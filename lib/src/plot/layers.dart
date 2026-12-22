import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/plot_data.dart';
import 'plot_frame.dart';
import 'plot_layer.dart';
import 'polyline.dart';

/// Look of a line. Fields left null use the chart's default.
@immutable
class LineStyle {
  /// Creates a line style.
  const LineStyle({this.color, this.width, this.dash, this.fillOpacity, this.pointRadius});

  /// Line color.
  final Color? color;

  /// Line width in logical pixels.
  final double? width;

  /// Alternating drawn and skipped lengths. An empty list draws a solid line.
  final List<double>? dash;

  /// Opacity of the fill under the line, from 0 to 1.
  final double? fillOpacity;

  /// Radius of the dot on each point. Dots are hidden when they would touch.
  final double? pointRadius;

  /// This style, with the fields set in [other] taking priority.
  LineStyle merge(LineStyle? other) => other == null
      ? this
      : LineStyle(
          color: other.color ?? color,
          width: other.width ?? width,
          dash: other.dash ?? dash,
          fillOpacity: other.fillOpacity ?? fillOpacity,
          pointRadius: other.pointRadius ?? pointRadius,
        );

  @override
  bool operator ==(Object other) =>
      other is LineStyle &&
      other.color == color &&
      other.width == width &&
      other.fillOpacity == fillOpacity &&
      other.pointRadius == pointRadius &&
      _sameDash(other.dash, dash);

  @override
  int get hashCode => Object.hash(color, width, fillOpacity, pointRadius, dash == null ? null : Object.hashAll(dash!));

  static bool _sameDash(List<double>? a, List<double>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// One line of a line chart.
@immutable
class LineSeries {
  /// Creates a line through [data].
  const LineSeries(this.data, {required this.label, this.color, this.style});

  /// Points to show.
  final PlotData data;

  /// Name in the legend and tooltip.
  final String label;

  /// Line color. Defaults to the next color of the theme's palette.
  final Color? color;

  /// Width, dashes, fill and dots.
  final LineStyle? style;

  /// [style] together with [color].
  LineStyle get lineStyle => LineStyle(color: color).merge(style);

  @override
  bool operator ==(Object other) =>
      other is LineSeries &&
      identical(other.data, data) &&
      other.label == label &&
      other.color == color &&
      other.style == style;

  @override
  int get hashCode => Object.hash(identityHashCode(data), label, color, style);
}

/// A line, with an optional fill, dashes and dots.
class LineLayer extends PlotLayer {
  /// Creates a line through [data].
  LineLayer(
    this.data, {
    required this.label,
    this.style = const LineStyle(),
    this.shape = LineShape.smooth,
    this.continues = false,
    this.fromZero = false,
    super.axis,
  });

  /// Points to draw.
  final PlotData data;

  /// Series name in the tooltip.
  final String label;

  /// Look of the line.
  final LineStyle style;

  /// How points are joined.
  final LineShape shape;

  /// Whether the first point is the end of another series. It is drawn, so the
  /// lines meet, but left out of the tooltip.
  final bool continues;

  /// Whether the y axis always includes zero, so the size of a fill can be compared.
  final bool fromZero;

  static final _line = Polyline();

  @override
  (double, double)? get xExtent => data.isEmpty ? null : (data.xs.first, data.xs.last);

  @override
  (double, double)? yExtent(PlotSpan span) {
    final range = data.valueRange(span.min, span.max, shape);
    return range == null || !fromZero ? range : (math.min(0, range.$1), math.max(0, range.$2));
  }

  @override
  Iterable<PlotData> get snapTo => [data];

  @override
  void paint(Canvas canvas, PlotFrame frame) {
    _line.trace(data, frame, axis, shape);
    if (_line.isEmpty) return;
    final color = style.color ?? frame.theme.palette.first;
    final scale = frame.scale(axis), fill = style.fillOpacity ?? 0;
    if (fill > 0) {
      final rect = scale.rect;
      _line.paintArea(
        canvas,
        scale.toPx(math.max(scale.min, math.min(0, scale.max))),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: fill),
              color.withValues(alpha: fill * 0.1),
            ],
          ).createShader(rect),
      );
    }
    final dash = style.dash;
    final stroke = Paint()
      ..strokeWidth = style.width ?? frame.theme.lineWidth
      ..color = color;
    if (dash != null && dash.isNotEmpty) {
      // The pattern is tied to the first data point, so dashes move with the line.
      canvas.drawPath(
        _line.toDashes(dash, _line.x(0) - frame.xToPx(data.xs.first)),
        stroke
          ..style = PaintingStyle.stroke
          ..strokeJoin = _line.length > frame.plot.width ? StrokeJoin.bevel : StrokeJoin.round,
      );
    } else {
      _line.paintLine(canvas, stroke);
    }
    final radius = style.pointRadius ?? 0;
    if (radius > 0) _paintPoints(canvas, frame, color, radius);
  }

  void _paintPoints(Canvas canvas, PlotFrame frame, Color color, double radius) {
    final start = data.lowerBound(frame.xMin), end = data.upperBound(frame.xMax);
    if (end - start > frame.plot.width / (radius * 3)) return;
    final scale = frame.scale(axis);
    final ring = Paint()..color = frame.theme.surface, dot = Paint()..color = color;
    for (var i = start; i < end; i++) {
      final at = Offset(frame.xToPx(data.xs[i]), scale.toPx(data.ys[i]));
      canvas
        ..drawCircle(at, radius + 1.5, ring)
        ..drawCircle(at, radius, dot);
    }
  }

  @override
  Iterable<PlotReadout> readouts(double x, PlotFrame frame) {
    final value = continues && data.isNotEmpty && x <= data.xs.first ? null : data.valueAt(x, shape);
    return [if (value != null) PlotReadout(label, value, color: style.color, axis: axis)];
  }
}

