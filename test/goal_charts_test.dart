import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/day_result.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/day_summary.dart';
import 'package:minimalist_nm/goal_charts.dart';
import 'package:minimalist_nm/onyx.dart';

class FixtureDays extends ClosedDays {
  FixtureDays()
    : super(
        BodyStore.memory(),
        MemoryRepository<Dish>(),
        DiaryClock(now: () => DateTime(2026, 1, 25)),
      );
  final reads = <DayKey, int>{};
  bool fail = false;
  @override
  Future<DayResult> read(DayKey day) async {
    reads[day] = (reads[day] ?? 0) + 1;
    if (fail) throw StateError('unavailable');
    final index = DateTime.parse(day.toString()).weekday;
    return DayResult.resolve(
      day: day,
      today: clock.today,
      dishes: [
        if (index != 6)
          Dish(
            'one',
            day,
            meal: Meal.lunch,
            title: 'Sample',
            kcal: index == 1 ? 1000 : 2000,
            proteinG: index == 2 ? 50 : 100,
            carbsG: index == 3 ? 50 : 200,
            fatG: index == 4 ? 90 : 60,
          ),
      ],
      water: [
        if (index != 5)
          Water(
            'drink',
            day,
            ml: 2000,
            recordedAt: clock.now(),
            offset: Duration.zero,
          ),
      ],
      targets: const {
        Metric.kcal: 2000,
        Metric.protein: 100,
        Metric.carbs: 200,
        Metric.fat: 60,
        Metric.water: 2000,
      },
    );
  }
}

void main() {
  test(
    'Monday to Sunday, rolling month, leap day and earliest calendar date',
    () {
      final week = goalDays(DayKey(2026, 1, 1), GoalRange.weekly);
      expect(week.first, DayKey(2025, 12, 29));
      expect(week.last, DayKey(2026, 1, 4));
      expect(week.length, 7);
      final month = goalDays(DayKey(2024, 3, 1), GoalRange.monthly);
      expect(month.length, 30);
      expect(month.first, DayKey(2024, 2, 1));
      expect(month[28], DayKey(2024, 2, 29));
      expect(goalDays(DayKey(1, 1, 1), GoalRange.monthly), [DayKey(1, 1, 1)]);
    },
  );

  Widget view(FixtureDays source) => MaterialApp(
    home: Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          GoalCharts(day: source.clock.today.shift(-1), source: source),
        ],
      ),
    ),
  );
  testWidgets(
    'Every weekly and monthly mark matches its goal, with cached reads and selectable columns',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final source = FixtureDays();
      await t.pumpWidget(view(source));
      await t.pumpAndSettle();
      void verify(int count) {
        final matrix = t.widget<GoalMatrix>(find.byType(GoalMatrix));
        expect(matrix.data.length, count);
        for (final d in matrix.data) {
          final day = DateTime.parse(d.day.toString()).weekday;
          for (final (i, name) in [
            'overall',
            'kcal',
            'protein',
            'carbs',
            'fat',
            'water',
          ].indexed) {
            final cell = t.widget<Container>(
              find.byKey(ValueKey('${d.day}/$name')),
            );
            final miss = i == 0 ? [1, 2, 5].contains(day) : day == i;
            final expected =
                day == 6 || d.day.compareTo(source.clock.today) >= 0
                ? Onyx.unknown
                : miss
                ? Onyx.missed
                : Onyx.met;
            expect(
              (cell.decoration! as BoxDecoration).color,
              expected,
              reason: '${d.day} $name',
            );
          }
        }
        expect(t.takeException(), isNull);
      }

      Future<void> tap(Finder f) async {
        await t.tap(f);
        await t.pumpAndSettle();
      }

      verify(7);
      await tap(find.text('Monthly'));
      verify(30);
      expect(source.reads.values.every((v) => v == 1), isTrue);
      await tap(find.byKey(const ValueKey('2026-01-21/fat')));
      expect(
        t.widget<DaySummary>(find.byType(DaySummary)).data.day,
        DayKey(2026, 1, 21),
      );
      await tap(find.byTooltip('Previous period'));
      verify(30);
      await tap(find.byTooltip('Next period'));
      expect(
        t.widget<GoalMatrix>(find.byType(GoalMatrix)).data.last.day,
        DayKey(2026, 1, 24),
      );
      expect(
        t
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Next period',
              ),
            )
            .onPressed,
        isNull,
      );
      await tap(find.text('Weekly'));
      verify(7);
    },
  );
  testWidgets('A failed load can be retried without false results', (t) async {
    final source = FixtureDays()..fail = true;
    await t.pumpWidget(view(source));
    await t.pumpAndSettle();
    expect(find.byType(GoalMatrix), findsNothing);
    source.fail = false;
    await t.tap(find.textContaining('Retry'));
    await t.pumpAndSettle();
    expect(find.byType(GoalMatrix), findsOneWidget);
  });
}
