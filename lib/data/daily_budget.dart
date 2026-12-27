part of 'body_store.dart';

/// Derived from immutable daily inputs. No exercise is written into base targets.
class DailyBudget {
  final Map<Metric, double> values;
  final double active, eligible, credit;
  final double? percent;
  final bool overlap, missingBaseline;
  const DailyBudget._(
    this.values,
    this.active,
    this.eligible,
    this.credit,
    this.percent,
    this.overlap,
    this.missingBaseline,
  );
  static const defaults = {
    Goal.lose: 25.0,
    Goal.maintain: 40.0,
    Goal.gain: 50.0,
  };

  static Map<Metric, double> scale(BaseTargets base, double credit) {
    final kcal = base.values[Metric.kcal];
    if (kcal == null || credit == 0) return base.values;
    final factor = (kcal + credit) / kcal;
    return Map.unmodifiable({
      for (final e in base.values.entries)
        e.key: switch (e.key) {
          Metric.water => e.value,
          Metric.kcal => kcal + credit,
          _ => e.value * factor,
        },
    });
  }

  factory DailyBudget.calculate(
    DayKey day,
    BaseTargets base,
    Profile? profile,
    Iterable<Workout> sessions,
  ) {
    final percent = base.exercisePercent ?? defaults[profile?.goal];
    final rest = profile == null
        ? null
        : BaseTargets.resting(day, profile, base.kg);
    final routine = rest == null
        ? null
        : rest *
              (BaseTargets.factors[profile!.activity]! - 1) /
              Duration.microsecondsPerDay;
    final intervals = sessions
        .where((w) => w.day == day && w.activeKcal != null)
        .toList();
    final edges = {
      for (final w in intervals) ...[w.startUtc, w.endUtc],
    }.toList()..sort();
    var active = 0.0, eligible = 0.0;
    var overlap = false;
    // Integrate the highest active rate per disjoint interval. Steps never enter this sum.
    for (var i = 1; i < edges.length; i++) {
      final a = edges[i - 1], b = edges[i];
      final span = b.difference(a).inMicroseconds;
      var rate = 0.0;
      var count = 0;
      for (final w in intervals) {
        if (!w.startUtc.isBefore(b) || !w.endUtc.isAfter(a)) continue;
        count++;
        rate = math.max(
          rate,
          w.activeKcal! / w.endUtc.difference(w.startUtc).inMicroseconds,
        );
      }
      if (count > 1) overlap = true;
      active += rate * span;
      if (routine != null) eligible += math.max(0.0, rate - routine) * span;
    }
    final missing =
        intervals.isNotEmpty &&
        (routine == null ||
            percent == null ||
            base.values[Metric.kcal] == null);
    final credit = missing ? 0.0 : eligible * (percent ?? 0) / 100;
    return DailyBudget._(
      scale(base, credit),
      active,
      eligible,
      credit,
      percent,
      overlap,
      missing,
    );
  }
}

extension ExerciseTargets on BodyStore {
  DailyBudget budgetOn(DayKey day, Iterable<Workout> sessions) {
    final base = targetsOn(day);
    return DailyBudget.calculate(
      day,
      base,
      history.profiles[base.revision],
      sessions,
    );
  }

  Future<void> saveExercisePercent(DayKey day, double? percent) async {
    if (percent != null && (!percent.isFinite || percent < 0 || percent > 100)) {
      throw ArgumentError('Expected 0 to 100 percent');
    }
    final next = targetsOn(day).withExercise(percent);
    await _owner?.collection('targets').doc(day.toString()).set(next.encode());
    snapshots[day] = next;
  }
}
