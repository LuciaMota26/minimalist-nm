import 'body_store.dart';
import 'day_key.dart';
import 'events.dart';

enum Outcome {
  met('Met'),
  missed('Not met'),
  unknown('Unassessed');

  const Outcome(this.label);
  final String label;
}

class DayResult {
  final DayKey day;
  final Map<Metric, Outcome> metrics;
  final Outcome overall;
  const DayResult._(this.day, this.metrics, this.overall);
  factory DayResult.unassessed(DayKey day) => DayResult._(
    day,
    Map.unmodifiable({for (final m in Metric.values) m: Outcome.unknown}),
    Outcome.unknown,
  );

  static const _limits = <Metric, (double, double?)>{
    Metric.kcal: (.9, 1.1),
    Metric.protein: (.9, null),
    Metric.carbs: (.8, 1.2),
    Metric.fat: (.8, 1.2),
    Metric.water: (1, null),
  };

  static Outcome _check(Metric metric, double total, double? target) {
    if (target == null || !target.isFinite || target <= 0 || !total.isFinite) {
      return Outcome.unknown;
    }
    final (min, max) = _limits[metric]!;
    final ratio = total / target;
    // Only absorb floating point error at inclusive boundaries, never round display values.
    const epsilon = 1e-12;
    return ratio + epsilon >= min && (max == null || ratio <= max + epsilon)
        ? Outcome.met
        : Outcome.missed;
  }

  factory DayResult.resolve({
    required DayKey day,
    required DayKey today,
    required Iterable<Dish> dishes,
    required Iterable<Water> water,
    required Map<Metric, double> targets,
  }) {
    if (day.compareTo(today) >= 0) return DayResult.unassessed(day);
    final totals = {for (final m in Metric.values) m: 0.0};
    var logged = false;
    for (final dish in dishes) {
      if (dish.day != day) continue;
      logged = true;
      totals[Metric.kcal] = totals[Metric.kcal]! + dish.kcal;
      totals[Metric.protein] = totals[Metric.protein]! + dish.proteinG;
      totals[Metric.carbs] = totals[Metric.carbs]! + dish.carbsG;
      totals[Metric.fat] = totals[Metric.fat]! + dish.fatG;
    }
    if (!logged) return DayResult.unassessed(day);
    for (final drink in water) {
      if (drink.day == day) {
        totals[Metric.water] = totals[Metric.water]! + drink.ml;
      }
    }
    final results = {
      for (final m in Metric.values) m: _check(m, totals[m]!, targets[m]),
    };
    final core = [
      results[Metric.kcal],
      results[Metric.protein],
      results[Metric.water],
    ];
    final overall = core.contains(Outcome.unknown)
        ? Outcome.unknown
        : core.contains(Outcome.missed)
        ? Outcome.missed
        : Outcome.met;
    return DayResult._(day, Map.unmodifiable(results), overall);
  }
}

/// Rebuild on every historical read. Never persist a score or refresh the device's health data here.
class ClosedDays {
  const ClosedDays(this.body, this.dishes, this.clock);
  final BodyStore body;
  final EventRepository<Dish> dishes;
  final DiaryClock clock;

  Future<DayResult> read(DayKey day) async {
    final today = clock.today;
    if (day.compareTo(today) >= 0) return DayResult.unassessed(day);
    final base = body.targetsOn(day);
    if (base.values.isEmpty) return DayResult.unassessed(day);
    final food = await dishes.read(day);
    if (food.isEmpty) return DayResult.unassessed(day);
    final (water, sessions) = await (
      body.water.read(day),
      body.health.savedSessions(day, base.kg),
    ).wait;
    final budget = body.budgetOn(day, sessions.map((s) => s.workout));
    return DayResult.resolve(
      day: day,
      today: today,
      dishes: food,
      water: water,
      targets: budget.values,
    );
  }
}
