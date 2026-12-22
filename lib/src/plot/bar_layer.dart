import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/align.dart';
import '../core/formats.dart';
import '../core/plot_data.dart';
import 'bolt_theme.dart';
import 'label_cache.dart';
import 'plot_frame.dart';
import 'plot_layer.dart';

/// One set of bars.
@immutable
class BarSeries {
  /// Bars showing the values of [data], one per period.
  const BarSeries(this.data, {required this.label, this.color, this.slot = 0}) : isTotal = false, opening = 0;

  /// Bars showing how much a running total grows in each period.
  const BarSeries.fromTotal(this.data, {required this.label, this.color, this.slot = 0, this.opening = 0})
    : isTotal = true;

  const BarSeries._(this.data, this.label, this.color, this.slot, this.isTotal, this.opening);

  /// Values to show. Points on the same date are added together.
  final PlotData data;

  /// Name in the legend and tooltip.
  final String label;

  /// Bar color. Defaults to the next color of the theme's palette.
  final Color? color;

  /// Position within a period. Series in the same slot are stacked, and slots
  /// are drawn side by side.
  final int slot;

  /// Whether [data] is a running total.
  final bool isTotal;

  /// Running total before the first point.
  final double opening;

  /// This series in another slot and color.
  BarSeries inSlot(int slot, Color? color) => BarSeries._(data, label, color, slot, isTotal, opening);

  @override
  bool operator ==(Object other) =>
      other is BarSeries &&
      identical(other.data, data) &&
      other.label == label &&
      other.color == color &&
      other.slot == slot &&
      other.isTotal == isTotal &&
      other.opening == opening;

  @override
  int get hashCode => Object.hash(identityHashCode(data), label, color, slot, isTotal, opening);
}

/// What one bar shows when it covers several periods.
enum BarMerge {
  /// The sum. Right for amounts, such as cost or quantity.
  sum,

  /// The average. Right for levels, such as headcount or temperature.
  average,
}

/// Bars, side by side or stacked.
///
/// Neighbouring periods share a bar when their own would be too thin to see.
/// Values are read from running totals, so a bar costs the same whether it
/// covers one period or thousands.
class BarLayer extends ColumnLayer {
  /// Creates bars.
  BarLayer(
    this.series, {
    this.hidden = const {},
    this.merge = BarMerge.sum,
    this.percent = false,
    this.maxWidth = 24,
    this.minWidth = 3,
    this.widthShare = 0.8,
    this.radius = 3,
    this.gap = 2,
    this.showValues = false,
    this.valueFormat,
    this.totalLabel,
    this.emptyLabel,
    super.axis,
  });

  /// Sets of bars. The first one is at the bottom of its stack.
  final List<BarSeries> series;

  /// Labels of series that are not drawn. They still take part in the x axis.
  final Set<String> hidden;

  /// What a bar shows when it covers several periods.
  final BarMerge merge;

  /// Whether every stack is scaled to 100.
  final bool percent;

  /// Widest a bar gets.
  final double maxWidth;

  /// Narrowest a bar gets before periods are merged.
  final double minWidth;

  /// Share of a period covered by its bars, from 0 to 1.
  final double widthShare;

  /// Corner radius at the end of a stack.
  final double radius;

  /// Space between stacked bars.
  final double gap;

  /// Whether to write the total above each stack, where it fits.
  final bool showValues;

  /// Formats values written by this layer.
  final ValueFormat? valueFormat;

  /// Name of the sum in the tooltip. Null leaves it out.
  final String? totalLabel;

  /// Shown in place of bars where every series is zero, such as `Off`.
  final String? emptyLabel;

  /// Running total of each series, all on the same x values.
  late final List<PlotData> _totals = _align(series);

  late final List<int> _shown = [
    for (var i = 0; i < series.length; i++)
      if (!hidden.contains(series[i].label) && series[i].data.isNotEmpty) i,
  ];

  late final int _slots = series.fold(0, (n, s) => math.max(n, s.slot + 1));

