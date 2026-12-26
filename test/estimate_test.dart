import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/estimate.dart';
import 'package:minimalist_nm/estimate_panel.dart';

const valid =
    '{"food":true,"title":"Two eggs","kcal":180,"proteinG":12.5,"carbsG":1,"fatG":13}';

class StubEstimator implements MealEstimator {
  final requests = <List<String>>[];
  final drafts = <Estimate?>[];
  final answers = <Completer<Estimate>>[];
  @override
  Future<Estimate> analyze(
    Uint8List photo,
    Estimate? previous,
    List<String> corrections,
  ) {
    requests.add(corrections);
    drafts.add(previous);
    final response = Completer<Estimate>();
    answers.add(response);
    return response.future;
  }
}

void main() {
  testWidgets(
    'A stalled first analysis can be retried without accepting a stale result',
    (tester) async {
      final stub = StubEstimator();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EstimatePanel(
              photo: Uint8List(0),
              retake: () {},
              estimator: stub,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 46));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(stub.requests.length, 2);
      stub.answers.last.complete(Estimate.parse(valid));
      await tester.pumpAndSettle();
      stub.answers.first.complete(
        Estimate.parse(valid.replaceFirst('180', '999')),
      );
      await tester.pumpAndSettle();
      expect(find.text('180 kcal'), findsOneWidget);
      expect(find.text('999 kcal'), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );

  test('Only complete, finite, nonnegative totals are accepted', () {
    expect(Estimate.parse(valid).proteinG, 12.5);
    for (final raw in [
      null,
      '',
      '[]',
      '{}',
      valid.replaceFirst('180', '-1'),
      valid.replaceFirst('180', '1e999'),
      valid.replaceFirst('180', '"180"'),
      valid.replaceFirst('Two eggs', '  '),
    ]) {
      expect(() => Estimate.parse(raw), throwsFormatException);
    }
    expect(() => Estimate.parse('{"food":false}'), throwsA(isA<NotFood>()));
  });
  testWidgets(
    'Spanish edits revise one draft and failed updates preserve the draft and input',
    (t) async {
      final stub = StubEstimator();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EstimatePanel(
              photo: Uint8List(0),
              retake: () {},
              estimator: stub,
            ),
          ),
        ),
      );
      expect(stub.requests.single, isEmpty);
      stub.answers.first.complete(Estimate.parse(valid));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Solo comí uno');
      await t.pump();
      await t.tap(find.text('Update estimate'));
      await t.pump();
      expect(stub.requests.last, ['Solo comí uno']);
      expect(stub.drafts.last!.kcal, 180);
      stub.answers.last.completeError(const FormatException());
      await t.pumpAndSettle();
      expect(find.text('180 kcal'), findsOneWidget);
      expect(find.text('Solo comí uno'), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pump();
      expect(stub.requests.last, ['Solo comí uno']);
      stub.answers.last.complete(
        Estimate.parse(
          valid.replaceFirst('180', '90').replaceFirst('Two eggs', 'One egg'),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('90 kcal'), findsOneWidget);
      expect(find.text('180 kcal'), findsNothing);
      await t.enterText(find.byType(TextField), 'Sin aceite');
      await t.pump();
      await t.tap(find.text('Update estimate'));
      await t.pump();
      expect(stub.requests.last, ['Solo comí uno', 'Sin aceite']);
      expect(stub.drafts.last!.title, 'One egg');
      await t.pumpWidget(const SizedBox());
      stub.answers.last.complete(Estimate.parse(valid));
      await t.pump();
      expect(t.takeException(), isNull);
    },
  );
}
