import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../core/ticks.dart';
import 'bolt_theme.dart';
import 'label_cache.dart';

/// Which y scale a layer uses.
enum PlotAxis {
  /// The main scale.
  primary,

  /// The second scale, used for period bars.
  secondary,
}

/// One y scale and the area it is drawn in.
class YScale {
  /// Creates a scale showing [min] to [max] in [rect].
  YScale(this.rect, this.min, this.max, this.ticks) : _perUnit = rect.height / (max - min);

  /// Area in the chart, in logical pixels.
  final Rect rect;

  /// Value at the bottom.
  final double min;

  /// Value at the top.
  final double max;

  /// Tick positions.
  final Ticks ticks;

  final double _perUnit;

  /// Step that rounds values on this scale to about three digits.
  double get detail => math.pow(10, (math.log(max - min) / math.ln10).floor() - 2).toDouble();

  /// Vertical position of [value].
  double toPx(double value) => rect.bottom - (value - min) * _perUnit;
}

/// Everything a layer needs to draw itself: areas, scales, theme and text.
///
/// A horizontal chart is an upright one turned by a quarter, so x runs down and
/// values run to the right. Layers draw it as if it were upright, because the
/// canvas is turned for them. Only text needs [paintLabel].
class PlotFrame {
  /// Creates a frame. Charts do this for you.
  PlotFrame({
    required this.size,
    required this.plot,
    required this.xMin,
    required this.xMax,
    required this.xTicks,
    required this.primary,
    required this.secondary,
    required this.theme,
    required this.labels,
    this.isHorizontal = false,
  }) : pxPerX = plot.width / (xMax - xMin);

  /// Size of the whole chart on the screen.
  final Size size;

  /// Area inside the axes, in upright coordinates.
  final Rect plot;

  /// First visible x value.
  final double xMin;

  /// Last visible x value.
  final double xMax;

  /// Tick positions of the x axis.
  final Ticks xTicks;

  /// Main y scale.
  final YScale primary;

  /// Second y scale, when a layer uses it.
  final YScale? secondary;

  /// Resolved theme.
  final BoltThemeData theme;

  /// Cached text.
  final LabelCache labels;

  /// Whether the chart is turned, with x running down.
  final bool isHorizontal;

  /// Pixels per x unit.
  final double pxPerX;

  /// The y scale for [axis].
  YScale scale(PlotAxis axis) => axis == PlotAxis.primary ? primary : secondary ?? primary;

  /// Position of [x] along the x axis.
  double xToPx(double x) => plot.left + (x - xMin) * pxPerX;

  /// The x value at position [px] along the x axis.
  double pxToX(double px) => xMin + (px - plot.left) / pxPerX;

  /// Where the upright position [at] is on the screen.
  Offset toScreen(Offset at) => isHorizontal ? Offset(size.width - at.dy, at.dx) : at;

  /// Where the upright area [rect] is on the screen.
  Rect rectToScreen(Rect rect) =>
      isHorizontal ? Rect.fromPoints(toScreen(rect.topLeft), toScreen(rect.bottomRight)) : rect;

  /// Turns [canvas], so that upright coordinates end up in the right place.
  void turn(Canvas canvas) {
    if (isHorizontal) canvas.transform(_matrix(0, 1, -1, 0, size.width, 0));
  }

  /// Draws [text] on a turned [canvas], with its corner at screen position [at].
  void paintText(Canvas canvas, TextPainter text, Offset at) {
    if (!isHorizontal) return text.paint(canvas, at);
    canvas
      ..save()
      ..transform(_matrix(0, -1, 1, 0, 0, size.width));
    text.paint(canvas, at);
    canvas.restore();
  }

  /// Draws [label] just past the upright position [at], towards higher values,
  /// or towards lower ones when [below] is set.
  void paintLabel(Canvas canvas, TextPainter label, Offset at, {bool below = false}) {
    final p = toScreen(at);
    paintText(
      canvas,
      label,
      isHorizontal
          ? Offset(below ? p.dx - label.width : p.dx, p.dy - label.height / 2)
          : Offset(p.dx - label.width / 2, below ? p.dy : p.dy - label.height),
    );
  }

  /// Space [label] takes along the x axis.
  double extentOf(TextPainter label) => isHorizontal ? label.height : label.width;

  /// The transform x' = [a]x + [c]y + [dx], y' = [b]x + [d]y + [dy].
  static Float64List _matrix(double a, double b, double c, double d, double dx, double dy) =>
      Float64List.fromList([a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, dx, dy, 0, 1]);
}
