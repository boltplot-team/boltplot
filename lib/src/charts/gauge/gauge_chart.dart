import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../plot/bolt_theme.dart';
import '../center_text.dart';
import '../donut/slice_path.dart';
import 'gauge_options.dart';

/// One value on a scale, as a progress ring or a gauge.
///
/// ```dart
/// GaugeChart(value: 0.72, label: 'Complete')
/// ```
///
/// A new [value] glides into place. Only the ring repaints while it does.
class GaugeChart extends StatefulWidget {
  /// Creates a gauge.
  const GaugeChart({
    super.key,
    required this.value,
    this.min = 0,
    this.max = 1,
    this.label = '',
    this.variant = GaugeVariant.ring,
    this.target,
    this.zones = const [],
    this.style = const GaugeStyle(),
    this.format,
    this.center,
    this.theme,
    this.animationDuration = const Duration(milliseconds: 700),
    this.semanticLabel,
  }) : assert(max > min, 'max must be greater than min');

  /// The value. The ring is full from [max] on.
  final double value;

  /// Value of an empty ring.
  final double min;

  /// Value of a full ring.
  final double max;

  /// Text under the value.
  final String label;

  /// Shape of the gauge.
  final GaugeVariant variant;

  /// Draws a line across the ring at this value.
  final double? target;

  /// Colored parts of the scale, from low to high.
  final List<GaugeZone> zones;

  /// Thickness, ends and colors.
  final GaugeStyle style;

  /// Formats the value. Defaults to its percentage of the scale.
  final ValueFormat? format;

  /// Replaces the text in the middle.
  final Widget? center;

  /// Colors and text. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Length of the animation when the gauge appears or [value] changes. Skipped
  /// when the system asks for less motion.
  final Duration animationDuration;

  /// Description for screen readers. Defaults to [label].
  final String? semanticLabel;

  @override
  State<GaugeChart> createState() => _GaugeChartState();
}

