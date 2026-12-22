import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/formats.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/label_cache.dart';
import '../../plot/plot_layer.dart';
import '../../plot/plot_tooltip.dart';
import 'donut_options.dart';
import 'slice_path.dart';

/// Lays out and draws the slices of a donut chart, and moves them to new values.
///
/// Notifies while slices move. That repaints the chart without rebuilding any
/// widget.
class DonutModel extends ChangeNotifier {
  List<DonutSlice> _slices = const [];
  Set<String> _hidden = const {};
  DonutVariant _variant = DonutVariant.donut;
  DonutStyle _style = const DonutStyle();
  BoltThemeData _theme = BoltThemeData.light;
  ValueFormat _format = defaultValueFormat;
  LabelCache? _labels;

  // Shown now, and the start and end of the current motion.
  Float64List _values = Float64List(0), _fromValues = Float64List(0), _toValues = Float64List(0);
  Float64List _lifts = Float64List(0), _fromLifts = Float64List(0), _toLifts = Float64List(0);
  double _sweep = 0, _fromSweep = 0;

  Size _size = Size.zero;
  Offset _center = Offset.zero;
  double _inner = 0, _outer = 0;

  /// Counts configuration changes, so painters know when to repaint.
  int version = 0;

  /// Sum of the visible slices.
  double get total => _toValues.fold(0, (a, b) => a + b);

  /// Share of slice [i] in the visible total.
  double share(int i) => total > 0 ? _toValues[i] / total : 0;

  /// The slice at [index], or null when it is hidden, empty or out of range.
  DonutSelection? select(int? index) => index == null || index < 0 || index >= _slices.length || _toValues[index] <= 0
      ? null
      : DonutSelection(index: index, slice: _slices[index], share: share(index));

