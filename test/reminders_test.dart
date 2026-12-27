import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/reminders.dart';
import 'package:minimalist_nm/reminder_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('onyx/test_reminders');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final day = DayKey(2026, 1, 1);
  late Reminders reminders;
  late ReminderDiary diary;
  late Map<String, Map<String, bool>> flags;
  late Map<String, dynamic> state;
  Dish dish(String id, Meal meal) => Dish(
    id,
    day,
    meal: meal,
    title: 'Test',
    kcal: 50,
    proteinG: 1,
    carbsG: 1,
    fatG: 1,
  );
  setUp(() {
    reminders = Reminders(channel: channel);
    diary = ReminderDiary(MemoryRepository<Dish>(), reminders);
    flags = {};
    state = {
      'allowed': false,
      'started': false,
      'waterStart': 360,
      'waterEnd': 1320,
      'waterEnabled': true,
      'times': {
        'weight': 380,
        'breakfast': 400,
        'brunch': 440,
        'lunch': 900,
        'dinner': 1260,
      },
      'enabled': {for (final slot in LogSlot.values) slot.name: true},
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments;
      if (call.method == 'update') {
        (flags[args['day']] ??= {}).addAll(
          Map<String, bool>.from(args['flags']),
        );
      }
      if (call.method == 'start') state['started'] = true;
      if (call.method == 'water') {
        state['waterStart'] = args['start'];
        state['waterEnd'] = args['end'];
        state['waterEnabled'] = args['enabled'];
      }
      if (call.method == 'set') {
        state['times'][args['slot']] = args['minute'];
        state['enabled'][args['slot']] = args['enabled'];
      }
      return state;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test(
    'Weight, meals and historical days stay independent; no Snack slot',
    () async {
      await reminders.weight(day, true);
      await diary.put(dish('a', Meal.lunch));
      await diary.put(dish('b', Meal.lunch));
      await diary.put(dish('c', Meal.snack));
      await diary.remove(day, 'a');
      await diary.read(day.shift(-1));
      expect(flags[day.toString()], {
        'weight': true,
        'breakfast': false,
        'brunch': false,
        'lunch': true,
        'dinner': false,
      });
      expect(flags[day.shift(-1).toString()]!['lunch'], false);
      await diary.remove(day, 'b');
      expect(flags[day.toString()]!['lunch'], false);
      await diary.put(dish('b', Meal.lunch));
      expect(flags[day.toString()]!['lunch'], true);
    },
  );
  test('Notification failure leaves committed dishes available', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => throw PlatformException(code: 'blocked'),
    );
    await diary.put(dish('x', Meal.dinner));
    expect(reminders.failed, true);
    expect((await diary.read(day)).single.id, 'x');
  });
  testWidgets('Opt-in, denial, per-slot toggles and configured times', (
    t,
  ) async {
    await reminders.refresh();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ReminderSettings(reminders)),
        ),
      ),
    );
    for (final time in ['06:20', '06:40', '07:20', '15:00', '21:00']) {
      expect(find.text(time), findsOneWidget);
    }
    expect(find.byType(Switch), findsNWidgets(6));
    await t.tap(find.text('Enable reminders'));
    await t.pumpAndSettle();
    expect(find.text('Open notification settings'), findsOneWidget);
    await t.tap(find.byType(Switch).first);
    await t.pumpAndSettle();
    expect(reminders.enabled[LogSlot.weight], false);
    expect(reminders.enabled[LogSlot.breakfast], true);
    await reminders.configure(LogSlot.breakfast, minute: 420);
    await t.pumpAndSettle();
    expect(find.text('07:00'), findsOneWidget);
  });

  test('Nine inclusive local water slots, capped before midnight', () {
    const schedule = WaterSchedule();
    expect(schedule.times, [360, 480, 600, 720, 840, 960, 1080, 1200, 1320]);
    expect(schedule.startingAt(455).times.last, 1415);
    expect(schedule.startingAt(1200).times, [1200, 1320]);
    expect(schedule.startingAt(1439).times, [1439]);
  });
  test('Meal and weight exceptions never change the water schedule', () async {
    await reminders.configureWater(const WaterSchedule(start: 390, end: 1230));
    await reminders.weight(day, true);
    await diary.put(dish('a', Meal.dinner));
    await reminders.refresh();
    expect(reminders.water.times, [390, 510, 630, 750, 870, 990, 1110, 1230]);
    expect(reminders.water.enabled, isTrue);
    expect(flags[day.toString()]!.containsKey('water'), isFalse);
  });
  testWidgets('Water has its own switch and reset retains disabled state', (
    t,
  ) async {
    await reminders.configureWater(const WaterSchedule(start: 480, end: 1200));
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ReminderSettings(reminders)),
        ),
      ),
    );
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.byType(Switch).last);
    expect(reminders.water.enabled, false);
    expect(reminders.enabled.values.every((v) => v), true);
    await tap(find.text('Water'));
    expect(find.text('7 per day'), findsOneWidget);
    await tap(find.text('Reset to 06:00 – 22:00'));
    expect(find.text('9 per day'), findsOneWidget);
    await tap(find.text('Save'));
    expect(reminders.water.enabled, false);
    expect(reminders.water.start, 360);
    expect(reminders.water.end, 1320);
  });
}
