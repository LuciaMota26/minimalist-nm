import 'package:minimalist_nm/day_summary.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/day_result.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/workouts.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  final day = DayKey(2026, 1, 1);
  final today = day.shift(1);
  const goals = {
    Metric.kcal: 2000.0,
    Metric.protein: 100.0,
    Metric.carbs: 200.0,
    Metric.fat: 50.0,
    Metric.water: 2000.0,
  };
  Dish dish({
    String id = 'lunch',
    DayKey? date,
    double kcal = 2000,
    double protein = 100,
    double carbs = 200,
    double fat = 50,
  }) => Dish(
    id,
    date ?? day,
    meal: Meal.lunch,
    title: 'Lunch bowl',
    kcal: kcal,
    proteinG: protein,
    carbsG: carbs,
    fatG: fat,
  );
  Water drink(int ml, {DayKey? date, String id = 'glass'}) => Water(
    id,
    date ?? day,
    ml: ml,
    recordedAt: DateTime.utc(2026, 1, 2),
    offset: Duration.zero,
  );
  DayResult assess(
    Dish food, {
    int ml = 2000,
    Map<Metric, double> targets = goals,
  }) => DayResult.resolve(
    day: day,
    today: today,
    dishes: [food],
    water: [drink(ml)],
    targets: targets,
  );

  test('Inclusive thresholds and independent binary outcomes', () {
    for (final food in [
      dish(kcal: 1800, protein: 90, carbs: 160, fat: 40),
      dish(kcal: 2200, protein: 180, carbs: 240, fat: 60),
    ]) {
      final r = assess(food);
      expect(r.metrics.values.every((v) => v == Outcome.met), isTrue);
      expect(r.overall, Outcome.met);
    }
    for (final kcal in [1799.99, 2200.01]) {
      expect(assess(dish(kcal: kcal)).overall, Outcome.missed);
    }
    expect(assess(dish(protein: 89.999)).overall, Outcome.missed);
    expect(assess(dish(), ml: 1999).overall, Outcome.missed);
    for (final food in [
      dish(carbs: 159.99, fat: 60.01),
      dish(carbs: 240.01, fat: 39.99),
    ]) {
      final r = assess(food, ml: 2250);
      expect(r.metrics[Metric.fat], Outcome.missed);
      expect(r.metrics[Metric.carbs], Outcome.missed);
      expect(r.overall, Outcome.met);
    }
  });
  test('Unknown goals cannot produce a failure or a false overall result', () {
    for (final m in Metric.values) {
      final result = assess(dish(), targets: Map.of(goals)..remove(m));
      expect(result.metrics[m], Outcome.unknown);
      expect(
        result.overall,
        [Metric.carbs, Metric.fat].contains(m) ? Outcome.met : Outcome.unknown,
      );
    }
  });
  test('Only closed local days with food qualify. Water uses the selected diary date.', () {
    for (final date in [day, day.shift(-1), today]) {
      final result = DayResult.resolve(
        day: day,
        today: date,
        dishes: [dish(date: date == today ? today : day)],
        water: [drink(2000)],
        targets: goals,
      );
      expect(result.overall, Outcome.unknown);
      expect(result.metrics.values.toSet(), {Outcome.unknown});
    }
    final result = DayResult.resolve(
      day: day,
      today: today,
      dishes: [
        dish(),
        dish(date: today),
      ],
      water: [drink(2000, date: today)],
      targets: goals,
    );
    expect(result.metrics[Metric.kcal], Outcome.met);
    expect(result.metrics[Metric.water], Outcome.missed);
    expect(result.overall, Outcome.missed);
  });

  late BodyStore body;
  late MemoryRepository<Dish> dishes;
  late ClosedDays history;
  late DateTime now;
  late DiaryClock clock;
  setUp(() async {
    body = BodyStore.memory();
    dishes = MemoryRepository<Dish>();
    now = DateTime.utc(2026, 1, 1, 23);
    clock = DiaryClock(now: () => now, offset: const Duration(hours: 1));
    history = ClosedDays(body, dishes, clock);
    await body.saveTargets(day, goals, null);
  });
  test(
    'Local midnight, partial meal, corrected hydration and last dish removed',
    () async {
      await dishes.put(dish());
      now = now.subtract(const Duration(seconds: 1));
      expect((await history.read(day)).overall, Outcome.unknown);
      now = now.add(const Duration(seconds: 1));
      expect((await history.read(day)).overall, Outcome.missed);
      await body.water.put(drink(1750));
      await body.water.put(drink(250, id: 'extra'));
      expect((await history.read(day)).overall, Outcome.met);
      await dishes.put(dish(id: 'second', kcal: 250));
      expect((await history.read(day)).overall, Outcome.missed);
      await dishes.remove(day, 'second');
      expect((await history.read(day)).overall, Outcome.met);
      await dishes.remove(day, 'lunch');
      expect((await history.read(day)).overall, Outcome.unknown);
    },
  );

  test(
    'Historical budget uses that date’s exercise, overrides and snapshot',
    () async {
      await body.saveProfile(
        day,
        Profile(
          birth: DayKey(1996, 1, 1),
          heightCm: 160,
          sex: Sex.male,
          goal: Goal.maintain,
          activity: ActivityLevel.low,
        ),
      );
      await body.saveEntry(Weight(day, 58.5));
      await body.saveExercisePercent(day, 40);
      await dishes.put(dish(kcal: 2300, protein: 98));
      await body.water.put(drink(2000));
      await body.saveTargets(today, {
        Metric.kcal: 3000,
        Metric.water: 3000,
      }, null);
      await body.saveExercisePercent(today, 0);
      final run = Workout(
        'run',
        sport: Sport.running,
        source: WorkoutSource.manual,
        start: DateTime.utc(2026, 1, 1, 12),
        end: DateTime.utc(2026, 1, 1, 13),
        offset: Duration.zero,
        activeKcal: 512,
      );
      await body.workouts.save(Session(run, Effort.moderate, null));
      final r = await history.read(day);
      expect(r.metrics[Metric.kcal], Outcome.met);
      expect(r.metrics[Metric.protein], Outcome.missed);
      expect(r.metrics[Metric.water], Outcome.met);
      await body.workouts.remove(run);
      final edited = await history.read(day);
      expect(edited.metrics[Metric.kcal], Outcome.missed);
      expect(edited.metrics[Metric.protein], Outcome.met);
    },
  );
  testWidgets('Progress shows yesterday and refreshes after a past edit', (
    t,
  ) async {
    await dishes.put(dish(fat: 20));
    await body.water.put(drink(2000));
    await t.pumpWidget(NutriMate(body: body, clock: clock, dishes: dishes));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> tab(String label) => tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(label),
      ),
    );
    Finder detail(String text) =>
        find.descendant(of: find.byType(DaySummary), matching: find.text(text));
    await tab('Progress');
    expect(find.text('2026-01-01'), findsOneWidget);
    expect(detail('Met'), findsOneWidget);
    await t.ensureVisible(find.text('Daily goals'));
    await t.pumpAndSettle();
    await tap(find.text('Daily goals'));
    expect(detail('Met'), findsNWidgets(5));
    expect(detail('Not met'), findsOneWidget);
    await tab('Diary');
    await dishes.remove(day, 'lunch');
    await tab('Progress');
    expect(detail('Unassessed'), findsWidgets);
  });
}
