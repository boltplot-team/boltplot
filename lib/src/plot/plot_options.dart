import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../core/formats.dart';
import 'plot_layer.dart';

/// Horizontal axis settings.
@immutable
class XAxisOptions {
  /// Creates x axis settings.
  const XAxisOptions({
    this.visible = true,
    this.min,
    this.max,
    this.labelSpacing = 58,
    this.dateFormat,
    this.format,
    this.categories,
  }) : hasHeader = false,
       headerFormat = null;

  /// Dates on two rows: days with their month below, or months with their year.
  const XAxisOptions.twoRows({
    this.visible = true,
    this.min,
    this.max,
    this.labelSpacing = 20,
    this.dateFormat,
    this.headerFormat,
    this.format,
    this.categories,
  }) : hasHeader = true;

  /// Whether to show labels.
  final bool visible;

  /// First x value. Defaults to the start of the data.
  final double? min;

  /// Last x value. Defaults to the end of the data.
  final double? max;

  /// Smallest distance between labels, in logical pixels. A horizontal chart
  /// uses the height of its text instead.
  final double labelSpacing;

  /// Formats dates. Use this to translate month names.
  final DateFormatter? dateFormat;

  /// Formats numbers, when x is not a date.
  final ValueFormat? format;

  /// Names for x = 0, 1, 2 and so on.
  final List<String>? categories;

  /// Whether dates have a second row.
  final bool hasHeader;

  /// Formats the second row. The unit is the one between ticks on the first row.
  final DateFormatter? headerFormat;

  /// These settings with other [categories].
  XAxisOptions withCategories(List<String>? categories) => XAxisOptions._(
    visible,
    min,
    max,
    labelSpacing,
    dateFormat,
    format,
    categories,
    hasHeader,
    headerFormat, //
  );

  const XAxisOptions._(
    this.visible,
    this.min,
    this.max,
    this.labelSpacing,
    this.dateFormat,
    this.format,
    this.categories,
    this.hasHeader,
    this.headerFormat,
  );

  @override
  bool operator ==(Object other) =>
      other is XAxisOptions &&
      other.visible == visible &&
      other.min == min &&
      other.max == max &&
      other.labelSpacing == labelSpacing &&
      other.dateFormat == dateFormat &&
      other.format == format &&
      other.hasHeader == hasHeader &&
      other.headerFormat == headerFormat &&
      listEquals(other.categories, categories);

  @override
  int get hashCode => Object.hash(visible, min, max, labelSpacing, dateFormat, format, hasHeader, headerFormat);
}

/// Vertical axis settings.
@immutable
class YAxisOptions {
  /// Creates y axis settings.
  const YAxisOptions({
    this.visible = true,
    this.grid = true,
    this.min,
    this.max,
    this.fitToView = true,
    this.labelSpacing = 48,
    this.format,
  });

  /// Whether to show labels.
  final bool visible;

  /// Whether to show grid lines.
  final bool grid;

  /// Lowest value. Defaults to fit the data.
  final double? min;

  /// Highest value. Defaults to fit the data.
  final double? max;

  /// Whether the axis follows the visible data while zooming and panning.
  final bool fitToView;

  /// Smallest distance between labels, in logical pixels.
  final double labelSpacing;

  /// Formats labels and tooltip values. See [compactFormat].
  final ValueFormat? format;

  /// These settings with another [format], and [max] if given.
  YAxisOptions withFormat(ValueFormat? format, {double? max}) => YAxisOptions(
    visible: visible,
    grid: grid,
    min: min,
    max: max ?? this.max,
    fitToView: fitToView,
    labelSpacing: labelSpacing,
    format: format,
  );

  @override
  bool operator ==(Object other) =>
      other is YAxisOptions &&
      other.visible == visible &&
      other.grid == grid &&
      other.min == min &&
      other.max == max &&
      other.fitToView == fitToView &&
      other.labelSpacing == labelSpacing &&
      other.format == format;

