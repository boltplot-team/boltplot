import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../core/ticks.dart';
import '../../plot/bar_layer.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/cartesian_plot.dart';
import '../../plot/plot_controller.dart';
import '../../plot/plot_layer.dart';
import '../../plot/plot_legend.dart';
import '../../plot/plot_options.dart';
import 'bar_options.dart';

/// Bars per date, number or category: stacked, side by side, or as percentages.
///
/// ```dart
/// BarChart(
///   series: [
///     BarSeries(PlotData.dates(days, masons), label: 'Mason'),
///     BarSeries(PlotData.dates(days, helpers), label: 'Helper'),
///   ],
/// )
/// ```
class BarChart extends StatefulWidget {
  /// Creates a bar chart.
  const BarChart({
    super.key,
    required this.series,
    this.categories,
    this.variant = BarVariant.stacked,
    this.direction = Axis.vertical,
    this.merge = BarMerge.sum,
    this.style = const BarStyle(),
    this.showValues = false,
    this.totalLabel = 'Total',
    this.emptyLabel,
    this.annotations = const [],
    this.xAxis = const XAxisOptions.twoRows(),
    this.yAxis = const YAxisOptions(),
    this.interaction = const PlotInteraction(),
    this.controller,
    this.theme,
    this.legend = LegendPosition.top,
    this.hidden,
    this.onToggleSeries,
    this.tooltipBuilder,
    this.onSelectionChanged,
    this.extraLayers = const [],
    this.animationDuration = const Duration(milliseconds: 700),
    this.semanticLabel,
  });

  /// What to show. In a stack, the first series is at the bottom.
  final List<BarSeries> series;

  /// Names for x = 0, 1, 2 and so on. Use with [PlotData.values].
  final List<String>? categories;

  /// How the series are arranged.
  final BarVariant variant;

  /// Which way the bars grow. [Axis.horizontal] suits rankings and long names.
  ///
  /// Without a fixed height, a horizontal chart is as tall as its bars need.
  final Axis direction;

  /// What a bar shows when zoomed out so far that it covers several periods.
  final BarMerge merge;

  /// Widths, corners and gaps.
  final BarStyle style;

  /// Whether to write the total above each bar, where it fits.
  final bool showValues;

  /// Name of the sum in the tooltip. Null leaves it out.
  final String? totalLabel;

  /// Shown where every series is zero, such as `Off` for days without work.
  final String? emptyLabel;

  /// Marked dates, values and periods.
  final List<PlotAnnotation> annotations;

  /// Horizontal axis settings.
  final XAxisOptions xAxis;

  /// Vertical axis settings.
  final YAxisOptions yAxis;

  /// What the user can do.
  final PlotInteraction interaction;

  /// Reads and changes the visible range and highlighted bar.
  final PlotController? controller;

  /// Colors and text. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Where the legend goes. A single series has no legend.
  final LegendPosition legend;

  /// Labels of hidden series. Leave null to let the chart keep track.
  final Set<String>? hidden;

  /// Called with the label of a tapped legend entry.
  final ValueChanged<String>? onToggleSeries;

  /// Replaces the built-in tooltip with a widget.
  final PlotTooltipBuilder? tooltipBuilder;

  /// Called when another bar is highlighted, and with null when none is.
  final ValueChanged<PlotSelection?>? onSelectionChanged;

  /// Your own layers, drawn on top. A [LineLayer] adds a line over the bars.
  final List<PlotLayer> extraLayers;

  /// Length of the entry animation.
  final Duration animationDuration;

  /// Description for screen readers. Defaults to the names of the series.
  final String? semanticLabel;

  @override
  State<BarChart> createState() => _BarChartState();
}

class _BarChartState extends State<BarChart> with LegendToggles<BarChart, String> {
  late BoltThemeData _theme;
  late List<PlotLayer> _layers;
  late XAxisOptions _xAxis;
  late YAxisOptions _yAxis;
  Set<String> _builtHidden = const {};

  @override
  Set<String>? get givenHidden => widget.hidden;

  @override
  ValueChanged<String>? get onToggle => widget.onToggleSeries;

