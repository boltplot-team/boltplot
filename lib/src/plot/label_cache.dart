import 'package:flutter/painting.dart';

import 'bolt_theme.dart';

/// Chart text styles, in the order they are used.
enum LabelKind {
  /// Axis labels and tooltip names.
  axis,

  /// Second row of a date axis.
  axisHeader,

  /// Annotation labels.
  annotation,

  /// Tooltip title.
  tooltipTitle,

  /// Tooltip series names.
  tooltipLabel,

  /// Tooltip values.
  tooltipValue,
}

/// Reuses laid out text between frames, because text layout is the slowest part
/// of drawing an axis.
class LabelCache {
  /// Creates a cache for one set of [styles].
  LabelCache(this.styles, this.scaler, this.direction);

  /// Creates a cache with the text styles of [theme].
  factory LabelCache.of(BoltThemeData theme, TextScaler scaler, TextDirection direction) {
    TextStyle style(Color color, double size, [FontWeight weight = FontWeight.w400]) => TextStyle(
      color: color,
      fontSize: size,
      fontWeight: weight,
      fontFamily: theme.fontFamily,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return LabelCache(
      {
        LabelKind.axis: style(theme.mutedText, theme.labelSize),
        LabelKind.axisHeader: style(theme.mutedText, theme.labelSize, FontWeight.w600),
        LabelKind.annotation: style(theme.text, theme.labelSize, FontWeight.w500),
        LabelKind.tooltipTitle: style(theme.text, theme.tooltipSize, FontWeight.w600),
        LabelKind.tooltipLabel: style(theme.mutedText, theme.tooltipSize),
        LabelKind.tooltipValue: style(theme.text, theme.tooltipSize, FontWeight.w600),
      },
      scaler,
      direction,
    );
  }

  /// Style of each kind of label.
  final Map<LabelKind, TextStyle> styles;

  /// The user's text size setting.
  final TextScaler scaler;

  /// Reading direction.
  final TextDirection direction;

  static const _capacity = 400;
  final Map<(LabelKind, String, Color?, double), TextPainter> _cache = {};

  /// Laid out [text], ready to paint. [color] replaces the color of the style.
  /// Text wider than [maxWidth] is cut short.
  TextPainter get(LabelKind kind, String text, {Color? color, double maxWidth = double.infinity}) {
    final key = (kind, text, color, maxWidth);
    // Removing and re-adding keeps the map ordered from least to most recent.
    final painter =
        _cache.remove(key) ??
        (TextPainter(
          text: TextSpan(
            text: text,
            style: color == null ? styles[kind] : styles[kind]?.copyWith(color: color),
          ),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
          ellipsis: maxWidth.isFinite ? '\u2026' : null,
        )..layout(maxWidth: maxWidth));
    _cache[key] = painter;
    if (_cache.length > _capacity) _cache.remove(_cache.keys.first)!.dispose();
    return painter;
  }

  /// Frees all text.
  void dispose() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }
}