  // Values of the period being drawn, reused to avoid allocating per bar.
  late final Float64List _raw = Float64List(series.length), _scaled = Float64List(series.length);
  late final Float64List _up = Float64List(_slots), _down = Float64List(_slots);
  late final Int32List _lastUp = Int32List(_slots), _lastDown = Int32List(_slots);

  final Map<int, (double, double)> _fullExtents = {};

  static final _noColumns = PlotData(Float64List(0), Float64List(0));

  @override
  late final PlotData columns = _totals.firstWhere((t) => t.isNotEmpty, orElse: () => _noColumns);

  @override
  late final double spacing = _usualGap(columns);

  /// Smallest space between bars side by side. They get twice as much where it fits.
  double get _slotGap => _slots > 1 ? 1 : 0;

  @override
  double headroom(PlotSpan span, YScale scale, LabelCache labels, {required bool isHorizontal}) {
    if (!showValues || columns.isEmpty) return 0;
    if (!isHorizontal) return 18;
    var width = 0.0;
    _eachColumn(_groupFor(span.width / (span.max - span.min)), span.min, span.max, (first, last) {
      _measure(first, last);
      for (var s = 0; s < _slots; s++) {
        width = math.max(width, labels.get(LabelKind.annotation, _totalText(s, scale)).width);
      }
    });
    return width + 8;
  }

  @override
  (double, double)? get xExtent =>
      columns.isEmpty ? null : (columns.xs.first - spacing / 2, columns.xs.last + spacing / 2);

  @override
  Iterable<PlotData> get snapTo => [columns];

  @override
  (double, double)? yExtent(PlotSpan span) {
    if (columns.isEmpty) return null;
    final group = _groupFor(span.width / (span.max - span.min));
    final (first, last) = xExtent!;
    final full = span.min <= first && span.max >= last;
    final known = full ? _fullExtents[group] : null;
    if (known != null) return known;
    var lo = 0.0, hi = 0.0;
    _eachColumn(group, span.min, span.max, (from, to) {
      _measure(from, to);
      for (var s = 0; s < _slots; s++) {
        if (_up[s] > hi) hi = _up[s];
        if (_down[s] < lo) lo = _down[s];
      }
    });
    return full ? _fullExtents[group] = (lo, hi) : (lo, hi);
  }

  @override
  PlotColumn columnAt(double x, double pxPerX) {
    final group = _groupFor(pxPerX);
    final (first, last) = _rangeAt(x, group);
    final center = _center(first, last, group), half = spacing * group / 2;
    return (
      first: columns.xs[first],
      last: columns.xs[last],
      start: center - half,
      end: center + half,
      faded: _isOff(first, last),
    );
  }

  @override
  void paint(Canvas canvas, PlotFrame frame) {
    if (columns.isEmpty) return;
    final scale = frame.scale(axis), theme = frame.theme, group = _groupFor(frame.pxPerX);
    final period = spacing * group * frame.pxPerX;
    final slot = math.min(period * widthShare / _slots, maxWidth + _slotGap * 2);
    final space = slot - _slotGap * 2 >= minWidth ? _slotGap * 2 : _slotGap;
    final width = math.max(slot - space, 1.0), corner = Radius.circular(math.min(radius, width / 2));
    final fills = [for (var i = 0; i < series.length; i++) Paint()..color = _color(i, theme)];
    final up = Float64List(_slots), down = Float64List(_slots);

    _eachColumn(group, frame.xMin, frame.xMax, (first, last) {
      final middle = frame.xToPx(_center(first, last, group));
      if (_isOff(first, last)) {
        _paintText(canvas, frame, emptyLabel!, middle, scale.toPx(0) - 4, period, faded: true);
        return;
      }
      _measure(first, last);
      up.fillRange(0, _slots, 0);
      down.fillRange(0, _slots, 0);
      for (final i in _shown) {
        final value = _scaled[i], s = series[i].slot;
        if (value == 0) continue;
        final rising = value > 0, from = rising ? up[s] : down[s];
        rising ? up[s] += value : down[s] += value;
        final tip = scale.toPx(from + value);
        var base = scale.toPx(from);
        if (from != 0) {
          final space = math.min(gap, math.max(0.0, (base - tip).abs() - 1));
          base += rising ? -space : space;
        }
        final left = middle + (s - _slots / 2) * slot + (slot - width) / 2, right = left + width;
        if (i != (rising ? _lastUp[s] : _lastDown[s]) || corner.x < 1) {
          canvas.drawRect(Rect.fromLTRB(left, math.min(tip, base), right, math.max(tip, base)), fills[i]);
        } else {
          canvas.drawRRect(
            rising
                ? RRect.fromLTRBAndCorners(left, tip, right, base, topLeft: corner, topRight: corner)
                : RRect.fromLTRBAndCorners(left, base, right, tip, bottomLeft: corner, bottomRight: corner),
            fills[i],
          );
        }
      }
      if (showValues) _paintTotals(canvas, frame, scale, middle, slot, period);
    });
  }

