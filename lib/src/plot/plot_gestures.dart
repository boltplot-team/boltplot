import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/painting.dart' show Axis;

enum _Phase { undecided, drag, longPress, pinch, ignored }

/// Tap, double tap, one finger drag, long press drag and pinch, in one recognizer.
///
/// It claims pinches and drags along [axis], and leaves other drags alone, so a
/// chart inside a scrolling page does not block the page.
class PlotGestureRecognizer extends OneSequenceGestureRecognizer {
  /// Creates a recognizer.
  PlotGestureRecognizer({super.debugOwner});

  /// Direction of the drags to claim.
  Axis axis = Axis.horizontal;

  /// Whether drags are wanted, including those that begin with a long press.
  bool Function() canDrag = () => true;

  /// Whether to claim drags of a finger that did not begin with a long press.
  bool Function() takesTouch = () => true;

  /// Whether pinches are wanted.
  bool Function() canPinch = () => true;

  /// A finger or button went down at a position.
  void Function(Offset at)? onDown;

  /// Tapped at a position.
  void Function(Offset at)? onTap;

  /// Tapped twice at a position.
  void Function(Offset at)? onDoubleTap;

  /// Dragged by [distance] along [axis]. [longPress] is set when the drag began with a long press.
  void Function(Offset at, double distance, PointerDeviceKind kind, {required bool longPress})? onDrag;

  /// Pinched by [scale] around [focus], while moving by [distance] along [axis].
  void Function(Offset focus, double scale, double distance)? onPinch;

  /// Released a drag at [velocity] pixels per second. 0 after a long press.
  void Function(double velocity)? onDragEnd;

  static const _longPress = Duration(milliseconds: 350);

  final Map<int, Offset> _pointers = {};
  Offset _start = Offset.zero;

  // Winning the pointer and starting a gesture are separate: with no competing
  // recognizer the pointer is won before the finger has moved.
  bool _won = false;
  _Phase _phase = _Phase.undecided;
  Timer? _timer;
  VelocityTracker? _velocity;
  Duration? _lastTapTime;
  Offset _lastTap = Offset.zero;

  double _along(Offset offset) => axis == Axis.horizontal ? offset.dx : offset.dy;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pointers[event.pointer] = event.localPosition;
    if (_pointers.length == 1) {
      onDown?.call(event.localPosition);
      _start = event.localPosition;
      _won = false;
      _phase = _Phase.undecided;
      _velocity = VelocityTracker.withKind(event.kind)..addPosition(event.timeStamp, event.localPosition);
      if (event.kind != PointerDeviceKind.mouse) {
        _timer = Timer(_longPress, () {
          if (_phase != _Phase.undecided || !canDrag()) return;
          resolve(GestureDisposition.accepted);
          if (!_won) return;
          _phase = _Phase.longPress;
          onDrag?.call(_start, 0, event.kind, longPress: true);
        });
      }
    } else if (canPinch()) {
      _timer?.cancel();
      _phase = _Phase.pinch;
      resolve(GestureDisposition.accepted);
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      _move(event);
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _timer?.cancel();
      if (event is PointerUpEvent && _pointers.length == 1) {
        if (_phase == _Phase.drag) {
          onDragEnd?.call(_releaseVelocity);
        } else if (_phase == _Phase.longPress) {
          onDragEnd?.call(0);
        } else if (_phase == _Phase.undecided) {
          resolve(GestureDisposition.accepted);
          if (_won) _tap(event);
        }
      }
      _pointers.remove(event.pointer);
      stopTrackingPointer(event.pointer);
    }
  }

  /// Speed at the end of a drag. The estimate can point backwards after a drag that
  /// stopped before its release, and then there is no speed left.
  double get _releaseVelocity {
    final estimate = _velocity!.getVelocityEstimate();
    if (estimate == null) return 0;
    final speed = _along(estimate.pixelsPerSecond);
    return speed * _along(estimate.offset) > 0 ? speed.clamp(-kMaxFlingVelocity, kMaxFlingVelocity) : 0;
  }

  void _move(PointerMoveEvent event) {
    final before = _pointers[event.pointer];
    if (before == null) return;
    if (_pointers.length == 1) {
      _velocity?.addPosition(event.timeStamp, event.localPosition);
      if (_phase == _Phase.undecided) {
        final moved = event.localPosition - _start, slop = computeHitSlop(event.kind, gestureSettings);
        if (moved.dx.abs() <= slop && moved.dy.abs() <= slop) return;
        _timer?.cancel();
        final across = axis == Axis.horizontal ? moved.dy : moved.dx;
        final wanted = event.kind == PointerDeviceKind.mouse || _along(moved).abs() > across.abs() && takesTouch();
        if (!canDrag() || !wanted) {
          _phase = _Phase.ignored;
          resolve(GestureDisposition.rejected);
          return;
        }
        resolve(GestureDisposition.accepted);
        if (_won) _phase = _Phase.drag;
      }
      if (_phase != _Phase.undecided && _phase != _Phase.ignored) {
        onDrag?.call(
          event.localPosition,
          _along(event.localPosition - before),
          event.kind,
          longPress: _phase == _Phase.longPress,
        );
      }
      _pointers[event.pointer] = event.localPosition;
      return;
    }
    if (!_won || _phase != _Phase.pinch) {
      _pointers[event.pointer] = event.localPosition;
      return;
    }
    final (oldFocus, oldSpan) = _spread();
    _pointers[event.pointer] = event.localPosition;
    final (focus, span) = _spread();
    onPinch?.call(focus, oldSpan < 1 ? 1 : span / oldSpan, _along(focus - oldFocus));
  }

  /// Center of all fingers and their average distance from it.
  (Offset, double) _spread() {
    final center = _pointers.values.reduce((a, b) => a + b) / _pointers.length.toDouble();
    return (center, _pointers.values.fold(0.0, (sum, p) => sum + (p - center).distance) / _pointers.length);
  }

  void _tap(PointerUpEvent event) {
    final last = _lastTapTime;
    if (last != null &&
        event.timeStamp - last < kDoubleTapTimeout &&
        (event.localPosition - _lastTap).distance < kDoubleTapSlop) {
      _lastTapTime = null;
      onDoubleTap?.call(event.localPosition);
      return;
    }
    _lastTapTime = event.timeStamp;
    _lastTap = event.localPosition;
    onTap?.call(event.localPosition);
  }

  @override
  void acceptGesture(int pointer) => _won = true;

  @override
  void rejectGesture(int pointer) {
    _timer?.cancel();
    _pointers.remove(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _timer?.cancel();
    _pointers.clear();
    _won = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  String get debugDescription => 'plot';
}

/// Pans a chart that is zoomed in with two fingers on a trackpad, before the page
/// around it scrolls.
class TrackpadPanRecognizer extends VerticalDragGestureRecognizer {
  /// Creates a recognizer.
  TrackpadPanRecognizer({super.debugOwner}) : super(supportedDevices: const {PointerDeviceKind.trackpad});

  /// Whether there is something to pan to.
  bool Function() canPan = () => true;

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => canPan() && super.isPointerPanZoomAllowed(event);
}
