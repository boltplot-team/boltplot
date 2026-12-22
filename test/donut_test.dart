import 'dart:math';

import 'package:boltplot/boltplot.dart';
import 'package:boltplot/src/charts/donut/slice_path.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _slices = [DonutSlice(50, label: 'Done'), DonutSlice(25, label: 'Doing'), DonutSlice(25, label: 'Open')];

void main() {
  group('slice shape', () {
    test('stays inside its angles and radii, for any size', () {
      final random = Random(1);
      for (var round = 0; round < 2000; round++) {
        final outer = 5 + random.nextDouble() * 200,
            inner = random.nextBool() ? 0.0 : outer * random.nextDouble() * 0.95;
        final start = random.nextDouble() * 7 - 3, sweep = pow(random.nextDouble(), 3) * pi * 1.999 + 1e-5;
        final path = slicePath(
          Offset.zero,
          inner,
          outer,
          start,
          sweep.toDouble(),
          gap: random.nextDouble() * 12,
          corner: random.nextDouble() * 12,
        );
        for (final contour in path.computeMetrics()) {
          for (var i = 0; i <= 12; i++) {
            final distance = contour.getTangentForOffset(contour.length * i / 12)!.position.distance;
            expect(distance, inInclusiveRange(inner * 0.998 - 0.1, outer * 1.002 + 0.1));
          }
        }
        for (final outside in [
          Offset.fromDirection(start - 0.02, (inner + outer) / 2),
          Offset.fromDirection(start + sweep / 2, outer + 0.5),
          if (inner > 1) Offset.fromDirection(start + sweep / 2, inner - 0.5),
        ]) {
          if (sweep < 6) expect(path.contains(outside), isFalse, reason: '$inner $outer $start $sweep $outside');
        }
      }
    });

    test('has a gap of the same width at the inner and outer edge', () {
      final path = slicePath(Offset.zero, 60, 100, 0, pi / 2, gap: 8);
      for (final x in [62.0, 80.0, 98.0]) {
        expect(path.contains(Offset(x, 3.8)), isFalse);
        expect(path.contains(Offset(x, 4.2)), isTrue);
      }
    });

    test('rounds its corners', () {
      final sharp = slicePath(Offset.zero, 60, 100, 0, pi / 2);
      final round = slicePath(Offset.zero, 60, 100, 0, pi / 2, corner: 10);
      expect(sharp.contains(const Offset(98.5, 1)), isTrue);
      expect(round.contains(const Offset(98.5, 1)), isFalse);
      expect(round.contains(const Offset(61.5, 1)), isFalse);
      expect(round.contains(Offset.fromDirection(pi / 4, 80)), isTrue);
    });

    test('a single slice is a closed ring', () {
      final ring = slicePath(Offset.zero, 60, 100, 0, pi * 2, gap: 8);
      expect(ring.contains(const Offset(80, 0)), isTrue);
      expect(ring.contains(Offset.zero), isFalse);
    });
  });

  group('chart', () {
    late ValueNotifier<int?> selected;
    DonutSelection? selection;

    setUp(() {
      selected = ValueNotifier(null);
      selection = null;
    });
    tearDown(() => selected.dispose());

    Widget chart({
      List<DonutSlice> slices = _slices,
      DonutVariant variant = DonutVariant.donut,
      DonutCenterBuilder? center,
      ValueChanged<DonutSelection>? onTap,
    }) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 460,
            height: 300,
            child: DonutChart(
              slices: slices,
              variant: variant,
              selected: selected,
              centerBuilder: center,
              onTap: onTap,
              onSelectionChanged: (s) => selection = s,
            ),
          ),
        ),
      ),
    );

    /// A point on the ring, [turn] of the way round from the top.
    Offset on(WidgetTester tester, double turn, [double radius = 125]) {
      final legend = tester.getRect(find.byType(PlotLegend)), frame = tester.getRect(find.byType(DonutChart));
      final center = Offset((frame.left + legend.left - 12) / 2, frame.center.dy);
      return center + Offset.fromDirection(turn * 2 * pi - pi / 2, radius);
    }

    testWidgets('every variant draws with full, empty and single data', (tester) async {
      for (final variant in DonutVariant.values) {
        for (final slices in [
          _slices,
          <DonutSlice>[],
          const [DonutSlice(0, label: 'a')],
          const [DonutSlice(4, label: 'a')],
        ]) {
          await tester.pumpWidget(chart(slices: slices, variant: variant));
          await tester.pumpAndSettle();
          selected.value = 0;
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          selected.value = null;
        }
      }
    });

    testWidgets('hovering shows the slice in the middle', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      expect(find.text('100'), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(on(tester, 0.6));
      await tester.pumpAndSettle();
      expect(selection!.slice.label, 'Doing');
      expect(selection!.share, 0.25);
      expect(find.text('Doing, 25%'), findsOneWidget);
      await mouse.moveTo(on(tester, 0.6, 20));
      await tester.pumpAndSettle();
      expect(selection, isNull);
      expect(find.text('Total'), findsOneWidget);
    });

    testWidgets('tapping selects, tapping again clears, and onTap reports the slice', (tester) async {
      final tapped = <String>[];
      await tester.pumpWidget(chart(onTap: (s) => tapped.add(s.slice.label)));
      await tester.pumpAndSettle();
      await tester.tapAt(on(tester, 0.25));
      expect(selected.value, 0);
      await tester.tapAt(on(tester, 0.25));
      expect(selected.value, null);
      await tester.tapAt(on(tester, 0.9));
      expect(selected.value, 2);
      await tester.tapAt(Offset.zero);
      expect(selected.value, null);
      expect(tapped, ['Done', 'Done', 'Open']);
    });

    testWidgets('hiding a slice shares out the rest', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsNWidgets(2));
      selected.value = 1;
      expect(selection!.share, 0.5);
      selected.value = 0;
      expect(selection, isNull);
    });

    testWidgets('arrow keys skip hidden slices', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Doing'));
      await tester.pumpAndSettle();
      Focus.of(tester.element(find.byType(TapRegion).last)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(selected.value, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(selected.value, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(selected.value, null);
    });

    testWidgets('new values glide in and end up exact', (tester) async {
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        chart(
          slices: const [
            DonutSlice(10, label: 'Done'),
            DonutSlice(30, label: 'Late'),
          ],
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      await tester.tapAt(on(tester, 0.2));
      expect(selection!.slice.label, 'Done');
      await tester.tapAt(on(tester, 0.3));
      expect(selection!.slice.label, 'Late');
    });

    testWidgets('only the middle rebuilds while hovering', (tester) async {
      var centers = 0;
      await tester.pumpWidget(
        chart(
          center: (context, s) {
            centers++;
            return Text(s?.slice.label ?? 'All');
          },
        ),
      );
      await tester.pumpAndSettle();
      final before = centers;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      for (final turn in [0.1, 0.12, 0.14, 0.16]) {
        await mouse.moveTo(on(tester, turn));
        await tester.pump();
      }
      expect(centers, before + 1);
      expect(find.text('Done'), findsNWidgets(2));
    });

    testWidgets('screen readers get every value', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(chart());
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Total 100. Done 50, 50%. Doing 25, 25%. Open 25, 25%'), findsOneWidget);
      handle.dispose();
    });
  });
}
