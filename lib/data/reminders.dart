import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'day_key.dart';
import 'events.dart';

enum LogSlot {
  weight,
  breakfast,
  brunch,
  lunch,
  dinner;

  String get label => name[0].toUpperCase() + name.substring(1);
}

class WaterSchedule {
  const WaterSchedule({this.start = 360, this.end = 1320, this.enabled = true})
    : assert(
        start >= 0 && start <= end && end < 1440 && (end - start) % 120 == 0,
      );
  final int start, end;
  final bool enabled;
  List<int> get times => [for (var m = start; m <= end; m += 120) m];
  WaterSchedule startingAt(int minute) {
    final last = minute + 120 * ((1439 - minute) ~/ 120);
    return WaterSchedule(
      start: minute,
      end: (minute + end - start).clamp(minute, last),
      enabled: enabled,
    );
  }
}

/// The Android receiver owns the schedule even when Flutter is stopped.
class Reminders extends ChangeNotifier {
  Reminders({MethodChannel? channel})
    : _channel =
          channel ??
          (Platform.isAndroid ? const MethodChannel('onyx/reminders') : null);
  final MethodChannel? _channel;
  WaterSchedule water = const WaterSchedule();
  bool started = false, allowed = false, failed = false;
  final times = <LogSlot, int>{};
  final enabled = <LogSlot, bool>{};

  Future<void> _call(String method, [Map<String, Object>? arguments]) async {
    if (_channel == null) return;
    try {
      final state = await _channel.invokeMapMethod<String, dynamic>(
        method,
        arguments,
      );
      if (state == null) return;
      for (final slot in LogSlot.values) {
        times[slot] = state['times'][slot.name] as int;
        enabled[slot] = state['enabled'][slot.name] as bool;
      }
      water = WaterSchedule(
        start: state['waterStart'] as int,
        end: state['waterEnd'] as int,
        enabled: state['waterEnabled'] as bool,
      );
      started = state['started'] as bool;
      allowed = state['allowed'] as bool;
      failed = false;
    } on PlatformException {
      failed = true;
    } on MissingPluginException {
      failed = true;
    }
    // A notification failure must never turn a committed entry into a failed save.
    notifyListeners();
  }

  Future<void> configureWater(WaterSchedule schedule) => _call('water', {
    'start': schedule.start,
    'end': schedule.end,
    'enabled': schedule.enabled,
  });
  Future<void> refresh() => _call('refresh');
  Future<void> activate() => _call(started && !allowed ? 'settings' : 'start');
  Future<void> configure(LogSlot slot, {int? minute, bool? active}) =>
      _call('set', {
        'slot': slot.name,
        'minute': minute ?? times[slot]!,
        'enabled': active ?? enabled[slot]!,
      });
  Future<void> update(DayKey day, Map<String, bool> flags) =>
      _call('update', {'day': day.toString(), 'flags': flags});
  Future<void> weight(DayKey day, bool exists) =>
      update(day, {'weight': exists});
}

class ReminderDiary implements EventRepository<Dish> {
  ReminderDiary(this.source, this.reminders);
  final EventRepository<Dish> source;
  final Reminders reminders;
  final _versions = <DayKey, int>{};
  @override
  Future<List<Dish>> read(DayKey day) async {
    final revision = _versions[day];
    final entries = await source.read(day);
    if (_versions[day] == revision) {
      final meals = entries.map((dish) => dish.meal).toSet();
      await reminders.update(day, {
        for (final meal in Meal.values)
          if (meal != Meal.snack) meal.name: meals.contains(meal),
      });
    }
    return entries;
  }

  @override
  Future<void> put(Dish event, {bool replace = false}) async {
    await source.put(event, replace: replace);
    _versions[event.day] = (_versions[event.day] ?? 0) + 1;
    if (event.meal != Meal.snack) {
      await reminders.update(event.day, {event.meal.name: true});
    }
  }

  @override
  Future<void> remove(DayKey day, String id) async {
    await source.remove(day, id);
    _versions[day] = (_versions[day] ?? 0) + 1;
    try {
      await read(day);
    } catch (_) {
      // The diary also reloads after deletion. Keep the prior suppression until a successful read.
    }
  }
}
