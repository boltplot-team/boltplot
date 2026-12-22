import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/formats.dart';
import '../core/plot_data.dart';
import '../core/ticks.dart';
import 'bolt_theme.dart';
import 'label_cache.dart';
import 'plot_frame.dart';
import 'plot_layer.dart';
import 'plot_options.dart';
import 'plot_slider.dart';
import 'polyline.dart';

/// Turns layers and options into a [PlotFrame], and draws it.
///
/// Notifies when the visible range changes. That repaints the chart without
/// rebuilding any widget.
class PlotModel extends ChangeNotifier {
  List<PlotLayer> _layers = const [];
  ColumnLayer? _columns;
  List<PlotAnnotation> _annotations = const [];
  XAxisOptions _xAxis = const XAxisOptions();
  YAxisOptions _yAxis = const YAxisOptions(), _secondaryAxis = const YAxisOptions();
  SecondaryPlacement _placement = SecondaryPlacement.panel;
  double _secondaryFraction = 0.28;
  bool _hasSlider = false, _isHorizontal = false;
  BoltThemeData _theme = BoltThemeData.light;
  LabelCache? _labels;

  double _fullMin = 0, _fullMax = 1, _viewMin = 0, _viewMax = 1;
  bool _isTime = false, _isUtc = false;

  PlotFrame? _frame;
  Size? _size;
  Rect? _plot;
  ui.Picture? _picture;
  double _leftGutter = 0, _rightGutter = 0;
  double? _longestName;

  /// Counts configuration changes, so painters know when to repaint.
  int version = 0;

  /// First x value of the data.
  double get fullMin => _fullMin;

  /// Last x value of the data.
  double get fullMax => _fullMax;

  /// First visible x value.
  double get viewMin => _viewMin;

  /// Last visible x value.
  double get viewMax => _viewMax;

  /// Whether only part of the data is visible.
  bool get isZoomed => _viewMin > _fullMin || _viewMax < _fullMax;

  /// Half the width of a column, or 0 without columns.
  double get columnPadding => (_columns?.spacing ?? 0) / 2;

  /// Shortest range that can be shown. Never narrower than three columns.
  double minSpan(double maxZoom) {
    final full = _fullMax - _fullMin;
    return math.max(full / maxZoom, math.min(full, (_columns?.spacing ?? 0) * 3));
  }

  /// Whether x values are dates.
  bool get isTime => _isTime;

  /// The current frame. Null before the first paint.
  PlotFrame? get frame => _frame ?? (_size == null ? null : frameFor(_size!));

  /// Plot area of the last frame, in upright coordinates. Null before the first paint.
  ///
  /// With [pxPerX] and [pxToX] this maps input to data without a new layout, so
  /// several events in one frame stay cheap.
  Rect? get plot => _plot;

  /// Pixels per x unit in the current range.
  double get pxPerX => _plot!.width / (_viewMax - _viewMin);

  /// The x value at position [px] along the x axis, kept inside the plot.
  double pxToX(double px) => _viewMin + (px.clamp(_plot!.left, _plot!.right) - _plot!.left) / pxPerX;

  /// Applies new settings. Does nothing when they are all unchanged.
  void configure({
    required List<PlotLayer> layers,
    required List<PlotAnnotation> annotations,
    required XAxisOptions xAxis,
    required YAxisOptions yAxis,
    required YAxisOptions secondaryAxis,
    required SecondaryPlacement placement,
    required double secondaryFraction,
    required bool hasSlider,
    required bool isHorizontal,
    required BoltThemeData theme,
    required TextScaler textScaler,
    required TextDirection textDirection,
  }) {
    final labels = _labels;
    final sameText =
        labels != null && theme == _theme && labels.scaler == textScaler && labels.direction == textDirection;
    if (sameText &&
        _sameLayers(layers) &&
        listEquals(annotations, _annotations) &&
        xAxis == _xAxis &&
        yAxis == _yAxis &&
        secondaryAxis == _secondaryAxis &&
        placement == _placement &&
        secondaryFraction == _secondaryFraction &&
        hasSlider == _hasSlider &&
        isHorizontal == _isHorizontal) {
      return;
    }
    if (!sameText) {
      labels?.dispose();
      _labels = LabelCache.of(theme, textScaler, textDirection);
    }
    _layers = layers;
    _annotations = annotations;
    _xAxis = xAxis;
    _yAxis = yAxis;
    _secondaryAxis = secondaryAxis;
    _placement = placement;
    _secondaryFraction = secondaryFraction;
    _hasSlider = hasSlider;
    _isHorizontal = isHorizontal;
    _theme = theme;
    _leftGutter = _rightGutter = 0;
    _longestName = null;
    version++;
    _measureData();
    _invalidate();
  }

