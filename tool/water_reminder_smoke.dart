// Disposable emulator only. The diary is in memory, alarm preferences are local.
import 'package:flutter/material.dart';
import 'package:minimalist_nm/data/body_store.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/reminders.dart';
import 'package:minimalist_nm/main.dart' as app;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = BodyStore.memory();
  final reminders = store.reminders;
  const clock = DiaryClock();
  runApp(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FilledButton(
                onPressed: () async {
                  await reminders.refresh();
                  if (!reminders.started || !reminders.allowed) {
                    await reminders.activate();
                  }
                  if (!reminders.allowed) return;
                  await reminders.configureWater(const WaterSchedule());
                  final day = clock.today;
                  await store.saveTargets(day, {Metric.water: 250}, null);
                  await store.water.put(store.water.draft(day, clock));
                  await reminders.refresh();
                  debugPrint('Water goal met. Check nine default slots.');
                },
                child: const Text('Meet water goal'),
              ),
              FilledButton(
                onPressed: () async {
                  final due = DateTime.now().add(const Duration(minutes: 2));
                  if (DayKey.at(due) != clock.today) return;
                  final start = due.hour * 60 + due.minute;
                  await reminders.configureWater(
                    const WaterSchedule(enabled: false),
                  );
                  await reminders.configureWater(
                    const WaterSchedule().startingAt(start),
                  );
                  runApp(app.NutriMate(body: store));
                },
                child: const Text('Schedule test in two minutes'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
