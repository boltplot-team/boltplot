import 'dart:math' as math;

/// Calendar unit of a time axis step.
enum TimeUnit {
  /// Seconds.
  second,

  /// Minutes.
  minute,

  /// Hours.
  hour,

  /// Days, including weeks as 7 days.
  day,

  /// Months, including quarters as 3 months.
  month,

  /// Years.
  year,
}

/// The largest unit that fits in [milliseconds].
TimeUnit timeUnitOf(double milliseconds) => switch (milliseconds) {
  >= 300 * 864e5 => TimeUnit.year,
  >= 27 * 864e5 => TimeUnit.month,
  >= 0.9 * 864e5 => TimeUnit.day,
  >= 0.9 * 36e5 => TimeUnit.hour,
  >= 0.9 * 6e4 => TimeUnit.minute,
  _ => TimeUnit.second,
};

/// Tick positions on an axis and the distance between them.
class Ticks {
  /// Creates ticks at [values].
  const Ticks(this.values, this.step, [this.unit]);

  /// Positions, ascending.
  final List<double> values;

  /// Distance between ticks, in axis units. For a time axis, in [unit]s.
  final double step;

  /// Calendar unit, on a time axis only.
  final TimeUnit? unit;

  /// About [count] round numbers between [min] and [max].
  factory Ticks.linear(double min, double max, int count) {
    if (!(max > min) || count < 1) return Ticks([min], 1);
    final raw = (max - min) / count;
    final magnitude = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final f = raw / magnitude;
    final step =
        magnitude *
        (f <= 1
            ? 1
            : f <= 2
            ? 2
            : f <= 2.5
            ? 2.5
            : f <= 5
            ? 5
            : 10);
    final first = (min / step - 1e-9).ceil(), last = (max / step + 1e-9).floor();
    return Ticks([for (var i = first; i <= last; i++) i * step], step);
  }

  static const _timeSteps = <(TimeUnit, int, double)>[
    (TimeUnit.second, 1, 1e3),
    (TimeUnit.second, 5, 5e3),
    (TimeUnit.second, 15, 15e3),
    (TimeUnit.second, 30, 30e3),
    (TimeUnit.minute, 1, 6e4),
    (TimeUnit.minute, 5, 3e5),
    (TimeUnit.minute, 15, 9e5),
    (TimeUnit.minute, 30, 18e5),
    (TimeUnit.hour, 1, 36e5),
    (TimeUnit.hour, 3, 108e5),
    (TimeUnit.hour, 6, 216e5),
    (TimeUnit.hour, 12, 432e5),
    (TimeUnit.day, 1, 864e5),
    (TimeUnit.day, 2, 1728e5),
    (TimeUnit.day, 7, 6048e5),
    (TimeUnit.day, 14, 12096e5),
    (TimeUnit.month, 1, 2.63e9),
    (TimeUnit.month, 3, 7.89e9),
    (TimeUnit.month, 6, 1.578e10),
  ];

  /// At most about [count] calendar-aligned dates between [min] and [max].
  factory Ticks.time(double min, double max, int count, {bool utc = false}) {
    if (!(max > min) || count < 1) return Ticks([min], 1, TimeUnit.day);
    final raw = (max - min) / count;
    var unit = TimeUnit.year, step = 0;
    for (final (u, s, ms) in _timeSteps) {
      if (ms >= raw) {
        (unit, step) = (u, s);
        break;
      }
    }
    if (step == 0) step = math.max(1, Ticks.linear(0, raw / 3.156e10, 1).step.ceil());

    DateTime at(int year, [int month = 1, int day = 1, int hour = 0, int minute = 0, int second = 0]) =>
        utc ? DateTime.utc(year, month, day, hour, minute, second) : DateTime(year, month, day, hour, minute, second);
    final d = DateTime.fromMillisecondsSinceEpoch(min.floor(), isUtc: utc);
    int floorTo(int value) => value - value % step;

    // Steps are counted in calendar units from an aligned start, so months keep
    // their real lengths and daylight saving changes do not shift the labels.
    final DateTime Function(int i) tick = switch (unit) {
      TimeUnit.year => (i) => at(floorTo(d.year) + i * step),
      TimeUnit.month => (i) => at(d.year, floorTo(d.month - 1) + 1 + i * step),
      TimeUnit.day => (i) => at(d.year, d.month, _alignDay(d, step) + i * step),
      TimeUnit.hour => (i) => at(d.year, d.month, d.day, floorTo(d.hour) + i * step),
      TimeUnit.minute => (i) => at(d.year, d.month, d.day, d.hour, floorTo(d.minute) + i * step),
      TimeUnit.second => (i) => at(d.year, d.month, d.day, d.hour, d.minute, floorTo(d.second) + i * step),
    };
    final values = <double>[];
    for (var i = 0; i < count * 4 + 8; i++) {
      final v = tick(i).millisecondsSinceEpoch.toDouble();
      if (v > max) break;
      if (v >= min && (values.isEmpty || v > values.last)) values.add(v);
    }
    return Ticks(values, step.toDouble(), unit);
  }

  /// Day of the month to count from, so ticks stay put while the chart pans.
  static int _alignDay(DateTime d, int step) {
    if (step == 1) return d.day;
    final days = DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 864e5;
    // Day 4 after the epoch was a Monday, so weekly ticks land on Mondays.
    return d.day - (days - 4) % step;
  }
}
