import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../core/plot_data.dart';
import '../../core/ticks.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/plot_frame.dart';
import '../../plot/polyline.dart';

/// Ways to draw a sparkline.
enum SparklineVariant {
  /// A line.
  line,

  /// A line with a soft fill below.
  area,

  /// A bar per value, starting at zero.
  bar,
}

/// A tiny chart without axes, for a card, a table row or a sentence.
///
/// ```dart
/// Sparkline(const [4, 6, 5, 9, 8, 12])
/// ```
///
/// It keeps no state and handles no input, so a table can have hundreds.
class Sparkline extends StatelessWidget {
  /// Shows [values] at equal distances.
  const Sparkline(
    List<num> this.values, {
    super.key,
    this.variant = SparklineVariant.line,
    this.shape = LineShape.straight,
    this.color,
    this.lineWidth = 1.5,
    this.showLast = true,
    this.min,
    this.max,
    this.theme,
    this.semanticLabel,
  }) : data = null;

  /// Shows [data], such as dates that are not evenly spaced. Also the faster
  /// choice for thousands of points.
  const Sparkline.data(
    PlotData this.data, {
    super.key,
    this.variant = SparklineVariant.line,
    this.shape = LineShape.straight,
    this.color,
    this.lineWidth = 1.5,
    this.showLast = true,
    this.min,
    this.max,
    this.theme,
    this.semanticLabel,
  }) : values = null;

  /// Values at equal distances, or null with [data].
  final List<num>? values;

  /// Points with their own x values, or null with [values].
  final PlotData? data;

  /// How the values are drawn.
  final SparklineVariant variant;

  /// How points are joined.
  final LineShape shape;

  /// Line or bar color. Defaults to the first color of the theme's palette.
  final Color? color;

  /// Width of the line.
  final double lineWidth;

  /// Whether to mark the last value with a dot, or with a stronger bar.
  final bool showLast;

  /// Value at the bottom. Set it together with [max] to compare several sparklines.
  final double? min;

  /// Value at the top.
  final double? max;

  /// Colors. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Description for screen readers. Defaults to the first, last, lowest and highest value.
  final String? semanticLabel;

  String get _summary {
    final list = values ?? data!.ys;
    if (list.isEmpty) return 'No data';
    final (lo, hi) =
        data?.valueRange(data!.xs.first, data!.xs.last) ??
        list.fold<(num, num)>((list.first, list.first), (r, v) => (math.min(r.$1, v), math.max(r.$2, v)));
    String text(num v) => defaultValueFormat(v.toDouble(), null);
    return 'From ${text(list.first)} to ${text(list.last)}, lowest ${text(lo)}, highest ${text(hi)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = this.theme ?? BoltThemeData.of(context);
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel ?? _summary,
      child: LimitedBox(
        maxWidth: 96,
        maxHeight: 28,
        child: CustomPaint(
          size: Size.infinite,
          painter: _SparklinePainter(this, color ?? theme.palette.first, theme.surface),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.chart, this.color, this.surface);

  final Sparkline chart;
  final Color color, surface;

  late final PlotData _data = chart.data ?? PlotData.values(chart.values!);

  static final _line = Polyline();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || _data.isEmpty) return;
    final isBar = chart.variant == SparklineVariant.bar, dot = chart.showLast && !isBar ? chart.lineWidth + 1 : 0.0;
    final inset = isBar ? 0.0 : math.max(dot, chart.lineWidth / 2);
    final area = (Offset.zero & size).deflate(math.min(inset, size.shortestSide / 3));
    var (lo, hi) = _data.valueRange(_data.xs.first, _data.xs.last, chart.shape)!;
    if (isBar) (lo, hi) = (math.min(0, lo), math.max(0, hi));
    lo = chart.min ?? lo;
    hi = chart.max ?? hi;
    // A flat line goes through the middle.
    if (!(hi > lo)) (lo, hi) = (lo - 1, lo + 1);
    final scale = YScale(area, lo, hi, const Ticks([], 1));
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    isBar ? _paintBars(canvas, area, scale) : _paintLine(canvas, area, scale, dot);
    canvas.restore();
  }

  void _paintLine(Canvas canvas, Rect area, YScale scale, double dot) {
    final first = _data.xs.first, last = _data.xs.last, span = last > first ? last - first : 1.0;
    _line.traceRange(_data, chart.shape, scale, min: first, max: first + span);
    if (chart.variant == SparklineVariant.area) {
      _line.paintArea(canvas, area.bottom, Paint()..color = color.withValues(alpha: color.a * 0.18));
    }
    _line.paintLine(
      canvas,
      Paint()
        ..strokeWidth = chart.lineWidth
        ..color = color,
    );
    if (dot == 0) return;
    final at = Offset(area.right, scale.toPx(_data.ys.last));
    canvas.drawCircle(at, dot, Paint()..color = color);
  }

  void _paintBars(Canvas canvas, Rect area, YScale scale) {
    // Bars thinner than two pixels share one that shows their average.
    final n = _data.length, bars = math.min(n, math.max(1, area.width ~/ 2)), slot = area.width / bars;
    final totals = _data.cumulative().ys, base = scale.toPx(0).clamp(area.top, area.bottom);
    final gap = slot >= 4 ? 1.5 : (slot >= 3 ? 1.0 : 0.5), corner = Radius.circular(math.min(1.5, (slot - gap) / 2));
    final last = Paint()..color = color;
    final rest = chart.showLast ? (Paint()..color = Color.lerp(surface, color, 0.5)!) : last;
    for (var b = 0; b < bars; b++) {
      final from = b * n ~/ bars, to = (b + 1) * n ~/ bars;
      final value = (totals[to - 1] - (from == 0 ? 0 : totals[from - 1])) / (to - from);
      if (value == 0) continue;
      final tip = scale.toPx(value), left = area.left + b * slot + gap / 2;
      canvas.drawRRect(
        RRect.fromLTRBR(left, math.min(tip, base), left + slot - gap, math.max(tip, base), corner),
        b == bars - 1 ? last : rest,
      );
    }
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.color != color ||
      old.surface != surface ||
      old.chart.variant != chart.variant ||
      old.chart.shape != chart.shape ||
      old.chart.lineWidth != chart.lineWidth ||
      old.chart.showLast != chart.showLast ||
      old.chart.min != chart.min ||
      old.chart.max != chart.max ||
      !identical(old.chart.data, chart.data) ||
      !listEquals(old.chart.values, chart.values);
}
