import 'dart:typed_data';

import 'plot_data.dart';

/// Whether [a] and [b] hold the same values.
bool sameValues(Float64List a, Float64List b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The x values of all [data] in order, each once. Null when there are none.
///
/// Returns the list of one of the series when the others add nothing.
Float64List? sharedXs(Iterable<PlotData> data) {
  Float64List? xs;
  for (final d in data) {
    if (d.isNotEmpty) xs = xs == null ? _union(d.xs, d.xs) : _union(xs, d.xs);
  }
  return xs;
}

Float64List _union(Float64List a, Float64List b) {
  if (!identical(a, b) && sameValues(a, b)) return a;
  final out = Float64List(a.length + b.length);
  var i = 0, j = 0, n = 0;
  while (i < a.length || j < b.length) {
    final x = j >= b.length || i < a.length && a[i] <= b[j] ? a[i++] : b[j++];
    if (n == 0 || out[n - 1] != x) out[n++] = x;
  }
  return n == a.length ? a : out.sublist(0, n);
}