  /// Applies new settings. Returns whether slices have to move.
  bool configure({
    required List<DonutSlice> slices,
    required Set<String> hidden,
    required DonutVariant variant,
    required DonutStyle style,
    required BoltThemeData theme,
    required ValueFormat format,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    final labels = _labels;
    final sameText =
        labels != null && theme == _theme && labels.scaler == textScaler && labels.direction == textDirection;
    final sameSlices = listEquals(slices, _slices) && setEquals(hidden, _hidden);
    if (sameText && sameSlices && variant == _variant && style == _style && format == _format) return false;
    if (!sameText) {
      labels?.dispose();
      _labels = LabelCache.of(theme, textScaler, textDirection);
    }
    version++;
    _variant = variant;
    _style = style;
    _theme = theme;
    _format = format;
    _size = Size.zero;
    if (sameSlices) return false;

    // Slices keep their size when others are added, removed or reordered.
    final before = {for (var i = 0; i < _slices.length; i++) _slices[i].label: (_values[i], _lifts[i], _toLifts[i])};
    _slices = [...slices];
    _hidden = {...hidden};
    final n = slices.length;
    _toValues = Float64List.fromList([for (final s in slices) hidden.contains(s.label) ? 0 : s.value]);
    // The first values are not moved to; the whole ring sweeps in instead.
    _values = Float64List.fromList([
      for (var i = 0; i < n; i++) before.isEmpty ? _toValues[i] : before[slices[i].label]?.$1 ?? 0,
    ]);
    _lifts = Float64List.fromList([for (final s in slices) before[s.label]?.$2 ?? 0]);
    _toLifts = Float64List.fromList([for (final s in slices) before[s.label]?.$3 ?? 0]);
    _begin();
    return true;
  }

  /// Raises the slice at [index] and lowers the others. Returns whether any has to move.
  bool raise(int? index) {
    var moves = false;
    for (var i = 0; i < _toLifts.length; i++) {
      final to = i == index ? 1.0 : 0.0;
      moves |= _toLifts[i] != to;
      _toLifts[i] = to;
    }
    if (moves) _begin();
    return moves;
  }

  void _begin() {
    _fromValues = Float64List.fromList(_values);
    _fromLifts = Float64List.fromList(_lifts);
    _fromSweep = _sweep;
  }

  /// Moves the slices to [t] of the way, from 0 to 1.
  void advance(double t) {
    for (var i = 0; i < _values.length; i++) {
      _values[i] = t >= 1 ? _toValues[i] : _fromValues[i] + (_toValues[i] - _fromValues[i]) * t;
      _lifts[i] = t >= 1 ? _toLifts[i] : _fromLifts[i] + (_toLifts[i] - _fromLifts[i]) * t;
    }
    _sweep = _fromSweep + (1 - _fromSweep) * t;
    notifyListeners();
  }

  // ---------------------------------------------------------------- layout

  double get _fullSweep => _variant == DonutVariant.half ? math.pi : math.pi * 2;

  double get _start => _variant == DonutVariant.half ? math.pi : (_style.startAngle - 90) * math.pi / 180;

  /// Fits the ring in [size] and returns the free area in its middle.
  Rect layOut(Size size) {
    if (size != _size) {
      _size = size;
      final half = _variant == DonutVariant.half, margin = _style.grow + 2;
      final radius = half ? math.min(size.width / 2, size.height) : size.shortestSide / 2;
      _outer = math.max(1, radius - margin);
      _inner = _variant == DonutVariant.pie ? 0 : _outer * (1 - _style.thickness);
      _center = Offset(size.width / 2, half ? (size.height + _outer) / 2 : size.height / 2);
    }
    return _variant == DonutVariant.half
        ? Rect.fromLTRB(_center.dx - _inner * 0.7, _center.dy - _inner * 0.6, _center.dx + _inner * 0.7, _center.dy)
        : Rect.fromCenter(center: _center, width: _inner * 1.4, height: _inner * 1.2);
  }

  /// Calls [visit] with the index, first angle and sweep of every visible slice,
  /// until it returns true.
  void _eachSlice(bool Function(int i, double start, double sweep) visit) {
    final sum = _values.fold(0.0, (a, b) => a + b);
    if (sum <= 0) return;
    var angle = _start;
    for (var i = 0; i < _values.length; i++) {
      final sweep = _values[i] / sum * _fullSweep * _sweep;
      if (sweep > 0 && visit(i, angle, sweep)) return;
      angle += sweep;
    }
  }

  /// Index of the slice at [at], or null. Reaches a little beyond the ring.
  int? sliceAt(Offset at) {
    final from = at - _center, distance = from.distance;
    if (distance > _outer + _style.grow + 4 || distance < _inner - 8) return null;
    final turn = (from.direction - _start) % (math.pi * 2);
    int? found;
    _eachSlice((i, start, sweep) {
      if (turn < start - _start || turn >= start - _start + sweep) return false;
      found = i;
      return true;
    });
    return found;
  }

  // ---------------------------------------------------------------- drawing

  /// Draws the slices, and a tooltip for slice [selected] of a pie.
  void paint(Canvas canvas, Size size, int? selected, {required bool focused, required bool tooltip}) {
    if (size.isEmpty) return;
    layOut(size);
    if (focused) {
      canvas.drawRRect(
        RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(4)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _theme.palette.first,
      );
    }
    var drawn = false;
    Rect? anchor;
    _eachSlice((i, start, sweep) {
      drawn = true;
      final outer = _outer + _style.grow * _lifts[i], color = _color(i);
      canvas.drawPath(
        slicePath(
          _center,
          _inner,
          outer,
          start,
          sweep,
          gap: _fullSweep - sweep < 1e-6 ? 0 : _style.gap,
          corner: _style.radius,
        ),
        Paint()..color = color,
      );
      final middle =
          _center + Offset.fromDirection(start + sweep / 2, _inner > 0 ? (_inner + outer) / 2 : outer * 0.65);
      if (_style.showPercent ?? _variant == DonutVariant.pie) _paintPercent(canvas, i, middle, color, sweep);
      if (i == selected) anchor = Rect.fromCircle(center: middle, radius: 8);
      return false;
    });
    if (!drawn) {
      canvas.drawPath(slicePath(_center, _inner, _outer, _start, _fullSweep), Paint()..color = _theme.grid);
    }
    final selection = select(selected);
    if (!tooltip || anchor == null || selection == null) return;
    final value = '${_format(selection.slice.value, null)} (${percentText(selection.share)})';
    paintTooltip(
      canvas,
      anchor: anchor!,
      chart: size,
      theme: _theme,
      labels: _labels!,
      title: selection.slice.label,
      readouts: [(PlotReadout(value, selection.slice.value, color: _color(selection.index), key: KeyShape.block), '')],
    );
  }

  void _paintPercent(Canvas canvas, int i, Offset at, Color fill, double sweep) {
    if (_toValues[i] <= 0) return;
    final ink = fill.computeLuminance() > 0.25 ? const Color(0xFF191919) : const Color(0xFFFFFFFF);
    final label = _labels!.get(LabelKind.annotation, percentText(share(i)), color: ink);
    final depth = _inner > 0 ? _outer - _inner : _outer * 0.6, across = (at - _center).distance * sweep;
    if (label.width + 6 > across || label.width + 6 > depth) return;
    label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
  }

  Color _color(int i) => _slices[i].color ?? _theme.seriesColor(i);

  @override
  void dispose() {
    _labels?.dispose();
    super.dispose();
  }
}
