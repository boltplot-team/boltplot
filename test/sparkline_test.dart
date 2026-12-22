import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _page(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('every variant draws any list at any size', (tester) async {
    final large = PlotData.values(Float64List.fromList([for (var i = 0; i < 50000; i++) (i * 37 % 101) - 20]));
    for (final variant in SparklineVariant.values) {
      for (final values in <List<num>>[
        [],
        [5],
        [3, 3, 3],
        [0, 0],
        [1, 5, -2, 8],
        [-4, -2],
      ]) {
        for (final size in const [Size.zero, Size(3, 3), Size(96, 28)]) {
          await tester.pumpWidget(
            _page(
              SizedBox.fromSize(
                size: size,
                child: Sparkline(values, variant: variant, shape: LineShape.smooth),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(_page(Sparkline.data(large, variant: variant)));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('has a size of its own inside a row', (tester) async {
    await tester.pumpWidget(
      _page(
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Visits'),
            Sparkline([1, 2, 3]),
          ],
        ),
      ),
    );
    expect(tester.getSize(find.byType(Sparkline)).width, 96);
    await tester.pumpWidget(_page(const SingleChildScrollView(child: Sparkline([1, 2, 3]))));
    expect(tester.getSize(find.byType(Sparkline)).height, 28);
  });

  testWidgets('the same values in a new list do not repaint', (tester) async {
    CustomPainter painter() => tester
        .widget<CustomPaint>(find.descendant(of: find.byType(Sparkline), matching: find.byType(CustomPaint)))
        .painter!;
    await tester.pumpWidget(_page(Sparkline([1, 2, 3].toList())));
    final first = painter();
    await tester.pumpWidget(_page(Sparkline([1, 2, 3].toList())));
    expect(painter().shouldRepaint(first), isFalse);
    await tester.pumpWidget(_page(Sparkline([1, 2, 4].toList())));
    expect(painter().shouldRepaint(first), isTrue);
  });

  testWidgets('screen readers get the range', (tester) async {
    await tester.pumpWidget(_page(const Sparkline([4, 9, 2, 6.5])));
    expect(find.bySemanticsLabel('From 4 to 6.5, lowest 2, highest 9'), findsOneWidget);
    await tester.pumpWidget(_page(Sparkline.data(PlotData.values([4, 9, 2, 6]))));
    expect(find.bySemanticsLabel('From 4 to 6, lowest 2, highest 9'), findsOneWidget);
  });
}
