import 'package:flutter/widgets.dart';

import 'bolt_theme.dart';
import 'layers.dart';
import 'plot_layer.dart';
import 'plot_tooltip.dart';
import 'polyline.dart';

/// Where the legend goes.
enum LegendPosition {
  /// Above the chart.
  top,

  /// Below the chart.
  bottom,

  /// To the right of the chart.
  right,

  /// No legend.
  none,
}

/// One entry of a [PlotLegend].
class LegendItem {
  /// Creates an entry with a line.
  const LegendItem({required this.id, required this.label, required this.style, this.value}) : key = KeyShape.line;

  /// Creates an entry with a colored block.
  LegendItem.block({required this.id, required this.label, required Color color, this.value})
    : style = LineStyle(color: color),
      key = KeyShape.block;

  /// Identifies the series.
  final Object id;

  /// Series name.
  final String label;

  /// Color, and the look of a line.
  final LineStyle style;

  /// Mark shown next to the name.
  final KeyShape key;

  /// Text after the name, such as a percentage.
  final String? value;
}

/// Names the series of a chart. Tapping an entry shows or hides its series.
class PlotLegend extends StatelessWidget {
  /// Creates a legend.
  const PlotLegend({
    super.key,
    required this.items,
    required this.hidden,
    required this.theme,
    this.onToggle,
    this.direction = Axis.horizontal,
  });

  /// Entries, in order.
  final List<LegendItem> items;

  /// Ids of the series that are hidden.
  final Set<Object> hidden;

  /// Colors and text.
  final BoltThemeData theme;

  /// Called with the id of a tapped entry. Null makes the legend read-only.
  final ValueChanged<Object>? onToggle;

  /// Whether entries run across or down.
  final Axis direction;

  @override
  Widget build(BuildContext context) => Wrap(
    direction: direction,
    spacing: direction == Axis.horizontal ? 4 : 0,
    children: [
      for (final item in items)
        _LegendButton(
          item: item,
          visible: !hidden.contains(item.id),
          theme: theme,
          onTap: onToggle == null ? null : () => onToggle!(item.id),
        ),
    ],
  );
}

class _LegendButton extends StatelessWidget {
  const _LegendButton({required this.item, required this.visible, required this.theme, required this.onTap});

  final LegendItem item;
  final bool visible;
  final BoltThemeData theme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Opacity(
      opacity: visible ? 1 : 0.4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: item.key == KeyShape.line ? const Size(18, 10) : const Size(10, 10),
              painter: _KeyPainter(item, theme.palette.first),
            ),
            const SizedBox(width: 6),
            Text(
              item.label,
              style: TextStyle(
                color: theme.mutedText,
                fontSize: theme.labelSize + 1,
                fontFamily: theme.fontFamily,
                decoration: visible ? TextDecoration.none : TextDecoration.lineThrough,
              ),
            ),
            if (item.value case final value? when visible) ...[
              const SizedBox(width: 6),
              Text(
                value,
                style: TextStyle(
                  color: theme.text,
                  fontSize: theme.labelSize + 1,
                  fontFamily: theme.fontFamily,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    final tap = onTap;
    if (tap == null) return content;
    return Semantics(
      button: true,
      toggled: visible,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => tap())},
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: tap, child: content),
      ),
    );
  }
}

class _KeyPainter extends CustomPainter {
  _KeyPainter(this.item, this.fallback);

  final LegendItem item;
  final Color fallback;

  @override
  void paint(Canvas canvas, Size size) {
    final style = item.style;
    if (item.key != KeyShape.line) return paintKey(canvas, Offset.zero & size, item.key, style.color ?? fallback);
    final line = Polyline()
      ..add(0, size.height / 2)
      ..add(size.width, size.height / 2);
    final dash = style.dash ?? const <double>[];
    canvas.drawPath(
      dash.isEmpty ? line.toPath() : line.toDashes(dash, 0),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = style.color ?? fallback,
    );
  }

  @override
  bool shouldRepaint(_KeyPainter old) =>
      old.item.style != item.style || old.item.key != item.key || old.fallback != fallback;
}

/// Puts a legend next to a chart.
class LegendFrame extends StatelessWidget {
  /// Creates a frame around [child].
  const LegendFrame({super.key, required this.position, required this.legend, required this.child, this.height = 300});

  /// Where the legend goes.
  final LegendPosition position;

  /// The legend.
  final Widget legend;

  /// The chart.
  final Widget child;

  /// Height of the chart where the parent leaves it open.
  final double height;

  @override
  Widget build(BuildContext context) => position == LegendPosition.none
      ? LimitedBox(maxHeight: height, child: child)
      : LayoutBuilder(
          builder: (context, constraints) {
            final bounded = constraints.hasBoundedHeight;
            if (position == LegendPosition.right) {
              return SizedBox(
                height: bounded ? null : height,
                child: Row(
                  children: [
                    Expanded(child: child),
                    const SizedBox(width: 12),
                    legend,
                  ],
                ),
              );
            }
            final body = bounded ? Expanded(child: child) : SizedBox(height: height, child: child);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              children: position == LegendPosition.top ? [legend, body] : [body, legend],
            );
          },
        );
}

/// Keeps track of the series a user has hidden from the legend.
mixin LegendToggles<W extends StatefulWidget, Id extends Object> on State<W> {
  final Set<Id> _hidden = {};

  /// Hidden series set by the app, or null to keep track here.
  Set<Id>? get givenHidden;

  /// Callback of the app.
  ValueChanged<Id>? get onToggle;

  /// Called after the hidden series changed, before the next build.
  void onHiddenChanged();

  /// Series that are hidden now.
  Set<Id> get hidden => givenHidden ?? _hidden;

  /// Shows or hides a series.
  void toggle(Object id) {
    onToggle?.call(id as Id);
    if (givenHidden != null) return;
    setState(() {
      if (!_hidden.remove(id)) _hidden.add(id as Id);
      onHiddenChanged();
    });
  }
}
