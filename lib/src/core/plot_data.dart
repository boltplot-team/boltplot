import 'dart:math' as math;
import 'dart:typed_data';

import 'sample_tree.dart';

/// How consecutive points are joined.
enum LineShape {
  /// Monotone cubic. Never overshoots, so a running total never appears to dip.
  smooth,

  /// Straight segments.
  straight,

  /// Holds each value until the next point.
  stepped,
}

/// An immutable series of points, stored as two flat [Float64List]s.
///
/// X values must be in ascending order. Dates are stored as milliseconds since
/// the epoch.
///
/// Charts compare data by identity. Keep the instance (in a field, a provider,
/// a bloc) and pass the same one on rebuild, instead of creating it in `build`.
class PlotData {
  /// Wraps [xs] and [ys] without copying them. Do not change the lists afterwards.
  PlotData(this.xs, this.ys, {this.isTime = false, this.isUtc = false}) {
    if (xs.length != ys.length) {
      throw ArgumentError('xs has ${xs.length} values but ys has ${ys.length}');
    }
    for (var i = 0; i < xs.length; i++) {
      if (!xs[i].isFinite || !ys[i].isFinite) {
        throw ArgumentError('Point $i is not finite: (${xs[i]}, ${ys[i]})');
      }
      if (i > 0 && xs[i] < xs[i - 1]) {
        throw ArgumentError('x values must be ascending, but point $i comes before point ${i - 1}');
      }
    }
  }

  /// Points on a numeric x axis, such as day number or percent of duration.
  factory PlotData.numbers(List<num> x, List<num> y) => PlotData(_toDoubles(x), _toDoubles(y));

  /// Points on a time axis.
  factory PlotData.dates(List<DateTime> dates, List<num> values) {
    final xs = Float64List(dates.length);
    for (var i = 0; i < xs.length; i++) {
      xs[i] = dates[i].millisecondsSinceEpoch.toDouble();
    }
    return PlotData(xs, _toDoubles(values), isTime: true, isUtc: dates.isNotEmpty && dates.first.isUtc);
  }

  /// One value for each category, or for 0, 1, 2...
  factory PlotData.values(List<num> values) =>
      PlotData(Float64List.fromList([for (var i = 0; i < values.length; i++) i.toDouble()]), _toDoubles(values));

  /// Reads points straight from your own models.
  ///
  /// ```dart
  /// PlotData.from(invoices, date: (e) => e.paidOn, value: (e) => e.amount)
  /// ```
  static PlotData from<T>(
    List<T> items, {
    required DateTime Function(T item) date,
    required num Function(T item) value,
  }) => PlotData.dates([...items.map(date)], [...items.map(value)]);

  /// X values, ascending.
  final Float64List xs;

  /// Y values, one for each x.
  final Float64List ys;

  /// Whether x values are milliseconds since the epoch.
  final bool isTime;

  /// Whether dates are shown in UTC instead of local time.
  final bool isUtc;

  /// Number of points.
  int get length => xs.length;

  /// Whether there are no points.
  bool get isEmpty => xs.isEmpty;

  /// Whether there is at least one point.
  bool get isNotEmpty => xs.isNotEmpty;

  /// Min/max index used to draw and scan large series. Built on first use.
  late final SampleTree? tree = length >= SampleTree.minLength ? SampleTree(ys) : null;

  /// The running total of this series: turns amounts per period into an S-curve.
  ///
  /// Computed once. Later calls return the same instance.
  PlotData cumulative() => _cumulative;

  late final PlotData _cumulative = _accumulate();

  PlotData _accumulate() {
    final out = Float64List(length);
    var sum = 0.0;
    for (var i = 0; i < out.length; i++) {
      out[i] = sum += ys[i];
    }
    return PlotData(xs, out, isTime: isTime, isUtc: isUtc);
  }

  /// This series with one more point in front.
  PlotData startingAt(double x, double y) => PlotData(
    Float64List(length + 1)
      ..[0] = x
      ..setRange(1, length + 1, xs),
    Float64List(length + 1)
      ..[0] = y
      ..setRange(1, length + 1, ys),
    isTime: isTime,
    isUtc: isUtc,
  );

  /// This series at the x values [at], holding each value until the next point.
  /// [before] is the value ahead of the first point.
  PlotData heldAt(Float64List at, {double before = 0}) {
    final out = Float64List(at.length);
    var next = 0, value = before;
    for (var i = 0; i < out.length; i++) {
      while (next < length && xs[next] <= at[i]) {
        value = ys[next++];
      }
      out[i] = value;
    }
    return PlotData(at, out, isTime: isTime, isUtc: isUtc);
  }

