import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/main.dart';
import 'package:minimalist_nm/onyx.dart';

void main() {
  testWidgets('Diary opens with all five meals', (tester) async {
    await tester.pumpWidget(const NutriMate());
    await tester.pumpAndSettle();
    for (final meal in ['Breakfast', 'Brunch', 'Lunch', 'Snack', 'Dinner']) {
      expect(find.text(meal), findsOneWidget);
    }
  });
  testWidgets('All tabs are reachable on a compact phone and Water uses ice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const NutriMate());
    for (final tab in [...TabPage.values.skip(1), TabPage.diary]) {
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(tab.label),
        ),
      );
      await tester.pumpAndSettle();
      final content = find.byKey(ValueKey(tab));
      expect(content, findsOneWidget);
      expect(
        Theme.of(tester.element(content)).colorScheme.primary,
        tab == TabPage.water ? Onyx.ice : Onyx.lime,
      );
      expect(tester.takeException(), isNull);
    }
  });
}