class _GaugeChartState extends State<GaugeChart> with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);
  late final _curve = CurvedAnimation(parent: _motion, curve: Curves.easeOutCubic);
  late final _share = Tween<double>(begin: 0, end: 0);
  late final Animation<double> _shown = _share.animate(_curve);
  bool _started = false;

  double _shareOf(double value) => ((value - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _moveTo(_shareOf(widget.value));
  }

  @override
  void didUpdateWidget(GaugeChart old) {
    super.didUpdateWidget(old);
    final share = _shareOf(widget.value);
    if (share != _share.end) _moveTo(share);
  }

  void _moveTo(double share) {
    _share
      ..begin = _shown.value
      ..end = share;
    if (widget.animationDuration == Duration.zero || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _motion.value = 1;
    } else {
      _motion
        ..duration = widget.animationDuration
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme ?? BoltThemeData.of(context), format = widget.format;
    String text(double value) =>
        format == null ? percentText((value - widget.min) / (widget.max - widget.min)) : format(value, null);
    final zone = widget.zones.where((z) => widget.value <= z.end).firstOrNull ?? widget.zones.lastOrNull;
    final label = [widget.label, ?zone?.label].where((l) => l.isNotEmpty).join(', ');
    final target = widget.target;
    return Semantics(
      container: true,
      label: widget.semanticLabel ?? label,
      value: target == null ? text(widget.value) : '${text(widget.value)}, target ${text(target)}',
      child: ExcludeSemantics(
        excluding: widget.center == null,
        child: LimitedBox(
          maxWidth: 160,
          maxHeight: 160,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final ring = _Ring(constraints.biggest, widget.variant, widget.style.thickness);
              return Stack(
                children: [
                  Positioned.fill(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _GaugePainter(
                          ring: ring,
                          shown: _shown,
                          color: zone?.color ?? widget.style.color ?? theme.palette.first,
                          track: widget.style.trackColor ?? theme.grid,
                          zones: [for (final z in widget.zones) (_shareOf(z.end), z.color)],
                          target: target == null ? null : _shareOf(target),
                          isRounded: widget.style.isRounded,
                          theme: theme,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: ring.hole,
                    child: Align(
                      alignment: widget.variant == GaugeVariant.half ? Alignment.bottomCenter : Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: widget.center ?? CenterText(value: text(widget.value), label: label, theme: theme),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Where the ring goes in a box.
@immutable
class _Ring {
  const _Ring._(this.center, this.inner, this.outer, this.start, this.sweep, this.hole);

  factory _Ring(Size size, GaugeVariant variant, double thickness) {
    const margin = 2.0;
    final width = size.width - margin * 2, height = size.height - margin * 2;
    final (start, sweep) = switch (variant) {
      GaugeVariant.ring => (-math.pi / 2, math.pi * 2),
      GaugeVariant.arc => (math.pi * 0.75, math.pi * 1.5),
      GaugeVariant.half => (math.pi, math.pi),
    };
    // Height of the shape for a radius of 1. An open arc ends above the bottom.
    final tall = switch (variant) {
      GaugeVariant.ring => 2.0,
      GaugeVariant.arc => 1 + math.sqrt1_2,
      GaugeVariant.half => 1.0,
    };
    final outer = math.max(1.0, math.min(width / 2, height / tall)), inner = outer * (1 - thickness);
    final center = Offset(size.width / 2, (size.height - outer * tall) / 2 + outer);
    final hole = variant == GaugeVariant.half
        ? Rect.fromLTRB(center.dx - inner * 0.75, center.dy - inner * 0.62, center.dx + inner * 0.75, center.dy)
        : Rect.fromCenter(center: center, width: inner * 1.5, height: inner * 1.1);
    return _Ring._(center, inner, outer, start, sweep, hole);
  }

  final Offset center;
  final double inner, outer, start, sweep;

  /// Free area in the middle.
  final Rect hole;

  /// Outline of the part between two shares of the scale.
  Path part(double from, double to, {double corner = 0, double gap = 0}) =>
      slicePath(center, inner, outer, start + sweep * from, sweep * (to - from), corner: corner, gap: gap);

  @override
  bool operator ==(Object other) =>
      other is _Ring &&
      other.center == center &&
      other.inner == inner &&
      other.outer == outer &&
      other.start == start &&
      other.sweep == sweep;

  @override
  int get hashCode => Object.hash(center, inner, outer, start, sweep);
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.ring,
    required this.shown,
    required this.color,
    required this.track,
    required this.zones,
    required this.target,
    required this.isRounded,
    required this.theme,
  }) : super(repaint: shown);

  final _Ring ring;
  final Animation<double> shown;
  final Color color, track;
  final List<(double, Color)> zones;
  final double? target;
  final bool isRounded;
  final BoltThemeData theme;

  // The empty ring stays the same while the value moves.
  late final Path _track = ring.part(0, 1, corner: _corner);

  double get _corner => isRounded ? (ring.outer - ring.inner) / 2 : 0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (zones.isEmpty) {
      canvas.drawPath(_track, Paint()..color = track);
    } else {
      _paintZones(canvas);
    }
    final share = shown.value;
    if (share > 0) canvas.drawPath(ring.part(0, share, corner: _corner), Paint()..color = color);
    if (target case final target?) _paintTarget(canvas, target);
  }

  void _paintZones(Canvas canvas) {
    canvas
      ..save()
      ..clipPath(_track);
    final fills = [for (final (end, color) in zones) (end, Color.lerp(theme.surface, color, 0.25)!), (1.0, track)];
    var from = 0.0;
    for (final (end, fill) in fills) {
      if (end <= from) continue;
      canvas.drawPath(ring.part(from, end, gap: 2), Paint()..color = fill);
      from = end;
    }
    canvas.restore();
  }

  void _paintTarget(Canvas canvas, double share) {
    final angle = ring.start + ring.sweep * share;
    final from = ring.center + Offset.fromDirection(angle, ring.inner - 1);
    final to = ring.center + Offset.fromDirection(angle, ring.outer + 1);
    // The outline keeps the line visible on both parts of the ring.
    for (final (width, color) in [(6.0, theme.surface), (2.5, theme.text)]) {
      canvas.drawLine(
        from,
        to,
        Paint()
          ..strokeWidth = width
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.ring != ring ||
      old.color != color ||
      old.track != track ||
      old.target != target ||
      old.isRounded != isRounded ||
      old.theme != theme ||
      !listEquals(old.zones, zones);
}
