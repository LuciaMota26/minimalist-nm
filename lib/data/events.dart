import 'day_key.dart';

enum Meal {
  breakfast('Breakfast'),
  brunch('Brunch'),
  lunch('Lunch'),
  snack('Snack'),
  dinner('Dinner');

  const Meal(this.label);
  final String label;
}

sealed class Event {
  final String id;
  final DayKey day;
  Event(this.id, this.day) {
    if (id.trim().isEmpty || id.contains('/')) {
      throw ArgumentError.value(id, 'id');
    }
  }
}

final class Dish extends Event {
  final Meal meal;
  final String title;
  final double kcal, proteinG, carbsG, fatG;
  Dish(
    super.id,
    super.day, {
    required this.meal,
    required this.title,
    required this.kcal,
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  }) {
    if (title.trim().isEmpty ||
        [kcal, proteinG, carbsG, fatG].any((n) => !n.isFinite || n < 0)) {
      throw ArgumentError('Invalid dish');
    }
  }
}

final class Water extends Event {
  final int ml;
  final DateTime recordedUtc;
  final Duration offset;
  Water(
    super.id,
    super.day, {
    required this.ml,
    required DateTime recordedAt,
    required this.offset,
  }) : recordedUtc = recordedAt.toUtc() {
    if (ml <= 0) throw ArgumentError.value(ml, 'ml');
  }
}

final class Weight extends Event {
  final double kg;
  Weight(DayKey day, this.kg) : super('weight', day) {
    if (!kg.isFinite || kg <= 0) throw ArgumentError.value(kg, 'kg');
  }
}

final class Measurements extends Event {
  final double neckCm, waistCm, heightCm;
  final double? hipsCm;
  Measurements(
    DayKey day, {
    required this.neckCm,
    required this.waistCm,
    required this.heightCm,
    this.hipsCm,
  }) : super('measurements', day) {
    if ([
      neckCm,
      waistCm,
      heightCm,
      ?hipsCm,
    ].any((n) => !n.isFinite || n <= 0)) {
      throw ArgumentError('Invalid measurements');
    }
  }
}

/// IDs are scoped by collection and diary day, never by the write timestamp.
abstract interface class EventRepository<T extends Event> {
  Future<List<T>> read(DayKey day);
  Future<void> put(T event, {bool replace = false});
  Future<void> remove(DayKey day, String id);
}

final class MemoryRepository<T extends Event> implements EventRepository<T> {
  final _days = <DayKey, Map<String, T>>{};
  @override
  Future<List<T>> read(DayKey day) async =>
      List<T>.unmodifiable(_days[day]?.values ?? <T>[]);
  @override
  Future<void> put(T event, {bool replace = false}) async {
    final bucket = _days[event.day] ??= {};
    if (bucket.containsKey(event.id) && !replace) {
      if (event is Weight || event is Measurements) {
        throw StateError('Confirm replacement first');
      }
      return;
    }
    bucket[event.id] = event;
  }

  @override
  Future<void> remove(DayKey day, String id) async {
    _days[day]?.remove(id);
  }
}

enum Sport {
  walking,
  running,
  cycling,
  spinning,
  strengthTraining,
  hiit,
  jumpRope,
  swimming,
  yoga,
  crossFit,
}

enum WorkoutSource { manual, healthConnect }

/// One day's portion of a session. The importer splits overnight sessions.
final class Workout extends Event {
  final Sport sport;
  final WorkoutSource source;
  final DateTime startUtc, endUtc;
  final Duration offset;
  final double? activeKcal;
  Workout(
    String id, {
    required this.sport,
    required this.source,
    required DateTime start,
    required DateTime end,
    required this.offset,
    Duration? endOffset,
    this.activeKcal,
  }) : startUtc = start.toUtc(),
       endUtc = end.toUtc(),
       super(id, DayKey.at(start, offset: offset)) {
    if (!end.isAfter(start) ||
        DayKey.at(
              end.subtract(const Duration(microseconds: 1)),
              offset: endOffset ?? offset,
            ) !=
            day) {
      throw ArgumentError('Expected a positive interval within one diary day');
    }
    final energy = activeKcal;
    if (energy != null && (!energy.isFinite || energy < 0)) {
      throw ArgumentError.value(energy, 'activeKcal');
    }
  }
}
