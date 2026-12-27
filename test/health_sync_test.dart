import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:minimalist_nm/data/day_key.dart';
import 'package:minimalist_nm/data/events.dart';
import 'package:minimalist_nm/data/health_sync.dart';
import 'package:minimalist_nm/data/workouts.dart';

class FakeHealth extends HealthBridge {
  Map response = {'state': 'denied'};
  bool fail = false;
  @override
  Future<Map> read(DayKey day, List<Session> manual) async {
    if (fail) throw PlatformException(code: 'revoked');
    return response;
  }
}

void main() {
  final day = DayKey(2026, 1, 1);
  final start = DateTime.utc(2026, 1, 1, 12);
  final end = start.add(const Duration(minutes: 30));
  Map row(String id, Sport sport, {double? kcal}) => {
    'id': id,
    'sport': sport.name,
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
    'offset': 0,
    'kcal': kcal,
  };
  Session manual(Sport sport) => Session(
    Workout(
      'manual',
      sport: sport,
      source: WorkoutSource.manual,
      start: start,
      end: end,
      offset: Duration.zero,
    ),
    Effort.moderate,
    null,
  );
  late FakeHealth bridge;
  late WorkoutStore store;
  late HealthSync health;
  setUp(() {
    bridge = FakeHealth();
    store = WorkoutStore(null);
    health = HealthSync(store, bridge: bridge);
  });
  test('Repeated imports replace daily totals, deduplicate equivalent sources and keep ignores', () async {
    final spin = row('app:1', Sport.spinning, kcal: 222);
    bridge.response = {
      'state': 'connected',
      'steps': 1234,
      'hours': List.filled(24, 0),
      'rows': [
        spin,
        spin,
        {...spin, 'id': 'other:2'},
      ],
    };
    for (var i = 0; i < 2; i++) {
      final data = await health.sync(day, 60);
      expect(data.steps, 1234);
      expect(data.sessions.single.workout.activeKcal, 222);
      expect(data.sessions.single.workout.source, WorkoutSource.healthConnect);
    }
    bridge.response['rows'] = [
      spin,
      {...spin, 'id': 'other:2'},
    ];
    bridge.response['steps'] = 2000;
    final data = await health.sync(day, 60);
    expect(data.steps, 2000);
    await health.ignore(data.sessions.single.workout);
    expect((await health.sync(day, 60)).sessions, isEmpty);
  });
  test('Manual overlap wins, local formula beats provider and absent weight stays pending', () async {
    bridge.response = {
      'state': 'connected',
      'rows': [row('app:2', Sport.walking, kcal: 999)],
    };
    expect(
      (await health.sync(day, null)).sessions.single.workout.activeKcal,
      isNull,
    );
    expect((await health.sync(day, 60)).sessions.single.workout.activeKcal, 63);
    await store.save(manual(Sport.walking));
    final w = (await health.sync(day, 60)).sessions.single.workout;
    expect(w.source, WorkoutSource.manual);
    expect(w.activeKcal, 63);
  });
  test('Provider energy follows exact manual interval and never becomes a second workout', () async {
    await store.save(manual(Sport.jumpRope));
    bridge.response = {
      'state': 'partial',
      'missing': ['Steps'],
      'matches': {'manual': 120.0},
      'rows': [row('app:3', Sport.jumpRope, kcal: 120)],
    };
    final data = await health.sync(day, null);
    expect(data.missing, ['Steps']);
    expect(data.steps, isNull);
    expect(data.sessions.single.workout.activeKcal, 120);
    bridge.response = {'state': 'denied'};
    expect(
      (await health.sync(day, null)).sessions.single.workout.activeKcal,
      120,
    );
    bridge.fail = true;
    expect((await health.sync(day, null)).state, 'error');
  });
  test('Missing or revoked access leaves manual entries available', () async {
    await store.save(manual(Sport.spinning));
    final result = await health.sync(day, 60);
    expect(result.state, 'denied');
    expect(result.sessions.single.workout.activeKcal, isNull);
  });
  test(
    'An overnight session clipped by Android remains separate on each day',
    () {
      final midnight = DateTime.utc(2026, 1, 2);
      for (final delta in [0, 1]) {
        final key = day.shift(delta);
        final a = midnight.add(Duration(minutes: 30 * (delta - 1)));
        final r = {
          ...row('app:night', Sport.running),
          'start': a.millisecondsSinceEpoch,
          'end': a.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        };
        final w = HealthSync.merge(key, [], {
          'rows': [r],
        }, 60).single;
        expect(w.minutes, 30);
        expect(w.workout.day, key);
      }
    },
  );
}
