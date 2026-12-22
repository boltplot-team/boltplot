import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'label_cache.dart';
import 'plot_frame.dart';
import 'plot_layer.dart';
import 'plot_model.dart';
import 'plot_options.dart';
import 'polyline.dart';

/// A line that stays on the chart and can be dragged to read values.
///
/// It replaces the crosshair and tooltip, which only show while pointing.
@immutable
class PlotSlider {
  /// Creates a slider that starts at x value [start].
  const PlotSlider({this.start, this.startLabel, this.label, this.color, this.width = 2, this.showValues = true});

  /// Creates a slider that starts at a date.
  PlotSlider.date(DateTime start, {this.startLabel, this.label, this.color, this.width = 2, this.showValues = true})
    : start = start.millisecondsSinceEpoch.toDouble();

  /// First position. Defaults to the end of the data.
  final double? start;

  /// Text next to the handle at [start], such as `Today`. The spot stays marked
  /// while the slider is somewhere else.
  final String? startLabel;

  /// Text next to the handle elsewhere. Defaults to the date or x value.
  final String Function(PlotSelection selection)? label;

  /// Color of the line and handle. Defaults to the text color.
  final Color? color;

  /// Width of the line.
  final double width;

  /// Whether to show a box with the value of each line.
  final bool showValues;

  @override
  bool operator ==(Object other) =>
      other is PlotSlider &&
      other.start == start &&
      other.startLabel == startLabel &&
      other.label == label &&
      other.color == color &&
      other.width == width &&
      other.showValues == showValues;

  @override
  int get hashCode => Object.hash(start, startLabel, label, color, width, showValues);
}

/// Draws a [PlotSlider] above the chart, without repainting the series.
class SliderPainter extends CustomPainter {
  /// Creates a painter.
  SliderPainter({
    required this.model,
    required this.slider,
    required this.cursor,
    required this.active,
    required this.focused,
    required this.reveal,
    required this.version,
    required this.showValues,
  }) : super(repaint: Listenable.merge([model, cursor, active, focused, reveal]));

  /// Space above the plot taken by the handle.
  static const handleHeight = 28.0;

  static const _handle = Size(28, 22);

  /// Chart to draw on.
  final PlotModel model;

  /// Look of the slider.
  final PlotSlider slider;

  /// Position, or null at the start.
  final ValueListenable<double?> cursor;

  /// Whether the pointer is on the slider.
  final ValueListenable<bool> active;

  /// Whether the chart has keyboard focus.
  final ValueListenable<bool> focused;

  /// Entry animation of the chart.
  final Animation<double> reveal;

  /// Configuration of [model].
  final int version;

  /// Whether to draw value boxes.
  final bool showValues;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final frame = model.frameFor(size), start = model.sliderStart(slider), x = cursor.value ?? start;
    final selection = model.select(x);
    if (selection == null) return;
    final px = frame.xToPx(x), color = slider.color ?? frame.theme.text;
    // Appears once the lines have been drawn this far.
    if (frame.plot.left + frame.plot.width * Curves.easeInOutCubic.transform(reveal.value) < px - 1) return;

    final atStart = (px - frame.xToPx(start)).abs() < 1;
    final text = (atStart ? slider.startLabel : null) ?? slider.label?.call(selection) ?? selection.title;
    final label = frame.labels.get(LabelKind.annotation, text);
    final labelWidth = label.width + 8, handleLeft = px - _handle.width / 2;
    final onLeft = handleLeft - labelWidth >= 0;
    final labelLeft = onLeft ? handleLeft - labelWidth : handleLeft + _handle.width + 8;
    if (!atStart) _paintStart(canvas, frame, start, labelLeft, labelLeft + labelWidth, handleLeft);

    canvas.drawLine(
      Offset(px, _handle.height - 2),
      Offset(px, frame.plot.bottom),
      Paint()
        ..color = color
        ..strokeWidth = slider.width,
    );
    _paintHandle(canvas, frame, Offset(px, _handle.height / 2), color);
    label.paint(canvas, Offset(labelLeft, (_handle.height - label.height) / 2));

