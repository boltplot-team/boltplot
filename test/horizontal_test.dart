import 'package:boltplot/boltplot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = ['Concrete works', 'Steel', 'Finishing', 'Electrical'];
final _spent = BarSeries(PlotData.values([80, 60, 40, 20]), label: 'Spent');
final _left = BarSeries(PlotData.values([20, 10, 30, 5]), label: 'Left');

Widget _page(Widget chart, {double height = 400}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: 700, height: height, child: chart),
    ),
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

extension on TestPointer {
  PointerScrollEvent scrollAt(Offset at, Offset delta) => (this..hover(at)).scroll(delta);
}

void main() {
  late PlotController controller;
  late _Probe probe;
  PlotSelection? selection;

  setUp(() {
    controller = PlotController();
    probe = _Probe();
    selection = null;
  });
  tearDown(() => controller.dispose());

  Widget bars({
    List<BarSeries>? series,
    List<String>? categories = _names,
    BarVariant variant = BarVariant.stacked,
    bool showValues = false,
    List<PlotAnnotation> annotations = const [],
  }) => BarChart(
    series: series ?? [_spent, _left],
    categories: categories,
    variant: variant,
    direction: Axis.horizontal,
    showValues: showValues,
    annotations: annotations,
    controller: controller,
    extraLayers: [probe],
    onSelectionChanged: (s) => selection = s,
  );

  Widget longList({ScrollController? page}) {
    const n = 200;
    final chart = bars(
      series: [
        BarSeries(PlotData.values([for (var i = 0; i < n; i++) n - i]), label: 'a'),
      ],
      categories: [for (var i = 0; i < n; i++) 'Supplier $i'],
    );
    return page == null
        ? _page(chart)
        : MaterialApp(
            home: Scaffold(
              body: ListView(
                controller: page,
                children: [
                  SizedBox(height: 300, child: chart),
                  const SizedBox(height: 2000),
                ],
              ),
            ),
          );
  }

  testWidgets('the first category is at the top and values run to the right', (tester) async {
    await tester.pumpWidget(_page(bars()));
    await tester.pumpAndSettle();
    final frame = probe.frame!, y = frame.primary;
    Offset at(double category, double value) => frame.toScreen(Offset(frame.xToPx(category), y.toPx(value)));
    expect(frame.isHorizontal, isTrue);
    expect(at(0, 0).dy, lessThan(at(3, 0).dy));
    expect(at(0, 0).dx, lessThan(at(0, 80).dx));
    expect(at(0, 0).dx, at(3, 0).dx);
    expect((y.min, y.max), (0, 100));
    expect(frame.xTicks.values, [0, 1, 2, 3]);
    final area = frame.rectToScreen(frame.plot);
    expect(area.left, greaterThan(60));
    expect(area.right, lessThanOrEqualTo(700));
    expect(area.bottom, lessThan(frame.size.height));
  });

  testWidgets('every variant draws with full, empty, single, dated and negative data', (tester) async {
    final days = [for (var i = 0; i < 40; i++) DateTime(2026, 12, 14 + i)];
    final odd = <(List<BarSeries>, List<String>?)>[
      ([_spent, _left], _names),
      ([], null),
      ([BarSeries(PlotData.values([]), label: 'a')], const []),
      (
        [
          BarSeries(PlotData.values([7]), label: 'a'),
        ],
        const ['Only'],
      ),
      (
        [
          BarSeries(PlotData.values([3, -2, 0]), label: 'a'),
          BarSeries(PlotData.values([-1, 4, 0]), label: 'b'),
        ],
        null,
      ),
      (
        [
          BarSeries(PlotData.dates(days, [for (final d in days) d.day]), label: 'a'),
        ],
        null,
      ),
    ];
    for (final variant in BarVariant.values) {
      for (final (series, names) in odd) {
        await tester.pumpWidget(
          _page(
            KeyedSubtree(
              key: UniqueKey(),
              child: bars(
                series: series,
                categories: names,
                variant: variant,
                showValues: true,
                annotations: const [
                  YMarker(3, label: 'Limit'),
                  XMarker(1, label: 'Here'),
                  XSpan(0, 1, label: 'Span'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(find.byType(CartesianPlot)));
        await mouse.moveBy(const Offset(0, 5));
        await tester.pump();
        expect(tester.takeException(), isNull);
        await mouse.removePointer();
      }
    }
  });

  testWidgets('hovering a row selects it without redrawing the bars', (tester) async {
    await tester.pumpWidget(_page(bars()));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byType(CartesianPlot)), frame = probe.frame!, paints = probe.paints;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: box.topLeft);
    for (var i = 0; i < 4; i++) {
      await mouse.moveTo(box.topLeft + frame.toScreen(Offset(frame.xToPx(i.toDouble()), 300)));
      await tester.pump();
      expect(selection!.title, _names[i]);
    }
    expect({for (final (r, text) in selection!.readouts) r.label: text}, {'Spent': '20', 'Left': '5', 'Total': '25'});
    expect(probe.paints, paints);
    await mouse.removePointer();
  });

  testWidgets('values get the room their text needs', (tester) async {
    final large = [
      BarSeries(PlotData.values([1234567, 900000]), label: 'a'),
    ];
    await tester.pumpWidget(_page(bars(series: large, categories: const ['A', 'B'], showValues: true)));
    await tester.pumpAndSettle();
    final frame = probe.frame!, end = frame.toScreen(Offset(0, frame.primary.toPx(1234567))).dx;
    final label = frame.labels.get(LabelKind.annotation, defaultValueFormat(1234567, frame.primary.detail));
    expect(end + 3 + label.width, lessThanOrEqualTo(frame.rectToScreen(frame.plot).right + 0.5));
  });

  testWidgets('long names are cut off instead of squeezing the bars', (tester) async {
    await tester.pumpWidget(_page(bars(categories: ['A' * 300, 'B', 'C', 'D'])));
    await tester.pumpAndSettle();
    expect(probe.frame!.rectToScreen(probe.frame!.plot).width, greaterThan(400));
  });

  testWidgets('up and down move between rows', (tester) async {
    await tester.pumpWidget(_page(bars()));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getTopLeft(find.byType(CartesianPlot)) + const Offset(300, 20));
    await tester.pump();
    expect(selection!.title, _names[0]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(selection!.title, _names[1]);
  });

  group('a long list', () {
    testWidgets('scrolls inside the chart, without the plot moving sideways', (tester) async {
      await tester.pumpWidget(longList());
      controller.showRange(-0.5, 11.5, animate: false);
      await tester.pumpAndSettle();
      final left = probe.frame!.rectToScreen(probe.frame!.plot).left;
      expect(probe.frame!.xTicks.values.length, 12);
      await tester.drag(find.byType(CartesianPlot), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(controller.min, greaterThan(4));
      expect(controller.max! - controller.min!, closeTo(12, 1e-6));
      expect(probe.frame!.rectToScreen(probe.frame!.plot).left, left);
    });

    testWidgets('takes the wheel until its end, then the page scrolls', (tester) async {
      final page = ScrollController();
      addTearDown(page.dispose);
      await tester.pumpWidget(longList(page: page));
      controller.showRange(-0.5, 11.5, animate: false);
      await tester.pumpAndSettle();
      final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.getCenter(find.byType(CartesianPlot)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      expect(controller.min, greaterThan(1));
      expect(page.offset, 0);
      controller.showRange(187.5, 199.5, animate: false);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      expect(page.offset, 100);
    });

    testWidgets('glides on after a flick, and never backwards after a stop', (tester) async {
      Future<double> release(List<double> steps) async {
        await tester.pumpWidget(longList());
        controller.showRange(99.5, 111.5, animate: false);
        await tester.pumpAndSettle();
        final at = tester.getCenter(find.byType(CartesianPlot));
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.down(at, timeStamp: Duration.zero);
        for (final (i, step) in steps.indexed) {
          await mouse.moveTo(at + Offset(0, step), timeStamp: Duration(milliseconds: 8 * (i + 1)));
        }
        final dragged = controller.min!;
        await mouse.up(timeStamp: Duration(milliseconds: 8 * (steps.length + 1)));
        await tester.pumpAndSettle();
        await mouse.removePointer();
        return controller.min! - dragged;
      }

      expect(await release([-20, -40, -60, -80, -100]), greaterThan(5));
      expect(await release([20, 40, 60, 80, 100]), lessThan(-5));
      expect(await release([-100, -100]), 0);
      expect(await release([-20, -40, -60, -80, -100, -100, -100, -100]), 0);
    });

    testWidgets('selects the row that a scroll brings under the mouse', (tester) async {
      await tester.pumpWidget(longList());
      controller.showRange(-0.5, 11.5, animate: false);
      await tester.pumpAndSettle();
      final box = tester.getRect(find.byType(CartesianPlot)), at = Offset(box.center.dx, box.top + 150);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: at - const Offset(0, 1));
      await mouse.moveTo(at);
      await tester.pump();
      final before = controller.cursor.value!;
      await tester.sendEventToBinding(TestPointer(9, PointerDeviceKind.mouse).scrollAt(at, const Offset(0, 300)));
      await tester.pumpAndSettle();
      final frame = probe.frame!, row = frame.toScreen(Offset(frame.xToPx(controller.cursor.value!), 0)).dy;
      expect(controller.cursor.value, greaterThan(before + 5));
      expect(row, closeTo(150, frame.pxPerX / 2 + 0.01));
      await mouse.removePointer();
    });

    testWidgets('a trackpad moves the chart and not the page', (tester) async {
      final page = ScrollController();
      addTearDown(page.dispose);
      await tester.pumpWidget(longList(page: page));
      controller.showRange(-0.5, 11.5, animate: false);
      await tester.pumpAndSettle();
      Future<void> swipe() async {
        final fingers = await tester.createGesture(kind: PointerDeviceKind.trackpad);
        await fingers.panZoomStart(tester.getCenter(find.byType(CartesianPlot)));
        for (var i = 1; i <= 10; i++) {
          await fingers.panZoomUpdate(tester.getCenter(find.byType(CartesianPlot)), pan: Offset(0, -10.0 * i));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await fingers.panZoomEnd();
        await tester.pumpAndSettle();
      }

      await swipe();
      expect(controller.min, greaterThan(1));
      expect(page.offset, 0);
      controller.reset(animate: false);
      await tester.pumpAndSettle();
      await swipe();
      expect(controller.isZoomed, isFalse);
      expect(page.offset, greaterThan(0));
    });

    testWidgets('a finger scrolls the page while everything is shown, and a long press reads values', (tester) async {
      final page = ScrollController();
      addTearDown(page.dispose);
      await tester.pumpWidget(longList(page: page));
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.byType(CartesianPlot));
      final press = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 400));
      expect(selection, isNotNull);
      await press.up();
      await tester.pump();
      await tester.dragFrom(center, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(page.offset, greaterThan(50));
    });
  });

  testWidgets('is as tall as its bars need inside a scrolling page', (tester) async {
    for (final (n, tall) in [(4, 176.0), (30, 1008.0)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: bars(
                series: [
                  BarSeries(PlotData.values([for (var i = 0; i < n; i++) i + 1]), label: 'a'),
                ],
                categories: [for (var i = 0; i < n; i++) '$i'],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(CartesianPlot)).height, tall);
      expect(probe.frame!.xTicks.values.length, n);
    }
  });
}
