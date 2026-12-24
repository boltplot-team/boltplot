import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// Reads and changes what a chart shows.
///
/// Give the same controller to several charts to keep their zoom and crosshair
/// in step.
class PlotController extends ChangeNotifier {
  /// Creates a controller that shows everything.
  PlotController();

  double? _min, _max;
  bool _animated = false, _wholeColumns = false;
  final Map<Object, (double, double, double)> _extents = {};

  /// Position of the crosshair on the x axis, or null when hidden.
  final ValueNotifier<double?> cursor = ValueNotifier(null);

  /// First visible x value, or null when everything is shown.
  double? get min => _min == null ? null : _min! - _padding;

  /// Last visible x value, or null when everything is shown.
  double? get max => _max == null ? null : _max! + _padding;

  /// Half a column, when the range was given as dates and a chart has columns.
  double get _padding => _wholeColumns ? _extents.values.fold(0, (p, e) => math.max(p, e.$3)) : 0;

  /// Whether only part of the data is shown.
  bool get isZoomed => _min != null;

  /// Whether the last change should be animated.
  bool get isAnimated => _animated;

  /// Shows x values from [min] to [max].
  void showRange(double min, double max, {bool animate = true}) {
    if (!(max > min)) throw ArgumentError('max ($max) must be greater than min ($min)');
    _set(min, max, animate);
  }

  /// Shows a period on a time axis. In a bar chart, the bars of both dates are
  /// shown in full.
  void showDates(DateTime start, DateTime end, {bool animate = true}) {
    if (end.isBefore(start)) throw ArgumentError('end ($end) must not be before start ($start)');
    _set(start.millisecondsSinceEpoch.toDouble(), end.millisecondsSinceEpoch.toDouble(), animate, wholeColumns: true);
  }

  /// Shows all data.
  void reset({bool animate = true}) => _set(null, null, animate);

  /// Zooms in when [factor] is above 1, and out when below, around x value [focus].
  void zoomBy(double factor, {double? focus, bool animate = true}) {
    if (_extents.isEmpty || factor <= 0) return;
    final fullMin = _extents.values.map((e) => e.$1).reduce(math.min);
    final fullMax = _extents.values.map((e) => e.$2).reduce(math.max);
    final lo = min ?? fullMin, hi = max ?? fullMax, center = focus ?? (lo + hi) / 2;
    final newLo = math.max(fullMin, center - (center - lo) / factor);
    final newHi = math.min(fullMax, center + (hi - center) / factor);
    newLo <= fullMin && newHi >= fullMax ? reset(animate: animate) : _set(newLo, newHi, animate);
  }

  /// Moves the crosshair to a date.
  void selectDate(DateTime date) => cursor.value = date.millisecondsSinceEpoch.toDouble();

  /// Hides the crosshair.
  void clearSelection() => cursor.value = null;

  void _set(double? min, double? max, bool animate, {bool wholeColumns = false}) {
    if (min == _min && max == _max && wholeColumns == _wholeColumns) return;
    _min = min;
    _max = max;
    _wholeColumns = wholeColumns;
    _animated = animate;
    notifyListeners();
  }

  @override
  void dispose() {
    cursor.dispose();
    super.dispose();
  }
}

/// Connects charts to a controller. Not part of the public API.
extension PlotAttachment on PlotController {
  /// Reports the range of a chart's data and half the width of a column.
  void attach(Object chart, double min, double max, [double padding = 0]) => _extents[chart] = (min, max, padding);

  /// Forgets a chart that no longer uses this controller.
  void detach(Object chart) => _extents.remove(chart);
}
