import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/workouts.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  final day = DayKey(2026, 1, 1);
  test('All sports use their own source, no invented energy', () {
    const mets = {
      Sport.walking: 3.0,
      Sport.running: 8.5,
      Sport.cycling: 6.8,
      Sport.strengthTraining: 3.5,
      Sport.hiit: 8.0,
      Sport.swimming: 5.8,
      Sport.yoga: 2.3,
      Sport.crossFit: 8.0,
    };
    for (final s in Sport.values) {
      final met = mets[s];
      expect(s.energy(minutes: 60, kg: null), isNull);
      expect(
        s.energy(minutes: 60, kg: 60, healthKcal: 123),
        closeTo(met == null ? 123 : (met - 1) * 63, .001),
      );
      if (met == null) expect(s.energy(minutes: 60, kg: 60), isNull);
    }
  });
  test('Distance bands and intensity apply to net energy', () {
    for (final (sport, km, met) in [
      (Sport.walking, 4.8, 4.8),
      (Sport.running, 10.0, 9.3),
      (Sport.cycling, 22.0, 10.0),
      (Sport.swimming, 1.0, 8.0),
    ]) {
      expect(
        sport.energy(minutes: 60, kg: 60, km: km, effort: Effort.light),
        closeTo((met - 1) * 63 * .75, .001),
      );
    }
    expect(() => Sport.running.energy(minutes: 0, kg: 60), throwsArgumentError);
    expect(
      () => Sport.walking.energy(minutes: 10, kg: 60, km: -1),
      throwsArgumentError,
    );
  });
  testWidgets('Log, update and remove a manual session', (t) async {
    final body = BodyStore.memory();
    await body.saveEntry(Weight(day, 60));
    await t.pumpWidget(
      NutriMate(
        body: body,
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

    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Activity'),
      ),
    );
    await tap(find.text('Add workout'));
    await tap(find.text('Save'));
    final first = (await body.workouts.read(day)).single;
    expect(first.workout.activeKcal, 63);
    final copy = Session.decode(first.workout.id, first.encode());
    expect(copy.time, '13:30');
    expect(copy.workout.day, day);
    await tap(find.text('Walking'));
    await t.enterText(find.byType(TextFormField).first, '60');
    await tap(find.text('Save'));
    expect((await body.workouts.read(day)).single.workout.activeKcal, 126);
    await tap(find.text('Walking'));
    await tap(find.text('Delete workout'));
    await tap(find.text('Delete'));
    expect(await body.workouts.read(day), isEmpty);
  });
}
