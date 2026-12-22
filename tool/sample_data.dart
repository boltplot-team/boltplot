import 'dart:math';
import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';

/// Made-up project figures for the demo.
class SampleProject {
  SampleProject._({
    required this.planned,
    required this.actual,
    required this.forecast,
    required this.earned,
    required this.early,
    required this.late,
    required this.dataDate,
  });

  final PlotData planned, actual, forecast, earned, early, late;
  final DateTime dataDate;

  static const budget = 48e6;

  /// A 24 month project, 14 months in.
  factory SampleProject.monthly() {
    final months = [for (var i = 0; i <= 24; i++) DateTime(2026, 1 + i)];
    const today = 14;
    double share(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t / (t * t + (1 - t) * (1 - t)));
    List<double> curve(int from, int to, double scale, double shift, [List<double>? noise]) => [
      for (var i = from; i <= to; i++) budget * scale * share(i / 24 + shift) * (noise == null ? 1 : noise[i]),
    ];
    const noise = [1.0, 0.7, 0.75, 0.8, 0.86, 0.9, 0.93, 0.97, 1.0, 1.04, 1.06, 1.09, 1.1, 1.09, 1.08];
    final actual = curve(0, today, 1, 0, noise);
    final remaining = budget * 1.07 - actual.last, planToday = budget * share(today / 24);
    return SampleProject._(
      planned: PlotData.dates(months, curve(0, 24, 1, 0)),
      actual: PlotData.dates(months.sublist(0, today + 1), actual),
      forecast: PlotData.dates(months.sublist(today + 1), [
        for (var i = today + 1; i <= 24; i++)
          actual.last + remaining * (budget * share(i / 24) - planToday) / (budget - planToday),
      ]),
      earned: PlotData.dates(months.sublist(0, today + 1), curve(0, today, 0.96, -0.015)),
      early: PlotData.dates(months, curve(0, 24, 1, 0.09)),
      late: PlotData.dates(months, curve(0, 24, 1, -0.09)..last = budget),
      dataDate: months[today],
    );
  }

  /// The same project sampled [points] times, to show large data.
  factory SampleProject.dense(int points) {
    final start = DateTime(2026).millisecondsSinceEpoch.toDouble();
    final length = DateTime(2028).millisecondsSinceEpoch - start, random = Random(7);
    PlotData make(int from, int to, double scale, double wobble, double shift) {
      final xs = Float64List(to - from), ys = Float64List(to - from);
      var drift = 0.0;
      for (var i = from; i < to; i++) {
        final t = (i / (points - 1) + shift).clamp(0.0, 1.0);
        drift = drift * 0.999 + (random.nextDouble() - 0.5) * wobble;
        xs[i - from] = start + length * i / (points - 1);
        ys[i - from] = budget * scale * t * t / (t * t + (1 - t) * (1 - t)) + drift * budget;
      }
      return PlotData(xs, ys, isTime: true);
    }

    final today = (points * 0.58).round();
    return SampleProject._(
      planned: make(0, points, 1, 0, 0),
      actual: make(0, today, 1.04, 0.0008, 0),
      forecast: make(today, points, 1.06, 0, 0),
      earned: make(0, today, 0.95, 0.0004, 0),
      early: make(0, points, 1, 0, 0.09),
      late: make(0, points, 1, 0, -0.09),
      dataDate: DateTime.fromMillisecondsSinceEpoch((start + length * 0.58).round()),
    );
  }
}

/// Made-up workers per day and role. Fridays are days off.
class SampleManpower {
  SampleManpower._(this.roles, {required this.isMonthly});

  final Map<String, PlotData> roles;
  final bool isMonthly;

  static final firstDay = DateTime(2026, 12, 14);
  static const _usual = {'Mason': 24, 'Steel fixer': 17, 'Carpenter': 16, 'Helper': 12, 'Electrician': 8};

  factory SampleManpower.daily(int days) {
    final random = Random(3), dates = [for (var i = 0; i < days; i++) firstDay.add(Duration(days: i, hours: 2))];
    final midnights = [for (final d in dates) DateTime(d.year, d.month, d.day)];
    return SampleManpower._({
      for (final MapEntry(key: role, value: usual) in _usual.entries)
        role: PlotData.dates(midnights, [
          for (final day in midnights) day.weekday == DateTime.friday ? 0 : usual + random.nextInt(4),
        ]),
    }, isMonthly: false);
  }

  /// Average workers per working day of each month.
  factory SampleManpower.monthly() {
    final random = Random(5), months = [for (var i = 0; i < 12; i++) DateTime(2027, 1 + i)];
    return SampleManpower._({
      for (final MapEntry(key: role, value: usual) in _usual.entries)
        role: PlotData.dates(months, [for (final _ in months) usual + random.nextInt(8) - 3]),
    }, isMonthly: true);
  }
}

/// Made-up orders per day and channel.
class SampleSales {
  SampleSales(int points) {
    final random = Random(11), start = DateTime(2026, 9).millisecondsSinceEpoch.toDouble();
    final xs = Float64List.fromList([for (var i = 0; i < points; i++) start + i * 90 * 864e5 / points]);
    const levels = {'Web': 120.0, 'App': 80.0, 'Store': 55.0};
    channels = {
      for (final MapEntry(key: channel, value: level) in levels.entries)
        channel: PlotData(xs, _walk(points, level, random), isTime: true),
    };
  }

  late final Map<String, PlotData> channels;

  static Float64List _walk(int points, double level, Random random) {
    final ys = Float64List(points), pull = 8 / points, step = level * 0.9 / sqrt(points);
    var drift = 0.0;
    for (var i = 0; i < points; i++) {
      drift += (random.nextDouble() - 0.5) * step * 2 - drift * pull;
      ys[i] = max(5, level * (1 + 0.35 * i / points) + drift * 1.5);
    }
    return ys;
  }
}

/// Made-up spend per supplier, largest first.
class SampleSuppliers {
  SampleSuppliers(int count) {
    const trades = ['Concrete', 'Steel', 'Glass and facade', 'Electrical', 'Plumbing', 'Timber', 'Cranes', 'Paint'];
    const names = ['North', 'Harbour', 'Summit', 'Oak', 'Delta', 'Bright', 'Union'];
    final random = Random(9);
    final rows = [
      for (var i = 0; i < count; i++) (900000 / pow(i + 1, 0.35), 20000 + random.nextInt(200000) / pow(i + 1, 0.35)),
    ]..sort((a, b) => (b.$1 + b.$2).compareTo(a.$1 + a.$2));
    this.names = [for (var i = 0; i < count; i++) '${names[i % 7]} ${trades[i * 5 % 8]}${i < 56 ? '' : ' $i'}'];
    paid = PlotData.values([for (final (paid, _) in rows) paid.round()]);
    open = PlotData.values([for (final (_, open) in rows) open.round()]);
  }

  late final List<String> names;
  late final PlotData paid, open;
}
