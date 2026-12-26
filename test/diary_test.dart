import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/main.dart';

void main() {
  testWidgets(
    'Switching days updates meal totals, energy, macros and goals together',
    (tester) async {
      final repo = MemoryRepository<Dish>();
      final clock = DiaryClock(now: () => DateTime(2026, 1, 1, 12));
      final today = clock.today;
      for (final id in ['Rice', 'Beans']) {
        await repo.put(
          Dish(
            id,
            today,
            meal: Meal.lunch,
            title: id,
            kcal: 300,
            proteinG: 10,
            carbsG: 40,
            fatG: 5,
          ),
        );
      }
      await repo.put(
        Dish(
          'toast',
          today.shift(-1),
          meal: Meal.breakfast,
          title: 'Toast',
          kcal: 120,
          proteinG: 4,
          carbsG: 18,
          fatG: 3,
        ),
      );
      await tester.pumpWidget(
        NutriMate(
          clock: clock,
          dishes: repo,
          targets: (d) => (
            kcal: d == today ? 500.0 : 1000.0,
            protein: 100.0,
            carbs: 200.0,
            fat: 50.0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('600 kcal'), findsOneWidget);
      expect(find.text('100 kcal over'), findsOneWidget);
      expect(find.text('20 / 100 g'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_right),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Previous day'));
      await tester.pumpAndSettle();
      expect(find.text('Toast'), findsOneWidget);
      expect(find.text('Rice'), findsNothing);
      expect(find.text('880 kcal left'), findsOneWidget);
      expect(find.text('4 / 100 g'), findsOneWidget);
      expect(find.text('18 / 200 g'), findsOneWidget);
      expect(find.text('3 / 50 g'), findsOneWidget);
      expect(
        tester
            .widgetList<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .map((w) => w.value),
        [.04, .09, .06],
      );
      await tester.tap(find.text('Water').last);
      await tester.pumpAndSettle();
      expect(find.text('Yesterday'), findsOneWidget);
      await tester.tap(find.byTooltip('Next day'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Diary').last);
      await tester.pumpAndSettle();
      expect(find.text('600 kcal'), findsOneWidget);
    },
  );
  testWidgets('No invented goals and the calendar rejects future days', (
    tester,
  ) async {
    await tester.pumpWidget(
      NutriMate(clock: DiaryClock(now: () => DateTime(2026, 2, 2))),
    );
    await tester.pumpAndSettle();
    expect(find.text('No target set'), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CalendarDatePicker>(find.byType(CalendarDatePicker))
          .lastDate,
      DateTime(2026, 2, 2),
    );
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday'), findsOneWidget);
  });
}
