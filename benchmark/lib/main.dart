import 'dart:math';
import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:fl_chart/fl_chart.dart' as fl;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Draws the same chart with each library and prints the time per frame.
///
/// Prints one `BENCH` line per case, then `BENCH done`. Shows lines, or another
/// chart with `?suite=` and `bars`, `rows`, `donut`, `areas` or `small`.
void main() => runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(body: Benchmark())));

const _frames = 60;
const _onlyBoltplot = bool.fromEnvironment('ONLY_BOLTPLOT');

class Benchmark extends StatefulWidget {
  const Benchmark({super.key});

  @override
  State<Benchmark> createState() => _BenchmarkState();
}

class _BenchmarkState extends State<Benchmark> {
  final _timings = <FrameTiming>[];
  Widget _chart = const SizedBox();

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    switch (Uri.base.queryParameters['suite']) {
      case 'bars':
        await _bars(Axis.vertical, const [28, 365, 3650, 36500]);
      case 'rows':
        await _bars(Axis.horizontal, const [28, 365, 3650]);
      case 'areas':
        await _areas();
      case 'small':
        await _small();
      case 'donut':
        await _donut();
      default:
        await _lines();
    }
    // ignore: avoid_print
    print('BENCH done');
  }

  Future<void> _lines() async {
    // The first round warms up shaders and fonts and is not reported.
    for (final (n, report) in [(1000, false), (1000, true), (10000, true), (100000, true), (1000000, true)]) {
      final random = Random(1);
      var y = 0.0;
      final ys = [for (var i = 0; i < n; i++) y += random.nextDouble() - 0.45];
      final xs = [for (var i = 0; i < n; i++) i.toDouble()];
      await _boltplot(n, xs, ys, report);
      // Takes seconds per frame beyond this size.
      if (n <= 100000 && !_onlyBoltplot) await _flChart(n, xs, ys, report);
    }
  }

  static const _colors = [Colors.blue, Colors.orange, Colors.teal, Colors.amber, Colors.pink];

  /// Five stacked series: moves the tooltip, then changes the last value every frame.
  Future<void> _bars(Axis direction, List<int> sizes) async {
    final name = direction == Axis.vertical ? 'bars' : 'rows';
    for (final (n, report) in [(sizes.first, false), for (final n in sizes) (n, true)]) {
      final random = Random(1);
      final ys = [
        for (var s = 0; s < 5; s++) Float64List.fromList([for (var i = 0; i < n; i++) 8.0 + random.nextInt(16)]),
      ];
      await _boltplotBars(name, direction, n, ys, report);
      if (n <= 3650 && !_onlyBoltplot) await _flBars(name, direction, n, ys, report);
    }
  }

  Future<void> _boltplotBars(String name, Axis direction, int n, List<Float64List> ys, bool report) async {
    final controller = PlotController(), key = GlobalKey();
    void show(List<PlotData> data) => setState(
      () => _chart = BarChart(
        key: key,
        direction: direction,
        series: [for (var s = 0; s < 5; s++) BarSeries(data[s], label: 'S$s', color: _colors[s])],
        legend: LegendPosition.none,
        controller: controller,
        animationDuration: Duration.zero,
      ),
    );
    show([for (final y in ys) PlotData.values(y)]);
    await _settle();
    await _measure('boltplot', '$name-hover', n, report, (i) => controller.cursor.value = n * (0.2 + 0.01 * i));
    controller.clearSelection();
    await _measure('boltplot', '$name-update', n, report, (i) {
      show([for (final y in ys) PlotData.values(Float64List.fromList(y)..last = 8.0 + i % 16)]);
    });
    setState(() => _chart = const SizedBox());
    await _settle();
    controller.dispose();
  }

  Future<void> _flBars(String name, Axis direction, int n, List<Float64List> ys, bool report) async {
    final key = GlobalKey();
    fl.BarChartGroupData group(int i, {double? last, bool touched = false}) {
      var from = 0.0;
      final items = <fl.BarChartRodStackItem>[];
      for (var s = 0; s < 5; s++) {
        final to = from + (last ?? ys[s][i]);
        items.add(fl.BarChartRodStackItem(from, to, _colors[s]));
        from = to;
      }
      return fl.BarChartGroupData(
        x: i,
        barRods: [fl.BarChartRodData(toY: from, width: max(1, 900 / n * 0.6), rodStackItems: items)],
        showingTooltipIndicators: touched ? const [0] : const [],
      );
    }

    void show(List<fl.BarChartGroupData> groups) => setState(
      () => _chart = fl.BarChart(
        key: key,
        duration: Duration.zero,
        fl.BarChartData(
          maxY: 120,
          rotationQuarterTurns: direction == Axis.vertical ? 0 : 1,
          barGroups: groups,
          // One label per bar is its default, and would be unfair to it.
          titlesData: fl.FlTitlesData(
            bottomTitles: fl.AxisTitles(sideTitles: fl.SideTitles(showTitles: n < 50)),
            topTitles: const fl.AxisTitles(),
            rightTitles: const fl.AxisTitles(),
          ),
        ),
      ),
    );
    final groups = [for (var i = 0; i < n; i++) group(i)];
    show(groups);
    await _settle();
    await _measure('fl_chart', '$name-hover', n, report, (i) {
      final at = (n * (0.2 + 0.01 * i)).toInt();
      show([...groups]..[at] = group(at, touched: true));
    });
    await _measure('fl_chart', '$name-update', n, report, (i) {
      show([...groups]..[n - 1] = group(n - 1, last: 8.0 + i % 16));
    });
    setState(() => _chart = const SizedBox());
    await _settle();
  }

  /// Five stacked areas: pans, then moves the tooltip.
  Future<void> _areas() async {
    for (final (n, report) in [(365, false), (365, true), (10000, true), (100000, true), (1000000, true)]) {
      final random = Random(1), xs = Float64List.fromList([for (var i = 0; i < n; i++) i.toDouble()]);
      final ys = [
        for (var s = 0; s < 5; s++) Float64List.fromList([for (var i = 0; i < n; i++) 10 + random.nextDouble() * 4]),
      ];
      await _boltplotAreas(n, xs, ys, report);
      if (n <= 10000 && !_onlyBoltplot) await _flAreas(n, xs, ys, report);
    }
  }

  Future<void> _boltplotAreas(int n, Float64List xs, List<Float64List> ys, bool report) async {
    final controller = PlotController();
    setState(
      () => _chart = LineChart(
        key: UniqueKey(),
        series: [for (var s = 0; s < 5; s++) LineSeries(PlotData(xs, ys[s]), label: 'S$s', color: _colors[s])],
        variant: LineVariant.stacked,
        shape: LineShape.straight,
        legend: LegendPosition.none,
        controller: controller,
        animationDuration: Duration.zero,
      ),
    );
    await _settle();
    await _measure('boltplot', 'areas-pan', n, report, (i) {
      controller.showRange(n * 0.001 * i, n * (0.5 + 0.001 * i), animate: false);
    });
    controller.reset(animate: false);
    await _settle();
    await _measure('boltplot', 'areas-hover', n, report, (i) => controller.cursor.value = n * (0.2 + 0.01 * i));
    setState(() => _chart = const SizedBox());
    await _settle();
    controller.dispose();
  }

  Future<void> _flAreas(int n, Float64List xs, List<Float64List> ys, bool report) async {
    final key = GlobalKey(), totals = Float64List(n);
    final edges = [
      for (final y in ys) [for (var i = 0; i < n; i++) fl.FlSpot(xs[i], totals[i] += y[i])],
    ];
    var from = 0.0, to = n - 1.0;
    int? touched;
    void show() {
      final bars = [
        for (var s = 4; s >= 0; s--)
          fl.LineChartBarData(
            spots: edges[s],
            color: _colors[s],
            dotData: const fl.FlDotData(show: false),
            belowBarData: fl.BarAreaData(show: true, color: _colors[s]),
          ),
      ];
      final at = touched;
      setState(
        () => _chart = fl.LineChart(
          key: key,
          duration: Duration.zero,
          fl.LineChartData(
            minX: from,
            maxX: to,
            minY: 0,
            maxY: 80,
            clipData: const fl.FlClipData.all(),
            lineBarsData: bars,
            showingTooltipIndicators: [
              if (at != null)
                fl.ShowingTooltipIndicators([
                  for (var b = 0; b < 5; b++) fl.LineBarSpot(bars[b], b, bars[b].spots[at]),
                ]),
            ],
          ),
        ),
      );
    }

    show();
    await _settle();
    await _measure('fl_chart', 'areas-pan', n, report, (i) {
      from = n * 0.001 * i;
      to = n * (0.5 + 0.001 * i);
      show();
    });
    (from, to) = (0, n - 1);
    show();
    await _settle();
    await _measure('fl_chart', 'areas-hover', n, report, (i) {
      touched = (n * (0.2 + 0.01 * i)).toInt();
      show();
    });
    setState(() => _chart = const SizedBox());
    await _settle();
  }

  /// Many small charts that all get a new value every frame.
  Future<void> _small() async {
    const n = 100, points = 30;
    final random = Random(1), values = [for (var i = 0; i < n + points + _frames; i++) 5 + random.nextDouble() * 10];
    Widget grid(Widget Function(int i) chart) => Wrap(
      children: [
        for (var i = 0; i < n; i++)
          Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(width: 82, height: 36, child: chart(i)),
          ),
      ],
    );
    Widget spark(int i, int frame) => Sparkline(values.sublist(i + frame, i + frame + points), showLast: false);
    Widget flSpark(int i, int frame) => fl.LineChart(
      duration: Duration.zero,
      fl.LineChartData(
        titlesData: const fl.FlTitlesData(show: false),
        gridData: const fl.FlGridData(show: false),
        borderData: fl.FlBorderData(show: false),
        lineTouchData: const fl.LineTouchData(enabled: false),
        lineBarsData: [
          fl.LineChartBarData(
            spots: [for (var p = 0; p < points; p++) fl.FlSpot(p.toDouble(), values[i + frame + p])],
            dotData: const fl.FlDotData(show: false),
            barWidth: 1.5,
          ),
        ],
      ),
    );
    Widget gauge(int i, int frame) => GaugeChart(
      value: values[i + frame] / 15,
      center: const SizedBox(),
      style: const GaugeStyle(isRounded: false),
      animationDuration: Duration.zero,
    );
    Widget flGauge(int i, int frame) {
      final share = values[i + frame] / 15;
      return fl.PieChart(
        duration: Duration.zero,
        fl.PieChartData(
          centerSpaceRadius: 13,
          sectionsSpace: 0,
          startDegreeOffset: -90,
          pieTouchData: fl.PieTouchData(enabled: false),
          sections: [
            fl.PieChartSectionData(value: share, color: Colors.blue, radius: 3, showTitle: false),
            fl.PieChartSectionData(value: 1 - share, color: Colors.black12, radius: 3, showTitle: false),
          ],
        ),
      );
    }

    for (final report in [false, true]) {
      for (final (library, name, chart) in [
        ('boltplot', 'sparklines', spark),
        ('fl_chart', 'sparklines', flSpark),
        ('boltplot', 'gauges', gauge),
        ('fl_chart', 'gauges', flGauge),
      ]) {
        setState(() => _chart = grid((i) => chart(i, 0)));
        await _settle();
        await _measure(library, name, n, report, (frame) => setState(() => _chart = grid((i) => chart(i, frame))));
        setState(() => _chart = const SizedBox());
        await _settle();
      }
    }
  }

  /// Highlights another slice every tenth frame.
  Future<void> _donut() async {
    for (final report in [false, true]) {
      const n = 8;
      final selected = ValueNotifier<int?>(null);
      setState(
        () => _chart = DonutChart(
          slices: [for (var i = 0; i < n; i++) DonutSlice(10.0 + i, label: 'S$i')],
          legend: LegendPosition.none,
          selected: selected,
          animationDuration: const Duration(milliseconds: 1),
        ),
      );
      await _settle();
      await _measure('boltplot', 'donut-hover', n, report, (i) => selected.value = i ~/ 10);
      final key = GlobalKey();
      void show(int? touched) => setState(
        () => _chart = fl.PieChart(
          key: key,
          duration: const Duration(milliseconds: 160),
          fl.PieChartData(
            centerSpaceRadius: 160,
            sections: [
              for (var i = 0; i < n; i++)
                fl.PieChartSectionData(
                  value: 10.0 + i,
                  color: Colors.primaries[i],
                  radius: i == touched ? 60 : 55,
                  showTitle: false,
                ),
            ],
          ),
        ),
      );
      show(null);
      await _settle();
      await _measure('fl_chart', 'donut-hover', n, report, (i) => i % 10 == 0 ? show(i ~/ 10) : null);
      setState(() => _chart = const SizedBox());
      await _settle();
      selected.dispose();
    }
  }

  Future<void> _boltplot(int n, List<double> xs, List<double> ys, bool report) async {
    final data = PlotData.numbers(xs, ys), controller = PlotController();
    final layers = [LineLayer(data, label: 'a', shape: LineShape.straight)];
    setState(
      () => _chart = CartesianPlot(
        key: UniqueKey(),
        layers: layers,
        controller: controller,
        animationDuration: Duration.zero,
      ),
    );
    await _settle();
    await _measure(
      'boltplot',
      'pan',
      n,
      report,
      (i) => controller.showRange(n * 0.001 * i, n * (0.5 + 0.001 * i), animate: false),
    );
    controller.reset(animate: false);
    await _settle();
    await _measure('boltplot', 'hover', n, report, (i) => controller.cursor.value = n * (0.2 + 0.01 * i));
    setState(() => _chart = const SizedBox());
    await _settle();
    controller.dispose();
  }

  Future<void> _flChart(int n, List<double> xs, List<double> ys, bool report) async {
    final spots = [for (var i = 0; i < n; i++) fl.FlSpot(xs[i], ys[i])];
    final lo = ys.reduce(min), hi = ys.reduce(max), line = GlobalKey();
    var from = 0.0, to = n - 1.0;
    int? touched;
    Widget build() {
      final bar = fl.LineChartBarData(spots: spots, dotData: const fl.FlDotData(show: false), barWidth: 2);
      final at = touched;
      return fl.LineChart(
        key: line,
        duration: Duration.zero,
        fl.LineChartData(
          minX: from,
          maxX: to,
          minY: lo,
          maxY: hi,
          clipData: const fl.FlClipData.all(),
          lineBarsData: [bar],
          showingTooltipIndicators: [
            if (at != null) fl.ShowingTooltipIndicators([fl.LineBarSpot(bar, 0, spots[at])]),
          ],
        ),
      );
    }

    setState(() => _chart = build());
    await _settle();
    await _measure('fl_chart', 'pan', n, report, (i) {
      from = n * 0.001 * i;
      to = n * (0.5 + 0.001 * i);
      setState(() => _chart = build());
    });
    from = 0;
    to = n - 1;
    setState(() => _chart = build());
    await _settle();
    await _measure('fl_chart', 'hover', n, report, (i) {
      touched = (n * (0.2 + 0.01 * i)).toInt();
      setState(() => _chart = build());
    });
    setState(() => _chart = const SizedBox());
    await _settle();
  }

  Future<void> _settle() async {
    for (var i = 0; i < 3; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  /// Runs [step] once per frame, for at most a few seconds.
  Future<void> _measure(String library, String action, int n, bool report, void Function(int i) step) async {
    _timings.clear();
    final clock = Stopwatch()..start();
    for (var i = 0; i < _frames && clock.elapsedMilliseconds < 4000; i++) {
      step(i);
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    final times = [for (final t in _timings) (t.buildDuration + t.rasterDuration).inMicroseconds / 1000]..sort();
    if (!report || times.isEmpty) return;
    String ms(double q) => times[((times.length - 1) * q).round()].toStringAsFixed(2);
    // ignore: avoid_print
    print('BENCH $library $action n=$n median=${ms(0.5)}ms p90=${ms(0.9)}ms frames=${times.length}');
  }

  @override
  Widget build(BuildContext context) => Center(child: SizedBox(width: 900, height: 450, child: _chart));
}
