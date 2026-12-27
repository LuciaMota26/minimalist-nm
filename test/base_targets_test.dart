import 'package:minimalist_nm/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/target_settings.dart';

void main() {
  final day = DayKey(2026, 1, 1);
  late BodyStore store;
  setUp(() => store = BodyStore.memory());
  Profile profile({
    Goal goal = Goal.maintain,
    ActivityLevel level = ActivityLevel.low,
  }) => Profile(
    birth: DayKey(1996, 1, 2),
    heightCm: 160,
    sex: Sex.female,
    goal: goal,
    activity: level,
  );
  test('Automatic targets use completed years and confirmed share', () async {
    await store.saveProfile(day, profile());
    expect(store.targetsOn(day).values, isEmpty);
    await store.saveEntry(Weight(day, 60));
    expect(store.targetsOn(day).values[Metric.kcal], closeTo(1294 * 1.2, .001));
    expect(store.targetsOn(day).values[Metric.water], isNull);
    await store.saveTargets(day, {}, 70);
    expect(store.targetsOn(day).values[Metric.water], 1400);
    expect(
      store.targetsOn(day.shift(1)).values[Metric.kcal],
      closeTo(1289 * 1.2, .001),
    );
    await expectLater(store.saveTargets(day, {}, 101), throwsArgumentError);
  });
  test(
    'Mixed overrides, reset, snapshot round trip and backdated weight',
    () async {
      await store.saveProfile(day, profile());
      await store.saveEntry(Weight(day, 60));
      await store.saveTargets(day, {
        Metric.kcal: 2000,
        Metric.protein: 100,
        Metric.water: 1750,
      }, 70);
      final frozen = store.targetsOn(day);
      expect(frozen.conflict, isTrue);
      expect(frozen.values[Metric.carbs], 225);
      expect(BaseTargets.decode(frozen.encode()).encode(), frozen.encode());
      final next = day.shift(1);
      await store.saveEntry(Weight(day, 61), today: next, replace: true);
      await store.saveProfile(
        next,
        profile(goal: Goal.gain, level: ActivityLevel.moderate),
      );
      expect(store.targetsOn(next).values, frozen.values);
      await store.saveTargets(next, {Metric.protein: 100}, 70);
      final updated = store.targetsOn(next);
      expect(updated.values[Metric.protein], 100);
      expect(updated.values[Metric.water], 1400);
      expect(updated.values[Metric.kcal], closeTo(1299 * 1.55 * 1.1, .001));
      await store.saveEntry(Weight(next, 62));
      expect(store.targetsOn(next).values[Metric.protein], 100);
      await store.saveTargets(next, {}, 70);
      expect(
        store.targetsOn(next).values[Metric.protein],
        closeTo(1309 * 1.55 * 1.1 * .25 / 4, .001),
      );
      expect(store.targetsOn(day).encode(), frozen.encode());
      expect(store.targetsOn(day.shift(-1)).values, isEmpty);
    },
  );
  testWidgets('Diary shows a manual macro without calories', (t) async {
    await store.saveTargets(day, {Metric.protein: 107}, null);
    await t.pumpWidget(
      NutriMate(
        body: store,
        clock: DiaryClock(now: () => DateTime(2026, 1, 1)),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('0 / 107 g'), findsOneWidget);
    expect(find.text('No target set'), findsOneWidget);
  });
  testWidgets('Edit and reset just one target', (t) async {
    await store.saveTargets(day, {Metric.kcal: 2000}, null);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TargetSettings(store: store, today: day, changed: () {}),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Protein');
    await t.enterText(find.byType(TextFormField), '105,5');
    await tap('Save');
    expect(store.targetsOn(day).values[Metric.protein], 105.5);
    await tap('Protein');
    await tap('Reset to automatic');
    expect(store.targetsOn(day).values[Metric.protein], 125);
  });
}