  bool _sameLayers(List<PlotLayer> other) {
    if (identical(other, _layers)) return true;
    if (other.length != _layers.length) return false;
    for (var i = 0; i < other.length; i++) {
      if (!identical(other[i], _layers[i])) return false;
    }
    return true;
  }

  void _measureData() {
    _columns = _layers
        .whereType<ColumnLayer>()
        .where((l) => l.axis == PlotAxis.primary && l.columns.isNotEmpty)
        .firstOrNull;
    double? lo, hi;
    for (final layer in _layers) {
      if (layer.xExtent case (final a, final b)) {
        lo = math.min(lo ?? a, a);
        hi = math.max(hi ?? b, b);
      }
    }
    final sources = _layers.expand((l) => l.snapTo).where((d) => d.isNotEmpty);
    _isTime = sources.any((d) => d.isTime);
    _isUtc = sources.any((d) => d.isUtc);
    var min = _xAxis.min ?? lo ?? 0, max = _xAxis.max ?? hi ?? 1;
    if (!(max > min)) {
      final pad = _isTime ? 432e5 : 0.5;
      min -= pad;
      max += pad;
    }
    _fullMin = min;
    _fullMax = max;
  }

  /// Shows [min] to [max], or everything when null. Kept inside the data.
  void show(double? min, double? max, {required double maxZoom, bool notify = true}) {
    final full = _fullMax - _fullMin;
    var lo = min ?? _fullMin, hi = max ?? _fullMax;
    final span = (hi - lo).clamp(minSpan(maxZoom), full), center = (lo + hi) / 2;
    lo = (center - span / 2).clamp(_fullMin, _fullMax - span);
    hi = span == full ? _fullMax : lo + span;
    if (span == full) lo = _fullMin;
    if (lo == _viewMin && hi == _viewMax) return;
    _viewMin = lo;
    _viewMax = hi;
    _invalidate();
    notify ? notifyListeners() : version++;
  }

  void _invalidate() {
    _frame = null;
    _picture?.dispose();
    _picture = null;
  }

  // ---------------------------------------------------------------- layout

  /// The frame for [size]. Computed again only after something changed.
  PlotFrame frameFor(Size size) {
    final current = _frame;
    if (current != null && current.size == size) return current;
    if (_size != size) _leftGutter = _rightGutter = 0;
    _invalidate();
    _size = size;
    final frame = _frame = _isHorizontal ? _layOutTurned(size) : _layOut(size);
    _plot = frame.plot;
    return frame;
  }

  bool get _hasHeader => _xAxis.hasHeader && _isTime && !_isHorizontal;

