part of 'body_store.dart';

enum Metric {
  kcal('Calories', 'kcal'),
  protein('Protein', 'g'),
  carbs('Carbs', 'g'),
  fat('Fat', 'g'),
  water('Water', 'ml');

  const Metric(this.label, this.unit);
  final String label, unit;
}

class BaseTargets {
  final DayKey? revision;
  final double? kg, share;
  final Map<Metric, double> manual, values;
  BaseTargets._(
    this.revision,
    this.kg,
    this.share,
    this.manual,
    this.values, [
    this.exercisePercent,
  ]);
  final double? exercisePercent;
  BaseTargets withExercise(double? percent) =>
      BaseTargets._(revision, kg, share, manual, values, percent);
  static int _age(DayKey day, Profile p) {
    final d = DateTime.parse(day.toString()),
        b = DateTime.parse(p.birth.toString());
    return d.year -
        b.year -
        (d.month * 100 + d.day < b.month * 100 + b.day ? 1 : 0);
  }

  static double? resting(DayKey day, Profile p, double? kg) {
    final age = _age(day, p);
    if (kg == null || age < 18) return null;
    final rest =
        10 * kg +
        6.25 * p.heightCm -
        5 * age +
        (p.sex == Sex.female ? -161 : 5);
    return rest > 0 && rest.isFinite ? rest : null;
  }

  static const factors = {
    ActivityLevel.low: 1.2,
    ActivityLevel.light: 1.375,
    ActivityLevel.moderate: 1.55,
    ActivityLevel.high: 1.725,
  };
  static const goals = {Goal.lose: .85, Goal.maintain: 1.0, Goal.gain: 1.10};
  factory BaseTargets.resolve(
    DayKey day,
    DayKey? revision,
    Profile? p,
    double? kg,
    Map<Metric, double> manual,
    double? share,
  ) {
    if ((share != null && (!share.isFinite || share <= 0 || share > 100)) ||
        manual.values.any((v) => !v.isFinite || v <= 0 || v >= 1e9)) {
      throw ArgumentError('Invalid target');
    }
    final values = Map.of(manual);
    if (p != null) {
      if (_age(day, p) >= 18) {
        final female = p.sex == Sex.female;
        final rest = resting(day, p, kg);
        if (rest != null) {
          final kcal = rest * factors[p.activity]! * goals[p.goal]!;
          if (kcal > 0 && kcal < 1e9) values[Metric.kcal] ??= kcal;
        }
        if (share != null) {
          values[Metric.water] ??= (female ? 2000 : 2500) * share / 100;
        }
      }
    }
    final k = values[Metric.kcal];
    if (k != null) {
      values[Metric.protein] ??= k * .25 / 4;
      values[Metric.carbs] ??= k * .45 / 4;
      values[Metric.fat] ??= k * .30 / 9;
    }
    return BaseTargets._(
      revision,
      kg,
      share,
      Map.unmodifiable(manual),
      Map.unmodifiable(values),
    );
  }

  bool get conflict =>
      values.containsKey(Metric.kcal) &&
      (values[Metric.kcal]! -
                  4 * values[Metric.protein]! -
                  4 * values[Metric.carbs]! -
                  9 * values[Metric.fat]!)
              .abs() >
          0.5;

  Map<String, dynamic> encode() => {
    'version': 1,
    'exercisePercent': exercisePercent,
    'revision': revision?.toString(),
    'kg': kg,
    'share': share,
    'manual': {for (final e in manual.entries) e.key.name: e.value},
    'values': {for (final e in values.entries) e.key.name: e.value},
  };
  factory BaseTargets.decode(Map<String, dynamic> m) {
    Map<Metric, double> read(Map data) => {
      for (final key in data.keys)
        Metric.values.byName(key): (data[key] as num).toDouble(),
    };
    if (m['version'] != 1) throw FormatException('Unknown target version');
    return BaseTargets._(
      m['revision'] == null ? null : DayKey.parse(m['revision']),
      (m['kg'] as num?)?.toDouble(),
      (m['share'] as num?)?.toDouble(),
      Map.unmodifiable(read(m['manual'])),
      Map.unmodifiable(read(m['values'])),
      (m['exercisePercent'] as num?)?.toDouble(),
    );
  }
}

extension TargetHistory on BodyStore {
  DayKey? _latest(Iterable<DayKey> days, DayKey day) {
    final list = days.where((d) => d.compareTo(day) <= 0).toList()..sort();
    return list.lastOrNull;
  }

  BaseTargets targetsOn(DayKey day) {
    final previous = snapshots[_latest(snapshots.keys, day)];
    if (previous == null) {
      return BaseTargets.resolve(day, null, null, null, {}, null);
    }
    if (snapshots.containsKey(day)) return previous;
    return BaseTargets.resolve(
      day,
      previous.revision,
      history.profiles[previous.revision],
      previous.kg,
      previous.manual,
      previous.share,
    ).withExercise(previous.exercisePercent);
  }

  BaseTargets preview(
    DayKey day, {
    Profile? profile,
    Weight? weight,
    Map<Metric, double>? manual,
    double? share,
  }) {
    final prior = targetsOn(day);
    final revision = profile == null
        ? _latest(history.profiles.keys, day)
        : day;
    final weights = Map.of(history.weights);
    if (weight != null) weights[weight.day] = weight;
    final kg = weights[_latest(weights.keys, day)]?.kg;
    return BaseTargets.resolve(
      day,
      revision,
      profile ?? history.profiles[revision],
      kg,
      manual ?? prior.manual,
      manual == null ? prior.share : share,
    ).withExercise(prior.exercisePercent);
  }

  Future<void> saveTargets(
    DayKey today,
    Map<Metric, double> manual,
    double? share,
  ) async {
    final next = preview(today, manual: manual, share: share);
    await _owner
        ?.collection('targets')
        .doc(today.toString())
        .set(next.encode());
    snapshots[today] = next;
  }
}
