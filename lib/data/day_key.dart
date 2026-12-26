/// Calendar date without a time zone. UTC arithmetic avoids DST drift.
final class DayKey implements Comparable<DayKey> {
  final DateTime _date;
  DayKey._(this._date);

  factory DayKey(int year, int month, int day) {
    final date = DateTime.utc(year, month, day);
    if (year < 1 ||
        year > 9999 ||
        date.year != year ||
        date.month != month ||
        date.day != day) {
      throw ArgumentError('Invalid calendar date');
    }
    return DayKey._(date);
  }

  factory DayKey.parse(String key) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key)) {
      throw FormatException('Expected YYYY-MM-DD', key);
    }
    final parts = key.split('-').map(int.parse).toList();
    try {
      return DayKey(parts[0], parts[1], parts[2]);
    } on ArgumentError {
      throw FormatException('Invalid calendar date', key);
    }
  }

  /// Use the original offset for imported records even after travelling.
  factory DayKey.at(DateTime instant, {Duration? offset}) {
    final wall = offset == null
        ? instant.toLocal()
        : instant.toUtc().add(offset);
    return DayKey(wall.year, wall.month, wall.day);
  }

  DayKey shift(int days) {
    final date = _date.add(Duration(days: days));
    return DayKey(date.year, date.month, date.day);
  }

  @override
  String toString() => _date.toIso8601String().substring(0, 10);
  @override
  int compareTo(DayKey other) => _date.compareTo(other._date);
  @override
  bool operator ==(Object other) => other is DayKey && _date == other._date;
  @override
  int get hashCode => _date.hashCode;
}

class DiaryClock {
  const DiaryClock({this.now = DateTime.now, this.offset});
  final DateTime Function() now;
  final Duration? offset;
  DayKey get today => DayKey.at(now(), offset: offset);
}