  PlotFrame _layOut(Size size) {
    final labels = _labels!, lineHeight = labels.get(LabelKind.axis, '0').height;
    final markers = _annotations.where((a) => a is! YMarker && a.label != null).length;
    final top = 8 + math.min(markers, 2) * (lineHeight + 4) + (_hasSlider ? SliderPainter.handleHeight : 0);
    final rows = _hasHeader ? 2 : 1;
    final bottom = size.height - (_xAxis.visible ? lineHeight * rows + 6 + 4 * rows : 2);
    final hasSecondary = _layers.any((l) => l.axis == PlotAxis.secondary);
    final overlay = hasSecondary && _placement == SecondaryPlacement.overlay;

    while (true) {
      final plot = Rect.fromLTRB(
        _leftGutter,
        top,
        math.max(_leftGutter + 1, size.width - math.max(_rightGutter, 12)),
        math.max(top + 1, bottom),
      );
      final secondaryHeight = plot.height * _secondaryFraction;
      final panelGap = hasSecondary && !overlay ? 16.0 : 0.0;
      final primaryRect = Rect.fromLTRB(
        plot.left,
        plot.top,
        plot.right,
        hasSecondary && !overlay ? plot.bottom - secondaryHeight - panelGap : plot.bottom,
      );
      final primary = _scale(PlotAxis.primary, _yAxis, primaryRect, plot.width);
      final secondary = hasSecondary
          ? _scale(
              PlotAxis.secondary,
              _secondaryAxis,
              Rect.fromLTRB(plot.left, plot.bottom - secondaryHeight, plot.right, plot.bottom),
              plot.width,
            )
          : null;

      // Gutters only grow while zooming, so the plot does not jitter sideways.
      var left = _yAxis.visible ? _labelWidth(primary, _yAxis) : 0.0, right = 0.0;
      if (secondary != null && _secondaryAxis.visible) {
        final width = _labelWidth(secondary, _secondaryAxis);
        overlay ? right = width : left = math.max(left, width);
      }
      if (left > _leftGutter || right > _rightGutter) {
        _leftGutter = math.max(left, _leftGutter);
        _rightGutter = math.max(right, _rightGutter);
        continue;
      }
      return PlotFrame(
        size: size,
        plot: plot,
        xMin: _viewMin,
        xMax: _viewMax,
        xTicks: _xTicks(plot.width),
        primary: primary,
        secondary: secondary,
        theme: _theme,
        labels: labels,
      );
    }
  }

  /// Lays out a chart that is turned by a quarter. In its upright coordinates the
  /// left edge is the top of the screen, and the bottom edge the left of the screen.
  PlotFrame _layOutTurned(Size size) {
    final labels = _labels!, lineHeight = labels.get(LabelKind.axis, '0').height;
    final markers = _annotations.where((a) => a is YMarker && a.label != null).length;
    final left = 8 + math.min(markers, 2) * (lineHeight + 4);
    final right = math.max(left + 1, size.height - (_yAxis.visible ? lineHeight + 10 : 2));
    final xTicks = _xTicks(right - left);
    if (_xAxis.visible) _leftGutter = math.max(_leftGutter, math.min(_nameWidth(xTicks) + 10, size.width * 0.4));

    final plot = Rect.fromLTRB(left, 16, right, math.max(17, size.width - _leftGutter));
    var count = math.max(1, plot.height ~/ _yAxis.labelSpacing);
    var primary = _scale(PlotAxis.primary, _yAxis, plot, plot.width, count);
    while (count > 1 && _yAxis.visible && !_yLabelsFit(primary)) {
      count = math.max(1, count * 2 ~/ 3);
      primary = _scale(PlotAxis.primary, _yAxis, plot, plot.width, count);
    }
    return PlotFrame(
      size: size,
      plot: plot,
      xMin: _viewMin,
      xMax: _viewMax,
      xTicks: xTicks,
      primary: primary,
      secondary: null,
      theme: _theme,
      labels: labels,
      isHorizontal: true,
    );
  }

  /// Width of the widest name on a turned x axis.
  double _nameWidth(Ticks ticks) {
    double widest(Iterable<String> names) =>
        names.fold(0.0, (w, name) => math.max(w, _labels!.get(LabelKind.axis, name).width));
    final names = _xAxis.categories;
    if (_isTime || names == null) return widest(ticks.values.map((x) => formatX(x, ticks)));
    // Looks at the whole list, so scrolling does not move the plot, but lays out
    // only the longest few.
    return _longestName ??= widest(([...names]..sort((a, b) => b.length.compareTo(a.length))).take(12));
  }

