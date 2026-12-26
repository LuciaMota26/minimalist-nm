import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/estimate.dart';
import 'package:minimalist_nm/data/firestore_dishes.dart';
import 'package:minimalist_nm/estimate_panel.dart';
import 'package:minimalist_nm/main.dart';

class SampleEstimator implements MealEstimator {
  @override
  Future<Estimate> analyze(
    Uint8List photo,
    Estimate? previous,
    List<String> corrections,
  ) async => Estimate.parse(
    '{"food":true,"title":"Toast","kcal":125,"proteinG":5,"carbsG":18,"fatG":3}',
  );
}

void main() {
  final clock = DiaryClock(now: () => DateTime(2026, 1, 1));
  Dish sample(String id) => Dish(
    id,
    clock.today,
    meal: Meal.breakfast,
    title: id,
    kcal: 120.5,
    proteinG: 4,
    carbsG: 20,
    fatG: 3,
  );
  test(
    'Only title, category and nutrition fields cross the Firestore boundary',
    () {
      final data = FirestoreDishes.encode(sample('Toast'));
      expect(
        data.keys,
        unorderedEquals([
          'meal',
          'title',
          'kcal',
          'proteinG',
          'carbsG',
          'fatG',
        ]),
      );
      final restored = FirestoreDishes.decode('Toast', clock.today, data);
      expect(restored.kcal, 120.5);
      expect(restored.meal, Meal.breakfast);
      expect(restored.title, 'Toast');
    },
  );
  testWidgets(
    'Swipe only one dish, switch days and undo on the original date',
    (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = MemoryRepository<Dish>();
      await repo.put(sample('Toast'));
      await repo.put(sample('Egg'));
      await t.pumpWidget(NutriMate(clock: clock, dishes: repo));
      await t.pumpAndSettle();
      expect(find.text('241 kcal'), findsOneWidget);
      await t.timedDrag(
        find.text('Toast'),
        const Offset(-150, 0),
        const Duration(milliseconds: 350),
      );
      await t.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      expect(find.text('Toast'), findsNothing);
      expect(find.text('Egg'), findsOneWidget);
      expect(find.text('121 kcal'), findsOneWidget);
      await t.tap(find.byTooltip('Previous day'));
      await t.pumpAndSettle();
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(await repo.read(clock.today.shift(-1)), isEmpty);
      expect(find.text('Egg'), findsNothing);
      await t.tap(find.byTooltip('Next day'));
      await t.pumpAndSettle();
      expect(find.text('241 kcal'), findsOneWidget);
      expect(find.text('Toast'), findsOneWidget);
    },
  );
  testWidgets('Save locks while pending and keeps a failed draft for retry', (
    t,
  ) async {
    final saves = <Estimate>[];
    final writing = Completer<void>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EstimatePanel(
            photo: Uint8List(0),
            retake: () {},
            estimator: SampleEstimator(),
            save: (d) async {
              saves.add(d);
              if (saves.length == 1) {
                throw StateError('offline');
              }
              await writing.future;
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Save dish'));
    await t.pumpAndSettle();
    expect(find.text('Toast'), findsOneWidget);
    await t.tap(find.text('Retry save'));
    await t.pump();
    expect(saves.length, 2);
    expect(saves.first, same(saves.last));
    expect(find.text('Saving…'), findsOneWidget);
    expect(find.text('Save dish'), findsNothing);
    await t.pumpWidget(const SizedBox());
    writing.complete();
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
