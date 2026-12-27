import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  final day = DayKey(2026, 1, 1);
  final next = day.shift(1);
  late BodyStore store;
  Profile profile(Goal goal, {ActivityLevel level = ActivityLevel.low}) =>
      Profile(
        birth: DayKey(1996, 1, 1),
        heightCm: 160,
        sex: Sex.male,
        goal: goal,
        activity: level,
      );
  const manual = {
    Metric.kcal: 2000.0,
    Metric.protein: 100.0,
    Metric.water: 1750.0,
  };
  Workout workout(
    int minute,
    int duration,
    double? kcal, {
    String id = 'run',
    int shift = 0,
  }) {
    final a = DateTime.utc(2026, 1, 1 + shift, 10, minute);
    return Workout(
      id,
      sport: Sport.running,
      source: WorkoutSource.manual,
      start: a,
      end: a.add(Duration(minutes: duration)),
      offset: Duration.zero,
      activeKcal: kcal,
    );
  }

  setUp(() async {
    store = BodyStore.memory();
    await store.saveProfile(day, profile(Goal.lose));
    await store.saveEntry(Weight(day, 58.5));
    await store.saveTargets(day, manual, null);
  });
  test('500 eligible kcal at 40% adjusts macros proportionally without changing base or water', () async {
    await store.saveExercisePercent(day, 40);
    // Rest = 1440, above-rest routine = 288 per day = 12 in one hour.
    final result = store.budgetOn(day, [workout(0, 60, 512)]);
    expect(result.active, closeTo(512, 1e-8));
    expect(result.eligible, closeTo(500, 1e-8));
    expect(result.credit, closeTo(200, 1e-8));
    expect(result.values[Metric.kcal], closeTo(2200, 1e-8));
    for (final metric in [Metric.protein, Metric.carbs, Metric.fat]) {
      expect(
        result.values[metric],
        closeTo(store.targetsOn(day).values[metric]! * 1.1, 1e-8),
      );
    }
    expect(result.values[Metric.water], 1750);
    expect(store.targetsOn(day).manual, manual);
    expect(store.budgetOn(day, []).values[Metric.kcal], 2000);
  });
  test('Duplicates and partial overlaps count highest rate once, independent of order', () {
    final a = workout(0, 60, 600);
    final b = workout(30, 60, 300, id: 'bike');
    for (final list in [
      [a, b, a],
      [b, a],
    ]) {
      final result = store.budgetOn(day, list);
      expect(result.active, closeTo(750, 1e-8));
      expect(result.eligible, closeTo(732, 1e-8));
      expect(result.overlap, isTrue);
      expect(result.credit, closeTo(183, 1e-8));
    }
    expect(store.budgetOn(day, [a, a]).credit, store.budgetOn(day, [a]).credit);
    expect(store.budgetOn(day, [workout(0, 60, 5)]).credit, 0);
    expect(
      store.budgetOn(day, [
        workout(0, 60, null),
        workout(0, 60, 500, shift: 1),
      ]).credit,
      0,
    );
  });
  test(
    'Dated rates survive edits, serialization, goal changes and reset',
    () async {
      expect(store.budgetOn(day, []).percent, 25);
      await store.saveExercisePercent(day, 0);
      await store.saveEntry(Weight(next, 59));
      await store.saveProfile(next, profile(Goal.gain));
      await store.saveTargets(next, manual, 60);
      expect(
        BaseTargets.decode(store.targetsOn(next).encode()).exercisePercent,
        0,
      );
      expect(store.budgetOn(next, [workout(0, 60, 512, shift: 1)]).credit, 0);
      await store.saveExercisePercent(next, null);
      expect(store.budgetOn(next, []).percent, 50);
      expect(store.budgetOn(day, []).percent, 0);
      await store.saveProfile(
        next,
        profile(Goal.maintain, level: ActivityLevel.high),
      );
      expect(store.budgetOn(next, []).percent, 40);
      expect(
        store.budgetOn(next, [workout(0, 60, 512, shift: 1)]).eligible,
        lessThan(500),
      );
      for (final n in [-1.0, 101.0, double.nan]) {
        await expectLater(
          store.saveExercisePercent(next, n),
          throwsArgumentError,
        );
      }
    },
  );
  test('No invented credit without profile or weight', () async {
    final empty = BodyStore.memory();
    await empty.saveTargets(day, manual, null);
    final result = empty.budgetOn(day, [workout(0, 30, 300)]);
    expect(result.missingBaseline, isTrue);
    expect(result.credit, 0);
  });
  testWidgets('Diary follows add, edit, override, reset and deletion', (
    t,
  ) async {
    await t.pumpWidget(
      NutriMate(
        body: store,
        clock: DiaryClock(now: () => DateTime(2026, 1, 1, 14)),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Future<void> tab(String name) => tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text(name),
      ),
    );
    Future<void> check(int kcal) async {
      await tab('Diary');
      expect(find.text('of $kcal kcal'), findsOneWidget);
    }

    await tab('Activity');
    await tap(find.text('Add workout'));
    await tap(find.text('Save'));
    await check(2014);
    await tab('Activity');
    await tap(find.text('Walking'));
    await t.enterText(find.byType(TextFormField).first, '60');
    await tap(find.text('Save'));
    await check(2028);
    await tab('Settings');
    await tap(find.text('Exercise adjustment'));
    await t.enterText(find.byType(TextFormField), '0');
    await tap(find.text('Save'));
    await check(2000);
    await tab('Settings');
    await tap(find.text('Exercise adjustment'));
    await tap(find.text('Reset to automatic'));
    await check(2028);
    await tab('Activity');
    await tap(find.text('Walking'));
    await tap(find.text('Delete workout'));
    await tap(find.text('Delete'));
    await check(2000);
  });
}
