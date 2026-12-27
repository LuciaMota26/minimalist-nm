import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  final today = DayKey(2026, 1, 2);
  late BodyStore store;
  setUp(() => store = BodyStore.memory());
  test('Goals are dated and survive serialization', () async {
    Profile make(Goal goal, {double fat = 20}) => Profile(
      birth: DayKey(1990, 1, 1),
      heightCm: 170,
      sex: Sex.female,
      goal: goal,
      activity: ActivityLevel.light,
      targetFat: fat,
    );
    final p = make(Goal.maintain);
    expect(Profile.decode(p.encode()).encode(), p.encode());
    expect(() => make(Goal.gain, fat: 100), throwsArgumentError);
    await expectLater(store.saveProfile(p.birth, p), throwsArgumentError);
    await store.saveProfile(today.shift(-1), p);
    await store.saveProfile(today, make(Goal.gain));
    expect(store.history.profileOn(today.shift(-1)), p);
    expect(store.history.profileOn(today)?.goal, Goal.gain);
  });
  test('Same-day logs are independent and replacements explicit', () async {
    final tape = Measurements(today, neckCm: 32, waistCm: 78, heightCm: 170);
    await store.saveEntry(tape);
    expect(store.history.weights, isEmpty);
    await store.saveEntry(Weight(today, 65));
    for (final entry in <Event>[tape, Weight(today, 66)]) {
      await expectLater(store.saveEntry(entry), throwsA(isA<DuplicateEntry>()));
    }
    await store.saveEntry(Weight(today, 66), replace: true);
    expect(store.history.weights[today]?.kg, 66);
    expect(store.history.measurements[today], tape);
  });
  testWidgets('Weight alone, decimal comma and duplicate confirmation', (
    t,
  ) async {
    await t.pumpWidget(
      NutriMate(
        body: store,
        clock: DiaryClock(now: () => DateTime(2026, 1, 2)),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Progress'),
      ),
    );
    for (final value in ['65,4', '66']) {
      await t.ensureVisible(find.byTooltip('Log weight'));
      await t.pumpAndSettle();
      await tap(find.byTooltip('Log weight'));
      expect(find.byType(TextFormField), findsOneWidget);
      await t.enterText(find.byType(TextFormField), value);
      await tap(find.text('Save'));
    }
    expect(store.history.weights[today]?.kg, 65.4);
    await tap(find.text('Replace'));
    expect(store.history.weights[today]?.kg, 66);
    expect(store.history.measurements, isEmpty);
  });
}
