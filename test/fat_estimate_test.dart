import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';

void main() {
  final day = DayKey(2026, 1, 1);
  final female = Measurements(
    day,
    neckCm: 33,
    waistCm: 72,
    hipsCm: 98,
    heightCm: 168,
  );
  final male = Measurements(day, neckCm: 38, waistCm: 85, heightCm: 180);
  test('Fit Generation Imagen22 cm fixtures retain precision', () {
    expect(
      FatEstimate.calculate(female, Sex.female).percent,
      closeTo(26.123748, 1e-6),
    );
    expect(
      FatEstimate.calculate(male, Sex.male).percent,
      closeTo(16.106606, 1e-6),
    );
  });
  test(
    'Reject missing hips, nonpositive logarithms and impossible percentages',
    () {
      expect(
        () => FatEstimate.calculate(male, Sex.female),
        throwsArgumentError,
      );
      for (final waist in [30.0, 38.0, 39.0, 1000.0]) {
        expect(
          () => FatEstimate.calculate(
            Measurements(day, neckCm: 38, waistCm: waist, heightCm: 180),
            Sex.male,
          ),
          throwsArgumentError,
        );
      }
    },
  );
  test(
    'Legacy measurements need profile, saved estimates survive profile changes',
    () async {
      final store = BodyStore.memory();
      Profile profile(Sex sex) => Profile(
        birth: DayKey(1990, 1, 1),
        heightCm: 168,
        sex: sex,
        goal: Goal.maintain,
        activity: ActivityLevel.light,
      );
      await store.saveEntry(female);
      expect(store.history.estimateOn(day), isNull);
      await store.saveProfile(day, profile(Sex.female));
      expect(store.history.estimateOn(day)?.percent, closeTo(26.12, .01));
      await store.saveEntry(female, replace: true);
      await store.saveProfile(day, profile(Sex.male));
      await store.saveEntry(Weight(day.shift(1), 65));
      expect(store.history.estimateOn(day)?.method, 'fg-v1-female');
      expect(store.history.estimateOn(day.shift(1)), isNull);
      await store.saveEntry(male, replace: true);
      expect(store.history.estimateOn(day)?.method, 'fg-v1-male');
    },
  );
}
