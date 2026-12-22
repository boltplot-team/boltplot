import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../core/align.dart';
import '../core/formats.dart';
import '../core/plot_data.dart';
import 'bolt_theme.dart';
import 'layers.dart';
import 'plot_frame.dart';
import 'plot_layer.dart';
import 'polyline.dart';

/// Filled areas on top of each other.
///
/// The totals are added up once. After that every edge is drawn like a single
/// line, so the cost depends on the pixels on screen.
class StackLayer extends PlotLayer {
  /// Creates a stack. Values should not be negative.
  StackLayer(
    this.series, {
    this.hidden = const {},
    this.shape = LineShape.smooth,
    this.percent = false,
    this.gap = 2,
    this.valueFormat,
    this.totalLabel,
    super.axis,
  });

  /// What to stack. The first one is at the bottom.
  final List<LineSeries> series;

  /// Labels of series that are not drawn. They still take part in the x axis.
  final Set<String> hidden;

  /// How points are joined.
  final LineShape shape;

  /// Whether the stack is scaled to 100 everywhere.
  final bool percent;

  /// Space between areas.
  final double gap;

  /// Formats values written by this layer.
  final ValueFormat? valueFormat;

  /// Name of the sum in the tooltip. Null leaves it out.
  final String? totalLabel;

  late final List<int> _shown = [
    for (var i = 0; i < series.length; i++)
      if (!hidden.contains(series[i].label) && series[i].data.isNotEmpty) i,
  ];

  late final Float64List? _xs = sharedXs(series.map((s) => s.data));

  /// Values of each visible series, all on the same x values.
  late final List<PlotData> _values = [
    for (final i in _shown) sameValues(series[i].data.xs, _xs!) ? series[i].data : series[i].data.sampledAt(_xs),
  ];

  /// Upper edge of each visible series.
  late final List<PlotData> _edges = _stack();

  static final _line = Polyline();

  List<PlotData> _stack() {
    if (_values.isEmpty) return const [];
    final n = _xs!.length, sum = Float64List(n), edges = <Float64List>[];
    for (final data in _values) {
      final ys = data.ys;
      for (var i = 0; i < n; i++) {
        sum[i] += ys[i];
      }
      edges.add(Float64List.fromList(sum));
    }
    if (percent) {
      for (final edge in edges) {
        for (var i = 0; i < n; i++) {
          edge[i] = sum[i] == 0 ? 0 : edge[i] / sum[i] * 100;
        }
      }
    }
    final first = _values.first;
    return [for (final edge in edges) PlotData(_xs, edge, isTime: first.isTime, isUtc: first.isUtc)];
  }

  @override
  (double, double)? get xExtent => _xs == null ? null : (_xs.first, _xs.last);

  @override
  (double, double)? yExtent(PlotSpan span) {
    if (percent) return (0, 100);
    var lo = 0.0, hi = 0.0;
    for (final edge in _edges) {
      if (edge.valueRange(span.min, span.max, shape) case (final a, final b)) {
        lo = math.min(lo, a);
        hi = math.max(hi, b);
      }
    }
    return (lo, hi);
  }

  @override
  Iterable<PlotData> get snapTo => _edges.isEmpty ? series.map((s) => s.data) : _edges.take(1);

  @override
  void paint(Canvas canvas, PlotFrame frame) {
    final scale = frame.scale(axis), theme = frame.theme, base = scale.toPx(0);
    // Each area reaches down to the baseline and is covered by the ones below
    // it. That needs half the points of an outline, and leaves no cracks.
    for (var k = _edges.length - 1; k >= 0; k--) {
      _line.trace(_edges[k], frame, axis, shape);
      if (_line.isEmpty) continue;
      final opacity = series[_shown[k]].style?.fillOpacity ?? 1;
      final fill = Color.lerp(theme.surface, _color(k, theme), opacity)!;
      _line.paintArea(canvas, base, Paint()..color = fill);
      // Among crowded points gaps would hide the areas, so there the line only
      // smooths the edge.
      final isCrowded = _line.length > frame.plot.width / 2;
      if (!isCrowded && (gap <= 0 || k == _edges.length - 1)) continue;
      canvas.drawPath(
        _line.toPath(),
        Paint()
          ..style = PaintingStyle.stroke
          // A width of 0 is one pixel of the screen, and the fastest line there is.
          ..strokeWidth = isCrowded ? 0 : gap
          ..strokeJoin = isCrowded ? StrokeJoin.bevel : StrokeJoin.miter
          ..color = isCrowded ? fill : theme.surface,
      );
    }
  }

  @override
  List<PlotReadout> readouts(double x, PlotFrame frame) {
    final inside = <(int, double)>[];
    for (var k = 0; k < _shown.length; k++) {
      final own = series[_shown[k]].data.xs, value = _values[k].valueAt(x, shape);
      if (value != null && x >= own.first && x <= own.last) inside.add((k, value));
    }
    final total = inside.fold(0.0, (sum, v) => sum + v.$2), format = valueFormat ?? defaultValueFormat;
    return [
      for (final (k, value) in inside)
        PlotReadout(
          series[_shown[k]].label,
          value,
          color: _color(k, frame.theme),
          axis: axis,
          key: KeyShape.block,
          dotAt: _edges[k].valueAt(x, shape),
          text: percent ? '${format(value, null)} (${percentText(total == 0 ? 0 : value / total)})' : null,
        ),
      if (totalLabel case final name? when inside.length > 1)
        PlotReadout(
          name,
          total,
          axis: axis,
          marker: false,
          key: KeyShape.none,
          isTotal: true,
          text: percent ? format(total, null) : null,
        ),
    ];
  }

  Color _color(int k, BoltThemeData theme) {
    final i = _shown[k];
    return series[i].lineStyle.color ?? theme.seriesColor(i);
  }
}