  bool _yLabelsFit(YScale scale) {
    final widths = [for (final v in scale.ticks.values) _axisLabel(v, scale, _yAxis).width];
    for (var i = 1; i < widths.length; i++) {
      final distance = scale.toPx(scale.ticks.values[i - 1]) - scale.toPx(scale.ticks.values[i]);
      if (distance < (widths[i - 1] + widths[i]) / 2 + 8) return false;
    }
    return true;
  }

  /// Smallest distance between labels on the x axis.
  double get _xSpacing => _isHorizontal ? _labels!.get(LabelKind.axis, '0').height + 3 : _xAxis.labelSpacing;

  /// Ticks under every column when they fit, and at round values otherwise.
  Ticks _xTicks(double width) {
    final perUnit = width / (_viewMax - _viewMin), columns = _columns;
    if (columns != null) {
      final points = columns.columns, slot = columns.spacing * perUnit;
      final every = _isTime ? 1 : math.max(1, Ticks.linear(0, _xSpacing / slot, 1).step.ceil());
      final first = points.lowerBound(_viewMin), end = points.upperBound(_viewMax);
      // Dates are not written under every point when several share a column.
      final column = columns.columnAt(_viewMin, perUnit), merged = column.first != column.last;
      if (!_isTime || slot >= _xSpacing && !merged) {
        final ticks = Ticks(
          [for (var i = (first + every - 1) ~/ every * every; i < end; i += every) points.xs[i]],
          columns.spacing * every,
          _isTime ? timeUnitOf(columns.spacing) : null,
        );
        if (!_isTime || _xLabelsFit(ticks, perUnit)) return ticks;
      }
    }
    if (_xAxis.categories != null && !_isTime) {
      final every = math.max(1, Ticks.linear(0, _xSpacing / perUnit, 1).step.ceil());
      final first = (_viewMin / every - 1e-9).ceil(), last = (_viewMax / every + 1e-9).floor();
      return Ticks([for (var i = first; i <= last; i++) (i * every).toDouble()], every.toDouble());
    }
    var count = math.max(1, width ~/ _xSpacing);
    while (true) {
      final ticks = _isTime
          ? Ticks.time(_viewMin, _viewMax, count, utc: _isUtc)
          : Ticks.linear(_viewMin, _viewMax, count);
      if (count == 1 || !_xAxis.visible || _xLabelsFit(ticks, perUnit)) return ticks;
      count = math.max(1, count * 2 ~/ 3);
    }
  }

  bool _xLabelsFit(Ticks ticks, double perUnit) {
    double? lastX, lastWidth;
    for (final x in ticks.values) {
      final label = _labels!.get(LabelKind.axis, formatX(x, ticks)), width = _isHorizontal ? label.height : label.width;
      if (lastX != null && (x - lastX) * perUnit < (width + lastWidth!) / 2 + (_isHorizontal ? 2 : 6)) return false;
      (lastX, lastWidth) = (x, width);
    }
    return true;
  }

  double _labelWidth(YScale scale, YAxisOptions axis) =>
      scale.ticks.values.fold(0.0, (w, v) => math.max(w, _axisLabel(v, scale, axis).width)) + 10;

  TextPainter _axisLabel(double value, YScale scale, YAxisOptions axis) =>
      _labels!.get(LabelKind.axis, (axis.format ?? defaultValueFormat)(value, scale.ticks.step));

