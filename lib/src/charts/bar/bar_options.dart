import 'package:flutter/foundation.dart';

/// Ways to arrange the series of a bar chart.
enum BarVariant {
  /// On top of each other. Shows the total and what it is made of.
  stacked,

  /// Side by side. Best for comparing a few series.
  grouped,

  /// On top of each other, with every bar scaled to 100%.
  percent,
}

/// Look of the bars.
@immutable
class BarStyle {
  /// Creates a style.
  const BarStyle({this.maxWidth = 40, this.minWidth = 3, this.widthShare, this.radius = 3, this.gap = 2})
    : assert(maxWidth > 0 && minWidth > 0),
      assert(widthShare == null || widthShare > 0 && widthShare <= 1);

  /// Widest a bar gets.
  final double maxWidth;

  /// Narrowest a bar gets before neighbouring periods share one.
  final double minWidth;

  /// Share of a period covered by its bars, from 0 to 1. Defaults to 0.6, and to
  /// 0.8 for bars side by side.
  final double? widthShare;

  /// Corner radius at the end of a bar.
  final double radius;

  /// Space between stacked bars.
  final double gap;

  @override
  bool operator ==(Object other) =>
      other is BarStyle &&
      other.maxWidth == maxWidth &&
      other.minWidth == minWidth &&
      other.widthShare == widthShare &&
      other.radius == radius &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(maxWidth, minWidth, widthShare, radius, gap);
}
