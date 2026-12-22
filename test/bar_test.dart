import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _days = [for (var i = 0; i < 28; i++) DateTime(2026, 12, 14 + i)];

/// Friday 18 December is a day off.
PlotData _workers(int usual) => PlotData.dates(_days, [for (final d in _days) d.weekday == 5 ? 0 : usual]);
final _masons = _workers(24), _fixers = _workers(18), _helpers = _workers(11);
final _series = [
  BarSeries(_masons, label: 'Mason'),
  BarSeries(_fixers, label: 'Steel fixer'),
  BarSeries(_helpers, label: 'Helper'),
];

Widget _app(Widget chart) => MaterialApp(
  home: Scaffold(
    body: Center(child: SizedBox(width: 760, height: 400, child: chart)),
  ),
);

/// Keeps the last frame and counts paints.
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
  group('layer', () {
    PlotSpan span(PlotData d, double width) => (min: d.xs.first, max: d.xs.last, width: width);

    test('stacks rising and falling values apart', () {
      final x = [0, 1, 2];
      final layer = BarLayer([
        BarSeries(PlotData.numbers(x, [5, 5, 5]), label: 'a'),
        BarSeries(PlotData.numbers(x, [-3, -3, -3]), label: 'b'),
        BarSeries(PlotData.numbers(x, [4, 4, 4]), label: 'c'),
      ]);
      expect(layer.yExtent((min: -0.5, max: 2.5, width: 300)), (-3, 9));
    });

    test('lines series up by date, not by position', () {
      final a = PlotData.dates([_days[0], _days[1], _days[3]], [1, 2, 4]);
      final b = PlotData.dates([_days[1], _days[2]], [10, 20]);
      final layer = BarLayer([BarSeries(a, label: 'a'), BarSeries(b, label: 'b')]);
      expect(layer.columns.xs, [for (var i = 0; i < 4; i++) _days[i].millisecondsSinceEpoch]);
      expect(layer.yExtent(span(layer.columns, 400))!.$2, 20);
      expect(layer.yExtent((min: a.xs[0] - 1, max: a.xs[0] + 1, width: 1e-3)), isNotNull);
    });

    test('adds points on the same date together', () {
      final paid = PlotData.dates([_days[0], _days[0], _days[2]], [5, 7, 3]);
      final layer = BarLayer([BarSeries(paid, label: 'Paid')]);
      expect(layer.columns.length, 2);
      expect(layer.yExtent(span(layer.columns, 400)), (0, 12));
    });

    test('merges thin bars by sum or average', () {
      final n = 1 << 20, xs = Float64List(n), ys = Float64List(n)..fillRange(0, n, 2);
      for (var i = 0; i < n; i++) {
        xs[i] = i.toDouble();
      }
      final data = PlotData(xs, ys), all = span(data, 1000);
      final sum = BarLayer([BarSeries(data, label: 'a')]);
      final average = BarLayer([BarSeries(data, label: 'a')], merge: BarMerge.average);
      final high = sum.yExtent(all)!.$2;
      expect(high, greaterThanOrEqualTo(2 * n / 1000));
      expect(high, lessThan(2 * n / 1000 * 10));
      expect(average.yExtent(all)!.$2, 2);
      final clock = Stopwatch()..start();
      for (var i = 1; i <= 100; i++) {
        sum.yExtent((min: all.min + i, max: all.max - i, width: 1000));
      }
      expect(clock.elapsedMilliseconds, lessThan(1000));
    });

    test('missing weekends do not widen the bars', () {
      final weekdays = [for (var i = 0; i < 40; i++) DateTime.utc(2026, 1, 5 + i)].where((d) => d.weekday < 6).toList();
      final layer = BarLayer([
        BarSeries(PlotData.dates(weekdays, [for (final _ in weekdays) 1]), label: 'a'),
      ]);
      expect(layer.spacing, 864e5);
    });

    test('a running total shows its growth, and series in one slot stack', () {
      final done = PlotData.numbers([0, 1, 2], [4, 10, 12]), left = PlotData.numbers([2, 3], [12, 20]);
      final layer = BarLayer([
        BarSeries.fromTotal(done, label: 'done'),
        BarSeries.fromTotal(left, label: 'left', opening: 12),
      ]);
      expect(layer.yExtent((min: -0.5, max: 3.5, width: 400)), (0, 8));
    });
  });

  testWidgets('every variant draws with full, empty, single and negative data', (tester) async {
    final odd = [
      _series,
      <BarSeries>[],
      [BarSeries(PlotData.dates([], []), label: 'a')],
      [
        BarSeries(PlotData.dates([DateTime(2026)], [5]), label: 'a'),
      ],
      [
        BarSeries(PlotData.values([3, -2, 0]), label: 'a'),
        BarSeries(PlotData.values([-1, 4, 0]), label: 'b'),
      ],
    ];
    for (final variant in BarVariant.values) {
      for (final series in odd) {
        await tester.pumpWidget(
          _app(BarChart(key: UniqueKey(), series: series, variant: variant, showValues: true, emptyLabel: 'Off')),
        );
        await tester.pumpAndSettle();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(find.byType(CartesianPlot)));
        await mouse.moveBy(const Offset(5, 0));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await mouse.removePointer();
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

    Widget chart({
      List<BarSeries>? series,
      BarVariant variant = BarVariant.stacked,
      List<String>? categories,
      XAxisOptions xAxis = const XAxisOptions.twoRows(),
    }) => _app(
      BarChart(
        series: series ?? _series,
        variant: variant,
        categories: categories,
        xAxis: xAxis,
        emptyLabel: 'Off',
        controller: controller,
        extraLayers: [probe],
        onSelectionChanged: (s) => selection = s,
      ),
    );

    List<String> rows() => [for (final (r, text) in selection!.readouts) '${r.label} $text'.trim()];

    testWidgets('the tooltip has the weekday, every series and the total', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      controller.selectDate(_days[3]);
      expect(selection!.title, 'Thu 17 Dec 2026');
      expect(rows(), ['Mason 24', 'Steel fixer 18', 'Helper 11', 'Total 53']);
      controller.selectDate(_days[4]);
      expect(rows(), ['Off']);
      await tester.pumpWidget(chart(variant: BarVariant.percent));
      controller.selectDate(_days[3]);
      expect(rows(), ['Mason 24 (45%)', 'Steel fixer 18 (34%)', 'Helper 11 (21%)', 'Total 53']);
      await tester.pumpWidget(chart(variant: BarVariant.grouped));
      controller.selectDate(_days[2]);
      expect(rows(), ['Mason 24', 'Steel fixer 18', 'Helper 11']);
    });

    testWidgets('every day is labelled and the y axis ends on a round number', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      expect(probe.frame!.xTicks.unit, TimeUnit.day);
      controller.showDates(_days.first, _days[20], animate: false);
      await tester.pump();
      expect(probe.frame!.xTicks.values, _masons.xs.sublist(0, 21));
      expect(probe.frame!.primary.min, 0);
      expect(probe.frame!.primary.max, 60);
      await tester.pumpWidget(chart(variant: BarVariant.percent));
      expect(probe.frame!.primary.max, 100);
    });

    testWidgets('values above full percent bars get room without a tick over 100', (tester) async {
      await tester.pumpWidget(
        _app(BarChart(series: _series, variant: BarVariant.percent, showValues: true, extraLayers: [probe])),
      );
      await tester.pumpAndSettle();
      final scale = probe.frame!.primary;
      expect(scale.toPx(100) - scale.rect.top, closeTo(18, 0.1));
      expect(scale.ticks.values.last, 100);
    });

    testWidgets('dates are not written under every point when points share a bar', (tester) async {
      await tester.pumpWidget(chart(variant: BarVariant.grouped));
      await tester.pumpAndSettle();
      controller.showDates(_days.first, _days[13], animate: false);
      await tester.pump();
      expect(probe.frame!.xTicks.values, _masons.xs.sublist(0, 14));
      await tester.pumpWidget(
        _app(
          BarChart(
            series: _series,
            variant: BarVariant.grouped,
            style: const BarStyle(minWidth: 9),
            extraLayers: [probe],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(probe.frame!.xTicks.values.length, lessThan(_days.length));
    });

    testWidgets('showing two dates shows both of their bars in full', (tester) async {
      controller.showDates(_days[7], _days[13], animate: false);
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      expect(probe.frame!.xMin, _masons.xs[7] - 432e5);
      expect(probe.frame!.xMax, _masons.xs[13] + 432e5);
      expect(probe.frame!.xTicks.values, _masons.xs.sublist(7, 14));
    });

    testWidgets('hiding a series from the legend leaves it out of the total', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mason'));
      await tester.pump();
      controller.selectDate(_days[3]);
      expect(rows(), ['Steel fixer 18', 'Helper 11', 'Total 29']);
      expect(probe.frame!.primary.max, lessThan(60));
    });

    testWidgets('hovering, and rebuilding with the same data, do not redraw the bars', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      final before = probe.paints;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.byType(CartesianPlot)));
      for (var i = 0; i < 10; i++) {
        await mouse.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      expect(selection, isNotNull);
      await tester.pumpWidget(
        chart(
          series: [
            BarSeries(_masons, label: 'Mason'),
            BarSeries(_fixers, label: 'Steel fixer'),
            BarSeries(_helpers, label: 'Helper'),
          ],
        ),
      );
      await tester.pump();
      expect(probe.paints, before);
    });

    testWidgets('arrow keys move one bar at a time, also when bars are merged', (tester) async {
      final many = PlotData.dates(
        [for (var i = 0; i < 2000; i++) DateTime(2026, 1, 1 + i)],
        [for (var i = 0; i < 2000; i++) 1],
      );
      await tester.pumpWidget(chart(series: [BarSeries(many, label: 'a')]));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.byType(CartesianPlot)));
      await tester.pumpAndSettle();
      final first = selection!;
      expect(first.title, contains('\u2013'));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(selection!.title, isNot(first.title));
      expect(selection!.x, greaterThan(first.x));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(selection!.title, first.title);
    });

    testWidgets('categories name the bars', (tester) async {
      await tester.pumpWidget(
        chart(
          series: [
            BarSeries(PlotData.values([3, 5, 4]), label: 'Floors'),
          ],
          categories: ['Tower A', 'Tower B', 'Tower C'],
        ),
      );
      await tester.pumpAndSettle();
      expect(probe.frame!.xTicks.values, [0, 1, 2]);
      controller.cursor.value = 1;
      expect(selection!.title, 'Tower B');
      expect(rows(), ['Floors 5']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long labels are spaced out instead of overlapping', (tester) async {
      await tester.pumpWidget(
        chart(xAxis: XAxisOptions(labelSpacing: 20, dateFormat: (d, _) => 'Day number ${d.day}')),
      );
      await tester.pumpAndSettle();
      controller.showDates(_days.first, _days.last, animate: false);
      expect(tester.takeException(), isNull);
    });
  });
}
