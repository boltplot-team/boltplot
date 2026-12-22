import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../core/plot_data.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/cartesian_plot.dart';
import '../../plot/layers.dart';
import '../../plot/plot_controller.dart';
import '../../plot/plot_layer.dart';
import '../../plot/plot_legend.dart';
import '../../plot/plot_options.dart';
import '../../plot/plot_slider.dart';
import '../../plot/stack_layer.dart';
import 'line_options.dart';

/// Values over time, numbers or categories: as lines, areas or stacked areas.
///
/// ```dart
/// LineChart(
///   series: [
///     LineSeries(PlotData.dates(days, visits), label: 'Visits'),
///     LineSeries(PlotData.dates(days, orders), label: 'Orders'),
///   ],
/// )
/// ```
///
/// For planned against actual totals, see `SCurveChart`.
class LineChart extends StatefulWidget {
  /// Creates a line chart.
  const LineChart({
    super.key,
    required this.series,
    this.categories,
    this.variant = LineVariant.line,
    this.shape = LineShape.smooth,
    this.totalLabel = 'Total',
    this.annotations = const [],
    this.xAxis = const XAxisOptions(),
    this.yAxis = const YAxisOptions(),
    this.interaction = const PlotInteraction(),
    this.slider,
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
  final List<LineSeries> series;

  /// Names for x = 0, 1, 2 and so on. Use with [PlotData.values].
  final List<String>? categories;

  /// How the series are shown.
  final LineVariant variant;

  /// How points are joined.
  final LineShape shape;

  /// Name of the sum in the tooltip of a stack. Null leaves it out.
  final String? totalLabel;

  /// Marked dates, values and periods.
  final List<PlotAnnotation> annotations;

  /// Horizontal axis settings.
  final XAxisOptions xAxis;

  /// Vertical axis settings.
  final YAxisOptions yAxis;

  /// What the user can do.
  final PlotInteraction interaction;

  /// Shows a line that stays in place and can be dragged, instead of the crosshair.
  final PlotSlider? slider;

  /// Reads and changes the visible range and crosshair.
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

  /// Called when the crosshair moves to another point, and with null when it hides.
  final ValueChanged<PlotSelection?>? onSelectionChanged;

  /// Your own layers, drawn on top.
  final List<PlotLayer> extraLayers;

  /// Length of the entry animation.
  final Duration animationDuration;

  /// Description for screen readers. Defaults to the last value of each series.
  final String? semanticLabel;

  @override
  State<LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<LineChart> with LegendToggles<LineChart, String> {
  late BoltThemeData _theme;
  late List<PlotLayer> _layers;
  late XAxisOptions _xAxis;
  late YAxisOptions _yAxis;
  Set<String> _builtHidden = const {};

  bool get _isStack => widget.variant == LineVariant.stacked || widget.variant == LineVariant.percent;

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
  void didUpdateWidget(LineChart old) {
    super.didUpdateWidget(old);
    final w = widget;
    final same =
        listEquals(old.series, w.series) &&
        listEquals(old.categories, w.categories) &&
        old.variant == w.variant &&
        old.shape == w.shape &&
        old.totalLabel == w.totalLabel &&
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
    final series = widget.series, y = widget.yAxis, percent = widget.variant == LineVariant.percent;
    final isArea = widget.variant == LineVariant.area;
    _layers = [
      if (_isStack)
        StackLayer(
          series,
          hidden: _builtHidden,
          shape: widget.shape,
          percent: percent,
          valueFormat: y.format,
          totalLabel: widget.totalLabel,
        )
      else
        for (var i = 0; i < series.length; i++)
          if (!_builtHidden.contains(series[i].label))
            LineLayer(
              series[i].data,
              label: series[i].label,
              shape: widget.shape,
              fromZero: isArea,
              style: LineStyle(fillOpacity: isArea ? 0.2 : null).merge(_style(i)),
            ),
      ...widget.extraLayers,
    ];
    _xAxis = widget.categories == null ? widget.xAxis : widget.xAxis.withCategories(widget.categories);
    _yAxis = percent ? y.withFormat(compactFormat(suffix: '%'), max: y.max ?? 100) : y;
  }

  LineStyle _style(int i) => LineStyle(color: _theme.seriesColor(i)).merge(widget.series[i].lineStyle);

  String get _summary {
    final format = widget.yAxis.format ?? defaultValueFormat;
    final values = [
      for (final s in widget.series)
        if (s.data.isNotEmpty) '${s.label} ${format(s.data.ys.last, null)}',
    ];
    return values.isEmpty ? 'Line chart, no data' : 'Line chart, last values. ${values.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final legend = widget.series.length < 2 ? LegendPosition.none : widget.legend;
    return LegendFrame(
      position: legend,
      legend: PlotLegend(
        theme: _theme,
        hidden: hidden,
        direction: legend == LegendPosition.right ? Axis.vertical : Axis.horizontal,
        items: [
          for (var i = 0; i < widget.series.length; i++)
            _isStack
                ? LegendItem.block(id: widget.series[i].label, label: widget.series[i].label, color: _style(i).color!)
                : LegendItem(id: widget.series[i].label, label: widget.series[i].label, style: _style(i)),
        ],
        onToggle: toggle,
      ),
      child: CartesianPlot(
        layers: _layers,
        annotations: widget.annotations,
        xAxis: _xAxis,
        yAxis: _yAxis,
        interaction: widget.interaction,
        slider: widget.slider,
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
