import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';

void main() {
  final date = DayKey.parse('2024-02-29');
  final next = date.shift(1);
  Dish fixture(DayKey day) => Dish(
    'same',
    day,
    meal: Meal.lunch,
    title: 'Rice bowl',
    kcal: 320,
    proteinG: 12,
    carbsG: 50,
    fatG: 8,
  );
  test('Strict keys and calendar arithmetic', () {
    expect(next.toString(), '2024-03-01');
    expect(next.shift(-1), date);
    expect(DayKey(2025, 12, 31).shift(1), DayKey(2026, 1, 1));
    for (final invalid in [
      '2025-02-29',
      '2024-2-29',
      '2024-04-31',
      '2024-13-01',
      '2024-01-00',
    ]) {
      expect(() => DayKey.parse(invalid), throwsFormatException);
    }
  });
  test(
    'Injected clock crosses local midnight and respects original offsets',
    () {
      var instant = DateTime.utc(2024, 2, 29, 22, 59);
      final clock = DiaryClock(
        now: () => instant,
        offset: const Duration(hours: 1),
      );
      expect(clock.today, date);
      instant = instant.add(const Duration(minutes: 1));
      expect(clock.today, next);
      expect(DayKey.at(instant, offset: const Duration(hours: -5)), date);
    },
  );
  test('Same ID on two days, retry, remove and undo are isolated', () async {
    final repo = MemoryRepository<Dish>();
    await repo.put(fixture(date));
    await repo.put(fixture(next));
    await repo.put(fixture(date));
    final first = await repo.read(DayKey(2024, 2, 29));
    expect(first.single.day, date);
    expect(() => first.clear(), throwsUnsupportedError);
    await repo.remove(date, 'same');
    expect(await repo.read(date), isEmpty);
    expect((await repo.read(next)).single.day, next);
    await repo.put(first.single);
    expect((await repo.read(date)).single.title, 'Rice bowl');
  });
  test('Backdated water preserves actual volume and UTC timestamp', () async {
    final repo = MemoryRepository<Water>();
    final stamp = DateTime.utc(2024, 3, 1, 12);
    await repo.put(
      Water('same', date, ml: 250, recordedAt: stamp, offset: Duration.zero),
    );
    expect(await repo.read(next), isEmpty);
    final saved = (await repo.read(date)).single;
    expect(saved.ml, 250);
    expect(saved.recordedUtc, stamp);
  });
  test(
    'Body histories are independent and require explicit replacement',
    () async {
      final weights = MemoryRepository<Weight>();
      final tape = MemoryRepository<Measurements>();
      await weights.put(Weight(date, 65));
      expect(await tape.read(date), isEmpty);
      await tape.put(
        Measurements(date, neckCm: 32, waistCm: 74, heightCm: 168),
      );
      await expectLater(weights.put(Weight(date, 64)), throwsStateError);
      await weights.put(Weight(date, 64), replace: true);
      expect((await weights.read(date)).single.kg, 64);
      expect((await tape.read(date)).single.waistCm, 74);
      expect(() => Weight(date, double.nan), throwsArgumentError);
    },
  );
  test(
    'Imported intervals use local days and keep missing energy unknown',
    () async {
      final repo = MemoryRepository<Workout>();
      final midnight = DateTime.utc(2024, 2, 29, 23);
      Workout session(DateTime start, DateTime end) => Workout(
        'source-id',
        sport: Sport.running,
        source: WorkoutSource.healthConnect,
        start: start,
        end: end,
        offset: const Duration(hours: 1),
      );
      final before = midnight.subtract(const Duration(minutes: 10));
      final after = midnight.add(const Duration(minutes: 20));
      expect(() => session(before, after), throwsArgumentError);
      await repo.put(session(before, midnight));
      await repo.put(session(midnight, after));
      await repo.remove(date, 'source-id');
      expect(await repo.read(date), isEmpty);
      final saved = (await repo.read(next)).single;
      expect(saved.startUtc, midnight);
      expect(saved.activeKcal, isNull);
    },
  );
}