  YScale _scale(PlotAxis axis, YAxisOptions options, Rect rect, double width, [int? ticks]) {
    final span = options.fitToView
        ? (min: _viewMin, max: _viewMax, width: width)
        : (min: _fullMin, max: _fullMax, width: width * (_fullMax - _fullMin) / (_viewMax - _viewMin));
    double? dataLo, dataHi;
    for (final layer in _layers) {
      if (layer.axis != axis) continue;
      if (layer.yExtent(span) case (final a, final b)) {
        dataLo = math.min(dataLo ?? a, a);
        dataHi = math.max(dataHi ?? b, b);
      }
    }
    var lo = dataLo ?? 0, hi = dataHi ?? 1;
    if (axis == PlotAxis.primary) {
      // Horizontal markers are always in view at full zoom. Their pull on the
      // axis fades out while zooming in, so the scale never jumps.
      final share = (span.max - span.min) / (_fullMax - _fullMin), pull = ((share - 0.5) * 2).clamp(0.0, 1.0);
      for (final marker in _annotations.whereType<YMarker>()) {
        if (marker.y > hi) hi += (marker.y - hi) * pull;
        if (marker.y < lo) lo -= (lo - marker.y) * pull;
      }
    }
    final count = ticks ?? math.max(1, rect.height ~/ options.labelSpacing);
    final columns = axis == PlotAxis.primary ? _columns : null;
    if (columns != null) {
      // Ending on round numbers keeps the scale still while panning.
      final top = hi, step = Ticks.linear(lo, hi, count).step;
      if (hi > lo) (lo, hi) = ((lo / step + 1e-9).floor() * step, (hi / step - 1e-9).ceil() * step);
      if (hi > lo) {
        final plain = YScale(rect, lo, hi, Ticks([lo], step));
        final headroom = columns.headroom(span, plain, _labels!, isHorizontal: _isHorizontal);
        hi = math.max(hi, lo + (top - lo) / (1 - math.min(headroom / rect.height, 0.5)));
      }
    } else {
      final positive = lo >= 0, pad = (hi - lo) * 0.06;
      if (axis == PlotAxis.primary) lo = positive ? math.max(0, lo - pad) : lo - pad;
      if (axis == PlotAxis.secondary && !positive) lo -= pad;
      hi += pad;
    }
    lo = options.min ?? lo;
    hi = options.max ?? hi;
    if (!(hi > lo)) {
      final half = lo == 0 ? 1.0 : lo.abs() * 0.1;
      (lo, hi) = lo == 0 ? (0, 1) : (lo - half, lo + half);
    }
    return YScale(rect, lo, hi, Ticks.linear(lo, hi, count));
  }

  // ---------------------------------------------------------------- drawing

  /// Draws axes, grid, layers and annotations. [reveal] runs from 0 to 1 while
  /// the chart appears.
  void paint(Canvas canvas, Size size, double reveal) {
    if (size.isEmpty) return;
    final frame = frameFor(size);
    canvas.save();
    frame.turn(canvas);
    _paintGrid(canvas, frame, frame.primary, _yAxis);
    if (frame.secondary case final secondary?) {
      final overlay = _placement == SecondaryPlacement.overlay;
      _paintGrid(canvas, frame, secondary, _secondaryAxis, right: overlay, lines: !overlay);
    }
    _paintSpans(canvas, frame);

    // While the chart appears only the clip or scale changes, so the drawing is
    // recorded once and replayed.
    final picture = _picture ??= _record(frame);
    if (reveal < 1) {
      canvas.save();
      if (_columns != null) {
        final base = frame.primary.toPx(0).clamp(frame.primary.rect.top, frame.primary.rect.bottom);
        canvas
          ..translate(0, base)
          ..scale(1, reveal)
          ..translate(0, -base);
      } else {
        canvas.clipRect(
          Rect.fromLTRB(0, 0, frame.plot.left + frame.plot.width * reveal, _isHorizontal ? size.width : size.height),
        );
      }
      canvas
        ..drawPicture(picture)
        ..restore();
    } else {
      canvas.drawPicture(picture);
    }
    _paintMarkers(canvas, frame);
    if (_xAxis.visible) _isHorizontal ? _paintNames(canvas, frame) : _paintXLabels(canvas, frame);
    canvas.restore();
  }

