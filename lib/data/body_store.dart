import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

import 'day_key.dart';
import 'events.dart';
import 'health_sync.dart';
import 'reminders.dart';
import 'water_store.dart';
import 'workouts.dart';

part 'base_targets.dart';
part 'daily_budget.dart';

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

/// Fit Generation, Imagen22.png. All measurements are in centimetres.
class FatEstimate {
  final String method;
  final double percent;
  const FatEstimate(this.method, this.percent);

  static FatEstimate calculate(Measurements m, Sex sex) {
    final female = sex == Sex.female;
    if (female && m.hipsCm == null) throw ArgumentError('Hips required');
    final span = m.waistCm + (female ? m.hipsCm! : 0) - m.neckCm;
    if (span <= 0) throw ArgumentError('Invalid circumference difference');
    double log10(double v) => math.log(v) / math.ln10;
    final density = female
        ? 1.29579 - 0.35004 * log10(span) + 0.22100 * log10(m.heightCm)
        : 1.0324 - 0.19077 * log10(span) + 0.15456 * log10(m.heightCm);
    final result = 495 / density - 450;
    if (!result.isFinite || result <= 0 || result >= 100) {
      throw ArgumentError('Invalid percentage');
    }
    return FatEstimate(female ? 'fg-v1-female' : 'fg-v1-male', result);
  }
}

class DuplicateEntry implements Exception {
  const DuplicateEntry();
}

class BodyHistory {
  final Map<DayKey, Profile> profiles = {};
  final Map<DayKey, Weight> weights = {};
  final Map<DayKey, Measurements> measurements = {};
  final estimates = <DayKey, FatEstimate>{};
  Profile? forMeasurement(DayKey day) =>
      profileOn(day) ??
      (profiles.isEmpty
          ? null
          : profiles[(profiles.keys.toList()..sort()).last]);

  FatEstimate? estimateOn(DayKey day) {
    if (estimates.containsKey(day)) return estimates[day];
    final m = measurements[day];
    final p = forMeasurement(day);
    if (m == null || p == null) return null;
    try {
      return FatEstimate.calculate(m, p.sex);
    } on ArgumentError {
      return null;
    }
  }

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
  final reminders = Reminders();
  late final workouts = WorkoutStore(_owner);
  late final health = HealthSync(workouts);
  late final water = WaterStore(_owner);
  final snapshots = <DayKey, BaseTargets>{};
  Future<void> load([DayKey? today]) async {
    final owner = _owner;
    if (owner == null) {
      if (today != null) {
        await reminders.weight(today, history.weights.containsKey(today));
      }
      return;
    }
    await water.load();
    final results = await Future.wait([
      for (final name in ['profiles', 'weights', 'measurements', 'targets'])
        owner.collection(name).get(const GetOptions(source: Source.server)),
    ]);
    for (final doc in results[3].docs) {
      snapshots[DayKey.parse(doc.id)] = BaseTargets.decode(doc.data());
    }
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
      if (m['method'] != null) {
        history.estimates[day] = FatEstimate(
          m['method'] as String,
          (m['percent'] as num).toDouble(),
        );
      }
      history.measurements[day] = Measurements(
        day,
        neckCm: (m['neckCm'] as num).toDouble(),
        waistCm: (m['waistCm'] as num).toDouble(),
        heightCm: (m['heightCm'] as num).toDouble(),
        hipsCm: (m['hipsCm'] as num?)?.toDouble(),
      );
    }
    if (today != null) {
      await reminders.weight(today, history.weights.containsKey(today));
    }
    if (today != null && !snapshots.containsKey(today)) {
      final prior = targetsOn(today);
      await saveTargets(today, prior.manual, prior.share);
    }
  }

  Future<void> saveProfile(DayKey today, Profile p) async {
    if (p.birth.compareTo(today) >= 0) {
      throw ArgumentError('Birth date must precede today');
    }
    final next = preview(today, profile: p);
    final owner = _owner;
    if (owner != null) {
      final batch = owner.firestore.batch();
      batch.set(owner.collection('profiles').doc(today.toString()), p.encode());
      batch.set(
        owner.collection('targets').doc(today.toString()),
        next.encode(),
      );
      await batch.commit();
    }
    snapshots[today] = next;
    history.profiles[today] = p;
  }

  Future<void> saveEntry(
    Event entry, {
    DayKey? today,
    bool replace = false,
  }) async {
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
    FatEstimate? estimate;
    if (entry is Measurements) {
      final p = history.forMeasurement(day);
      if (p != null) {
        estimate = FatEstimate.calculate(entry, p.sex);
        fields['method'] = estimate.method;
        fields['percent'] = estimate.percent;
      }
    }
    final effective = today ?? day;
    final next = entry is Weight ? preview(effective, weight: entry) : null;
    final owner = _owner;
    if (owner != null) {
      final doc = owner.collection(name).doc(day.toString());
      await owner.firestore.runTransaction((tx) async {
        if (!replace && (await tx.get(doc)).exists) {
          throw const DuplicateEntry();
        }
        tx.set(doc, fields);
        if (next != null) {
          tx.set(
            owner.collection('targets').doc(effective.toString()),
            next.encode(),
          );
        }
      });
    }
    if (next != null) snapshots[effective] = next;
    if (entry is Weight) {
      history.weights[day] = entry;
      await reminders.weight(day, true);
    }
    if (entry is Measurements) history.measurements[day] = entry;
    if (estimate != null) history.estimates[day] = estimate;
  }
}
