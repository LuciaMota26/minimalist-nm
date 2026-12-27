import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';

enum Goal {
  lose('Lose weight'),
  maintain('Maintain weight'),
  gain('Gain muscle');

  const Goal(this.label);
  final String label;
}

enum ActivityLevel { low, light, moderate, high }

enum Sex { female, male }

class Profile {
  final DayKey birth;
  final double heightCm;
  final Sex sex;
  final Goal goal;
  final ActivityLevel activity;
  final double? targetKg, targetFat;
  Profile({
    required this.birth,
    required this.heightCm,
    required this.sex,
    required this.goal,
    required this.activity,
    this.targetKg,
    this.targetFat,
  }) {
    if ([heightCm, ?targetKg, ?targetFat].any((n) => !n.isFinite || n <= 0) ||
        (targetFat ?? 0) >= 100) {
      throw ArgumentError('Invalid profile measurements');
    }
  }
  Map<String, dynamic> encode() => {
    'birth': birth.toString(),
    'heightCm': heightCm,
    'sex': sex.name,
    'goal': goal.name,
    'activity': activity.name,
    'targetKg': targetKg,
    'targetFat': targetFat,
  };
  factory Profile.decode(Map<String, dynamic> m) => Profile(
    birth: DayKey.parse(m['birth']),
    heightCm: (m['heightCm'] as num).toDouble(),
    sex: Sex.values.byName(m['sex']),
    goal: Goal.values.byName(m['goal']),
    activity: ActivityLevel.values.byName(m['activity']),
    targetKg: (m['targetKg'] as num?)?.toDouble(),
    targetFat: (m['targetFat'] as num?)?.toDouble(),
  );
}

class DuplicateEntry implements Exception {
  const DuplicateEntry();
}

class BodyHistory {
  final Map<DayKey, Profile> profiles = {};
  final Map<DayKey, Weight> weights = {};
  final Map<DayKey, Measurements> measurements = {};
  Profile? profileOn(DayKey date) {
    final keys = profiles.keys.where((k) => k.compareTo(date) <= 0).toList()
      ..sort();
    return keys.isEmpty ? null : profiles[keys.last];
  }
}

/// A null owner provides an isolated in-memory store for widget tests.
class BodyStore {
  BodyStore.memory() : _owner = null;
  BodyStore.firestore(DocumentReference<Map<String, dynamic>> owner)
    : _owner = owner;
  final DocumentReference<Map<String, dynamic>>? _owner;
  final history = BodyHistory();
  Future<void> load() async {
    final owner = _owner;
    if (owner == null) return;
    final results = await Future.wait([
      for (final name in ['profiles', 'weights', 'measurements'])
        owner.collection(name).get(const GetOptions(source: Source.server)),
    ]);
    for (final doc in results[0].docs) {
      history.profiles[DayKey.parse(doc.id)] = Profile.decode(doc.data());
    }
    for (final doc in results[1].docs) {
      final day = DayKey.parse(doc.id);
      history.weights[day] = Weight(day, (doc['kg'] as num).toDouble());
    }
    for (final doc in results[2].docs) {
      final day = DayKey.parse(doc.id);
      final m = doc.data();
      history.measurements[day] = Measurements(
        day,
        neckCm: (m['neckCm'] as num).toDouble(),
        waistCm: (m['waistCm'] as num).toDouble(),
        heightCm: (m['heightCm'] as num).toDouble(),
        hipsCm: (m['hipsCm'] as num?)?.toDouble(),
      );
    }
  }

  Future<void> saveProfile(DayKey today, Profile p) async {
    if (p.birth.compareTo(today) >= 0) {
      throw ArgumentError('Birth date must precede today');
    }
    await _owner?.collection('profiles').doc(today.toString()).set(p.encode());
    history.profiles[today] = p;
  }

  Future<void> saveEntry(Event entry, {bool replace = false}) async {
    final day = entry.day;
    final (name, fields, exists) = switch (entry) {
      Weight w => (
        'weights',
        <String, dynamic>{'kg': w.kg},
        history.weights.containsKey(day),
      ),
      Measurements m => (
        'measurements',
        <String, dynamic>{
          'neckCm': m.neckCm,
          'waistCm': m.waistCm,
          'heightCm': m.heightCm,
          'hipsCm': m.hipsCm,
        },
        history.measurements.containsKey(day),
      ),
      _ => throw ArgumentError('Expected body entry'),
    };
    if (exists && !replace) throw const DuplicateEntry();
    final owner = _owner;
    if (owner != null) {
      final doc = owner.collection(name).doc(day.toString());
      await owner.firestore.runTransaction((tx) async {
        if (!replace && (await tx.get(doc)).exists) {
          throw const DuplicateEntry();
        }
        tx.set(doc, fields);
      });
    }
    if (entry is Weight) history.weights[day] = entry;
    if (entry is Measurements) history.measurements[day] = entry;
  }
}
