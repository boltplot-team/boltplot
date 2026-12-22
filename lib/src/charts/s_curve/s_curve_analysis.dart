import 'dart:math' as math;
import 'dart:typed_data';

import '../../core/plot_data.dart';

/// Earned value figures of a project on one date.
///
/// Pure Dart, so it also works in tests, isolates and background jobs.
class SCurveAnalysis {
  /// Creates an analysis from known totals.
  const SCurveAnalysis({required this.budget, required this.planned, required this.actual, this.earned});

  /// Reads the totals on [date] from cumulative series.
  ///
  /// Before a series starts its total is 0. After it ends its last total is used.
  /// [budget] defaults to the last planned value.
  factory SCurveAnalysis.on(
    DateTime date, {
    required PlotData planned,
    required PlotData actual,
    PlotData? earned,
    double? budget,
  }) {
    final x = date.millisecondsSinceEpoch.toDouble();
    double at(PlotData d) => d.isEmpty || x < d.xs.first ? 0 : d.valueAt(x) ?? d.ys.last;
    return SCurveAnalysis(
      budget: budget ?? (planned.isEmpty ? 0 : planned.ys.last),
      planned: at(planned),
      actual: at(actual),
      earned: earned == null ? null : at(earned),
    );
  }

  /// Total approved budget (BAC).
  final double budget;

  /// Planned value to date (PV).
  final double planned;

  /// Actual cost to date (AC).
  final double actual;

  /// Earned value to date (EV): the budgeted cost of the work done.
  final double? earned;

  /// Actual minus planned. Positive means more was spent than planned by now.
  double get spendVariance => actual - planned;

  /// Earned minus actual (CV). Negative means the work done cost too much.
  double? get costVariance => earned == null ? null : earned! - actual;

  /// Earned minus planned (SV). Negative means less work is done than planned.
  double? get scheduleVariance => earned == null ? null : earned! - planned;

  /// Cost performance index (CPI). Below 1 is over budget.
  double? get costIndex => earned == null || actual == 0 ? null : earned! / actual;

  /// Schedule performance index (SPI). Below 1 is behind schedule.
  double? get scheduleIndex => earned == null || planned == 0 ? null : earned! / planned;

  /// Expected final cost if the current cost performance continues (EAC).
  double? get estimateAtCompletion {
    final cpi = costIndex;
    return cpi == null || cpi == 0 ? null : budget / cpi;
  }

  /// Expected cost of the remaining work (ETC).
  double? get estimateToComplete {
    final eac = estimateAtCompletion;
    return eac == null ? null : eac - actual;
  }

  /// Spreads [total] over a period in an S shape, as a cumulative series.
  ///
  /// Use it for a first plan when there is no detailed schedule yet. A [steepness]
  /// of 1 gives a straight line, and higher values put more work in the middle.
  static PlotData distribute({
    required double total,
    required DateTime start,
    required DateTime end,
    int points = 25,
    double steepness = 2,
  }) {
    if (points < 2) throw ArgumentError.value(points, 'points', 'must be at least 2');
    if (!end.isAfter(start)) throw ArgumentError('end must be after start');
    final xs = Float64List(points), ys = Float64List(points);
    final from = start.millisecondsSinceEpoch, length = end.millisecondsSinceEpoch - from;
    for (var i = 0; i < points; i++) {
      final t = i / (points - 1), a = math.pow(t, steepness), b = math.pow(1 - t, steepness);
      xs[i] = (from + length * t).roundToDouble();
      ys[i] = total * a / (a + b);
    }
    return PlotData(xs, ys, isTime: true, isUtc: start.isUtc);
  }
}