/// The filled area between two series, such as early and late dates.
class BandLayer extends PlotLayer {
  /// Creates a band between [a] and [b].
  const BandLayer(this.a, this.b, {required this.color, this.shape = LineShape.smooth, super.axis});

  /// One edge.
  final PlotData a;

  /// The other edge.
  final PlotData b;

  /// Fill color.
  final Color color;

  /// How points are joined.
  final LineShape shape;

  @override
  void paint(Canvas canvas, PlotFrame frame) => _paintBetween(canvas, frame, axis, a, b, shape, color, color);
}

/// Shades the gap between two series by which one is higher.
class VarianceLayer extends PlotLayer {
  /// Creates shading between [base] and [compared].
  const VarianceLayer(
    this.base,
    this.compared, {
    required this.label,
    required this.above,
    required this.below,
    this.opacity = 0.22,
    this.shape = LineShape.smooth,
    super.axis,
  });

  /// Reference series, such as the plan.
  final PlotData base;

  /// Series measured against [base].
  final PlotData compared;

  /// Name of the tooltip row.
  final String label;

  /// Color where [compared] is above [base].
  final Color above;

  /// Color where [compared] is below [base].
  final Color below;

  /// Opacity of the shading. At 0 only the tooltip row is added.
  final double opacity;

  /// How points are joined.
  final LineShape shape;

  @override
  void paint(Canvas canvas, PlotFrame frame) {
    if (opacity <= 0) return;
    _paintBetween(
      canvas,
      frame,
      axis,
      base,
      compared,
      shape,
      above.withValues(alpha: opacity),
      below.withValues(alpha: opacity),
    );
  }

  @override
  Iterable<PlotReadout> readouts(double x, PlotFrame frame) {
    final a = base.valueAt(x, shape), b = compared.valueAt(x, shape);
    if (a == null || b == null) return const [];
    return [PlotReadout(label, b - a, color: b > a ? above : below, axis: axis, marker: false, signed: true)];
  }
}

void _paintBetween(
  Canvas canvas,
  PlotFrame frame,
  PlotAxis axis,
  PlotData a,
  PlotData b,
  LineShape shape,
  Color above,
  Color below,
) {
  if (a.isEmpty || b.isEmpty) return;
  final scale = frame.scale(axis);
  final left = math.max(frame.xToPx(math.max(a.xs.first, b.xs.first)), frame.plot.left - 8);
  final right = math.min(frame.xToPx(math.min(a.xs.last, b.xs.last)), frame.plot.right + 8);
  if (right <= left) return;

  // One sample per pixel, split wherever the two lines cross.
  final top = Polyline(), bottom = Polyline();
  var side = 0.0;
  void flush() {
    if (top.length > 1) {
      final path = top.toPath();
      for (var i = bottom.length - 1; i >= 0; i--) {
        path.lineTo(bottom.x(i), bottom.y(i));
      }
      canvas.drawPath(path..close(), Paint()..color = side > 0 ? above : below);
    }
    top.clear();
    bottom.clear();
  }

  final steps = (right - left).ceil();
  var lastPx = left, lastA = 0.0, lastB = 0.0;
  for (var i = 0; i <= steps; i++) {
    final px = i == steps ? right : left + i;
    final x = frame.pxToX(px);
    final va = a.valueAt(x.clamp(a.xs.first, a.xs.last), shape)!;
    final vb = b.valueAt(x.clamp(b.xs.first, b.xs.last), shape)!;
    final gap = vb - va;
    if (i > 0 && gap.sign != 0 && side != 0 && gap.sign != side) {
      final before = lastB - lastA, t = before / (before - gap);
      final crossX = lastPx + (px - lastPx) * t, crossY = scale.toPx(lastA + (va - lastA) * t);
      top.add(crossX, crossY);
      bottom.add(crossX, crossY);
      flush();
      top.add(crossX, crossY);
      bottom.add(crossX, crossY);
    }
    if (gap.sign != 0) side = gap.sign;
    top.add(px, scale.toPx(va));
    bottom.add(px, scale.toPx(vb));
    (lastPx, lastA, lastB) = (px, va, vb);
  }
  flush();
}
