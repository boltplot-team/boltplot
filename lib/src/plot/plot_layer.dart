import 'dart:ui';

import '../core/plot_data.dart';
import 'label_cache.dart';
import 'plot_frame.dart';

/// Mark next to a series name.
enum KeyShape {
  /// A short line.
  line,

  /// A colored block.
  block,

  /// Nothing.
  none,
}

/// One row of the tooltip.
class PlotReadout {
  /// Creates a readout.
  const PlotReadout(
    this.label,
    this.value, {
    this.color,
    this.axis = PlotAxis.primary,
    this.marker = true,
    this.signed = false,
    this.key = KeyShape.line,
    this.isTotal = false,
    this.text,
    this.dotAt,
  });

  /// Series name.
  final String label;

  /// Value under the crosshair.
  final double value;

  /// Color of the key next to the name.
  final Color? color;

  /// Scale the value belongs to. Decides how it is formatted.
  final PlotAxis axis;

  /// Whether to draw a dot on the line at this value.
  final bool marker;

  /// Whether to show a plus sign on positive values.
  final bool signed;

  /// Mark next to the name.
  final KeyShape key;

  /// Whether this row sums up the ones above it.
  final bool isTotal;

  /// Shown instead of the formatted [value].
  final String? text;

  /// Where the dot goes on the y axis. Defaults to [value], and differs in a stack.
  final double? dotAt;
}

/// The part of the x axis being drawn.
typedef PlotSpan = ({double min, double max, double width});

/// Something drawn inside the axes.
///
/// Extend this to add your own marks to any chart. Layers with the same content
/// should be the same instance between builds, so the chart can reuse its last
/// drawing.
abstract class PlotLayer {
  /// Creates a layer.
  const PlotLayer({this.axis = PlotAxis.primary});

  /// Scale this layer uses.
  final PlotAxis axis;

  /// First and last x value, or null to leave the x axis alone.
  (double, double)? get xExtent => null;

  /// Lowest and highest value in [span], or null to leave the y axis alone.
  (double, double)? yExtent(PlotSpan span) => null;

  /// Series whose points the crosshair snaps to.
  Iterable<PlotData> get snapTo => const [];

  /// Draws the layer. The canvas is already clipped to the plot area.
  void paint(Canvas canvas, PlotFrame frame);

  /// Tooltip rows at [x].
  Iterable<PlotReadout> readouts(double x, PlotFrame frame) => const [];
}

/// One column on the x axis: its first and last x value, its edges, and whether
/// its axis label recedes.
typedef PlotColumn = ({double first, double last, double start, double end, bool faded});

/// A layer that divides the x axis into columns, such as bars.
///
/// On the main axis it also decides how the chart behaves: columns are labelled
/// and highlighted as a whole, and the y axis ends on a round number.
abstract class ColumnLayer extends PlotLayer {
  /// Creates a layer.
  const ColumnLayer({super.axis});

  /// Points at the x value of every column.
  PlotData get columns;

  /// Usual distance between columns.
  double get spacing;

  /// Free space past the highest value in [span], in logical pixels, such as for
  /// text. [scale] is the y axis without it.
  double headroom(PlotSpan span, YScale scale, LabelCache labels, {required bool isHorizontal}) => 0;

  /// The column nearest to [x], at [pxPerX] pixels per x unit.
  PlotColumn columnAt(double x, double pxPerX);
}
