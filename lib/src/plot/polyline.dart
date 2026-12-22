import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../core/plot_data.dart';
import 'plot_frame.dart';

/// A growing list of screen points that is reused between frames.
class Polyline {
  /// Creates a line without points.
  Polyline();

  static const _columnWidth = 0.5, _maxOutline = 1000, _maxClimb = 40000.0;

  Float32List _xy = Float32List(2048), _strip = Float32List(0);
  int _length = 0;

  /// Number of points.
  int get length => _length >> 1;

  /// Whether there are no points.
  bool get isEmpty => _length == 0;

  /// Removes all points and keeps the memory.
  void clear() => _length = 0;

  /// Adds a point.
  void add(double x, double y) {
    if (_length + 2 > _xy.length) _xy = Float32List(_xy.length * 2)..setRange(0, _length, _xy);
    _xy[_length++] = x;
    _xy[_length++] = y;
  }

  /// Horizontal position of point [i].
  double x(int i) => _xy[i * 2];

  /// Vertical position of point [i].
  double y(int i) => _xy[i * 2 + 1];

  /// The open line.
  Path toPath() {
    final path = Path();
    if (isEmpty) return path;
    path.moveTo(_xy[0], _xy[1]);
    for (var i = 2; i < _length; i += 2) {
      path.lineTo(_xy[i], _xy[i + 1]);
    }
    return path;
  }

  /// Pixels the line goes up and down in total.
  double get _climb {
    var sum = 0.0;
    for (var i = 3; i < _length; i += 2) {
      sum += (_xy[i] - _xy[i - 2]).abs();
    }
    return sum;
  }

  /// Draws the line with round corners.
  ///
  /// A noisy line goes up and down across the whole chart, and the renderer on the
  /// web takes tens of milliseconds to stroke it in one go. Its segments one by one
  /// take a few, and look the same in an opaque color. Other lines are faster whole.
  void paintLine(Canvas canvas, Paint paint) {
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    if (kIsWeb && paint.color.a == 1 && _climb > _maxClimb) {
      canvas.drawRawPoints(PointMode.polygon, Float32List.sublistView(_xy, 0, _length), paint);
    } else {
      // Round joins cannot be seen between points this close, and are slower.
      canvas.drawPath(toPath(), paint..strokeJoin = length > _maxOutline ? StrokeJoin.bevel : StrokeJoin.round);
    }
  }

  /// Fills the area between the line and [baseline].
  ///
  /// An outline with thousands of corners takes a renderer a hundred milliseconds
  /// to fill. Longer lines are drawn as a strip of triangles, which takes one or
  /// two. The upper edge of a strip is not smoothed: draw a line over it.
  void paintArea(Canvas canvas, double baseline, Paint paint) {
    if (length < 2) return;
    if (length <= _maxOutline) {
      final outline = toPath()
        ..lineTo(_xy[_length - 2], baseline)
        ..lineTo(_xy[0], baseline)
        ..close();
      canvas.drawPath(outline, paint);
      return;
    }
    if (_strip.length < _length * 2) _strip = Float32List(_xy.length * 2);
    for (var i = 0; i < _length; i += 2) {
      _strip[i * 2] = _strip[i * 2 + 2] = _xy[i];
      _strip[i * 2 + 1] = _xy[i + 1];
      _strip[i * 2 + 3] = baseline;
    }
    final strip = Vertices.raw(VertexMode.triangleStrip, Float32List.sublistView(_strip, 0, _length * 2));
    canvas.drawVertices(strip, BlendMode.srcOver, paint);
    strip.dispose();
  }

  /// The line cut into dashes. [pattern] alternates drawn and skipped lengths,
  /// and [offset] is how far into the pattern the line starts.
  Path toDashes(List<double> pattern, double offset) {
    final path = Path(), total = pattern.fold(0.0, (a, b) => a + b);
    if (length < 2) return path;
    if (total <= 0) return toPath();
    var left = offset % total, slot = 0;
    while (left >= pattern[slot]) {
      left -= pattern[slot];
      slot = (slot + 1) % pattern.length;
    }
    left = pattern[slot] - left;
    var px = _xy[0], py = _xy[1], drawing = slot.isEven;
    if (drawing) path.moveTo(px, py);
    for (var i = 2; i < _length; i += 2) {
      final dx = _xy[i] - px, dy = _xy[i + 1] - py, distance = math.sqrt(dx * dx + dy * dy);
      var done = 0.0;
      while (distance - done > left) {
        done += left;
        final x = px + dx * done / distance, y = py + dy * done / distance;
        drawing ? path.lineTo(x, y) : path.moveTo(x, y);
        slot = (slot + 1) % pattern.length;
        drawing = slot.isEven;
        left = pattern[slot];
      }
      left -= distance - done;
      px = _xy[i];
      py = _xy[i + 1];
      if (drawing) path.lineTo(px, py);
    }
    return path;
  }

