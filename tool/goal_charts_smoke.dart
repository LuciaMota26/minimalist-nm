// Visual fixture for the isolated Android emulator. All diary entries stay in memory.
import 'package:flutter/material.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/main.dart' as app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = BodyStore.memory();
  final dishes = MemoryRepository<Dish>();
  final clock = DiaryClock(now: () => DateTime(2026, 1, 25, 12));
  await store.saveTargets(clock.today.shift(-30), {
    Metric.kcal: 2000,
    Metric.protein: 100,
    Metric.carbs: 200,
    Metric.fat: 60,
    Metric.water: 2000,
  }, null);
  for (var i = 1; i <= 30; i++) {
    if (i % 8 == 4) continue;
    final day = clock.today.shift(-i);
    await dishes.put(
      Dish(
        'example',
        day,
        meal: Meal.lunch,
        title: 'Sample day',
        kcal: i % 7 == 3 ? 2400 : 2000,
        proteinG: i % 6 == 0 ? 80 : 105,
        carbsG: i % 3 == 2 ? 250 : 210,
        fatG: i % 4 == 1 ? 80 : 60,
      ),
    );
    await store.water.put(
      Water(
        'sample',
        day,
        ml: i % 5 == 2 ? 1500 : 2000,
        recordedAt: clock.now(),
        offset: Duration.zero,
      ),
    );
  }
  runApp(app.NutriMate(body: store, clock: clock, dishes: dishes));
}