    final marked = [
      for (final (readout, _) in selection.readouts)
        if (readout.marker) (readout, frame.scale(readout.axis).toPx(readout.dotAt ?? readout.value)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    if (showValues) _paintValues(canvas, frame, px, marked);
    for (final (readout, y) in marked) {
      final at = Offset(px, y);
      canvas
        ..drawCircle(at, 6.5, Paint()..color = readout.color ?? frame.theme.palette.first)
        ..drawCircle(at, 3.75, Paint()..color = frame.theme.surface);
    }
  }

  void _paintHandle(Canvas canvas, PlotFrame frame, Offset center, Color color) {
    final shape = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: _handle.width, height: _handle.height),
      const Radius.circular(6),
    );
    final ring = Paint()..style = PaintingStyle.stroke;
    if (focused.value) {
      canvas.drawRRect(
        shape.inflate(2.5),
        ring
          ..strokeWidth = 2
          ..color = frame.theme.palette.first,
      );
    } else if (active.value) {
      canvas.drawRRect(
        shape.inflate(2),
        ring
          ..strokeWidth = 4
          ..color = color.withValues(alpha: 0.18),
      );
    }
    canvas.drawRRect(shape, Paint()..color = color);
    final arrows = Path();
    for (final side in const [-1.0, 1.0]) {
      arrows
        ..moveTo(center.dx + side * 4, center.dy - 3.5)
        ..lineTo(center.dx + side * 7.5, center.dy)
        ..lineTo(center.dx + side * 4, center.dy + 3.5);
    }
    arrows
      ..moveTo(center.dx - 7, center.dy)
      ..lineTo(center.dx + 7, center.dy);
    canvas.drawPath(
      arrows,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = frame.theme.surface,
    );
  }

  /// Marks the start while the slider is away from it.
  void _paintStart(
    Canvas canvas,
    PlotFrame frame,
    double start,
    double labelLeft,
    double labelRight,
    double handleLeft,
  ) {
    final name = slider.startLabel;
    if (name == null || start < frame.xMin || start > frame.xMax) return;
    final px = frame.xToPx(start), label = frame.labels.get(LabelKind.axis, name);
    final line = Polyline()
      ..add(px, frame.plot.top)
      ..add(px, frame.plot.bottom);
    canvas.drawPath(
      line.toDashes(const [4, 4], 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..color = frame.theme.mutedText,
    );
    final left = (px - label.width / 2).clamp(0.0, math.max(0.0, frame.size.width - label.width)).toDouble();
    final takenLeft = math.min(labelLeft, handleLeft) - 6;
    final takenRight = math.max(labelRight, handleLeft + _handle.width) + 6;
    if (left + label.width < takenLeft || left > takenRight) {
      label.paint(canvas, Offset(left, (_handle.height - label.height) / 2));
    }
  }

  /// Puts the highest values above left and the rest below right, which is where
  /// a rising curve leaves space.
  void _paintValues(Canvas canvas, PlotFrame frame, double px, List<(PlotReadout, double)> marked) {
    if (marked.isEmpty) return;
    const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 5), gap = 14.0, spacing = 4.0;
    final theme = frame.theme, area = frame.primary.rect;
    final boxes = [
      for (final (readout, _) in marked)
        frame.labels.get(
          LabelKind.tooltipValue,
          '${readout.label} ${model.shortValue(readout, frame)}',
          color: Color.lerp(readout.color, theme.text, 0.55),
        ),
    ];
    final height = boxes.first.height + padding.vertical, upper = (marked.length / 2).floor().clamp(1, marked.length);

    bool fits(int i, {required bool left}) {
      final width = boxes[i].width + padding.horizontal + gap;
      return left ? px - width >= 0 : px + width <= frame.size.width;
    }

    void box(int i, double top, {required bool left}) {
      final width = boxes[i].width + padding.horizontal;
      final wanted = left ? px - gap - width : px + gap;
      final x = wanted.clamp(0.0, math.max(0.0, frame.size.width - width)).toDouble();
      final shape = RRect.fromRectAndRadius(Rect.fromLTWH(x, top, width, height), const Radius.circular(6));
      canvas
        ..drawRRect(shape, Paint()..color = theme.tooltipBackground)
        ..drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = marked[i].$1.color ?? theme.palette.first,
        );
      boxes[i].paint(canvas, Offset(x + padding.left, top + padding.top));
    }

    final lower = marked.length - upper, lowerHeight = lower * (height + spacing);
    var y = lower == 0 ? area.bottom : math.min(marked.last.$2 + 10, area.bottom - lowerHeight);
    final lowerTop = y;
    for (var i = upper; i < marked.length; i++) {
      box(i, y, left: !fits(i, left: false));
      y += height + spacing;
    }
    y = math.min(marked.first.$2 - 10, lowerTop - spacing) - height;
    y = math.max(y, area.top + (upper - 1) * (height + spacing));
    for (var i = upper - 1; i >= 0; i--) {
      box(i, y, left: fits(i, left: true));
      y -= height + spacing;
    }
  }

  @override
  bool shouldRepaint(SliderPainter old) =>
      old.model != model ||
      old.version != version ||
      old.slider != slider ||
      old.cursor != cursor ||
      old.showValues != showValues;
}
