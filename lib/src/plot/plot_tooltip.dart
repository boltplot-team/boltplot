import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'bolt_theme.dart';
import 'label_cache.dart';
import 'plot_layer.dart';

/// Draws the key of a series, such as a short line or a colored block, in [box].
void paintKey(Canvas canvas, Rect box, KeyShape shape, Color color) {
  switch (shape) {
    case KeyShape.line:
      canvas.drawLine(
        Offset(box.left + 1, box.center.dy),
        Offset(box.right - 1, box.center.dy),
        Paint()
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    case KeyShape.block:
      final block = Rect.fromCenter(center: box.center, width: 10, height: 10);
      canvas.drawRRect(RRect.fromRectAndRadius(block, const Radius.circular(3)), Paint()..color = color);
    case KeyShape.none:
  }
}

/// Draws a tooltip beside [anchor], inside [chart]. See [tooltipOffset] for [isRow].
void paintTooltip(
  Canvas canvas, {
  required Rect anchor,
  required Size chart,
  required BoltThemeData theme,
  required LabelCache labels,
  required String title,
  required List<(PlotReadout, String)> readouts,
  bool isRow = false,
}) {
  const padding = 10.0, key = 12.0, gap = 6.0, rowGap = 4.0, ruleGap = 6.0;
  final heading = labels.get(LabelKind.tooltipTitle, title);
  final rows = [
    for (final (readout, text) in readouts)
      (
        readout,
        labels.get(readout.isTotal ? LabelKind.tooltipValue : LabelKind.tooltipLabel, readout.label),
        labels.get(LabelKind.tooltipValue, text),
      ),
  ];
  double indent(PlotReadout r) => r.key == KeyShape.none ? 0 : key + gap;

  var width = heading.width, height = heading.height + 2;
  for (final (readout, label, value) in rows) {
    width = math.max(width, indent(readout) + label.width + 16 + value.width);
    height += math.max(label.height, value.height) + rowGap + (readout.isTotal ? ruleGap : 0);
  }
  final size = Size(width + padding * 2, height + padding * 2);
  final box = tooltipOffset(anchor, chart, size, isRow: isRow) & size;
  final shape = RRect.fromRectAndRadius(box, const Radius.circular(8));
  final border = Paint()
    ..style = PaintingStyle.stroke
    ..color = theme.tooltipBorder;
  canvas
    ..drawRRect(shape.shift(const Offset(0, 2)).inflate(1), Paint()..color = const Color(0x14000000))
    ..drawRRect(shape, Paint()..color = theme.tooltipBackground)
    ..drawRRect(shape, border);
  heading.paint(canvas, box.topLeft + const Offset(padding, padding));

  final left = box.left + padding, right = box.right - padding;
  var y = box.top + padding + heading.height + 2;
  for (final (readout, label, value) in rows) {
    y += rowGap;
    if (readout.isTotal) {
      canvas.drawLine(Offset(left, y + ruleGap / 2 - 1), Offset(right, y + ruleGap / 2 - 1), border);
      y += ruleGap;
    }
    final rowHeight = math.max(label.height, value.height);
    paintKey(canvas, Rect.fromLTWH(left, y, key, rowHeight), readout.key, readout.color ?? theme.palette.first);
    label.paint(canvas, Offset(left + indent(readout), y));
    value.paint(canvas, Offset(right - value.width, y));
    y += rowHeight;
  }
}

/// Places a tooltip beside [anchor], on the side with more room. When the anchor
/// is a row across the chart, the tooltip goes below or above its end.
Offset tooltipOffset(Rect anchor, Size chart, Size tooltip, {bool isRow = false}) {
  const gap = 12.0;
  if (isRow) {
    final below = anchor.bottom + gap / 2, above = anchor.top - gap / 2 - tooltip.height;
    final y = below + tooltip.height <= chart.height ? below : above;
    return Offset(math.max(0, anchor.right - tooltip.width - gap), math.max(0, y));
  }
  final right = anchor.right + gap, left = anchor.left - gap - tooltip.width;
  final x = right + tooltip.width <= chart.width ? right : (left >= 0 ? left : (chart.width - tooltip.width) / 2);
  return Offset(math.max(0, x), math.max(0, math.min(anchor.top + 4, chart.height - tooltip.height)));
}
