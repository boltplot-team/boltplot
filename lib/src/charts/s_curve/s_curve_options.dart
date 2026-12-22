import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../plot/bolt_theme.dart';
import '../../plot/layers.dart';

/// Ways to show the same S-curve data.
enum SCurveVariant {
  /// Lines only.
  line,

  /// Lines with a soft fill underneath.
  area,

  /// Shades the gap between planned and actual, by whether it is good or bad.
  variance,

  /// Cumulative lines with bars for the amount in each period.
  combo,

  /// A band between the early and late plan, also called a banana curve.
  envelope,
}

/// What it means when actual is above planned.
enum SCurveGoal {
  /// The curve shows cost, so being above plan is bad.
  cost,

  /// The curve shows progress, so being above plan is good.
  progress,
}

/// Look of an S-curve. Fields left null use the theme.
@immutable
class SCurveStyle {
  /// Creates a style.
  const SCurveStyle({
    this.planned,
    this.actual,
    this.forecast,
    this.earned,
    this.early,
    this.late,
    this.favourable,
    this.adverse,
    this.varianceOpacity = 0.22,
    this.envelopeOpacity = 0.14,
    this.barWidth = 24,
  });

  /// Planned line.
  final LineStyle? planned;

  /// Actual line.
  final LineStyle? actual;

  /// Forecast line. Defaults to the actual color, dashed.
  final LineStyle? forecast;

  /// Earned value line.
  final LineStyle? earned;

  /// Early edge of the envelope.
  final LineStyle? early;

  /// Late edge of the envelope.
  final LineStyle? late;

  /// Shading where actual is better than planned.
  final Color? favourable;

  /// Shading where actual is worse than planned.
  final Color? adverse;

  /// Opacity of the variance shading.
  final double varianceOpacity;

  /// Opacity of the envelope.
  final double envelopeOpacity;

  /// Widest a period bar gets.
  final double barWidth;

  /// Fills in everything left null.
  SCurveStyle resolve(BoltThemeData theme) {
    Color slot(int i) => theme.palette[i % theme.palette.length];
    final edge = LineStyle(color: slot(0).withValues(alpha: 0.6), width: 1.25);
    final actualLine = LineStyle(color: slot(1), width: theme.lineWidth + 0.5).merge(actual);
    return SCurveStyle(
      planned: LineStyle(color: slot(0), width: theme.lineWidth).merge(planned),
      actual: actualLine,
      forecast: LineStyle(color: actualLine.color, width: theme.lineWidth, dash: const [6, 4]).merge(forecast),
      earned: LineStyle(color: slot(2), width: theme.lineWidth).merge(earned),
      early: edge.merge(early),
      late: edge.merge(late),
      favourable: favourable ?? theme.positive,
      adverse: adverse ?? theme.negative,
      varianceOpacity: varianceOpacity,
      envelopeOpacity: envelopeOpacity,
      barWidth: barWidth,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SCurveStyle &&
      other.planned == planned &&
      other.actual == actual &&
      other.forecast == forecast &&
      other.earned == earned &&
      other.early == early &&
      other.late == late &&
      other.favourable == favourable &&
      other.adverse == adverse &&
      other.varianceOpacity == varianceOpacity &&
      other.envelopeOpacity == envelopeOpacity &&
      other.barWidth == barWidth;

  @override
  int get hashCode => Object.hash(
    planned,
    actual,
    forecast,
    earned,
    early,
    late,
    favourable,
    adverse,
    varianceOpacity,
    envelopeOpacity,
    barWidth,
  );
}

/// Text used by an S-curve. Replace it to translate or rename the series.
@immutable
class SCurveLabels {
  /// Creates labels.
  const SCurveLabels({
    this.planned = 'Planned',
    this.actual = 'Actual',
    this.forecast = 'Forecast',
    this.earned = 'Earned',
    this.early = 'Early plan',
    this.late = 'Late plan',
    this.variance = 'Variance',
    this.today = 'Today',
    this.perPeriod = '(period)',
  });

  /// Name of the planned series.
  final String planned;

  /// Name of the actual series.
  final String actual;

  /// Name of the forecast series.
  final String forecast;

  /// Name of the earned value series.
  final String earned;

  /// Name of the early plan.
  final String early;

  /// Name of the late plan.
  final String late;

  /// Name of the difference between actual and planned.
  final String variance;

  /// Label of the data date line.
  final String today;

  /// Added after a series name for the amount in one period.
  final String perPeriod;

  @override
  bool operator ==(Object other) =>
      other is SCurveLabels &&
      other.planned == planned &&
      other.actual == actual &&
      other.forecast == forecast &&
      other.earned == earned &&
      other.early == early &&
      other.late == late &&
      other.variance == variance &&
      other.today == today &&
      other.perPeriod == perPeriod;

  @override
  int get hashCode => Object.hash(planned, actual, forecast, earned, early, late, variance, today, perPeriod);
}
