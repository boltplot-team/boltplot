import 'dart:ui' as ui show Brightness;

import 'package:flutter/widgets.dart';

/// Sets the look of all charts below it.
///
/// ```dart
/// BoltTheme(
///   light: BoltThemeData.light.copyWith(palette: brandColors),
///   child: const MyApp(),
/// )
/// ```
///
/// Each chart takes [light] or [dark], whichever suits the text around it.
class BoltTheme extends InheritedTheme {
  /// Creates a theme for the charts in [child].
  const BoltTheme({super.key, this.light = BoltThemeData.light, this.dark = BoltThemeData.dark, required super.child});

  /// Used on light backgrounds.
  final BoltThemeData light;

  /// Used on dark backgrounds.
  final BoltThemeData dark;

  @override
  Widget wrap(BuildContext context, Widget child) => BoltTheme(light: light, dark: dark, child: child);

  @override
  bool updateShouldNotify(BoltTheme oldWidget) => light != oldWidget.light || dark != oldWidget.dark;
}

/// Colors and text sizes shared by all charts.
///
/// Set it for the whole app with a [BoltTheme], or pass it to one chart.
@immutable
class BoltThemeData {
  /// Creates a theme.
  const BoltThemeData({
    required this.surface,
    required this.grid,
    required this.axis,
    required this.text,
    required this.mutedText,
    required this.palette,
    required this.positive,
    required this.negative,
    required this.tooltipBackground,
    required this.tooltipBorder,
    this.fontFamily,
    this.labelSize = 11,
    this.tooltipSize = 12,
    this.lineWidth = 2,
  });

  /// Background behind the chart. Used for the ring around markers.
  final Color surface;

  /// Horizontal grid lines.
  final Color grid;

  /// Baseline, crosshair and focus outline.
  final Color axis;

  /// Tooltip values and annotation labels.
  final Color text;

  /// Axis labels, legend and tooltip names.
  final Color mutedText;

  /// Series colors, assigned in order.
  final List<Color> palette;

  /// Favourable variance.
  final Color positive;

  /// Adverse variance.
  final Color negative;

  /// Tooltip fill.
  final Color tooltipBackground;

  /// Tooltip outline.
  final Color tooltipBorder;

  /// Font for all chart text. Defaults to the font of the app theme.
  final String? fontFamily;

  /// Size of axis and legend text.
  final double labelSize;

  /// Size of tooltip text.
  final double tooltipSize;

  /// Default line width.
  final double lineWidth;

  /// Text that should recede, such as days off.
  Color get fadedText => mutedText.withValues(alpha: mutedText.a * 0.6);

  /// Color of series number [index]. Past the end of [palette], colors repeat in
  /// a shade closer to the text color.
  Color seriesColor(int index) {
    final color = palette[index % palette.length];
    return index < palette.length ? color : Color.lerp(color, text, 0.4)!;
  }

  /// Default for light backgrounds.
  static const light = BoltThemeData(
    surface: Color(0xFFFFFFFF),
    grid: Color(0xFFEDEDED),
    axis: Color(0xFFB8B8B8),
    text: Color(0xFF191919),
    mutedText: Color(0xFF666666),
    palette: [
      Color(0xFF257DE0), Color(0xFFF47230), Color(0xFF00B894), Color(0xFFF2A600), //
      Color(0xFFEE7FAC), Color(0xFF008A17), Color(0xFF6A4CE2), Color(0xFFEC4647),
    ],
    positive: Color(0xFF0AAC23),
    negative: Color(0xFFDC3C3D),
    tooltipBackground: Color(0xFFFFFFFF),
    tooltipBorder: Color(0xFFDEDEDE),
  );

  /// Default for dark backgrounds.
  static const dark = BoltThemeData(
    surface: Color(0xFF191919),
    grid: Color(0xFF2B2B2B),
    axis: Color(0xFF5C5C5C),
    text: Color(0xFFEFEFEF),
    mutedText: Color(0xFF9C9C9C),
    palette: [
      Color(0xFF338CED), Color(0xFFE76624), Color(0xFF00A888), Color(0xFFD28E05), //
      Color(0xFFE24D8B), Color(0xFF0AAC23), Color(0xFF9887EF), Color(0xFFEB6263),
    ],
    positive: Color(0xFF0AAC23),
    negative: Color(0xFFDC3C3D),
    tooltipBackground: Color(0xFF262626),
    tooltipBorder: Color(0xFF3D3D3D),
  );

  /// The theme from the closest [BoltTheme], or the default one.
  ///
  /// Light or dark follows the color of the text around the chart. That works with Material, Cupertino and any
  /// other design system.
  static BoltThemeData of(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    // Material apps underline text twice where no text style is set.
    final text = style.decorationStyle == TextDecorationStyle.double ? null : style;
    final ink = text?.color ?? context.dependOnInheritedWidgetOfExactType<IconTheme>()?.data.color;
    final isDark = ink == null
        ? MediaQuery.platformBrightnessOf(context) == ui.Brightness.dark
        : ink.computeLuminance() > _readableOnDark;
    final theme = context.dependOnInheritedWidgetOfExactType<BoltTheme>();
    final data = isDark ? theme?.dark ?? dark : theme?.light ?? light;
    return data.fontFamily == null ? data.copyWith(fontFamily: text?.fontFamily) : data;
  }

  /// Text brighter than this has more contrast on black than on white.
  static const _readableOnDark = 0.18;

  /// A copy with some values replaced.
  BoltThemeData copyWith({
    Color? surface,
    Color? grid,
    Color? axis,
    Color? text,
    Color? mutedText,
    List<Color>? palette,
    Color? positive,
    Color? negative,
    Color? tooltipBackground,
    Color? tooltipBorder,
    String? fontFamily,
    double? labelSize,
    double? tooltipSize,
    double? lineWidth,
  }) => BoltThemeData(
    surface: surface ?? this.surface,
    grid: grid ?? this.grid,
    axis: axis ?? this.axis,
    text: text ?? this.text,
    mutedText: mutedText ?? this.mutedText,
    palette: palette ?? this.palette,
    positive: positive ?? this.positive,
    negative: negative ?? this.negative,
    tooltipBackground: tooltipBackground ?? this.tooltipBackground,
    tooltipBorder: tooltipBorder ?? this.tooltipBorder,
    fontFamily: fontFamily ?? this.fontFamily,
    labelSize: labelSize ?? this.labelSize,
    tooltipSize: tooltipSize ?? this.tooltipSize,
    lineWidth: lineWidth ?? this.lineWidth,
  );

  List<Object?> get _props => [
    surface, grid, axis, text, mutedText, positive, negative, tooltipBackground, tooltipBorder, fontFamily, //
    labelSize, tooltipSize, lineWidth, ...palette,
  ];

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is BoltThemeData && _listEquals(_props, other._props);

  @override
  int get hashCode => Object.hashAll(_props);

  static bool _listEquals(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