  ui.Picture _record(PlotFrame frame) {
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    // Lines may poke out at the ends of the data, but not where it is cut off.
    final left = frame.plot.left - (_viewMin <= _fullMin ? 6 : 0);
    final right = frame.plot.right + (_viewMax >= _fullMax ? 6 : 0);
    for (final layer in _layers) {
      final rect = frame.scale(layer.axis).rect;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(left, rect.top - 6, right, rect.bottom + 1.5));
      layer.paint(canvas, frame);
      canvas.restore();
    }
    return recorder.endRecording();
  }

  void _paintGrid(
    Canvas canvas,
    PlotFrame frame,
    YScale scale,
    YAxisOptions axis, {
    bool right = false,
    bool lines = true,
  }) {
    final grid = Paint()..color = _theme.grid, rect = scale.rect;
    for (final value in scale.ticks.values) {
      final y = scale.toPx(value);
      if (axis.grid && lines) canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid..strokeWidth = 1);
      if (axis.visible) {
        final label = _axisLabel(value, scale, axis);
        if (_isHorizontal) {
          final middle = frame.toScreen(Offset(rect.right, y)).dx - label.width / 2;
          final x = middle.clamp(0.0, math.max(0.0, frame.size.width - label.width)).toDouble();
          frame.paintText(canvas, label, Offset(x, rect.right + 7));
        } else {
          label.paint(canvas, Offset(right ? rect.right + 8 : rect.left - 8 - label.width, y - label.height / 2));
        }
      }
    }
    if (!lines) return;
    final base = scale.min < 0 && scale.max > 0 ? scale.toPx(0) : rect.bottom;
    canvas.drawLine(
      Offset(rect.left, base),
      Offset(rect.right, base),
      Paint()
        ..color = _theme.axis
        ..strokeWidth = 1,
    );
  }

  void _paintXLabels(Canvas canvas, PlotFrame frame) {
    final ticks = frame.xTicks, room = ticks.step * frame.pxPerX - 6;
    final maxWidth = _xAxis.categories == null || room < 12 ? double.infinity : room.floorToDouble();
    var free = 0.0;
    for (final value in ticks.values) {
      final faded = _columns?.columnAt(value, frame.pxPerX).faded ?? false;
      final label = frame.labels.get(
        LabelKind.axis,
        formatX(value, ticks),
        color: faded ? _theme.fadedText : null,
        maxWidth: maxWidth,
      );
      final left = (frame.xToPx(value) - label.width / 2)
          .clamp(0.0, math.max(0.0, frame.size.width - label.width))
          .toDouble();
      if (left < free) continue;
      label.paint(canvas, Offset(left, frame.plot.bottom + 7));
      free = left + label.width + (maxWidth.isFinite ? 0 : 5);
    }
    if (_hasHeader) _paintXHeaders(canvas, frame);
  }

  /// Labels of a turned x axis, to the left of their rows.
  void _paintNames(Canvas canvas, PlotFrame frame) {
    final ticks = frame.xTicks, right = _leftGutter - 8;
    for (final value in ticks.values) {
      final faded = _columns?.columnAt(value, frame.pxPerX).faded ?? false;
      final label = frame.labels.get(
        LabelKind.axis,
        formatX(value, ticks),
        color: faded ? _theme.fadedText : null,
        maxWidth: math.max(0, right.ceilToDouble()),
      );
      frame.paintText(canvas, label, Offset(right - label.width, frame.xToPx(value) - label.height / 2));
    }
  }

  /// Second row of the x axis, written where its text changes.
  void _paintXHeaders(Canvas canvas, PlotFrame frame) {
    final ticks = frame.xTicks, plot = frame.plot;
    String text(double x) => (_xAxis.headerFormat ?? headerDateFormat)(_date(x), ticks.unit);
    final headers = <(double, TextPainter)>[];
    var last = '';
    for (final x in ticks.values) {
      final header = text(x);
      if (header != last && header.isNotEmpty) {
        final label = frame.labels.get(LabelKind.axisHeader, header);
        // A period that started before the view stays at the left edge.
        final started = headers.isEmpty && _viewMin > _fullMin && text(_viewMin) == header;
        final left = started ? plot.left : math.max(plot.left, frame.xToPx(x) - label.width / 2);
        headers.add((math.min(left, frame.size.width - label.width), label));
      }
      last = header;
    }
    final y = plot.bottom + 7 + frame.labels.get(LabelKind.axis, '0').height + 4;
    for (var i = 0; i < headers.length; i++) {
      final (left, label) = headers[i];
      if (i + 1 < headers.length && left + label.width + 8 > headers[i + 1].$1) continue;
      label.paint(canvas, Offset(left, y));
    }
  }

  void _paintSpans(Canvas canvas, PlotFrame frame) {
    for (final span in _annotations.whereType<XSpan>()) {
      final rect = Rect.fromLTRB(
        frame.xToPx(span.start),
        frame.plot.top,
        frame.xToPx(span.end),
        frame.plot.bottom,
      ).intersect(frame.plot);
      if (rect.width > 0) {
        canvas.drawRect(rect, Paint()..color = (span.color ?? _theme.mutedText).withValues(alpha: 0.1));
      }
    }
  }

  void _paintMarkers(Canvas canvas, PlotFrame frame) {
    final plot = frame.plot, area = frame.rectToScreen(plot), line = Polyline();
    void dashed(PlotAnnotation a, Offset from, Offset to) {
      line
        ..clear()
        ..add(from.dx, from.dy)
        ..add(to.dx, to.dy);
      canvas.drawPath(
        a.dash.isEmpty ? line.toPath() : line.toDashes(a.dash, 0),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.25
          ..color = a.color ?? _theme.mutedText,
      );
    }

    // Labels above the plot, moved up a row where they would overlap.
    final rowEnds = <double>[];
    void topLabel(String text, double x) {
      final label = frame.labels.get(LabelKind.annotation, text);
      final left = (x - label.width / 2).clamp(0.0, math.max(0.0, frame.size.width - label.width)).toDouble();
      var row = rowEnds.indexWhere((end) => left > end + 8);
      if (row < 0) {
        row = rowEnds.length;
        rowEnds.add(0);
      }
      rowEnds[row] = left + label.width;
      final y = area.top - 2 - (row + 1) * (label.height + 4) + 2;
      if (y >= -1) frame.paintText(canvas, label, Offset(left, y));
    }

    // Labels on a line that runs across the screen at [y]. Bars start at the left.
    void insideLabel(String text, double y) {
      final label = frame.labels.get(LabelKind.annotation, text), above = y - label.height - 3;
      final x = _isHorizontal ? area.right - label.width - 6 : area.left + 6;
      frame.paintText(canvas, label, Offset(x, above < 0 ? y + 3 : above));
    }

    final labelled = <(double, String)>[];
    for (final a in _annotations) {
      switch (a) {
        case XMarker(:final x, :final label):
          if (x < _viewMin || x > _viewMax) continue;
          final px = frame.xToPx(x);
          dashed(a, Offset(px, plot.top), Offset(px, plot.bottom));
          if (label != null) _isHorizontal ? insideLabel(label, px) : labelled.add((px, label));
        case YMarker(:final y, :final label):
          final py = frame.primary.toPx(y), rect = frame.primary.rect;
          if (py < rect.top - 1 || py > rect.bottom + 1) continue;
          dashed(a, Offset(rect.left, py), Offset(rect.right, py));
          if (label != null) {
            _isHorizontal ? labelled.add((frame.toScreen(Offset(0, py)).dx, label)) : insideLabel(label, py);
          }
        case XSpan(:final start, :final end, :final label):
          final from = math.max(start, _viewMin), to = math.min(end, _viewMax);
          if (label != null && to > from) {
            final middle = frame.xToPx((from + to) / 2);
            _isHorizontal ? insideLabel(label, middle) : labelled.add((middle, label));
          }
      }
    }
    labelled.sort((a, b) => a.$1.compareTo(b.$1));
    for (final (x, text) in labelled) {
      topLabel(text, x);
    }
  }

  /// [value] as text: short next to [ticks], and exact without them.
  String formatX(double value, [Ticks? ticks]) {
    if (_xAxis.categories case final names? when !_isTime) {
      final i = value.round();
      return i >= 0 && i < names.length ? names[i] : '';
    }
    return _isTime
        ? (_xAxis.dateFormat ?? (_hasHeader && ticks != null ? shortDateFormat : defaultDateFormat))(
            _date(value),
            ticks?.unit,
          )
        : (_xAxis.format ?? defaultValueFormat)(value, ticks?.step);
  }

  /// Name of the point at [x], or of the whole column there.
  String _title(double x, PlotFrame frame) {
    final columns = _columns;
    if (columns == null) return formatX(x);
    final column = columns.columnAt(x, frame.pxPerX), unit = timeUnitOf(columns.spacing);
    String name(double x) => _isTime && _xAxis.dateFormat == null ? periodDateFormat(_date(x), unit) : formatX(x);
    final first = name(column.first), last = name(column.last);
    return first == last ? first : '$first \u2013 $last';
  }

  /// Area highlighted around [x]: its column, or null without columns.
  Rect? columnRect(double x, PlotFrame frame) {
    final column = _columns?.columnAt(x, frame.pxPerX);
    if (column == null) return null;
    return Rect.fromLTRB(
      frame.xToPx(column.start),
      frame.plot.top,
      frame.xToPx(column.end),
      frame.plot.bottom,
    ).intersect(frame.plot);
  }

  DateTime _date(double value) => DateTime.fromMillisecondsSinceEpoch(value.round(), isUtc: _isUtc);

  // ---------------------------------------------------------------- selection

  /// The data point closest to [x], or [x] itself when there is none in view.
  double snap(double x) {
    double? best;
    for (final data in _layers.expand((l) => l.snapTo)) {
      final i = data.nearestIndex(x);
      if (i < 0 || data.xs[i] < _viewMin || data.xs[i] > _viewMax) continue;
      if (best == null || (data.xs[i] - x).abs() < (best - x).abs()) best = data.xs[i];
    }
    return best ?? x.clamp(_viewMin, _viewMax);
  }

  /// The data point after [x], or before it when [forward] is false.
  double step(double x, {required bool forward}) {
    final columns = _columns, frame = this.frame;
    if (columns != null && frame != null) {
      final points = columns.columns, column = columns.columnAt(x, frame.pxPerX);
      final i = forward ? points.upperBound(column.last) : points.lowerBound(column.first) - 1;
      return i < 0 || i >= points.length ? x : points.xs[i];
    }
    double? best;
    for (final PlotData data in _layers.expand((l) => l.snapTo)) {
      final i = forward ? data.upperBound(x) : data.lowerBound(x) - 1;
      if (i < 0 || i >= data.length) continue;
      if (best == null || (data.xs[i] - x).abs() < (best - x).abs()) best = data.xs[i];
    }
    return best ?? x;
  }

  /// First position of [slider].
  double sliderStart(PlotSlider slider) => (slider.start ?? _fullMax).clamp(_fullMin, _fullMax);

  /// [readout] rounded to about three digits, for the boxes next to a slider.
  String shortValue(PlotReadout readout, PlotFrame frame) {
    return readout.text ??
        ((readout.axis == PlotAxis.primary ? _yAxis : _secondaryAxis).format ?? defaultValueFormat)(
          readout.value,
          frame.scale(readout.axis).detail,
        );
  }

  /// What the tooltip shows at [x].
  PlotSelection? select(double x) {
    final frame = this.frame;
    if (frame == null || x < _viewMin || x > _viewMax) return null;
    final readouts = <(PlotReadout, String)>[];
    // Rows on the main axis come first, whatever order the layers are drawn in.
    final sorted = [
      for (final axis in PlotAxis.values) ..._layers.where((l) => l.axis == axis).expand((l) => l.readouts(x, frame)),
    ];
    for (final r in sorted) {
      final format = (r.axis == PlotAxis.primary ? _yAxis : _secondaryAxis).format ?? defaultValueFormat;
      final text = r.text ?? format(r.value, null);
      readouts.add((r, r.signed && r.value > 0 ? '+$text' : text));
    }
    return readouts.isEmpty
        ? null
        : PlotSelection(x: x, date: _isTime ? _date(x) : null, title: _title(x, frame), readouts: readouts);
  }

  @override
  void dispose() {
    _invalidate();
    _labels?.dispose();
    super.dispose();
  }
}
