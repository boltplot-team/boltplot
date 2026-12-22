import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Shapes of a gauge.
enum GaugeVariant {
  /// A full circle. The usual progress ring.
  ring,

  /// Three quarters of a circle, open at the bottom.
  arc,

  /// The upper half of a circle.
  half,
}

/// A part of the scale with its own color, such as a warning level.
@immutable
class GaugeZone {
  /// Creates a zone that starts where the one before it ends.
  const GaugeZone(this.end, {required this.color, this.label});

  /// Value where the zone ends.
  final double end;

  /// Color of the zone, and of the ring while the value is inside it.
  final Color color;

  /// Name shown while the value is inside it, so color is not the only sign.
  final String? label;

  @override
  bool operator ==(Object other) =>
      other is GaugeZone && other.end == end && other.color == color && other.label == label;

  @override
  int get hashCode => Object.hash(end, color, label);
}

/// Look of a gauge.
@immutable
class GaugeStyle {
  /// Creates a style.
  const GaugeStyle({this.thickness = 0.16, this.isRounded = true, this.color, this.trackColor})
    : assert(thickness > 0 && thickness <= 1);

  /// Width of the ring, as a share of its radius.
  final double thickness;

  /// Whether the ends of the ring are round.
  final bool isRounded;

  /// Color of the filled part. Defaults to the first color of the theme's
  /// palette. Zones take priority.
  final Color? color;

  /// Color of the empty part. Defaults to the grid color of the theme.
  final Color? trackColor;

  @override
  bool operator ==(Object other) =>
      other is GaugeStyle &&
      other.thickness == thickness &&
      other.isRounded == isRounded &&
      other.color == color &&
      other.trackColor == trackColor;

  @override
  int get hashCode => Object.hash(thickness, isRounded, color, trackColor);
}
