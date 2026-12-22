import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:boltplot/boltplot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _months = [for (var i = 0; i < 13; i++) DateTime(2026, 1 + i)];
final _planned = PlotData.dates(_months, [0, 2, 6, 14, 26, 40, 55, 69, 80, 89, 95, 98, 100]);
final _actual = PlotData.dates(_months.sublist(0, 7), [0, 1, 4, 12, 27, 45, 62]);
final _forecast = PlotData.dates(_months.sublist(7), [76, 88, 97, 103, 107, 110]);

Widget _app(Widget chart, {double height = 400}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: 700, height: height, child: chart),
    ),
  ),
);

/// Counts paints, to prove what does and does not redraw.
class _CountingLayer extends PlotLayer {
  int paints = 0;

  @override
  void paint(Canvas canvas, PlotFrame frame) => paints++;
}

void main() {
  testWidgets('every variant, shape and bar placement draws', (tester) async {
    for (final variant in SCurveVariant.values) {
      for (final shape in LineShape.values) {
        for (final placement in SecondaryPlacement.values) {
          await tester.pumpWidget(
            _app(
              SCurveChart(
                planned: _planned,
                actual: _actual,
                forecast: _forecast,
                earned: _actual,
                early: _planned,
                late: _planned,
                variant: variant,
                shape: shape,
                barPlacement: placement,
                dataDate: _months[6],
                annotations: [
                  const YMarker(105, label: 'Budget'),
                  XSpan.dates(_months[2], _months[3], label: 'Shutdown'),
                ],
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('empty, single point and flat data draw', (tester) async {
    for (final data in [
      null,
      PlotData.dates([], []),
      PlotData.dates([DateTime(2026)], [5]),
      PlotData.dates([DateTime(2026), DateTime(2027)], [0, 0]),
      PlotData.numbers([0, 1, 2], [-5, -5, -5]),
      PlotData.numbers([0, 1, 2], [-5, 3, -1]),
    ]) {
      for (final variant in SCurveVariant.values) {
        await tester.pumpWidget(_app(SCurveChart(planned: data, actual: data, variant: variant)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('works without a fixed height and at tiny sizes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [SCurveChart(planned: _planned)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 20,
            height: 10,
            child: SCurveChart(planned: _planned, legend: LegendPosition.none),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('hover selects the nearest point without redrawing the series', (tester) async {
    final counter = _CountingLayer(), extra = [counter];
    PlotSelection? selection;
    await tester.pumpWidget(
      _app(
        SCurveChart(planned: _planned, actual: _actual, extraLayers: extra, onSelectionChanged: (s) => selection = s),
      ),
    );
    await tester.pumpAndSettle();
    final before = counter.paints;
    expect(before, 1, reason: 'the entry animation replays one recording');

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final box = tester.getRect(find.byType(CartesianPlot));
    for (var i = 1; i < 10; i++) {
      await mouse.moveTo(Offset(box.left + box.width * i / 10, box.center.dy));
      await tester.pump();
    }
    expect(selection, isNotNull);
    expect(_months, contains(selection!.date));
    expect(selection!.readouts.first.$1.label, 'Planned');
    expect(counter.paints, before);

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(selection, isNull);
  });

  testWidgets('rebuilding the parent does not redraw the series', (tester) async {
    final extra = [_CountingLayer()];
    for (var i = 0; i < 3; i++) {
      await tester.pumpWidget(
        _app(
          SCurveChart(
            planned: _planned,
            extraLayers: extra,
            style: SCurveStyle(planned: LineStyle(width: 3, dash: [4, 2])), // ignore: prefer_const_constructors
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
    expect(extra.single.paints, 1);
  });

  testWidgets('variance shows in the tooltip with its sign', (tester) async {
    final controller = PlotController();
    PlotSelection? selection;
    await tester.pumpWidget(
      _app(
        SCurveChart(
          planned: _planned,
          actual: _actual,
          controller: controller,
          onSelectionChanged: (s) => selection = s,
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.selectDate(_months[5]);
    await tester.pump();
    expect(
      {for (final (r, text) in selection!.readouts) r.label: text},
      {'Planned': '40', 'Actual': '45', 'Variance': '+5'},
    );
    controller.dispose();
  });

  testWidgets('combo bars show the amount in each period and start the forecast from actual', (tester) async {
    final controller = PlotController();
    PlotSelection? selection;
    await tester.pumpWidget(
      _app(
        SCurveChart(
          planned: _planned,
          actual: _actual,
          forecast: _forecast,
          variant: SCurveVariant.combo,
          controller: controller,
          onSelectionChanged: (s) => selection = s,
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.selectDate(_months[7]);
    await tester.pump();
    final values = {for (final (r, text) in selection!.readouts) r.label: text};
    expect(values.keys, ['Planned', 'Forecast', 'Planned (period)', 'Forecast (period)']);
    expect(values['Planned (period)'], '14');
    expect(values['Forecast (period)'], '14');
    controller.selectDate(_months[6]);
    await tester.pump();
    expect(
      [for (final (r, _) in selection!.readouts) r.label],
      ['Planned', 'Actual', 'Variance', 'Planned (period)', 'Actual (period)'],
    );
    controller.dispose();
  });

  testWidgets('controller zooms, clamps and resets', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(_app(SCurveChart(planned: _planned, controller: controller)));
    await tester.pumpAndSettle();
    controller.showDates(_months[3], _months[6]);
    await tester.pumpAndSettle();
    expect(controller.isZoomed, isTrue);
    controller.zoomBy(0.0001);
    await tester.pumpAndSettle();
    expect(controller.isZoomed, isFalse);
    controller.showDates(DateTime(1990), DateTime(1991));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    controller.dispose();
  });

  testWidgets('double tap zooms in and out, and a drag pans while zoomed', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(_app(SCurveChart(planned: _planned, controller: controller)));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(CartesianPlot));
    Future<void> doubleTap() async {
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(center);
      await tester.pumpAndSettle();
    }

    await doubleTap();
    expect(controller.isZoomed, isTrue);
    final before = controller.min!;
    await tester.dragFrom(center, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(controller.min, greaterThan(before));
    await doubleTap();
    expect(controller.isZoomed, isFalse);
    controller.dispose();
  });

  testWidgets('a tap shows values, alone and inside a scrolling page', (tester) async {
    for (final scrolls in [false, true]) {
      final controller = PlotController();
      final chart = SCurveChart(planned: _planned, controller: controller);
      await tester.pumpWidget(_app(scrolls ? ListView(children: [SizedBox(height: 300, child: chart)]) : chart));
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.byType(CartesianPlot)));
      await tester.pump();
      expect(controller.cursor.value, isNotNull, reason: 'scrolls: $scrolls');
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    }
  });

  testWidgets('long press reads values while zoomed instead of panning', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(_app(SCurveChart(planned: _planned, controller: controller)));
    await tester.pumpAndSettle();
    controller.showDates(_months[2], _months[8], animate: false);
    await tester.pump();
    final finger = await tester.startGesture(tester.getCenter(find.byType(CartesianPlot)));
    await tester.pump(const Duration(milliseconds: 500));
    final first = controller.cursor.value, range = controller.min;
    await finger.moveBy(const Offset(150, 0));
    await tester.pump();
    expect(first, isNotNull);
    expect(controller.cursor.value, greaterThan(first!));
    expect(controller.min, range);
    await finger.up();
    controller.dispose();
  });

  testWidgets('pinch zooms', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(_app(SCurveChart(planned: _planned, controller: controller)));
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(CartesianPlot));
    final a = await tester.startGesture(center - const Offset(30, 0), pointer: 1);
    final b = await tester.startGesture(center + const Offset(30, 0), pointer: 2);
    await a.moveBy(const Offset(-60, 0));
    await b.moveBy(const Offset(60, 0));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(controller.isZoomed, isTrue);
    final full = _planned.xs.last - _planned.xs.first;
    expect(full / (controller.max! - controller.min!), closeTo(3, 0.2));
    controller.dispose();
  });

  testWidgets('a page scrolls when dragged or scrolled over a chart', (tester) async {
    final scroll = ScrollController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              SizedBox(height: 400, child: SCurveChart(planned: _planned)),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final center = tester.getCenter(find.byType(CartesianPlot));
    await tester.dragFrom(center, const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(50));
    final offset = scroll.offset;
    final mouse = TestPointer(9, PointerDeviceKind.mouse)..hover(center);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 80)));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(offset));
  });

  testWidgets('arrow keys move between points and Escape hides the crosshair', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(_app(SCurveChart(planned: _planned, legend: LegendPosition.none, controller: controller)));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    expect(controller.cursor.value, _planned.xs[2]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(controller.cursor.value, _planned.xs[1]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(controller.cursor.value, isNull);
    controller.dispose();
  });

  testWidgets('legend hides a series', (tester) async {
    final controller = PlotController();
    PlotSelection? selection;
    await tester.pumpWidget(
      _app(
        SCurveChart(
          planned: _planned,
          actual: _actual,
          controller: controller,
          onSelectionChanged: (s) => selection = s,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Planned'));
    await tester.pumpAndSettle();
    controller.selectDate(_months[3]);
    await tester.pump();
    expect([for (final (r, _) in selection!.readouts) r.label], ['Actual']);
    controller.dispose();
  });

  testWidgets('custom tooltip gets the selection', (tester) async {
    final controller = PlotController();
    await tester.pumpWidget(
      _app(
        SCurveChart(
          planned: _planned,
          controller: controller,
          tooltipBuilder: (context, s) => Text('custom ${s.readouts.single.$2}'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    controller.selectDate(_months[12]);
    await tester.pump();
    expect(find.text('custom 100'), findsOneWidget);
    controller.dispose();
  });

  group('slider', () {
    late PlotController controller;
    PlotSelection? selection;

    setUp(() {
      controller = PlotController();
      selection = null;
    });
    tearDown(() => controller.dispose());

    Future<Rect> pump(WidgetTester tester, {PlotSlider slider = const PlotSlider(), bool scrolls = false}) async {
      final chart = SCurveChart(
        planned: _planned,
        actual: _actual,
        forecast: _forecast,
        dataDate: _months[6],
        slider: slider,
        legend: LegendPosition.none,
        controller: controller,
        onSelectionChanged: (s) => selection = s,
      );
      await tester.pumpWidget(
        _app(
          scrolls
              ? ListView(
                  children: [
                    SizedBox(height: 380, child: chart),
                    const SizedBox(height: 900),
                  ],
                )
              : chart,
        ),
      );
      await tester.pumpAndSettle();
      return tester.getRect(find.byType(CartesianPlot));
    }

    /// Screen position of a month, from the left gutter to the 12 px right margin.
    Offset at(WidgetTester tester, Rect box, int month) {
      final semantics = tester.getSize(find.byType(CartesianPlot));
      const gutter = 32.0;
      final share =
          (_months[month].millisecondsSinceEpoch - _planned.xs.first) / (_planned.xs.last - _planned.xs.first);
      return box.topLeft + Offset(gutter + (semantics.width - gutter - 12) * share, box.height / 2);
    }

    testWidgets('dragging moves it smoothly and it settles on a point', (tester) async {
      final box = await pump(tester);
      final finger = await tester.startGesture(at(tester, box, 6));
      await finger.moveBy(const Offset(-30, 0));
      await tester.pump();
      await finger.moveBy(const Offset(-51, 0));
      await tester.pump();
      expect(_planned.xs, isNot(contains(controller.cursor.value)));
      expect(controller.cursor.value, lessThan(_planned.xs[6]));
      await finger.up();
      await tester.pumpAndSettle();
      expect(_planned.xs, contains(controller.cursor.value));
      expect(_months.sublist(4, 6), contains(selection!.date));
    });

    testWidgets('stays when the pointer leaves, and Escape returns it to the start', (tester) async {
      final box = await pump(tester);
      await tester.tapAt(at(tester, box, 3));
      await tester.pumpAndSettle();
      expect(controller.cursor.value, _planned.xs[3]);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: box.center);
      await mouse.moveTo(box.center + const Offset(40, 0));
      await mouse.moveTo(Offset.zero);
      await tester.pump();
      expect(controller.cursor.value, _planned.xs[3]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.cursor.value, isNull);
      expect(selection!.date, _months[6]);
    });

    testWidgets('while zoomed, dragging the slider moves it and dragging elsewhere pans', (tester) async {
      final box = await pump(tester);
      controller.showDates(_months[4], _months[8], animate: false);
      await tester.pump();
      final range = controller.min;
      await tester.dragFrom(box.center + const Offset(16, 0), const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(controller.min, range);
      final moved = controller.cursor.value;
      expect(moved, lessThan(_planned.xs[6]));
      await tester.dragFrom(Offset(box.right - 60, box.center.dy), const Offset(-60, 0));
      await tester.pumpAndSettle();
      expect(controller.min, greaterThan(range!));
      expect(controller.cursor.value, moved);
    });

    testWidgets('the page still scrolls when dragged over it', (tester) async {
      final box = await pump(tester, scrolls: true);
      await tester.dragFrom(at(tester, box, 6), const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, greaterThan(50));
      expect(controller.cursor.value, isNull);
    });

    testWidgets('screen readers can read and move it', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester);
      await tester.tap(find.byType(CartesianPlot));
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.byType(CartesianPlot));
      expect(node.value, contains('Planned'));
      final before = controller.cursor.value!;
      tester.semantics.increase(find.semantics.byValue(node.value));
      await tester.pump();
      expect(controller.cursor.value, greaterThan(before));
      handle.dispose();
    });

    testWidgets('draws at both ends with every variant', (tester) async {
      for (final variant in SCurveVariant.values) {
        for (final data in [
          _planned,
          PlotData.dates([], []),
          PlotData.dates([DateTime(2026)], [5]),
        ]) {
          await tester.pumpWidget(
            _app(
              SCurveChart(
                planned: data,
                actual: _actual,
                earned: _actual,
                variant: variant,
                slider: const PlotSlider(startLabel: 'Now'),
                controller: controller,
              ),
            ),
          );
          await tester.pumpAndSettle();
          for (final x in [_planned.xs.first, _planned.xs[3], _planned.xs.last]) {
            controller.cursor.value = x;
            await tester.pump();
            expect(tester.takeException(), isNull);
          }
        }
      }
    });
  });

  testWidgets('a reduced large series looks the same as the full series', (tester) async {
    const n = 60000, width = 400.0, height = 200.0;
    final random = Random(3), xs = Float64List(n), ys = Float64List(n);
    var v = 0.0;
    for (var i = 0; i < n; i++) {
      xs[i] = i.toDouble();
      ys[i] = v += random.nextDouble() - 0.5;
    }
    final data = PlotData(xs, ys);
    final (lo, hi) = data.valueRange(0, n - 1)!;
    const plot = Rect.fromLTWH(0, 0, width, height);
    final labels = LabelCache(const {}, TextScaler.noScaling, TextDirection.ltr);
    final frame = PlotFrame(
      size: plot.size,
      plot: plot,
      xMin: 0,
      xMax: n - 1,
      xTicks: const Ticks([], 1),
      primary: YScale(plot, lo, hi, const Ticks([], 1)),
      secondary: null,
      theme: BoltThemeData.light,
      labels: labels,
    );
    final reduced = Polyline()..trace(data, frame, PlotAxis.primary, LineShape.straight), full = Polyline();
    for (var i = 0; i < n; i++) {
      full.add(frame.xToPx(xs[i]), frame.primary.toPx(ys[i]));
    }
    expect(reduced.length, lessThan(n / 10));

    Future<ByteData> render(Polyline line) async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawPath(
        line.toPath(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final image = await recorder.endRecording().toImage(width.toInt(), height.toInt());
      return (await image.toByteData())!;
    }

    await tester.runAsync(() async {
      final a = await render(reduced), b = await render(full);
      var different = 0;
      for (var i = 3; i < a.lengthInBytes; i += 4) {
        if ((a.getUint8(i) - b.getUint8(i)).abs() > 64) different++;
      }
      expect(different / (width * height), lessThan(0.002));
    });
  });
}
