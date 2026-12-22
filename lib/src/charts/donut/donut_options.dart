import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Shapes of a donut chart.
enum DonutVariant {
  /// A ring, with room for a figure in the middle.
  donut,

  /// A full circle.
  pie,

  /// The upper half of a ring.
  half,
}

/// One part of the whole.
@immutable
class DonutSlice {
  /// Creates a slice.
  const DonutSlice(this.value, {required this.label, this.color}) : assert(value >= 0, 'A slice cannot be negative');

  /// Size of the slice. Zero or more.
  final double value;

  /// Name in the legend and in the middle.
  final String label;

  /// Fill color. Defaults to the next color of the theme's palette.
  final Color? color;

  @override
  bool operator ==(Object other) =>
      other is DonutSlice && other.value == value && other.label == label && other.color == color;

  @override
  int get hashCode => Object.hash(value, label, color);
}

/// Look of the ring.
@immutable
class DonutStyle {
  /// Creates a style.
  const DonutStyle({
    this.thickness = 0.26,
    this.gap = 3,
    this.radius = 0,
    this.startAngle = 0,
    this.grow = 5,
    this.showPercent,
  }) : assert(thickness > 0 && thickness <= 1),
       assert(gap >= 0 && radius >= 0 && grow >= 0);

  /// Width of the ring, as a share of its radius. A pie is always filled.
  final double thickness;

  /// Space between slices, the same from the inner to the outer edge.
  final double gap;

  /// Corner radius of the slices.
  final double radius;

  /// Where the first slice starts, in degrees clockwise from the top. Ignored by
  /// [DonutVariant.half].
  final double startAngle;

  /// How far a highlighted slice grows.
  final double grow;

  /// Whether to write percentages on the slices, where they fit. Defaults to
  /// true for a pie.
  final bool? showPercent;

  @override
  bool operator ==(Object other) =>
      other is DonutStyle &&
      other.thickness == thickness &&
      other.gap == gap &&
      other.radius == radius &&
      other.startAngle == startAngle &&
      other.grow == grow &&
      other.showPercent == showPercent;

  @override
  int get hashCode => Object.hash(thickness, gap, radius, startAngle, grow, showPercent);
}

/// A highlighted slice.
@immutable
class DonutSelection {
  /// Creates a selection.
  const DonutSelection({required this.index, required this.slice, required this.share});

  /// Position in the list of slices.
  final int index;

  /// The slice.
  final DonutSlice slice;

  /// Part of the visible total, from 0 to 1.
  final double share;
}