  String _totalText(int slot, YScale scale) {
    var total = 0.0;
    for (final i in _shown) {
      if (series[i].slot == slot) total += _raw[i];
    }
    return (valueFormat ?? defaultValueFormat)(total, scale.detail);
  }

  void _paintTotals(Canvas canvas, PlotFrame frame, YScale scale, double middle, double slot, double period) {
    for (var s = 0; s < _slots; s++) {
      if (_up[s] == 0 && _down[s] == 0) continue;
      final text = _totalText(s, scale);
      final x = middle + (s - (_slots - 1) / 2) * slot, room = _slots == 1 ? period : slot;
      _up[s] > 0
          ? _paintText(canvas, frame, text, x, scale.toPx(_up[s]) - 3, room)
          : _paintText(canvas, frame, text, x, scale.toPx(_down[s]) + 3, room, below: true);
    }
  }

  void _paintText(
    Canvas canvas,
    PlotFrame frame,
    String text,
    double x,
    double y,
    double room, {
    bool faded = false,
    bool below = false,
  }) {
    final label = faded
        ? frame.labels.get(LabelKind.axis, text, color: frame.theme.fadedText)
        : frame.labels.get(LabelKind.annotation, text);
    if (frame.extentOf(label) <= room - 2) frame.paintLabel(canvas, label, Offset(x, y), below: below);
  }

  @override
  List<PlotReadout> readouts(double x, PlotFrame frame) {
    if (columns.isEmpty) return const [];
    final (first, last) = _rangeAt(x, _groupFor(frame.pxPerX));
    if (_isOff(first, last)) {
      return [PlotReadout(emptyLabel!, 0, axis: axis, marker: false, key: KeyShape.none, text: '')];
    }
    final xs = columns.xs;
    _measure(first, last);
    final format = valueFormat ?? defaultValueFormat;
    var total = 0.0;
    final rows = <PlotReadout>[];
    for (final i in _shown) {
      final s = series[i], own = s.data.xs, value = _raw[i];
      if (xs[last] < own.first || xs[first] > own.last) continue;
      // The opening balance is not an amount added in a period.
      if (s.opening != 0 && xs[last] <= own.first) continue;
      total += value;
      rows.add(
        PlotReadout(
          s.label,
          value,
          color: _color(i, frame.theme),
          axis: axis,
          marker: false,
          key: KeyShape.block,
          text: percent ? '${format(value, null)} (${percentText(_scaled[i] / 100)})' : null,
        ),
      );
    }
    final name = totalLabel;
    if (name != null && rows.length > 1 && _slots == 1) {
      rows.add(
        PlotReadout(
          name,
          total,
          axis: axis,
          marker: false,
          key: KeyShape.none,
          isTotal: true,
          text: percent ? format(total, null) : null,
        ),
      );
    }
    return rows;
  }

