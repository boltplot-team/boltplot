import 'dart:math' as math;
import 'dart:ui';

/// Outline of a ring slice from angle [start], [sweep] radians wide.
///
/// The [gap] to the next slice has the same width from the inner to the outer
/// edge. Gap and [corner] shrink with slices too small for them.
Path slicePath(
  Offset center,
  double inner,
  double outer,
  double start,
  double sweep, {
  double gap = 0,
  double corner = 0,
}) {
  final outerRect = Rect.fromCircle(center: center, radius: outer);
  if (sweep >= math.pi * 2 - 1e-6) {
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(outerRect);
    return inner > 0 ? (ring..addOval(Rect.fromCircle(center: center, radius: inner))) : ring;
  }

  final end = start + sweep, sine = sweep < math.pi ? math.sin(sweep / 2) : 1.0;
  var half = math.min(gap / 2, outer * sine / 2);
  // The edges of a wide slice must not cross the hole.
  if (inner > 0 && sweep >= math.pi) half = math.min(half, inner * 0.9);
  Offset polar(double radius, double angle) => center + Offset.fromDirection(angle, radius);
  // A point on the trimmed edge at angle [a]. [side] is 1 for the first edge and -1 for the last.
  Offset edge(double a, double along, int side) => polar(along, a) + Offset.fromDirection(a + side * math.pi / 2, half);

  // Where a corner circle touches the arc, as an angle, and the edge, as a distance.
  (double, double) corners(double toCenter, double radius) => (
    math.asin(math.min(1, (half + radius) / toCenter)),
    math.sqrt(math.max(0, toCenter * toCenter - (half + radius) * (half + radius))),
  );

  var round = math.min(corner, (outer - inner) / 2);
  if (sweep < math.pi) round = math.min(round, math.max(0, (outer * sine - half) / (1 + sine)));
  final (outerTurn, outerReach) = corners(outer - round, round);

  // The two edges of a narrow slice meet at a point. Beyond it there is an inner arc.
  final tip = half / sine, hasArc = inner > tip;
  var innerRound = hasArc ? round : 0.0;
  if (hasArc && sine < 1) innerRound = math.min(innerRound, math.max(0, (inner * sine - half) / (1 - sine)));

  final path = Path();
  if (hasArc) {
    final (innerTurn, innerReach) = corners(inner + innerRound, innerRound);
    final turn = Radius.circular(innerRound), from = edge(start, innerReach, 1);
    path
      ..moveTo(from.dx, from.dy)
      ..addOuter(edge, polar, outerRect, start, end, outerTurn, outerReach, outer, round);
    final last = edge(end, innerReach, -1);
    path.lineTo(last.dx, last.dy);
    if (innerRound > 0) path.arcToPoint(polar(inner, end - innerTurn), radius: turn);
    path.arcTo(Rect.fromCircle(center: center, radius: inner), end - innerTurn, -(sweep - 2 * innerTurn), false);
    if (innerRound > 0) path.arcToPoint(from, radius: turn);
  } else {
    final from = sweep < math.pi ? polar(tip, start + sweep / 2) : edge(start, 0, 1);
    path
      ..moveTo(from.dx, from.dy)
      ..addOuter(edge, polar, outerRect, start, end, outerTurn, outerReach, outer, round);
    if (sweep >= math.pi) {
      final last = edge(end, 0, -1);
      path.lineTo(last.dx, last.dy);
    }
  }
  return path..close();
}

extension on Path {
  void addOuter(
    Offset Function(double, double, int) edge,
    Offset Function(double, double) polar,
    Rect rect,
    double start,
    double end,
    double turn,
    double reach,
    double outer,
    double round,
  ) {
    final first = edge(start, reach, 1);
    lineTo(first.dx, first.dy);
    if (round > 0) arcToPoint(polar(outer, start + turn), radius: Radius.circular(round));
    arcTo(rect, start + turn, end - start - 2 * turn, false);
    if (round > 0) arcToPoint(edge(end, reach, -1), radius: Radius.circular(round));
  }
}
