import 'dart:ui' as ui;

import 'package:boltplot/boltplot.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

final _key = GlobalKey();

Widget _page(Widget chart, {double width = 200, double height = 200}) => MaterialApp(
  home: Center(
    child: RepaintBoundary(
      key: _key,
      child: SizedBox(width: width, height: height, child: chart),
    ),
  ),
);

/// Share of the ring that has [color], counted on its middle line.
Future<double> _filled(WidgetTester tester, Color color) async {
  final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = (await tester.runAsync(boundary.toImage))!;
  final bytes = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
  var hits = 0;
  for (var i = 0; i < 360; i++) {
    final at = const Offset(100, 100) + Offset.fromDirection(i * 3.14159265 / 180, 98 * 0.92);
    final p = (at.dy.round() * image.width + at.dx.round()) * 4;
    if (bytes.getUint32(p) >> 8 == color.toARGB32() & 0xFFFFFF) hits++;
  }
  image.dispose();
  return hits / 360;
}

void main() {
  const red = Color(0xFFDC3C3D), green = Color(0xFF0AAC23), blue = Color(0xFF257DE0);

  testWidgets('every variant draws at any value and size', (tester) async {
    for (final variant in GaugeVariant.values) {
      for (final value in [-1.0, 0.0, 0.001, 0.5, 0.999, 1.0, 3.0]) {
        for (final side in [0.0, 6.0, 40.0, 200.0]) {
          await tester.pumpWidget(
            _page(
              GaugeChart(
                key: UniqueKey(),
                value: value,
                variant: variant,
                target: 0.8,
                label: 'Done',
                zones: const [
                  GaugeZone(0.4, color: red),
                  GaugeZone(0.9, color: green),
                ],
              ),
              width: side,
              height: side,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('the ring is filled as far as the value, and glides to a new one', (tester) async {
    Widget gauge(double value) => _page(
      GaugeChart(
        value: value,
        max: 200,
        style: const GaugeStyle(isRounded: false, color: blue),
      ),
    );
    await tester.pumpWidget(gauge(50));
    await tester.pumpAndSettle();
    expect(find.text('25%'), findsOneWidget);
    expect(await _filled(tester, blue), closeTo(0.25, 0.02));
    await tester.pumpWidget(gauge(150));
    await tester.pump(const Duration(milliseconds: 100));
    expect(await _filled(tester, blue), inExclusiveRange(0.26, 0.74));
    await tester.pumpAndSettle();
    expect(await _filled(tester, blue), closeTo(0.75, 0.02));
  });

  testWidgets('without animation a new value shows at once', (tester) async {
    Widget gauge(double value) => _page(
      GaugeChart(
        value: value,
        animationDuration: Duration.zero,
        style: const GaugeStyle(isRounded: false, color: blue),
      ),
    );
    await tester.pumpWidget(gauge(0.2));
    expect(await _filled(tester, blue), closeTo(0.2, 0.02));
    await tester.pumpWidget(gauge(0.6));
    expect(await _filled(tester, blue), closeTo(0.6, 0.02));
  });

  testWidgets('the zone of the value gives its color and name', (tester) async {
    Widget gauge(double value) => _page(
      GaugeChart(
        value: value,
        label: 'Budget used',
        animationDuration: Duration.zero,
        zones: const [
          GaugeZone(0.8, color: green, label: 'on track'),
          GaugeZone(1, color: red, label: 'too high'),
        ],
      ),
    );
    await tester.pumpWidget(gauge(0.5));
    expect(find.text('Budget used, on track'), findsOneWidget);
    expect(await _filled(tester, green), greaterThan(0.4));
    await tester.pumpWidget(gauge(0.9));
    expect(find.text('Budget used, too high'), findsOneWidget);
    expect(await _filled(tester, red), greaterThan(0.8));
  });

  testWidgets('screen readers get the value and target', (tester) async {
    await tester.pumpWidget(
      _page(
        GaugeChart(
          value: 72,
          max: 100,
          target: 80,
          label: 'Speed',
          format: compactFormat(suffix: ' km/h'),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.byType(GaugeChart)),
      matchesSemantics(label: 'Speed', value: '72 km/h, target 80 km/h'),
    );
  });

  testWidgets('only the ring repaints while it moves', (tester) async {
    var builds = 0;
    final center = Builder(
      builder: (context) {
        builds++;
        return const Text('x');
      },
    );
    await tester.pumpWidget(_page(GaugeChart(value: 0.2, center: center)));
    await tester.pumpAndSettle();
    expect(builds, 1);
  });
}
