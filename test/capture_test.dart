import 'package:minimalist_nm/data/estimate.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/capture.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';

class OfflineEstimator implements MealEstimator {
  @override
  Future<Estimate> analyze(
    Uint8List photo,
    Estimate? previous,
    List<String> corrections,
  ) async => throw const NotFood();
}

class FakePhotos implements PhotoSource {
  bool denied = false, cancel = false, released = false;
  int captures = 0;
  @override
  Future<void> open() async {
    released = false;
    if (denied) {
      throw CameraException('CameraAccessDenied', 'Denied');
    }
  }

  @override
  Widget preview() => const Text('Live');
  @override
  Future<void> release() async {
    released = true;
  }

  @override
  Future<Uint8List?> read({required bool gallery}) async {
    if (cancel) return null;
    captures++;
    return base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwAF/gL+X2NDWQAAAABJRU5ErkJggg==',
    );
  }
}

void main() {
  Future<void> open(WidgetTester tester, FakePhotos source) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CaptureSheet(
            meal: Meal.dinner,
            day: DayKey(2026, 1, 2),
            source: source,
            estimator: OfflineEstimator(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026-01-02'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
  }

  testWidgets('Denied permission still allows a gallery selection', (
    tester,
  ) async {
    final source = FakePhotos()..denied = true;
    await open(tester, source);
    expect(find.textContaining('Camera access denied'), findsOneWidget);
    await tester.tap(find.byTooltip('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Close preview'), findsOneWidget);
    expect(source.released, isTrue);
  });
  testWidgets('Cancel restores preview and retake reopens camera', (
    tester,
  ) async {
    final source = FakePhotos()..cancel = true;
    await open(tester, source);
    await tester.tap(find.byTooltip('Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Live'), findsOneWidget);
    source.cancel = false;
    await tester.tap(find.byTooltip('Take photo'));
    await tester.pumpAndSettle();
    expect(source.captures, 1);
    expect(source.released, isTrue);
    await tester.tap(find.text('Retake'));
    await tester.pumpAndSettle();
    expect(find.text('Live'), findsOneWidget);
  });
}