  /// This series at the x values [at], read from straight lines between points.
  /// [outside] is the value before the first and after the last point.
  PlotData sampledAt(Float64List at, {double outside = 0}) {
    final out = Float64List(at.length);
    var next = 0;
    for (var i = 0; i < out.length; i++) {
      final x = at[i];
      while (next < length && xs[next] <= x) {
        next++;
      }
      if (next == 0 || next == length && x > xs[length - 1]) {
        out[i] = outside;
      } else {
        out[i] = xs[next - 1] == x ? ys[next - 1] : valueInSegment(next - 1, x, LineShape.straight);
      }
    }
    return PlotData(at, out, isTime: isTime, isUtc: isUtc);
  }

  /// Index of the first point with x at or after [x].
  int lowerBound(double x) {
    var lo = 0, hi = length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (xs[mid] < x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Index of the first point with x after [x].
  int upperBound(double x) {
    var lo = 0, hi = length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (xs[mid] <= x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  /// Index of the point closest to [x], or -1 when empty.
  int nearestIndex(double x) {
    if (isEmpty) return -1;
    final i = lowerBound(x);
    if (i == 0) return 0;
    if (i == length) return length - 1;
    return x - xs[i - 1] <= xs[i] - x ? i - 1 : i;
  }

  /// The value at [x] on the drawn line, or null outside the data.
  double? valueAt(double x, [LineShape shape = LineShape.straight]) {
    if (isEmpty || x < xs.first || x > xs.last) return null;
    final i = upperBound(x) - 1;
    return i >= length - 1 ? ys[length - 1] : valueInSegment(i, x, shape);
  }

  /// The value at [x] between points [i] and [i] + 1.
  double valueInSegment(int i, double x, LineShape shape) {
    final y0 = ys[i], y1 = ys[i + 1], h = xs[i + 1] - xs[i];
    if (shape == LineShape.stepped) return x >= xs[i + 1] ? y1 : y0;
    if (h <= 0) return y1;
    final t = (x - xs[i]) / h;
    if (shape == LineShape.straight) return y0 + (y1 - y0) * t;
    return hermite(t, y0, y1, tangent(i) * h, tangent(i + 1) * h);
  }

  /// Cubic Hermite interpolation with end slopes [m0] and [m1].
  static double hermite(double t, double y0, double y1, double m0, double m1) {
    final t2 = t * t, t3 = t2 * t;
    return y0 * (2 * t3 - 3 * t2 + 1) + m0 * (t3 - 2 * t2 + t) + y1 * (3 * t2 - 2 * t3) + m1 * (t3 - t2);
  }

  /// Slope of the smooth curve at point [i] (Steffen's monotone method).
  ///
  /// Needs only the neighbouring points, so nothing is precomputed.
  double tangent(int i) {
    if (length < 2) return 0;
    if (i == 0) return _endTangent(_slope(0), length > 2 ? tangent(1) : _slope(0));
    if (i == length - 1) return _endTangent(_slope(i - 1), length > 2 ? tangent(i - 1) : _slope(0));
    final h0 = xs[i] - xs[i - 1], h1 = xs[i + 1] - xs[i];
    final s0 = _slope(i - 1), s1 = _slope(i);
    if (s0 * s1 <= 0 || h0 + h1 <= 0) return 0;
    final p = (s0 * h1 + s1 * h0) / (h0 + h1);
    return s0.sign * math.min(2 * math.min(s0.abs(), s1.abs()), p.abs());
  }

  double _slope(int i) {
    final h = xs[i + 1] - xs[i];
    return h > 0 ? (ys[i + 1] - ys[i]) / h : 0;
  }

  static double _endTangent(double slope, double next) => (3 * slope - next) / 2;

  /// Lowest and highest value drawn between [x0] and [x1], or null when nothing is there.
  (double, double)? valueRange(double x0, double x1, [LineShape shape = LineShape.straight]) {
    if (isEmpty || x1 < xs.first || x0 > xs.last) return null;
    var lo = double.infinity, hi = double.negativeInfinity;
    void add(double? v) {
      if (v == null) return;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }

    add(valueAt(x0, shape));
    add(valueAt(x1, shape));
    final start = lowerBound(x0), end = upperBound(x1), tree = this.tree;
    if (tree == null) {
      for (var i = start; i < end; i++) {
        add(ys[i]);
      }
    } else {
      tree.visit(
        start,
        end,
        onPoint: (i) => add(ys[i]),
        onBlock: (_, _, min, max) {
          add(ys[min]);
          add(ys[max]);
        },
      );
    }
    return lo <= hi ? (lo, hi) : null;
  }

  static Float64List _toDoubles(List<num> values) {
    if (values is Float64List) return values;
    final out = Float64List(values.length);
    for (var i = 0; i < out.length; i++) {
      out[i] = values[i].toDouble();
    }
    return out;
  }
}
