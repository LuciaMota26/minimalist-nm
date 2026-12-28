import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/water_store.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  final today = DayKey(2026, 1, 2);
  final yesterday = today.shift(-1);
  var now = DateTime.utc(2026, 1, 1, 23, 30);
  final clock = DiaryClock(now: () => now, offset: const Duration(hours: 1));
  test('Retries, sorting, volume validation and original offset', () async {
    final water = WaterStore(null);
    final first = water.draft(today, clock);
    await water.put(first);
    await water.configure(330);
    await water.put(first);
    now = now.add(const Duration(minutes: 10));
    await water.put(water.draft(today, clock));
    final entries = await water.read(today);
    expect(entries.map((e) => e.ml), [330, 250]);
    expect(entries.last.offset, const Duration(hours: 1));
    expect(await water.read(yesterday), isEmpty);
    await expectLater(water.configure(0), throwsArgumentError);
    expect(water.quick, 330);
  });
  testWidgets('One quick action, target history, backfill and reset', (
    t,
  ) async {
    final store = BodyStore.memory();
    await store.saveTargets(yesterday, {Metric.water: 1500}, null);
    await store.saveTargets(today, {Metric.water: 250}, null);
    await t.pumpWidget(NutriMate(body: store, clock: clock));
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Finder tab(String name) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text(name),
    );
    await tap(tab('Water'));
    await tap(find.text('+ 250 ml'));
    expect(find.text('of 250 ml'), findsOneWidget);
    await tap(find.text('Edit volume'));
    await t.enterText(find.byType(TextFormField), '330');
    await tap(find.text('Save'));
    await tap(find.text('+ 330 ml'));
    expect(find.text('580 ml'), findsOneWidget);
    await tap(find.byTooltip('Previous day'));
    expect(find.text('of 1500 ml'), findsOneWidget);
    expect(find.text('No water logged'), findsOneWidget);
    await tap(find.text('+ 330 ml'));
    await tap(find.text('+ 330 ml'));
    final duplicates = await store.water.read(yesterday);
    expect(duplicates.length, 2);
    expect(find.text('660 ml'), findsOneWidget);
    final row = find.byType(Dismissible).first;
    await t.ensureVisible(row);
    await t.pumpAndSettle();
    await t.drag(row, const Offset(-550, 0));
    await t.pumpAndSettle();
    expect((await store.water.read(yesterday)).single.id, duplicates.last.id);
    expect(find.text('330 ml'), findsNWidgets(2));
    await tap(tab('Settings'));
    await tap(find.text('Quick add volume'));
    await tap(find.text('Reset to 250 ml'));
    await tap(tab('Water'));
    expect(find.text('+ 250 ml'), findsOneWidget);
    expect((await store.water.read(yesterday)).single.ml, 330);
    await tap(find.byTooltip('Next day'));
    expect(find.text('580 ml'), findsOneWidget);
    expect((await store.water.read(today)).length, 2);
  });
}
