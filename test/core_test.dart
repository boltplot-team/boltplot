import 'dart:math';
import 'dart:typed_data';

import 'package:boltplot/boltplot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PlotData', () {
    test('rejects unusable input', () {
      expect(() => PlotData.numbers([1, 2], [1]), throwsArgumentError);
      expect(() => PlotData.numbers([2, 1], [1, 2]), throwsArgumentError);
      expect(() => PlotData.numbers([1, 2], [1, double.nan]), throwsArgumentError);
    });

    test('cumulative sums amounts', () {
      expect(PlotData.numbers([0, 1, 2], [5, 10, -3]).cumulative().ys, [5, 15, 12]);
    });

    test('valueAt follows each shape', () {
      final d = PlotData.numbers([0, 10, 20], [0, 100, 100]);
      expect(d.valueAt(5), 50);
      expect(d.valueAt(5, LineShape.stepped), 0);
      expect(d.valueAt(10, LineShape.stepped), 100);
      expect(d.valueAt(20, LineShape.smooth), 100);
      expect(d.valueAt(-1), isNull);
      expect(d.valueAt(21), isNull);
      expect(PlotData.numbers([], []).valueAt(0), isNull);
      expect(PlotData.numbers([3], [7]).valueAt(3, LineShape.smooth), 7);
    });

    test('smooth curves never leave the range of their neighbours', () {
      final random = Random(1);
      for (var run = 0; run < 50; run++) {
        var x = 0.0, y = 0.0;
        final xs = <num>[], ys = <num>[];
        for (var i = 0; i < 20; i++) {
          xs.add(x += random.nextDouble() * 10);
          ys.add(y += random.nextInt(4) == 0 ? 0 : random.nextDouble() * 100);
        }
        final d = PlotData.numbers(xs, ys);
        for (var i = 0; i < d.length - 1; i++) {
          var last = d.ys[i];
          for (var s = 1; s <= 20; s++) {
            final v = d.valueInSegment(i, d.xs[i] + (d.xs[i + 1] - d.xs[i]) * s / 20, LineShape.smooth);
            expect(v, greaterThanOrEqualTo(last - 1e-9));
            expect(v, lessThanOrEqualTo(d.ys[i + 1] + 1e-9));
            last = v;
          }
        }
      }
    });

    test('valueRange on large data equals a full scan', () {
      final random = Random(2), n = 20000;
      final xs = Float64List(n), ys = Float64List(n);
      for (var i = 0; i < n; i++) {
        xs[i] = i.toDouble();
        ys[i] = random.nextDouble() * 1000 - 500;
      }
      final d = PlotData(xs, ys);
      for (var run = 0; run < 200; run++) {
        final a = random.nextInt(n - 1), b = a + 1 + random.nextInt(n - a - 1);
        final part = ys.sublist(a, b + 1);
        expect(d.valueRange(a.toDouble(), b.toDouble()), (part.reduce(min), part.reduce(max)));
      }
    });

    test('duplicate x values are a vertical step', () {
      final d = PlotData.numbers([0, 1, 1, 2], [0, 10, 20, 30]);
      for (final shape in LineShape.values) {
        expect(d.valueAt(1, shape), 20);
        expect(d.valueAt(1.5, shape), isNotNull);
      }
    });
  });

  group('Ticks', () {
    test('linear ticks are round and inside the range', () {
      expect(Ticks.linear(0, 100, 5).values, [0, 20, 40, 60, 80, 100]);
      expect(Ticks.linear(-1, 1, 4).values, [-1, -0.5, 0, 0.5, 1]);
      expect(Ticks.linear(5, 5, 4).values, [5]);
    });

    test('months land on the first', () {
      final a = DateTime.utc(2026, 1, 15).millisecondsSinceEpoch.toDouble();
      final b = DateTime.utc(2027, 2, 15).millisecondsSinceEpoch.toDouble();
      final ticks = Ticks.time(a, b, 6, utc: true);
      final dates = [for (final v in ticks.values) DateTime.fromMillisecondsSinceEpoch(v.toInt(), isUtc: true)];
      expect(ticks.unit, TimeUnit.month);
      expect(dates, [
        for (final m in [4, 7, 10, 13]) DateTime.utc(2026, m),
      ]);
    });

    test('weeks land on Mondays and do not depend on the start', () {
      for (var day = 1; day < 20; day++) {
        final a = DateTime.utc(2026, 3, day).millisecondsSinceEpoch.toDouble();
        final ticks = Ticks.time(a, a + 42 * 864e5, 7, utc: true);
        for (final v in ticks.values) {
          expect(DateTime.fromMillisecondsSinceEpoch(v.toInt(), isUtc: true).weekday, DateTime.monday);
        }
      }
    });

    test('every zoom level gives a sensible number of ticks', () {
      final a = DateTime(2026, 2, 27, 23, 59).millisecondsSinceEpoch.toDouble();
      for (var span = 2000.0; span < 4e12; span *= 1.3) {
        final n = Ticks.time(a, a + span, 8).values.length;
        expect(n, inInclusiveRange(1, 10), reason: 'span $span');
      }
    });
  });

  group('formats', () {
    test('axis labels are as precise as the step', () {
      expect(defaultValueFormat(1200000, 200000), '1.2M');
      expect(defaultValueFormat(1000000, 200000), '1M');
      expect(defaultValueFormat(1250000, 50000), '1.25M');
      expect(defaultValueFormat(2500, 500), '2500');
      expect(defaultValueFormat(0, 500), '0');
      expect(defaultValueFormat(0.3, 0.1), '0.3');
      expect(compactFormat(prefix: r'$')(-20000, 10000), r'-$20K');
    });

    test('exact values are grouped', () {
      expect(defaultValueFormat(1234567.891, null), '1,234,567.89');
      expect(defaultValueFormat(100, null), '100');
      expect(defaultValueFormat(-0.0001, null), '0');
    });
  });

  group('SCurveAnalysis', () {
    test('earned value figures', () {
      const a = SCurveAnalysis(budget: 1000, planned: 500, actual: 600, earned: 450);
      expect(a.costIndex, 0.75);
      expect(a.scheduleIndex, 0.9);
      expect(a.costVariance, -150);
      expect(a.scheduleVariance, -50);
      expect(a.estimateAtCompletion, closeTo(1333.33, 0.01));
      expect(a.estimateToComplete, closeTo(733.33, 0.01));
    });

    test('nothing spent yet gives no index', () {
      const a = SCurveAnalysis(budget: 1000, planned: 0, actual: 0, earned: 0);
      expect(a.costIndex, isNull);
      expect(a.scheduleIndex, isNull);
      expect(a.estimateAtCompletion, isNull);
    });

    test('distribute starts at zero, ends at the total and never falls', () {
      final d = SCurveAnalysis.distribute(total: 900, start: DateTime(2026), end: DateTime(2027), points: 13);
      expect(d.ys.first, 0);
      expect(d.ys.last, 900);
      expect(d.ys[6], closeTo(450, 1e-6));
      for (var i = 1; i < d.length; i++) {
        expect(d.ys[i], greaterThan(d.ys[i - 1]));
      }
    });
  });

  test('a running total is computed once', () {
    final data = PlotData.values([1, 2, 3]);
    expect(data.cumulative().ys, [1, 3, 6]);
    expect(identical(data.cumulative(), data.cumulative()), isTrue);
  });

  test('values can be held at other positions', () {
    final data = PlotData.numbers([1, 3], [10, 30]);
    expect(data.heldAt(Float64List.fromList([0, 1, 2, 3, 4]), before: 5).ys, [5, 10, 10, 30, 30]);
  });

  test('two-row dates and period names', () {
    final day = DateTime(2026, 12, 7);
    expect(shortDateFormat(day, TimeUnit.day), '07');
    expect(headerDateFormat(day, TimeUnit.day), 'Dec 2026');
    expect(shortDateFormat(day, TimeUnit.month), 'Dec');
    expect(headerDateFormat(day, TimeUnit.month), '2026');
    expect(periodDateFormat(day, TimeUnit.day), 'Mon 7 Dec 2026');
    expect(periodDateFormat(day, TimeUnit.month), 'Dec 2026');
  });
}
