import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../core/plot_data.dart';
import '../../plot/bar_layer.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/cartesian_plot.dart';
import '../../plot/layers.dart';
import '../../plot/plot_controller.dart';
import '../../plot/plot_frame.dart';
import '../../plot/plot_layer.dart';
import '../../plot/plot_legend.dart';
import '../../plot/plot_options.dart';
import '../../plot/plot_slider.dart';
import 's_curve_options.dart';

/// The series of an [SCurveChart].
enum SCurveSeries {
  /// Baseline plan.
  planned,

  /// What has happened so far.
  actual,

  /// Expected totals from now on.
  forecast,

  /// Budgeted cost of the work done.
  earned,

  /// Plan with everything as early as possible.
  early,

  /// Plan with everything as late as possible.
  late,
}

/// Planned, actual and forecast totals over time.
///
/// ```dart
/// SCurveChart(
///   planned: PlotData.dates(months, plannedCost).cumulative(),
///   actual: PlotData.dates(monthsToDate, actualCost).cumulative(),
///   variant: SCurveVariant.variance,
///   dataDate: DateTime.now(),
/// )
/// ```
///
/// All series hold running totals. Use [PlotData.cumulative] to turn amounts per
/// period into a running total.
class SCurveChart extends StatefulWidget {
  /// Creates an S-curve.
  const SCurveChart({
    super.key,
    this.planned,
    this.actual,
    this.forecast,
    this.earned,
    this.early,
    this.late,
    this.variant = SCurveVariant.line,
    this.shape = LineShape.smooth,
    this.goal = SCurveGoal.cost,
    this.style = const SCurveStyle(),
    this.labels = const SCurveLabels(),
    this.dataDate,
    this.annotations = const [],
    this.xAxis = const XAxisOptions(),
    this.yAxis = const YAxisOptions(),
    this.barAxis,
    this.barPlacement = SecondaryPlacement.panel,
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

  /// Baseline plan.
  final PlotData? planned;

  /// What has happened so far.
  final PlotData? actual;

  /// Expected totals from now on. Joined to the end of [actual].
  final PlotData? forecast;

  /// Earned value: the budgeted cost of the work done.
  final PlotData? earned;

  /// Plan with every activity as early as possible, for [SCurveVariant.envelope].
  final PlotData? early;

  /// Plan with every activity as late as possible, for [SCurveVariant.envelope].
  final PlotData? late;

  /// How the data is shown.
  final SCurveVariant variant;

  /// How points are joined.
  final LineShape shape;

  /// Whether being above plan is good or bad.
  final SCurveGoal goal;

  /// Colors, widths and dashes.
  final SCurveStyle style;

  /// Series names and other text.
  final SCurveLabels labels;

  /// Draws a line at this date.
  final DateTime? dataDate;

  /// Milestones, budget lines and shaded periods.
  final List<PlotAnnotation> annotations;

  /// Horizontal axis settings.
  final XAxisOptions xAxis;

  /// Vertical axis settings.
  final YAxisOptions yAxis;

  /// Axis of the period bars. Defaults to the number format of [yAxis].
  final YAxisOptions? barAxis;

  /// Whether period bars get their own panel or share the main one.
  final SecondaryPlacement barPlacement;

  /// What the user can do.
  final PlotInteraction interaction;

  /// Shows a line that stays in place and can be dragged, instead of the crosshair.
  ///
  /// It starts at [dataDate], or else at the end of [actual].
  final PlotSlider? slider;

  /// Reads and changes the visible range and crosshair.
  final PlotController? controller;

  /// Colors and text. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Where the legend goes.
  final LegendPosition legend;

  /// Hidden series. Leave null to let the chart keep track.
  final Set<SCurveSeries>? hidden;

  /// Called when a legend entry is tapped.
  final ValueChanged<SCurveSeries>? onToggleSeries;

  /// Replaces the built-in tooltip with a widget.
  final PlotTooltipBuilder? tooltipBuilder;

  /// Called when the crosshair moves to another point, and with null when it hides.
  final ValueChanged<PlotSelection?>? onSelectionChanged;

  /// Your own layers, drawn on top.
  final List<PlotLayer> extraLayers;

  /// Length of the entry animation.
  final Duration animationDuration;

  /// Description for screen readers. Defaults to the final value of each series.
  final String? semanticLabel;

  @override
  State<SCurveChart> createState() => _SCurveChartState();
}

class _SCurveChartState extends State<SCurveChart> with LegendToggles<SCurveChart, SCurveSeries> {
  late BoltThemeData _theme;
  late SCurveStyle _style;
  late List<PlotLayer> _layers;
  late List<PlotAnnotation> _annotations;
  PlotSlider? _slider;
  Set<SCurveSeries> _builtHidden = const {};
  PlotData? _joinedForecast;

  @override
  Set<SCurveSeries>? get givenHidden => widget.hidden;

  @override
  ValueChanged<SCurveSeries>? get onToggle => widget.onToggleSeries;

  @override
  void onHiddenChanged() => _rebuild();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _joinForecast();
    _rebuild();
  }

  @override
  void didUpdateWidget(SCurveChart old) {
    super.didUpdateWidget(old);
    final w = widget;
    if (!identical(old.forecast, w.forecast) || !identical(old.actual, w.actual)) _joinForecast();
    final same =
        identical(old.planned, w.planned) &&
        identical(old.actual, w.actual) &&
        identical(old.forecast, w.forecast) &&
        identical(old.earned, w.earned) &&
        identical(old.early, w.early) &&
        identical(old.late, w.late) &&
        old.variant == w.variant &&
        old.shape == w.shape &&
        old.goal == w.goal &&
        old.barPlacement == w.barPlacement &&
        old.style == w.style &&
        old.labels == w.labels &&
        old.dataDate == w.dataDate &&
        old.slider == w.slider &&
        old.theme == w.theme &&
        old.interaction.crosshair == w.interaction.crosshair &&
        listEquals(old.annotations, w.annotations) &&
        listEquals(old.extraLayers, w.extraLayers) &&
        setEquals(_builtHidden, hidden);
    if (!same) _rebuild();
  }

  /// Starts the forecast where actual ends, so there is no gap between them.
  void _joinForecast() {
    final forecast = widget.forecast, actual = widget.actual;
    final gap =
        forecast != null &&
        actual != null &&
        forecast.isNotEmpty &&
        actual.isNotEmpty &&
        forecast.xs.first > actual.xs.last;
    _joinedForecast = gap ? forecast.startingAt(actual.xs.last, actual.ys.last) : forecast;
  }

  PlotData? _data(SCurveSeries series) => switch (series) {
    SCurveSeries.planned => widget.planned,
    SCurveSeries.actual => widget.actual,
    SCurveSeries.forecast => _joinedForecast,
    SCurveSeries.earned => widget.earned,
    SCurveSeries.early => widget.early,
    SCurveSeries.late => widget.late,
  };

  LineStyle _line(SCurveSeries series) => switch (series) {
    SCurveSeries.planned => _style.planned!,
    SCurveSeries.actual => _style.actual!,
    SCurveSeries.forecast => _style.forecast!,
    SCurveSeries.earned => _style.earned!,
    SCurveSeries.early => _style.early!,
    SCurveSeries.late => _style.late!,
  };

  String _label(SCurveSeries series) => switch (series) {
    SCurveSeries.planned => widget.labels.planned,
    SCurveSeries.actual => widget.labels.actual,
    SCurveSeries.forecast => widget.labels.forecast,
    SCurveSeries.earned => widget.labels.earned,
    SCurveSeries.early => widget.labels.early,
    SCurveSeries.late => widget.labels.late,
  };

  /// Series this variant can show, whether or not they are hidden.
  Iterable<SCurveSeries> get _available => SCurveSeries.values.where((s) {
    final edge = s == SCurveSeries.early || s == SCurveSeries.late;
    return (_data(s)?.isNotEmpty ?? false) && (!edge || widget.variant == SCurveVariant.envelope);
  });

  void _rebuild() {
    _theme = widget.theme ?? BoltThemeData.of(context);
    _style = widget.style.resolve(_theme);
    _builtHidden = {...hidden};
    final variant = widget.variant, shape = widget.shape, labels = widget.labels;
    PlotData? shown(SCurveSeries s) => _available.contains(s) && !_builtHidden.contains(s) ? _data(s) : null;

    final planned = shown(SCurveSeries.planned), actual = shown(SCurveSeries.actual);
    final forecast = shown(SCurveSeries.forecast);
    final early = shown(SCurveSeries.early), late = shown(SCurveSeries.late);
    final higherIsGood = widget.goal == SCurveGoal.progress;

    // Bars behind the lines are faded, or lines of the same color would vanish.
    final barOpacity = widget.barPlacement == SecondaryPlacement.overlay ? 0.35 : 1.0;
    Color barColor(LineStyle style, [double opacity = 1]) =>
        style.color!.withValues(alpha: style.color!.a * barOpacity * opacity);

    // Drawn back to front, so actual ends up on top.
    const order = [
      SCurveSeries.early, SCurveSeries.late, SCurveSeries.planned, //
      SCurveSeries.earned, SCurveSeries.forecast, SCurveSeries.actual,
    ];
    final lines = {
      for (final s in order)
        if (shown(s) case final data?)
          s: LineLayer(
            data,
            label: _label(s),
            shape: shape,
            continues: s == SCurveSeries.forecast && !identical(data, widget.forecast),
            style: variant == SCurveVariant.area && s != SCurveSeries.forecast
                ? const LineStyle(fillOpacity: 0.2).merge(_line(s))
                : _line(s),
          ),
    };

    _layers = [
      if (variant == SCurveVariant.combo)
        BarLayer(axis: PlotAxis.secondary, maxWidth: _style.barWidth, [
          if (planned != null)
            BarSeries.fromTotal(
              planned,
              label: '${labels.planned} ${labels.perPeriod}',
              color: barColor(_style.planned!),
            ),
          if (actual != null)
            BarSeries.fromTotal(
              actual,
              label: '${labels.actual} ${labels.perPeriod}',
              color: barColor(_style.actual!),
              slot: 1,
            ),
          if (forecast != null)
            BarSeries.fromTotal(
              forecast,
              label: '${labels.forecast} ${labels.perPeriod}',
              color: barColor(_style.forecast!, 0.45),
              slot: 1,
              opening: identical(forecast, widget.forecast) ? 0 : forecast.ys.first,
            ),
        ]),
      if (early != null && late != null)
        BandLayer(
          early,
          late,
          color: _style.planned!.color!.withValues(alpha: _style.envelopeOpacity),
          shape: shape,
        ),
      ...lines.values,
      if (planned != null && actual != null)
        VarianceLayer(
          planned,
          actual,
          label: labels.variance,
          above: higherIsGood ? _style.favourable! : _style.adverse!,
          below: higherIsGood ? _style.adverse! : _style.favourable!,
          opacity: variant == SCurveVariant.variance ? _style.varianceOpacity : 0,
          shape: shape,
        ),
      ...widget.extraLayers,
    ];
    final dataDate = widget.dataDate, slider = widget.slider, done = widget.actual;
    _slider = slider == null || slider.start != null
        ? slider
        : PlotSlider(
            start:
                dataDate?.millisecondsSinceEpoch.toDouble() ?? (done != null && done.isNotEmpty ? done.xs.last : null),
            startLabel: slider.startLabel ?? (dataDate == null ? null : labels.today),
            label: slider.label,
            color: slider.color,
            width: slider.width,
            showValues: slider.showValues,
          );
    // The slider marks the data date itself when it starts there.
    final marked =
        _slider != null && _slider!.start == dataDate?.millisecondsSinceEpoch && widget.interaction.crosshair;
    _annotations = [
      if (dataDate != null && !marked) XMarker.date(dataDate, label: labels.today),
      ...widget.annotations,
    ];
  }

  String get _summary {
    final format = widget.yAxis.format ?? defaultValueFormat;
    final totals = [for (final s in _available) '${_label(s)} ${format(_data(s)!.ys.last, null)}'];
    return 'S-curve. ${totals.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final plot = CartesianPlot(
      layers: _layers,
      annotations: _annotations,
      xAxis: widget.xAxis,
      yAxis: widget.yAxis,
      secondaryAxis: widget.barAxis ?? YAxisOptions(format: widget.yAxis.format, labelSpacing: 32),
      secondaryPlacement: widget.barPlacement,
      secondaryFraction: widget.barPlacement == SecondaryPlacement.panel ? 0.28 : 0.45,
      interaction: widget.interaction,
      slider: _slider,
      controller: widget.controller,
      theme: _theme,
      tooltipBuilder: widget.tooltipBuilder,
      onSelectionChanged: widget.onSelectionChanged,
      animationDuration: widget.animationDuration,
      semanticLabel: widget.semanticLabel ?? _summary,
    );
    return LegendFrame(
      position: widget.legend,
      legend: PlotLegend(
        theme: _theme,
        hidden: hidden,
        direction: widget.legend == LegendPosition.right ? Axis.vertical : Axis.horizontal,
        items: [for (final s in _available) LegendItem(id: s, label: _label(s), style: _line(s))],
        onToggle: toggle,
      ),
      child: plot,
    );
  }
}