  /// Replaces the points with the part of [data] that is visible in [frame].
  void trace(PlotData data, PlotFrame frame, PlotAxis axis, LineShape shape) =>
      traceRange(data, shape, frame.scale(axis), min: frame.xMin, max: frame.xMax);

  /// Replaces the points with the part of [data] between x values [min] and [max],
  /// drawn across the area of [scale].
  ///
  /// Where many points share half a pixel only the first, lowest, highest and
  /// last are kept. The result looks the same as drawing every point.
  void traceRange(PlotData data, LineShape shape, YScale scale, {required double min, required double max}) {
    clear();
    if (data.isEmpty) return;
    const overscan = 8.0;
    final left = scale.rect.left, ppx = scale.rect.width / (max - min), xs = data.xs, ys = data.ys;
    final x0 = min - overscan / ppx, x1 = max + overscan / ppx;
    if (xs.last < x0 || xs.first > x1) return;

    double toPx(double x) => left + (x - min) * ppx;

    /// Draws segment [i] to [i] + 1, between x values [from] and [to].
    void segment(int i, double from, double to) {
      final width = (to - from) * ppx;
      if (shape == LineShape.stepped) {
        add(toPx(to), scale.toPx(ys[i]));
        if (to >= xs[i + 1]) add(toPx(to), scale.toPx(ys[i + 1]));
        return;
      }
      final h = xs[i + 1] - xs[i];
      if (shape == LineShape.smooth && width > 3) {
        final m0 = data.tangent(i) * h, m1 = data.tangent(i + 1) * h;
        final steps = math.min((width / 4).ceil(), 400);
        for (var s = 1; s < steps; s++) {
          final x = from + (to - from) * s / steps;
          add(toPx(x), scale.toPx(PlotData.hermite((x - xs[i]) / h, ys[i], ys[i + 1], m0, m1)));
        }
      }
      add(toPx(to), scale.toPx(to >= xs[i + 1] ? ys[i + 1] : data.valueInSegment(i, to, shape)));
    }

    final start = data.lowerBound(x0), end = data.upperBound(x1);
    if (start > 0) add(toPx(x0), scale.toPx(data.valueInSegment(start - 1, x0, shape)));

    void point(int i) {
      if (i == 0) {
        add(toPx(xs[0]), scale.toPx(ys[0]));
      } else {
        segment(i - 1, math.max(xs[i - 1], x0), xs[i]);
      }
    }

    void exact(int i) => add(toPx(xs[i]), scale.toPx(ys[i]));

    final tree = data.tree;
    if (tree == null) {
      for (var i = start; i < end; i++) {
        point(i);
      }
    } else {
      // Columns are counted from the first data point, not from the edge of the
      // screen, so the line does not shimmer while panning.
      var column = -1, first = 0, last = 0, lowest = 0, highest = 0;
      void flush() {
        if (column < 0) return;
        point(first);
        final a = math.min(lowest, highest), b = math.max(lowest, highest);
        if (a != first && a != last) exact(a);
        if (b != a && b != first && b != last) exact(b);
        if (last != first) exact(last);
      }

      void merge(int from, int to, int low, int high) {
        final c = ((xs[from] - xs[0]) * ppx / _columnWidth).floor();
        if (c != column) {
          flush();
          column = c;
          first = from;
          lowest = low;
          highest = high;
        } else {
          if (ys[low] < ys[lowest]) lowest = low;
          if (ys[high] > ys[highest]) highest = high;
        }
        last = to;
      }

      tree.visit(
        start,
        end,
        canMerge: (from, to) => (xs[to] - xs[from]) * ppx <= _columnWidth,
        onPoint: (i) => merge(i, i, i, i),
        onBlock: merge,
      );
      flush();
    }
    if (end < data.length && end > 0) segment(end - 1, math.max(xs[end - 1], x0), x1);
  }
}
