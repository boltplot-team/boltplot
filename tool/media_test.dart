import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recorder.dart';
import 'sample_data.dart';
import 'scenes.dart';

/// Records the animations and images of the README. Run it with `tool/record.sh`.
void main() {
  final out = Platform.environment['OUT'] ?? 'build/media';
  const card = Size(640, 400);
  final short = compactFormat(prefix: r'$');
  // Tooltips show whole dollars.
  String money(double value, double? detail) => detail == null && value.abs() >= 1000
      ? '\$${defaultValueFormat(value.roundToDouble(), null)}'
      : short(value, detail);

  setUpAll(() async {
    Directory(out).createSync(recursive: true);
    await Recorder.loadFonts();
  });

  void scene(String name, Size size, Future<void> Function(Recorder r) play, {double ratio = 1.5}) {
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      await play(Recorder(tester, size, ratio: ratio));
      await tester.pumpWidget(const SizedBox());
      debugDisableShadows = true;
      tester.view.reset();
    });
  }

  Rect plot(WidgetTester tester) => tester.getRect(find.byType(CartesianPlot).first);

  scene('line', card, (r) async {
    final sales = SampleSales(90);
    Future<void> show(LineVariant variant, {bool reveal = true}) => r.show(
      SceneCard(
        title: 'Orders by channel',
        code: 'LineVariant.${variant.name}',
        child: LineChart(
          key: ValueKey(variant),
          series: [for (final MapEntry(:key, :value) in sales.channels.entries) LineSeries(value, label: key)],
          variant: variant,
          animationDuration: reveal ? const Duration(milliseconds: 700) : Duration.zero,
        ),
      ),
    );
    await show(LineVariant.line, reveal: false);
    await r.tester.pump();
    final area = plot(r.tester);
    Offset at(double x, double y) => Offset(area.left + area.width * x, area.top + area.height * y);
    await r.start('$out/line');
    await r.run(0.3, to: at(0.2, 0.7));
    await r.run(1.4, to: at(0.62, 0.45));
    for (final (variant, x) in [
      (LineVariant.area, 0.35),
      (LineVariant.stacked, 0.72),
      (LineVariant.percent, 0.3),
      (LineVariant.line, 0.2),
    ]) {
      await show(variant);
      await r.run(0.8);
      await r.run(variant == LineVariant.line ? 0.5 : 1.1, to: at(x, variant == LineVariant.line ? 0.7 : 0.5));
    }
    await r.stop();
  });

  scene('bars', card, (r) async {
    final crew = SampleManpower.daily(14);
    Future<void> show(BarVariant variant, {bool reveal = true}) => r.show(
      SceneCard(
        title: 'Crew on site',
        code: 'BarVariant.${variant.name}',
        child: BarChart(
          key: ValueKey(variant),
          series: [for (final MapEntry(:key, :value) in crew.roles.entries.take(4)) BarSeries(value, label: key)],
          variant: variant,
          emptyLabel: 'Off',
          annotations: [XMarker.date(DateTime(2026, 12, 17), label: 'Today')],
          animationDuration: reveal ? const Duration(milliseconds: 700) : Duration.zero,
        ),
      ),
    );
    await show(BarVariant.stacked, reveal: false);
    await r.tester.pump();
    final area = plot(r.tester);
    Offset at(double x, double y) => Offset(area.left + area.width * x, area.top + area.height * y);
    await r.start('$out/bars');
    await r.run(0.3, to: at(0.25, 0.6));
    await r.run(1.6, to: at(0.66, 0.5));
    for (final (variant, x) in [(BarVariant.grouped, 0.3), (BarVariant.percent, 0.8), (BarVariant.stacked, 0.25)]) {
      await show(variant);
      await r.run(0.8);
      await r.run(1.3, to: at(x, 0.6));
    }
    await r.stop();
  });

  scene('ranking', card, ratio: 1.2, (r) async {
    final suppliers = SampleSuppliers(200), controller = PlotController();
    await r.show(
      SceneCard(
        title: 'Spend by supplier',
        subtitle: '200 rows',
        code: 'direction: Axis.horizontal',
        child: BarChart(
          direction: Axis.horizontal,
          categories: suppliers.names,
          series: [
            BarSeries(suppliers.paid, label: 'Paid'),
            BarSeries(suppliers.open, label: 'Open'),
          ],
          showValues: true,
          yAxis: YAxisOptions(format: money),
          controller: controller,
          animationDuration: Duration.zero,
        ),
      ),
    );
    controller.showRange(-0.5, 8.5, animate: false);
    await r.tester.pump();
    final area = plot(r.tester);
    Offset at(double x, double y) => Offset(area.left + area.width * x, area.top + area.height * y);
    await r.start('$out/ranking');
    await r.run(0.4, to: at(0.5, 0.2));
    await r.run(1.2, to: at(0.55, 0.7));
    for (final way in [1, -1]) {
      await r.run(1.7, each: (t) => r.scroll(Offset(0, way * 22 * sin(pi * t))));
      await r.run(0.5);
    }
    await r.run(0.7, to: at(0.5, 0.2));
    await r.stop();
    controller.dispose();
  });

  scene('s_curve', card, (r) async {
    final p = SampleProject.monthly();
    Future<void> show(SCurveVariant variant, {bool reveal = true}) => r.show(
      SceneCard(
        title: 'Tower A, cost to date',
        code: 'SCurveVariant.${variant.name}',
        child: SCurveChart(
          key: ValueKey(variant),
          planned: p.planned,
          actual: p.actual,
          forecast: p.forecast,
          earned: variant == SCurveVariant.line ? p.earned : null,
          early: p.early,
          late: p.late,
          variant: variant,
          dataDate: p.dataDate,
          yAxis: YAxisOptions(format: money),
          slider: const PlotSlider(),
          animationDuration: reveal ? const Duration(milliseconds: 700) : Duration.zero,
        ),
      ),
    );
    await show(SCurveVariant.line, reveal: false);
    await r.tester.pumpAndSettle();
    final area = plot(r.tester), slider = find.byIcon(Icons.unfold_more);
    expect(slider, findsNothing);
    // 14 of 24 months, inside the part of the chart right of its axis.
    Offset at(double month, double y) =>
        Offset(area.left + 40 + (area.width - 48) * month / 24, area.top + area.height * y);
    await r.start('$out/s_curve');
    await r.run(0.5, to: at(14, 0.62));
    await r.press();
    await r.run(1.3, to: at(7, 0.62));
    await r.run(1.7, to: at(19, 0.62));
    await r.run(1.0, to: at(14, 0.62));
    await r.release();
    await r.run(0.5);
    for (final variant in [SCurveVariant.variance, SCurveVariant.combo, SCurveVariant.envelope, SCurveVariant.line]) {
      await show(variant);
      await r.run(variant == SCurveVariant.line ? 1.1 : 1.7);
    }
    await r.stop();
  });

  scene('donut', card, (r) async {
    Future<void> show(DonutVariant variant, List<double> values) => r.show(
      SceneCard(
        title: 'Activities',
        code: 'DonutVariant.${variant.name}',
        child: DonutChart(
          slices: [
            for (final (i, name) in ['Completed', 'In progress', 'In review', 'Not started'].indexed)
              DonutSlice(values[i], label: name),
          ],
          totalLabel: 'Activities',
          variant: variant,
        ),
      ),
    );
    const first = [98.0, 52.0, 34.0, 66.0], second = [142.0, 38.0, 21.0, 49.0];
    await show(DonutVariant.donut, first);
    await r.tester.pumpAndSettle();
    final box = r.tester.getRect(find.byType(DonutChart));
    final painted = r.tester
        .widgetList(find.descendant(of: find.byType(DonutChart), matching: find.byType(CustomPaint)))
        .length;
    expect(painted, greaterThan(0));
    final legend = r.tester.getRect(find.text('Completed')),
        center = Offset((box.left + legend.left - 20) / 2, box.center.dy);
    Offset on(double turn, [double radius = 118]) => center + Offset.fromDirection(-pi / 2 + turn * 2 * pi, radius);
    await r.start('$out/donut');
    await r.run(0.5, to: on(0.2));
    for (final turn in [0.5, 0.67, 0.85]) {
      await r.run(0.55, to: on(turn));
    }
    await show(DonutVariant.donut, second);
    await r.run(1.1);
    final entry = r.tester.getCenter(find.text('Not started'));
    await r.run(0.7, to: entry);
    await r.click();
    await r.run(1.1);
    await r.click();
    await r.run(0.9);
    await show(DonutVariant.half, second);
    await r.run(1.3, to: center + const Offset(0, 170));
    await show(DonutVariant.pie, second);
    await r.run(1.2);
    await show(DonutVariant.donut, first);
    await r.run(1.1);
    await r.stop();
  });

  scene('gauge', const Size(640, 300), (r) async {
    Future<void> show(double a, double b, double c) => r.show(
      SceneCard(
        title: 'Plant status',
        code: 'GaugeChart',
        child: Row(
          children: [
            Expanded(
              child: GaugeChart(value: a, label: 'Complete'),
            ),
            const SizedBox(width: 28),
            Expanded(
              child: GaugeChart(
                value: b,
                max: 160,
                target: 120,
                variant: GaugeVariant.arc,
                label: 'Target 120 t',
                format: compactFormat(suffix: ' t'),
              ),
            ),
            const SizedBox(width: 28),
            Expanded(
              child: GaugeChart(
                value: c,
                variant: GaugeVariant.half,
                label: 'Load',
                zones: const [
                  GaugeZone(0.7, color: Color(0xFF0AAC23), label: 'normal'),
                  GaugeZone(0.9, color: Color(0xFFF2A600), label: 'watch'),
                  GaugeZone(1, color: Color(0xFFDC3C3D), label: 'too high'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    await show(0.64, 92, 0.48);
    await r.tester.pumpAndSettle();
    await r.start('$out/gauge');
    await r.run(0.7);
    for (final (a, b, c) in [(0.78, 118.0, 0.82), (0.93, 141.0, 0.95), (0.35, 57.0, 0.61), (0.64, 92.0, 0.48)]) {
      await show(a, b, c);
      await r.run(1.4);
    }
    await r.stop();
  });

  scene('sparkline', const Size(640, 300), (r) async {
    final random = Random(6);
    const names = ['Requests', 'Latency', 'Errors', 'Revenue'];
    // A loop of values, so that the end of the recording meets its start.
    final feeds = [
      for (var i = 0; i < 4; i++)
        () {
          final a = 0.6 + random.nextDouble(), b = random.nextDouble() * 6;
          final jitter = [for (var k = 0; k < 60; k++) random.nextDouble() * 5];
          return [
            for (var k = 0; k < 60; k++)
              20 + 7 * sin(2 * pi * k / 60 * 2 + b) + 4 * a * sin(2 * pi * k / 60 * 5) + jitter[k],
          ];
        }(),
    ];
    Future<void> show(int shift) => r.show(
      SceneCard(
        title: 'Live services',
        code: 'Sparkline',
        child: Column(
          children: [
            for (final (i, name) in names.indexed)
              Expanded(
                child: Row(
                  children: [
                    SizedBox(width: 84, child: Text(name, style: const TextStyle(fontSize: 13))),
                    for (final variant in SparklineVariant.values)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 24, top: 9, bottom: 9),
                          child: Sparkline(
                            [for (var k = 0; k < 28; k++) feeds[i][(k + shift) % 60]],
                            variant: variant,
                            min: variant == SparklineVariant.bar ? 0 : 6,
                            max: 38,
                            shape: LineShape.smooth,
                            color: BoltThemeData.light.palette[i],
                          ),
                        ),
                      ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        feeds[i][(27 + shift) % 60].toStringAsFixed(1),
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    await show(0);
    await r.tester.pumpAndSettle();
    await r.start('$out/sparkline');
    for (var i = 0; i < 60; i++) {
      await show(i);
      await r.run(0.09);
    }
    await r.stop();
  });

  scene('million', card, ratio: 1.2, (r) async {
    final random = Random(4), controller = PlotController();
    var level = 0.0;
    final start = DateTime(2026, 3, 2).millisecondsSinceEpoch.toDouble();
    final data = PlotData(
      Float64List.fromList([for (var i = 0; i < 1000000; i++) start + i * 1000]),
      Float64List.fromList([
        for (var i = 0; i < 1000000; i++)
          50 +
              18 * sin(i / 160000) +
              7 * sin(i / 31000) +
              (level = level * 0.9995 + (random.nextDouble() - 0.5) * 0.45),
      ]),
      isTime: true,
    );
    await r.show(
      SceneCard(
        title: '1,000,000 points',
        subtitle: 'one per second',
        child: LineChart(
          series: [LineSeries(data, label: 'Sensor', style: const LineStyle(pointRadius: 3.5))],
          shape: LineShape.straight,
          controller: controller,
          interaction: const PlotInteraction(maxZoom: 40000, wheelZoom: WheelZoom.always),
          animationDuration: Duration.zero,
        ),
      ),
    );
    await r.tester.pumpAndSettle();
    final area = plot(r.tester);
    Offset at(double x, double y) => Offset(area.left + area.width * x, area.top + area.height * y);
    await r.start('$out/million');
    await r.run(0.6, to: at(0.45, 0.5));
    await r.run(2.8, each: (_) => r.scroll(const Offset(0, -34)));
    await r.run(0.4);
    await r.press();
    await r.run(1.1, to: at(0.7, 0.5));
    await r.release();
    await r.run(0.9);
    await r.run(2.1, each: (_) => r.scroll(const Offset(0, 50)));
    await r.run(0.4, to: at(0.45, 0.5));
    await r.stop();
    controller.dispose();
  });

  scene('hero', const Size(1080, 640), ratio: 1.25, (r) async {
    const surface = Color(0xFF14171D);
    final charts = BoltThemeData.dark.copyWith(
      surface: surface,
      grid: const Color(0xFF21252D),
      tooltipBackground: const Color(0xFF1D2129),
      tooltipBorder: const Color(0xFF323844),
    );
    final sales = SampleSales(90), suppliers = SampleSuppliers(5), project = SampleProject.monthly();
    List<double> trend(int seed, double slope) {
      final random = Random(seed);
      return [for (var i = 0; i < 24; i++) 20 + slope * i + random.nextDouble() * 7];
    }

    Future<void> show({required List<double> shares, required double goal}) => r.show(
      dark: true,
      charts: charts,
      ColoredBox(
        color: const Color(0xFF0B0D11),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              SizedBox(
                height: 98,
                child: Row(
                  spacing: 14,
                  children: [
                    Expanded(child: Kpi('Revenue', r'$1.84M', '+12.4%', trend(1, 0.7))),
                    Expanded(child: Kpi('Orders', '24,310', '+8.1%', trend(2, 0.5), variant: SparklineVariant.bar)),
                    Expanded(child: Kpi('Conversion', '3.92%', '+0.6%', trend(3, 0.3), variant: SparklineVariant.line)),
                    Expanded(child: Kpi('Refunds', '1.1%', '-0.3%', trend(4, -0.5))),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                flex: 13,
                child: Row(
                  spacing: 14,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Panel(
                        title: 'Orders by channel',
                        padding: 18,
                        child: LineChart(
                          series: [
                            for (final MapEntry(:key, :value) in sales.channels.entries) LineSeries(value, label: key),
                          ],
                          variant: LineVariant.area,
                          animationDuration: Duration.zero,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Panel(
                        title: 'Traffic',
                        padding: 18,
                        child: DonutChart(
                          slices: [
                            for (final (i, name) in ['Search', 'Direct', 'Social', 'Email'].indexed)
                              DonutSlice(shares[i], label: name),
                          ],
                          totalLabel: 'Visits, K',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                flex: 10,
                child: Row(
                  spacing: 14,
                  children: [
                    Expanded(
                      child: Panel(
                        title: 'Top suppliers',
                        padding: 18,
                        child: BarChart(
                          direction: Axis.horizontal,
                          categories: suppliers.names,
                          series: [
                            BarSeries(suppliers.paid, label: 'Paid'),
                            BarSeries(suppliers.open, label: 'Open'),
                          ],
                          legend: LegendPosition.none,
                          yAxis: YAxisOptions(format: money),
                          animationDuration: Duration.zero,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Panel(
                        title: 'Project cost',
                        padding: 18,
                        child: SCurveChart(
                          planned: project.planned,
                          actual: project.actual,
                          forecast: project.forecast,
                          dataDate: project.dataDate,
                          legend: LegendPosition.none,
                          yAxis: YAxisOptions(format: money),
                          animationDuration: Duration.zero,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Panel(
                        title: 'Monthly goal',
                        padding: 18,
                        child: GaugeChart(value: goal, target: 0.9, label: 'of target', variant: GaugeVariant.arc),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    const before = [46.0, 27.0, 18.0, 12.0], after = [38.0, 34.0, 25.0, 9.0];
    await show(shares: before, goal: 0.72);
    await r.tester.pumpAndSettle();
    final line = plot(r.tester), rows = r.tester.getRect(find.byType(CartesianPlot).at(1));
    final donut = r.tester.getRect(find.byType(DonutChart));
    Offset within(Rect box, double x, double y) => Offset(box.left + box.width * x, box.top + box.height * y);
    await r.start('$out/hero');
    await r.run(0.4, to: within(line, 0.25, 0.55));
    await r.run(2.0, to: within(line, 0.72, 0.4));
    await r.run(0.8, to: within(donut, 0.52, 0.35));
    await r.run(0.5);
    await show(shares: after, goal: 0.94);
    await r.run(1.1);
    await r.run(0.9, to: within(rows, 0.4, 0.62));
    await r.run(1.0, to: within(rows, 0.4, 0.1));
    await r.run(0.4);
    await show(shares: before, goal: 0.72);
    await r.run(1.1, to: within(line, 0.25, 0.55));
    await r.stop();
  });

  scene('themes', const Size(1080, 330), (r) async {
    final sales = SampleSales(40);
    const brand = BoltThemeData.light;
    final looks = {
      'Light': (BoltThemeData.light, const Color(0xFFF1F3F6)),
      'Dark': (BoltThemeData.dark, const Color(0xFF0D0D0D)),
      'Your brand': (
        brand.copyWith(
          surface: const Color(0xFFFBF7F0),
          grid: const Color(0xFFECE4D8),
          palette: const [Color(0xFF5B3FD6), Color(0xFFD9480F), Color(0xFF0B8F7A)],
        ),
        const Color(0xFFEFE7DA),
      ),
    };
    await r.show(
      Row(
        children: [
          for (final MapEntry(key: name, value: (charts, backdrop)) in looks.entries)
            Expanded(
              child: Theme(
                data: ThemeData(brightness: name == 'Dark' ? Brightness.dark : Brightness.light, fontFamily: 'Roboto'),
                child: Material(
                  color: backdrop,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: BoltTheme(
                      light: charts,
                      dark: charts,
                      child: Panel(
                        title: name,
                        child: LineChart(
                          series: [
                            for (final MapEntry(:key, :value) in sales.channels.entries) LineSeries(value, label: key),
                          ],
                          variant: name == 'Dark' ? LineVariant.stacked : LineVariant.area,
                          animationDuration: Duration.zero,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    await r.tester.pumpAndSettle();
    await r.savePng('$out/themes.png');
  });

  scene('benchmark', const Size(1080, 210), (r) async {
    String milliseconds(double value, double? detail) =>
        value == 0 || value >= 20 ? '${value.round()} ms' : '${value.toStringAsFixed(1)} ms';
    const cases = [
      ('Line', '100K points, hover', 4.3, 122.1),
      ('Stacked areas', '5 x 10K points, pan', 6.2, 273.0),
      ('Stacked bars', '5 x 3,650, hover', 3.1, 74.5),
      ('Horizontal bars', '5 x 3,650, hover', 3.0, 52.9),
    ];
    await r.show(
      ColoredBox(
        color: const Color(0xFFF1F3F6),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            spacing: 14,
            children: [
              for (final (name, load, ours, theirs) in cases)
                Expanded(
                  child: Panel(
                    title: name,
                    padding: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(load, style: const TextStyle(color: Color(0xFF666666), fontSize: 11)),
                        const SizedBox(height: 6),
                        Expanded(
                          child: BarChart(
                            direction: Axis.horizontal,
                            categories: const ['boltplot', 'fl_chart'],
                            series: [
                              BarSeries(PlotData.values([ours, 0]), label: 'boltplot'),
                              BarSeries(
                                PlotData.values([0, theirs]),
                                label: 'fl_chart',
                                color: const Color(0xFF9AA3AF),
                              ),
                            ],
                            showValues: true,
                            legend: LegendPosition.none,
                            yAxis: YAxisOptions(format: milliseconds),
                            animationDuration: Duration.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await r.tester.pumpAndSettle();
    await r.savePng('$out/benchmark.png');
  });
}
