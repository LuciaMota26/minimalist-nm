import 'dart:io';

import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';
import 'workouts.dart';

class HealthBridge {
  const HealthBridge();
  static const channel = MethodChannel('onyx/health');
  Future<void> request() async {
    await channel.invokeMethod('request');
  }

  Future<Map> read(DayKey day, List<Session> manual) async {
    if (!Platform.isAndroid) return {'state': 'unavailable'};
    return (await channel.invokeMapMethod('read', {
      'day': day.toString(),
      'manual': [
        for (final s in manual)
          if (!s.workout.sport.local)
            {
              'id': s.workout.id,
              'start': s.workout.startUtc.millisecondsSinceEpoch,
              'end': s.workout.endUtc.millisecondsSinceEpoch,
            },
      ],
    }))!;
  }
}

class ActivityDay {
  final String state;
  final int? steps;
  final List<int> hours;
  final List<Session> sessions;
  final List<String> missing;
  ActivityDay(this.state, this.steps, this.hours, this.sessions, this.missing);
}

class HealthSync {
  final WorkoutStore store;
  final HealthBridge bridge;
  HealthSync(this.store, {this.bridge = const HealthBridge()});
  final _memory = <DayKey, Map<String, dynamic>>{};
  DocumentReference<Map<String, dynamic>>? _doc(DayKey day) =>
      store.owner?.collection('healthDays').doc(day.toString());

  Future<void> ignore(Workout w) async {
    final ref = _doc(w.day);
    if (ref == null) {
      final cache = _memory.putIfAbsent(w.day, () => {});
      cache['ignored'] = [...?cache['ignored'] as List?, w.id];
    } else {
      await ref.set({
        'ignored': FieldValue.arrayUnion([w.id]),
      }, SetOptions(merge: true));
    }
  }

  Future<Map<String, dynamic>> _saved(DayKey day) async {
    final ref = _doc(day);
    return ref == null
        ? _memory.putIfAbsent(day, () => {})
        : (await ref.get(const GetOptions(source: Source.server))).data() ??
              <String, dynamic>{};
  }

  /// Read history without prompting for permissions or modifying imported data.
  Future<List<Session>> savedSessions(DayKey day, double? kg) async {
    final (manual, cache) = await (store.read(day), _saved(day)).wait;
    return merge(day, manual, cache, kg);
  }

  Future<ActivityDay> sync(DayKey day, double? kg) async {
    final manual = await store.read(day);
    final ref = _doc(day);
    final cache = await _saved(day);
    var state = 'error';
    var missing = <String>[];
    try {
      final result = await bridge.read(day, manual);
      state = result['state'] as String;
      missing = List<String>.from(result['missing'] ?? []);
      final update = <String, dynamic>{
        if (result.containsKey('steps') || result['emptySteps'] == true) ...{
          'steps': result['steps'],
          'hours': result['hours'] ?? <int>[],
        },
        if (result.containsKey('rows'))
          'rows': [
            for (final row in result['rows'] as List)
              Map<String, dynamic>.from(row as Map),
          ],
        if (result.containsKey('matches'))
          'matches': [
            for (final s in manual)
              if (result['matches'][s.workout.id] != null)
                {
                  'id': s.workout.id,
                  'start': s.workout.startUtc.millisecondsSinceEpoch,
                  'end': s.workout.endUtc.millisecondsSinceEpoch,
                  'sport': s.workout.sport.name,
                  'kcal': result['matches'][s.workout.id],
                },
          ],
      };
      if (update.isNotEmpty) {
        await ref?.set(update, SetOptions(merge: true));
        cache.addAll(update);
      }
    } on MissingPluginException {
      state = 'unavailable';
    } on PlatformException {
      state = 'error';
    } on FirebaseException {
      state = 'error';
    }
    return ActivityDay(
      state,
      cache['steps'] as int?,
      List<int>.from(cache['hours'] ?? []),
      merge(day, manual, cache, kg),
      missing,
    );
  }

  static List<Session> merge(
    DayKey day,
    List<Session> manual,
    Map cache,
    double? kg,
  ) {
    final list = <Session>[];
    for (final s in manual) {
      final w = s.workout;
      final match = (cache['matches'] as List? ?? [])
          .where(
            (m) =>
                m['id'] == w.id &&
                m['sport'] == w.sport.name &&
                m['start'] == w.startUtc.millisecondsSinceEpoch &&
                m['end'] == w.endUtc.millisecondsSinceEpoch,
          )
          .firstOrNull;
      final energy =
          w.activeKcal ??
          w.sport.energy(
            minutes: s.minutes,
            kg: kg,
            km: s.km,
            effort: s.effort,
            healthKcal: (match?['kcal'] as num?)?.toDouble(),
          );
      list.add(
        Session(
          Workout(
            w.id,
            sport: w.sport,
            source: w.source,
            start: w.startUtc,
            end: w.endUtc,
            offset: w.offset,
            activeKcal: energy,
          ),
          s.effort,
          s.km,
        ),
      );
    }
    final rows = cache['rows'] as List? ?? [];
    final ignored = (cache['ignored'] as List? ?? []).toSet();
    final hidden = rows.where((r) => ignored.contains(r['id'])).toList();
    final seen = <String>{};
    for (final r in rows) {
      if (hidden.any(
        (h) =>
            h['sport'] == r['sport'] &&
            h['start'] < r['end'] &&
            r['start'] < h['end'],
      )) {
        continue;
      }
      final id = r['id'] as String;
      if (!seen.add(id)) continue;
      final sport = Sport.values.byName(r['sport']);
      final start = DateTime.fromMillisecondsSinceEpoch(
        r['start'],
        isUtc: true,
      );
      final end = DateTime.fromMillisecondsSinceEpoch(r['end'], isUtc: true);
      final offset = Duration(minutes: r['offset']);
      if (!end.isAfter(start) || DayKey.at(start, offset: offset) != day) {
        continue;
      }
      final km = (r['km'] as num?)?.toDouble();
      final minutes = end.difference(start).inMilliseconds / 60000;
      final kcal = sport.energy(
        minutes: minutes,
        kg: kg,
        km: km,
        healthKcal: (r['kcal'] as num?)?.toDouble(),
      );
      final i = list.indexWhere((s) {
        final w = s.workout;
        return sport == w.sport &&
            start.isBefore(w.endUtc) &&
            w.startUtc.isBefore(end);
      });
      if (i >= 0) {
        final s = list[i], w = s.workout;
        if (w.activeKcal == null &&
            kcal != null &&
            !sport.local &&
            start == w.startUtc &&
            end == w.endUtc) {
          list[i] = Session(
            Workout(
              w.id,
              sport: sport,
              source: w.source,
              start: w.startUtc,
              end: w.endUtc,
              offset: w.offset,
              activeKcal: kcal,
            ),
            s.effort,
            s.km,
          );
        }
        continue;
      }
      list.add(
        Session(
          Workout(
            id,
            sport: sport,
            source: WorkoutSource.healthConnect,
            start: start,
            end: end,
            offset: offset,
            endOffset: Duration(minutes: r['endOffset'] ?? r['offset']),
            activeKcal: kcal,
          ),
          Effort.moderate,
          km,
        ),
      );
    }
    list.sort((a, b) => b.workout.startUtc.compareTo(a.workout.startUtc));
    return list;
  }
}
