import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';

enum Effort { light, moderate, vigorous }

extension SportDetails on Sport {
  String get label => switch (this) {
    Sport.hiit => 'HIIT',
    Sport.crossFit => 'CrossFit',
    Sport.strengthTraining => 'Strength Training',
    Sport.jumpRope => 'Jump Rope',
    _ => name[0].toUpperCase() + name.substring(1),
  };
  bool get distanceBased => const {
    Sport.walking,
    Sport.running,
    Sport.cycling,
    Sport.swimming,
  }.contains(this);
  bool get local => this != Sport.spinning && this != Sport.jumpRope;

  // NutriMate 3bf308b, physical_activity_calculator.dart. Speeds in km/h.
  double? energy({
    required num minutes,
    required double? kg,
    Effort effort = Effort.moderate,
    double? km,
    double? healthKcal,
  }) {
    if (!minutes.isFinite ||
        minutes <= 0 ||
        (km != null && (!distanceBased || km <= 0 || !km.isFinite))) {
      throw ArgumentError('Invalid duration or distance');
    }
    if (!local) {
      if (healthKcal != null && (!healthKcal.isFinite || healthKcal < 0)) {
        throw ArgumentError('Invalid active energy');
      }
      return healthKcal;
    }
    if (kg == null) return null;
    if (!kg.isFinite || kg <= 0) throw ArgumentError('Invalid weight');
    final speed = km == null ? null : km * 60 / minutes;
    final met = switch (this) {
      Sport.walking =>
        speed == null
            ? 3.0
            : speed < 3.2
            ? 2.8
            : speed < 4.8
            ? 3.5
            : speed < 6.4
            ? 4.8
            : 6.5,
      Sport.running =>
        speed == null
            ? 8.5
            : speed < 8
            ? 7.5
            : speed < 10
            ? 8.5
            : 9.3,
      Sport.cycling =>
        speed == null
            ? 6.8
            : speed < 16
            ? 4.0
            : speed < 19
            ? 6.8
            : speed < 22
            ? 7.8
            : 10.0,
      Sport.swimming =>
        speed == null || speed < 1
            ? 5.8
            : speed < 2
            ? 8.0
            : 10.0,
      Sport.strengthTraining => 3.5,
      Sport.hiit || Sport.crossFit => 8.0,
      Sport.yoga => 2.3,
      Sport.spinning || Sport.jumpRope => throw StateError('Provider required'),
    };
    final multiplier = switch (effort) {
      Effort.light => .75,
      Effort.moderate => 1.0,
      Effort.vigorous => 1.3,
    };
    return (met - 1) * multiplier * 3.5 * kg * minutes / 200;
  }
}

class Session {
  final Workout workout;
  final Effort effort;
  final double? km;
  Session(this.workout, this.effort, this.km);
  int get minutes => workout.endUtc.difference(workout.startUtc).inMinutes;
  DateTime get wall => workout.startUtc.add(workout.offset);
  String get time =>
      '${wall.hour.toString().padLeft(2, '0')}:${wall.minute.toString().padLeft(2, '0')}';
  String get pending =>
      workout.sport.local ? 'Weight needed' : 'Health Connect pending';
  Map<String, dynamic> encode() => {
    'sport': workout.sport.name,
    'start': Timestamp.fromDate(workout.startUtc),
    'minutes': minutes,
    'offset': workout.offset.inMinutes,
    'effort': effort.name,
    'km': km,
    'activeKcal': workout.activeKcal,
    'source': 'manual',
    'method': workout.sport.local ? 'met-v1' : 'healthConnect',
    'status': workout.activeKcal == null ? 'pending' : 'ready',
  };
  factory Session.decode(String id, Map<String, dynamic> data) {
    final start = (data['start'] as Timestamp).toDate().toUtc();
    return Session(
      Workout(
        id,
        sport: Sport.values.byName(data['sport']),
        source: WorkoutSource.manual,
        start: start,
        end: start.add(Duration(minutes: data['minutes'] as int)),
        offset: Duration(minutes: data['offset'] as int),
        activeKcal: (data['activeKcal'] as num?)?.toDouble(),
      ),
      Effort.values.byName(data['effort']),
      (data['km'] as num?)?.toDouble(),
    );
  }
}

class WorkoutStore {
  WorkoutStore(this.owner);
  final DocumentReference<Map<String, dynamic>>? owner;
  final _memory = <DayKey, Map<String, Session>>{};
  int _seq = 0;
  CollectionReference<Map<String, dynamic>> _docs(DayKey day) =>
      owner!.collection('days').doc(day.toString()).collection('workouts');
  String newId(DayKey day) =>
      owner == null ? 'manual-${_seq++}' : _docs(day).doc().id;
  Future<List<Session>> read(DayKey day) async {
    final list = owner == null
        ? <Session>[...?_memory[day]?.values]
        : (await _docs(day).get(const GetOptions(source: Source.server))).docs
              .map((d) => Session.decode(d.id, d.data()))
              .toList();
    list.sort((a, b) => b.workout.startUtc.compareTo(a.workout.startUtc));
    return list;
  }

  Future<void> save(Session s) async {
    final w = s.workout;
    if (owner == null) {
      (_memory[w.day] ??= {})[w.id] = s;
    } else {
      await _docs(w.day).doc(w.id).set(s.encode());
    }
  }

  Future<void> remove(Workout w) async {
    if (owner == null) {
      _memory[w.day]?.remove(w.id);
    } else {
      await _docs(w.day).doc(w.id).delete();
    }
  }
}
