import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _days = [for (var i = 0; i < 10; i++) DateTime(2026, 3, 1 + i)];
final _web = PlotData.dates(_days, [10, 12, 14, 13, 15, 18, 20, 19, 22, 24]);
final _app = PlotData.dates(_days, [30, 28, 26, 27, 25, 22, 20, 21, 18, 16]);
final _series = [LineSeries(_web, label: 'Web'), LineSeries(_app, label: 'App')];

Widget _page(Widget chart) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 700, height: 400, child: chart)),
  ),
);

class _Probe extends PlotLayer {
  PlotFrame? frame;
  int paints = 0;

  @override
  void paint(Canvas canvas, PlotFrame frame) {
    this.frame = frame;
    paints++;
  }
}

void main() {
  const all = (min: 0.0, max: 3.0, width: 300.0);

  group('stack', () {
    test('adds series up, and hidden ones do not count', () {
      final series = [
        LineSeries(PlotData.values([1, 2, 3, 4]), label: 'a'),
        LineSeries(PlotData.values([10, 10, 10, 10]), label: 'b'),
      ];
      expect(StackLayer(series).yExtent(all), (0, 14));
      expect(StackLayer(series, hidden: {'b'}).yExtent(all), (0, 4));
      expect(StackLayer(series, percent: true).yExtent(all), (0, 100));
      expect(StackLayer(series, hidden: {'a', 'b'}).xExtent, (0, 3));
    });

    test('lines series up by x, and fills missing points from their neighbours', () {
      final layer = StackLayer([
        LineSeries(PlotData.numbers([0, 2], [0, 20]), label: 'a'),
        LineSeries(PlotData.numbers([1, 3], [5, 5]), label: 'b'),
      ], shape: LineShape.straight);
      expect(layer.snapTo.single.xs, [0, 1, 2, 3]);
      expect(layer.yExtent((min: 1, max: 1.001, width: 100))!.$2, closeTo(15, 0.01));
      expect(layer.yExtent(all)!.$2, 25);
    });

    test('is computed once, so large data stays fast', () {
      const n = 200000;
      final xs = Float64List.fromList([for (var i = 0; i < n; i++) i.toDouble()]);
      final layer = StackLayer([
        for (var s = 0; s < 5; s++) LineSeries(PlotData(xs, Float64List(n)..fillRange(0, n, s + 1)), label: '$s'),
      ]);
      expect(layer.yExtent((min: 0, max: n - 1, width: 900)), (0, 15));
      final clock = Stopwatch()..start();
      for (var i = 0; i < 200; i++) {
        layer.yExtent((min: i.toDouble(), max: n - 1.0 - i, width: 900));
      }
      expect(clock.elapsedMilliseconds, lessThan(200));
    });
  });

  test('sampledAt reads between points and outside', () {
    final data = PlotData.numbers([1, 3, 3, 5], [10, 20, 40, 60]);
    expect(data.sampledAt(Float64List.fromList([0, 1, 2, 3, 4, 5, 6])).ys, [0, 10, 15, 40, 50, 60, 0]);
    expect(PlotData.values([]).sampledAt(Float64List.fromList([0, 1]), outside: 7).ys, [7, 7]);
  });

  testWidgets('every variant and shape draws with full, empty, single, uneven and negative data', (tester) async {
    final odd = [
      _series,
      <LineSeries>[],
      [LineSeries(PlotData.dates([], []), label: 'a')],
      [
        LineSeries(PlotData.dates([DateTime(2026)], [5]), label: 'a'),
      ],
      [
        LineSeries(PlotData.values([0, 0, 0]), label: 'a'),
        LineSeries(PlotData.values([0, 0]), label: 'b'),
      ],
      [
        LineSeries(PlotData.values([3, -2, 0]), label: 'a'),
        LineSeries(PlotData.values([-1, 4]), label: 'b'),
      ],
    ];
    for (final variant in LineVariant.values) {
      for (final shape in LineShape.values) {
        for (final series in odd) {
          await tester.pumpWidget(_page(LineChart(key: UniqueKey(), series: series, variant: variant, shape: shape)));
          await tester.pumpAndSettle();
          final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
          await mouse.addPointer(location: tester.getCenter(find.byType(CartesianPlot)));
          await mouse.moveBy(const Offset(5, 0));
          await tester.pump();
          expect(tester.takeException(), isNull);
          await mouse.removePointer();
        }
      }
    }
  });

  group('chart', () {
    late PlotController controller;
    late _Probe probe;
    PlotSelection? selection;

    setUp(() {
      controller = PlotController();
      probe = _Probe();
      selection = null;
    });
    tearDown(() => controller.dispose());

    Widget chart({LineVariant variant = LineVariant.line, List<LineSeries>? series, List<String>? categories}) => _page(
      LineChart(
        series: series ?? _series,
        categories: categories,
        variant: variant,
        controller: controller,
        extraLayers: [probe],
        onSelectionChanged: (s) => selection = s,
      ),
    );

    Map<String, String> rows() => {for (final (r, text) in selection!.readouts) r.label: text};

    testWidgets('lines fit the data, and areas start at zero', (tester) async {
      final high = [
        LineSeries(PlotData.values([100, 110, 105]), label: 'a'),
      ];
      await tester.pumpWidget(chart(series: high));
      await tester.pumpAndSettle();
      expect(probe.frame!.primary.min, greaterThan(90));
      await tester.pumpWidget(chart(series: high, variant: LineVariant.area));
      await tester.pumpAndSettle();
      expect(probe.frame!.primary.min, 0);
    });

    testWidgets('a stack lists its parts and their total, with dots on the edges', (tester) async {
      await tester.pumpWidget(chart(variant: LineVariant.stacked));
      await tester.pumpAndSettle();
      controller.selectDate(_days[2]);
      await tester.pump();
      expect(rows(), {'Web': '14', 'App': '26', 'Total': '40'});
      expect([for (final (r, _) in selection!.readouts) r.dotAt], [14, 40, null]);
      await tester.pumpWidget(chart(variant: LineVariant.percent));
      await tester.pumpAndSettle();
      controller.selectDate(_days[6]);
      await tester.pump();
      expect(rows(), {'Web': '20 (50%)', 'App': '20 (50%)', 'Total': '40'});
      expect((probe.frame!.primary.min, probe.frame!.primary.max), (0, 100));
    });

    testWidgets('the legend hides a line and takes it out of the stack', (tester) async {
      await tester.pumpWidget(chart(variant: LineVariant.stacked));
      await tester.pumpAndSettle();
      await tester.tap(find.text('App'));
      await tester.pumpAndSettle();
      controller.selectDate(_days[2]);
      await tester.pump();
      expect(rows(), {'Web': '14'});
      expect(probe.frame!.primary.max, lessThan(30));
    });

    testWidgets('categories label whole points only, at any zoom', (tester) async {
      final names = [for (var i = 0; i < 40; i++) 'Item $i'];
      final series = [
        LineSeries(PlotData.values([for (var i = 0; i < 40; i++) i % 7]), label: 'a'),
      ];
      await tester.pumpWidget(chart(series: series, categories: names));
      await tester.pumpAndSettle();
      expect(probe.frame!.xTicks.values.length, inInclusiveRange(5, 13));
      controller.showRange(3.2, 6.1, animate: false);
      await tester.pump();
      expect(probe.frame!.xTicks.values, [4, 5, 6]);
      controller.cursor.value = 5;
      await tester.pump();
      expect(selection!.title, 'Item 5');
    });

    testWidgets('hovering, and rebuilding with the same data, do not redraw the lines', (tester) async {
      for (final variant in [LineVariant.line, LineVariant.stacked]) {
        await tester.pumpWidget(chart(variant: variant));
        await tester.pumpAndSettle();
        final before = probe.paints;
        for (var i = 0; i < 5; i++) {
          controller.selectDate(_days[i]);
          await tester.pump();
        }
        await tester.pumpWidget(
          chart(
            variant: variant,
            series: [
              LineSeries(_web, label: 'Web'),
              LineSeries(_app, label: 'App'),
            ],
          ),
        );
        await tester.pump();
        expect(probe.paints, before);
        controller.clearSelection();
      }
    });

    testWidgets('a slider reads every line of a stack', (tester) async {
      await tester.pumpWidget(
        _page(
          LineChart(
            series: _series,
            variant: LineVariant.percent,
            slider: PlotSlider.date(_days[4]),
            controller: controller,
            onSelectionChanged: (s) => selection = s,
          ),
        ),
      );
      await tester.pumpAndSettle();
      controller.selectDate(_days[5]);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(rows()['Web'], '18 (45%)');
    });

    testWidgets('screen readers get the last values', (tester) async {
      await tester.pumpWidget(chart());
      expect(find.bySemanticsLabel(RegExp('Web 24, App 16')), findsOneWidget);
    });
  });
}