  @override
  void onHiddenChanged() => _rebuild();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rebuild();
  }

  @override
  void didUpdateWidget(BarChart old) {
    super.didUpdateWidget(old);
    final w = widget;
    final same =
        listEquals(old.series, w.series) &&
        listEquals(old.categories, w.categories) &&
        old.variant == w.variant &&
        old.merge == w.merge &&
        old.style == w.style &&
        old.showValues == w.showValues &&
        old.totalLabel == w.totalLabel &&
        old.emptyLabel == w.emptyLabel &&
        old.xAxis == w.xAxis &&
        old.yAxis == w.yAxis &&
        old.theme == w.theme &&
        listEquals(old.extraLayers, w.extraLayers) &&
        setEquals(_builtHidden, hidden);
    if (!same) _rebuild();
  }

  void _rebuild() {
    _theme = widget.theme ?? BoltThemeData.of(context);
    _builtHidden = {...hidden};
    final variant = widget.variant, style = widget.style, y = widget.yAxis, percent = variant == BarVariant.percent;
    _layers = [
      BarLayer(
        variant == BarVariant.grouped ? _sideBySide() : widget.series,
        hidden: _builtHidden,
        merge: widget.merge,
        percent: percent,
        maxWidth: style.maxWidth,
        minWidth: style.minWidth,
        widthShare: style.widthShare ?? (variant == BarVariant.grouped ? 0.8 : 0.6),
        radius: style.radius,
        gap: style.gap,
        showValues: widget.showValues,
        valueFormat: y.format,
        totalLabel: widget.totalLabel,
        emptyLabel: widget.emptyLabel,
      ),
      ...widget.extraLayers,
    ];
    _xAxis = widget.categories == null ? widget.xAxis : widget.xAxis.withCategories(widget.categories);
    _yAxis = percent ? y.withFormat(compactFormat(suffix: '%')) : y;
  }

  /// Gives every visible series its own slot. Colors stay with their series.
  List<BarSeries> _sideBySide() {
    var slot = 0;
    return [
      for (var i = 0; i < widget.series.length; i++)
        widget.series[i].inSlot(
          _builtHidden.contains(widget.series[i].label) ? 0 : slot++,
          widget.series[i].color ?? _theme.seriesColor(i),
        ),
    ];
  }

  String get _summary {
    final layer = _layers.first as BarLayer, xs = layer.columns.xs;
    final names = [for (final s in widget.series) s.label].join(', ');
    if (xs.isEmpty) return 'Bar chart, no data';
    String name(double x) {
      final names = widget.categories, i = x.round();
      if (names != null) return i >= 0 && i < names.length ? names[i] : '$i';
      if (!layer.columns.isTime) return defaultValueFormat(x, null);
      final date = DateTime.fromMillisecondsSinceEpoch(x.round(), isUtc: layer.columns.isUtc);
      final format = widget.xAxis.dateFormat;
      return format == null ? periodDateFormat(date, timeUnitOf(layer.spacing)) : format(date, null);
    }

    return 'Bar chart of $names, from ${name(xs.first)} to ${name(xs.last)}';
  }

  /// Height used where the parent leaves it open.
  double get _height {
    if (widget.direction == Axis.vertical) return 300;
    final side = widget.variant == BarVariant.grouped ? widget.series.length - _builtHidden.length : 1;
    return 48 + (_layers.first as BarLayer).columns.length.clamp(1, 100) * (18 + 14.0 * side.clamp(1, 12));
  }

  @override
  Widget build(BuildContext context) {
    final legend = widget.series.length < 2 ? LegendPosition.none : widget.legend;
    return LegendFrame(
      position: legend,
      height: _height,
      legend: PlotLegend(
        theme: _theme,
        hidden: hidden,
        direction: legend == LegendPosition.right ? Axis.vertical : Axis.horizontal,
        items: [
          for (var i = 0; i < widget.series.length; i++)
            LegendItem.block(
              id: widget.series[i].label,
              label: widget.series[i].label,
              color: widget.series[i].color ?? _theme.seriesColor(i),
            ),
        ],
        onToggle: toggle,
      ),
      child: CartesianPlot(
        layers: _layers,
        annotations: widget.annotations,
        xAxis: _xAxis,
        yAxis: _yAxis,
        interaction: widget.interaction,
        direction: widget.direction,
        controller: widget.controller,
        theme: _theme,
        tooltipBuilder: widget.tooltipBuilder,
        onSelectionChanged: widget.onSelectionChanged,
        animationDuration: widget.animationDuration,
        semanticLabel: widget.semanticLabel ?? _summary,
      ),
    );
  }
}