  Color _color(int i, BoltThemeData theme) => series[i].color ?? theme.seriesColor(i);

  // ---------------------------------------------------------------- periods

  /// Periods per bar: 1, 2, 4, 8...
  int _groupFor(double pxPerX) {
    final period = spacing * pxPerX, needed = (minWidth + _slotGap) * math.max(1, _slots) / widthShare;
    var group = 1;
    while (period * group < needed && group < columns.length) {
      group *= 2;
    }
    return group;
  }

  /// First and last period of the bar at [x].
  (int, int) _rangeAt(double x, int group) {
    final first = columns.nearestIndex(x) ~/ group * group;
    return (first, math.min(first + group, columns.length) - 1);
  }

  /// Calls [column] with the first and last period of each bar between [x0] and [x1].
  void _eachColumn(int group, double x0, double x1, void Function(int first, int last) column) {
    final n = columns.length, half = spacing * group / 2;
    var first = math.max(0, columns.lowerBound(x0) - group) ~/ group * group;
    for (; first < n && columns.xs[first] - half <= x1; first += group) {
      column(first, math.min(first + group, n) - 1);
    }
  }

  /// Middle of a bar. The last bar may be short of periods, but keeps its place.
  double _center(int first, int last, int group) => last - first + 1 < group
      ? columns.xs[first] + spacing * (group - 1) / 2
      : (columns.xs[first] + columns.xs[last]) / 2;

  double _amount(int i, int first, int last) {
    final s = series[i], total = _totals[i];
    // Read directly where possible, which avoids rounding errors.
    if (first == last && !s.isTotal && identical(total, s.data.cumulative())) return s.data.ys[first];
    final sum = total.ys[last] - (first == 0 ? s.opening : total.ys[first - 1]);
    return merge == BarMerge.average ? sum / (last - first + 1) : sum;
  }

  bool _isOff(int first, int last) {
    if (emptyLabel == null) return false;
    for (var i = 0; i < series.length; i++) {
      if (series[i].data.isNotEmpty && _amount(i, first, last) != 0) return false;
    }
    return true;
  }

  /// Fills the value buffers for one bar.
  void _measure(int first, int last) {
    _up.fillRange(0, _slots, 0);
    _down.fillRange(0, _slots, 0);
    for (final i in _shown) {
      final value = _raw[i] = _scaled[i] = _amount(i, first, last), s = series[i].slot;
      if (value > 0) {
        _up[s] += value;
        _lastUp[s] = i;
      } else if (value < 0) {
        _down[s] += value;
        _lastDown[s] = i;
      }
    }
    if (!percent) return;
    for (final i in _shown) {
      final s = series[i].slot, size = _up[s] - _down[s];
      if (size > 0) _scaled[i] = _raw[i] / size * 100;
    }
    for (var s = 0; s < _slots; s++) {
      final size = _up[s] - _down[s];
      if (size == 0) continue;
      _up[s] = _up[s] / size * 100;
      _down[s] = _down[s] / size * 100;
    }
  }

  /// Running totals of [series] on the x values of all of them together.
  static List<PlotData> _align(List<BarSeries> series) {
    final totals = [for (final s in series) s.isTotal ? s.data : s.data.cumulative()];
    final xs = sharedXs(totals);
    if (xs == null) return totals;
    return [
      for (var i = 0; i < totals.length; i++)
        totals[i].isEmpty || sameValues(totals[i].xs, xs) ? totals[i] : totals[i].heldAt(xs, before: series[i].opening),
    ];
  }

  /// Median distance between columns, so missing weekends do not widen the bars.
  static double _usualGap(PlotData columns) {
    final xs = columns.xs, n = xs.length;
    if (n < 2) return columns.isTime ? 864e5 : 1;
    final step = math.max(1, (n - 1) ~/ 512);
    final gaps = [for (var i = 1; i < n; i += step) xs[i] - xs[i - 1]]..sort();
    return gaps[gaps.length ~/ 2];
  }
}