  @override
  int get hashCode => Object.hash(visible, grid, min, max, fitToView, labelSpacing, format);
}

/// Where layers on the secondary axis are drawn.
enum SecondaryPlacement {
  /// In their own panel below the main one. Easiest to read correctly.
  panel,

  /// Over the bottom of the main panel, with labels on the right.
  overlay,
}

/// When the mouse wheel zooms.
enum WheelZoom {
  /// Only with Ctrl or Cmd held, so the page still scrolls.
  withModifier,

  /// Always.
  always,

  /// Never.
  never,
}

/// What the user can do with a chart.
@immutable
class PlotInteraction {
  /// Creates interaction settings.
  const PlotInteraction({
    this.crosshair = true,
    this.zoom = true,
    this.snap = true,
    this.wheelZoom = WheelZoom.withModifier,
    this.maxZoom = 2000,
  });

  /// A chart that does not respond to input.
  static const none = PlotInteraction(crosshair: false, zoom: false);

  /// Whether hovering, tapping and arrow keys show values.
  final bool crosshair;

  /// Whether the user can zoom and pan.
  final bool zoom;

  /// Whether the crosshair jumps to the nearest data point.
  final bool snap;

  /// When the mouse wheel zooms.
  final WheelZoom wheelZoom;

  /// Largest zoom factor.
  final double maxZoom;
}

/// Something marked on the chart that is not a series.
@immutable
sealed class PlotAnnotation {
  const PlotAnnotation({this.label, this.color, this.dash = const [4, 4]});

  /// Text shown next to the mark.
  final String? label;

  /// Color of the mark. Defaults to the muted text color.
  final Color? color;

  /// Dash pattern of the line. Empty for a solid line.
  final List<double> dash;
}

/// A vertical line, such as today or a milestone.
class XMarker extends PlotAnnotation {
  /// Marks a numeric x value.
  const XMarker(this.x, {super.label, super.color, super.dash});

  /// Marks a date.
  XMarker.date(DateTime date, {super.label, super.color, super.dash}) : x = date.millisecondsSinceEpoch.toDouble();

  /// Position on the x axis.
  final double x;

  @override
  bool operator ==(Object other) =>
      other is XMarker && other.x == x && other.label == label && other.color == color && listEquals(other.dash, dash);

  @override
  int get hashCode => Object.hash(x, label, color);
}

/// A horizontal line, such as an approved budget.
class YMarker extends PlotAnnotation {
  /// Marks a value.
  const YMarker(this.y, {super.label, super.color, super.dash});

  /// Position on the main y axis.
  final double y;

  @override
  bool operator ==(Object other) =>
      other is YMarker && other.y == y && other.label == label && other.color == color && listEquals(other.dash, dash);

  @override
  int get hashCode => Object.hash(y, label, color);
}

/// A shaded period, such as a shutdown.
class XSpan extends PlotAnnotation {
  /// Shades from [start] to [end].
  const XSpan(this.start, this.end, {super.label, super.color});

  /// Shades between two dates.
  XSpan.dates(DateTime start, DateTime end, {super.label, super.color})
    : start = start.millisecondsSinceEpoch.toDouble(),
      end = end.millisecondsSinceEpoch.toDouble();

  /// First x value.
  final double start;

  /// Last x value.
  final double end;

  @override
  bool operator ==(Object other) =>
      other is XSpan && other.start == start && other.end == end && other.label == label && other.color == color;

  @override
  int get hashCode => Object.hash(start, end, label, color);
}

/// What is under the crosshair.
class PlotSelection {
  /// Creates a selection.
  const PlotSelection({required this.x, required this.date, required this.title, required this.readouts});

  /// Position on the x axis.
  final double x;

  /// [x] as a date, on a time axis.
  final DateTime? date;

  /// Formatted position.
  final String title;

  /// Values at this position, with their formatted text.
  final List<(PlotReadout readout, String text)> readouts;
}
