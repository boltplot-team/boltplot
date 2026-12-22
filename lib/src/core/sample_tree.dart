import 'dart:typed_data';

/// Finds the lowest and highest point of any block of samples without scanning it.
///
/// Level 0 covers blocks of [baseSize] points, and each level above covers twice
/// as many. Walking it makes drawing cost depend on the pixels on screen, not on
/// the number of points in the series.
class SampleTree {
  /// Indexes [ys]. Runs once, in O(n).
  SampleTree(this._ys) {
    final blocks = _ys.length ~/ baseSize;
    if (blocks == 0) return;
    final min = Int32List(blocks), max = Int32List(blocks);
    for (var b = 0; b < blocks; b++) {
      final start = b * baseSize;
      var lo = start, hi = start;
      for (var i = start + 1; i < start + baseSize; i++) {
        if (_ys[i] < _ys[lo]) lo = i;
        if (_ys[i] > _ys[hi]) hi = i;
      }
      min[b] = lo;
      max[b] = hi;
    }
    _min.add(min);
    _max.add(max);
    while (_min.last.length > 1) {
      final childMin = _min.last, childMax = _max.last;
      final n = childMin.length >> 1;
      final levelMin = Int32List(n), levelMax = Int32List(n);
      for (var b = 0; b < n; b++) {
        final l = b * 2, r = l + 1;
        levelMin[b] = _ys[childMin[r]] < _ys[childMin[l]] ? childMin[r] : childMin[l];
        levelMax[b] = _ys[childMax[r]] > _ys[childMax[l]] ? childMax[r] : childMax[l];
      }
      _min.add(levelMin);
      _max.add(levelMax);
    }
  }

  /// Shorter series are scanned directly.
  static const minLength = 1024;

  /// Points in a level 0 block.
  static const baseSize = 16;

  final Float64List _ys;
  final List<Int32List> _min = [], _max = [];

  /// Walks points [start] to [end] (exclusive), left to right.
  ///
  /// Uses the largest blocks that [canMerge] allows, given their first and last
  /// index, and single points everywhere else.
  void visit(
    int start,
    int end, {
    required void Function(int index) onPoint,
    required void Function(int first, int last, int minIndex, int maxIndex) onBlock,
    bool Function(int first, int last)? canMerge,
  }) {
    var i = start, level = -1;
    bool usable(int level) {
      if (level >= _min.length) return false;
      final size = baseSize << level;
      if (i % size != 0 || i + size > end) return false;
      return canMerge == null || canMerge(i, i + size - 1);
    }

    while (i < end) {
      while (usable(level + 1)) {
        level++;
      }
      while (level >= 0 && !usable(level)) {
        level--;
      }
      if (level < 0) {
        onPoint(i++);
      } else {
        final size = baseSize << level, block = i ~/ size;
        onBlock(i, i + size - 1, _min[level][block], _max[level][block]);
        i += size;
      }
    }
  }
}
