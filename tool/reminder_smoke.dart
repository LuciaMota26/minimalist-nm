// Disposable emulator only. This changes local reminder settings.
import 'package:flutter/material.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/reminders.dart';
import 'package:minimalist_nm/main.dart' as app;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = BodyStore.memory();
  final dishes = MemoryRepository<Dish>();
  final reminders = store.reminders;
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () async {
              await reminders.refresh();
              await reminders.activate();
              if (!reminders.allowed) return;
              final now = DateTime.now();
              final today = DayKey.at(now);
              final due = now.add(const Duration(minutes: 2));
              if (DayKey.at(due) != today) return;
              for (final slot in LogSlot.values) {
                await reminders.configure(
                  slot,
                  minute: due.hour * 60 + due.minute,
                  active: slot != LogSlot.dinner,
                );
              }
              await store.saveEntry(Weight(today, 60));
              final diary = ReminderDiary(dishes, reminders);
              Dish dish(String id, Meal meal) => Dish(
                id,
                today,
                meal: meal,
                title: 'Test',
                kcal: 100,
                proteinG: 0,
                carbsG: 0,
                fatG: 0,
              );
              await diary.put(dish('a', Meal.breakfast));
              await diary.put(dish('b', Meal.breakfast));
              await diary.remove(today, 'a');
              await diary.put(dish('c', Meal.brunch));
              await diary.remove(today, 'c');
              await diary.put(dish('d', Meal.snack));
              runApp(app.NutriMate(body: store, dishes: dishes));
            },
            child: const Text('Run disposable reminder test'),
          ),
        ),
      ),
    ),
  );
}
