import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'bolt_theme.dart';
import 'plot_controller.dart';
import 'plot_frame.dart';
import 'plot_gestures.dart';
import 'plot_layer.dart';
import 'plot_model.dart';
import 'plot_options.dart';
import 'plot_slider.dart';
import 'plot_tooltip.dart';

/// Builds a tooltip for [selection].
typedef PlotTooltipBuilder = Widget Function(BuildContext context, PlotSelection selection);

/// Axes, zooming, crosshair and tooltip around any set of [PlotLayer]s.
///
/// Ready-made charts such as `SCurveChart` are built on this. Use it directly to
/// combine layers in your own way.
class CartesianPlot extends StatefulWidget {
  /// Creates a plot.
  const CartesianPlot({
    super.key,
    required this.layers,
    this.annotations = const [],
    this.xAxis = const XAxisOptions(),
    this.yAxis = const YAxisOptions(),
    this.secondaryAxis = const YAxisOptions(),
    this.secondaryPlacement = SecondaryPlacement.panel,
    this.secondaryFraction = 0.28,
    this.interaction = const PlotInteraction(),
    this.slider,
    this.direction = Axis.vertical,
    this.controller,
    this.theme,
    this.tooltipBuilder,
    this.onSelectionChanged,
    this.animationDuration = const Duration(milliseconds: 700),
    this.semanticLabel,
  }) : assert(secondaryFraction > 0 && secondaryFraction < 1),
       assert(slider == null || direction == Axis.vertical, 'A horizontal plot cannot have a slider');

  /// What to draw, from back to front.
  final List<PlotLayer> layers;

  /// Marked dates, values and periods.
  final List<PlotAnnotation> annotations;

  /// Horizontal axis settings.
  final XAxisOptions xAxis;

  /// Main vertical axis settings.
  final YAxisOptions yAxis;

  /// Settings of the axis used by layers on [PlotAxis.secondary].
  final YAxisOptions secondaryAxis;

  /// Where layers on [PlotAxis.secondary] are drawn.
  final SecondaryPlacement secondaryPlacement;

  /// Share of the height given to layers on [PlotAxis.secondary].
  final double secondaryFraction;

  /// What the user can do.
  final PlotInteraction interaction;

  /// Shows a line that stays in place and can be dragged, instead of the crosshair.
  final PlotSlider? slider;

  /// Which way values run. With [Axis.horizontal] they run to the right, and x
  /// runs down. Layers on [PlotAxis.secondary] are not supported there.
  final Axis direction;

  /// Reads and changes the visible range and crosshair.
  final PlotController? controller;

  /// Colors and text. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Replaces the built-in tooltip with a widget.
  final PlotTooltipBuilder? tooltipBuilder;

  /// Called when the crosshair moves to another point, and with null when it hides.
  final ValueChanged<PlotSelection?>? onSelectionChanged;

  /// Length of the entry animation. Skipped when the system asks for less motion.
  final Duration animationDuration;

  /// Description for screen readers.
  final String? semanticLabel;

  @override
  State<CartesianPlot> createState() => _CartesianPlotState();
}

class _CartesianPlotState extends State<CartesianPlot> with TickerProviderStateMixin {
  final _model = PlotModel();
  final _focus = FocusNode(debugLabel: 'CartesianPlot');
  final _focused = ValueNotifier(false), _onSlider = ValueNotifier(false);
  late final _reveal = AnimationController(vsync: this);
  late final _glide = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(_onGlide);
  late final _settle = AnimationController(vsync: this, duration: const Duration(milliseconds: 180))
    ..addListener(_onSettle);
  late final _fling = AnimationController.unbounded(vsync: this)..addListener(_onFling);

  PlotController? _ownController;
  late PlotController _controller;
  (double, double) _glideFrom = (0, 1), _glideTo = (0, 1);
  Offset? _mouse;
  double _flingAt = 0, _panZoomScale = 1, _settleFrom = 0, _settleTo = 0, _grabOffset = 0;
  double? _selected;
  bool _started = false, _pointerFocus = false, _grabbed = false;

  bool get _isHorizontal => widget.direction == Axis.horizontal;

  /// The part of [offset] that runs along the x axis.
  double _along(Offset offset) => _isHorizontal ? offset.dy : offset.dx;

  bool get _reducedMotion => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    _connect(widget.controller);
  }

  void _connect(PlotController? controller) {
    _controller = controller ?? (_ownController ??= PlotController());
    _controller.addListener(_onRange);
    _controller.cursor.addListener(_onCursor);
  }

  void _disconnect() {
    _controller.removeListener(_onRange);
    _controller.cursor.removeListener(_onCursor);
    _controller.detach(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
    if (_started) return;
    _started = true;
    if (_reducedMotion || widget.animationDuration == Duration.zero) {
      _reveal.value = 1;
    } else {
      _reveal
        ..duration = widget.animationDuration
        ..forward();
    }
  }

  @override
  void didUpdateWidget(CartesianPlot old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      _disconnect();
      _connect(widget.controller);
    }
    _configure();
  }

  void _configure() {
    assert(
      !_isHorizontal || widget.layers.every((l) => l.axis == PlotAxis.primary),
      'A horizontal plot has no secondary axis',
    );
    _model.configure(
      layers: widget.layers,
      annotations: widget.annotations,
      xAxis: widget.xAxis,
      yAxis: widget.yAxis,
      secondaryAxis: widget.secondaryAxis,
      placement: widget.secondaryPlacement,
      secondaryFraction: widget.secondaryFraction,
      hasSlider: widget.slider != null && widget.interaction.crosshair,
      isHorizontal: _isHorizontal,
      theme: widget.theme ?? BoltThemeData.of(context),
      textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
    );
    _controller.attach(this, _model.fullMin, _model.fullMax, _model.columnPadding);
    if (!_glide.isAnimating) {
      _model.show(_controller.min, _controller.max, maxZoom: widget.interaction.maxZoom, notify: false);
    }
  }

  @override
  void dispose() {
    _disconnect();
    _ownController?.dispose();
    _reveal.dispose();
    _glide.dispose();
    _fling.dispose();
    _settle.dispose();
    _focus.dispose();
    _focused.dispose();
    _onSlider.dispose();
    _model.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- range

  void _onRange() {
    final to = (_controller.min ?? _model.fullMin, _controller.max ?? _model.fullMax);
    if (_controller.isAnimated && !_reducedMotion) {
      _glideFrom = (_model.viewMin, _model.viewMax);
      _glideTo = to;
      _glide.forward(from: 0);
    } else {
      _glide.stop();
      _show(to);
    }
  }

  void _show((double, double) range) => _model.show(range.$1, range.$2, maxZoom: widget.interaction.maxZoom);

  void _onGlide() {
    final t = Curves.easeOutCubic.transform(_glide.value);
    double mix(double a, double b) => a + (b - a) * t;
    _show((mix(_glideFrom.$1, _glideTo.$1), mix(_glideFrom.$2, _glideTo.$2)));
  }

  void _onFling() {
    final delta = _fling.value - _flingAt;
    _flingAt = _fling.value;
    _pan(delta);
  }

  /// How far the visible range moves along when the chart is dragged by [distance].
  double _shift(double distance) => _model.plot == null || !_model.isZoomed
      ? 0
      : (-distance / _model.pxPerX).clamp(_model.fullMin - _model.viewMin, _model.fullMax - _model.viewMax);

  void _pan(double distance) {
    if (_model.plot == null || !_model.isZoomed || distance == 0) return;
    final moved = _shift(distance);
    if (moved == 0) {
      _fling.stop();
      return;
    }
    _controller.showRange(_model.viewMin + moved, _model.viewMax + moved, animate: false);
    _followMouse();
  }

  void _zoom(double factor, double px, {bool animate = false}) {
    if (_model.plot == null || !widget.interaction.zoom || factor <= 0) return;
    _fling.stop();
    final full = _model.fullMax - _model.fullMin, span = _model.viewMax - _model.viewMin;
    final next = (span / factor).clamp(_model.minSpan(widget.interaction.maxZoom), full);
    if (next >= full) return _controller.reset(animate: animate);
    final focus = _model.pxToX(px);
    final lo = (focus - (focus - _model.viewMin) * next / span).clamp(_model.fullMin, _model.fullMax - next);
    _controller.showRange(lo, lo + next, animate: animate);
    if (!animate) _followMouse();
  }

  // ---------------------------------------------------------------- crosshair

  void _onCursor() {
    final x = _controller.cursor.value ?? _sliderStart;
    final at = x == null ? null : _resolve(x);
    if (at == _selected) return;
    _selected = at;
    widget.onSelectionChanged?.call(at == null ? null : _model.select(at));
  }

  double _resolve(double x) => widget.interaction.snap && widget.slider == null ? _model.snap(x) : x;

  double? get _sliderStart => widget.slider == null ? null : _model.sliderStart(widget.slider!);

  /// Horizontal distance from [at] to the slider.
  double? _toSlider(Offset at) {
    final x = _controller.cursor.value ?? _sliderStart, plot = _model.plot;
    if (widget.slider == null || x == null || plot == null) return null;
    return at.dx - (plot.left + (x - _model.viewMin) * _model.pxPerX);
  }

  /// Moves the slider from where it was let go to the nearest point.
  void _settleSlider(double x) {
    final start = _sliderStart!;
    var to = x;
    if (widget.interaction.snap) {
      to = _model.snap(x);
      if ((start - x).abs() < (to - x).abs()) to = start;
    }
    _settleFrom = _controller.cursor.value ?? start;
    _settleTo = to;
    if (_reducedMotion) {
      _controller.cursor.value = to;
    } else {
      _settle.forward(from: 0);
    }
  }

  void _onSettle() {
    final t = Curves.easeOutCubic.transform(_settle.value);
    _controller.cursor.value = _settle.isCompleted ? _settleTo : _settleFrom + (_settleTo - _settleFrom) * t;
  }

  void _onHover(Offset at) {
    _mouse = at;
    if (widget.slider == null) return _pointAt(at);
    _onSlider.value = (_toSlider(at)?.abs() ?? double.infinity) <= 14;
  }

  void _onTap(Offset at) {
    if (widget.slider == null || _model.plot == null) return _pointAt(at);
    if (widget.interaction.crosshair) _settleSlider(_model.pxToX(_along(at)));
  }

  void _hideCrosshair() {
    _mouse = null;
    _onSlider.value = false;
    if (widget.slider == null) _controller.clearSelection();
  }

  void _pointAt(Offset at) {
    if (_model.plot == null || !widget.interaction.crosshair) return;
    _controller.cursor.value = _resolve(_model.pxToX(_along(at)));
  }

  /// Selects what has moved under a resting mouse.
  void _followMouse() {
    if (_mouse case final at? when widget.slider == null) _pointAt(at);
  }

  // ---------------------------------------------------------------- input

  void _onDrag(Offset at, double distance, PointerDeviceKind kind, {required bool longPress}) {
    if (kind == PointerDeviceKind.mouse) _mouse = at;
    if (_grabbed) {
      _pointAt(at.translate(-_grabOffset, 0));
    } else if (longPress || !_model.isZoomed) {
      _grabbed = widget.slider != null;
      _pointAt(at);
    } else {
      _pan(distance);
    }
  }

  void _onDown(Offset at) {
    _fling.stop();
    _settle.stop();
    final distance = widget.interaction.crosshair ? _toSlider(at) : null;
    _grabbed = distance != null && distance.abs() <= 24;
    _grabOffset = _grabbed ? distance! : 0;
    if (_focus.hasFocus) return;
    _pointerFocus = true;
    _focus.requestFocus();
  }

  void _onDragEnd(double velocity) {
    if (_grabbed) {
      _grabbed = false;
      final x = _controller.cursor.value;
      if (x != null) _settleSlider(x);
      return;
    }
    if (!_model.isZoomed || velocity.abs() < 80 || _reducedMotion) return;
    _flingAt = 0;
    _fling.animateWith(FrictionSimulation(0.05, 0, velocity));
  }

  void _onSignal(PointerSignalEvent event) {
    final options = widget.interaction;
    if (!options.zoom) return;
    if (event is PointerScaleEvent) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoom(event.scale, _along(event.localPosition)),
      );
    } else if (event is PointerScrollEvent) {
      final keys = HardwareKeyboard.instance, delta = event.scrollDelta;
      final zoom = switch (options.wheelZoom) {
        WheelZoom.always => true,
        WheelZoom.never => false,
        WheelZoom.withModifier => keys.isControlPressed || keys.isMetaPressed,
      };
      final along = _along(delta), lengthwise = along.abs() > (_isHorizontal ? delta.dx : delta.dy).abs();
      // A horizontal chart scrolls with the wheel, and hands over to the page at its ends.
      if (_model.isZoomed && lengthwise && (!_isHorizontal || !zoom && _shift(-along) != 0)) {
        GestureBinding.instance.pointerSignalResolver.register(event, (_) => _pan(-along));
      } else if (zoom && delta.dy != 0) {
        GestureBinding.instance.pointerSignalResolver.register(
          event,
          (_) => _zoom(math.exp(-delta.dy / 300), _along(event.localPosition)),
        );
      }
    }
  }

  void _onTrackpad(PointerPanZoomUpdateEvent event) {
    if (event.scale != _panZoomScale) {
      _zoom(event.scale / _panZoomScale, _along(event.localPosition));
      _panZoomScale = event.scale;
    } else if (!_isHorizontal && event.localPanDelta.dx.abs() > event.localPanDelta.dy.abs()) {
      _pan(event.localPanDelta.dx);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey, options = widget.interaction, cursor = _controller.cursor;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed || keys.isAltPressed) return KeyEventResult.ignored;
    final next = _isHorizontal ? LogicalKeyboardKey.arrowDown : LogicalKeyboardKey.arrowRight;
    final previous = _isHorizontal ? LogicalKeyboardKey.arrowUp : LogicalKeyboardKey.arrowLeft;
    if (options.crosshair && (key == next || key == previous)) {
      final forward = key == next, x = cursor.value ?? _sliderStart;
      final to = x == null
          ? _model.snap(forward ? _model.viewMin : _model.viewMax)
          : _model.step(_resolve(x), forward: forward);
      if (to < _model.viewMin || to > _model.viewMax) {
        final span = _model.viewMax - _model.viewMin;
        _controller.showRange(to - span / 2, to + span / 2, animate: false);
      }
      _settle.stop();
      cursor.value = to;
      return KeyEventResult.handled;
    }
    final frame = _model.frame;
    if (options.zoom && frame != null) {
      final x = cursor.value, focus = x == null ? frame.plot.center.dx : frame.xToPx(x);
      if (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add || key == LogicalKeyboardKey.numpadAdd) {
        _zoom(1.5, focus, animate: true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.minus || key == LogicalKeyboardKey.numpadSubtract) {
        _zoom(1 / 1.5, focus, animate: true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
        _controller.reset();
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.escape && cursor.value != null) {
      _controller.clearSelection();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.interaction, builder = widget.tooltipBuilder, slider = widget.slider;
    Widget chart = Stack(
      fit: StackFit.expand,
      children: [
        // Hovering repaints only the second layer, never the series.
        RepaintBoundary(child: CustomPaint(painter: _ChartPainter(_model, _reveal, _model.version))),
        if (options.crosshair)
          RepaintBoundary(
            child: CustomPaint(
              painter: slider == null
                  ? _CrosshairPainter(
                      _model,
                      _controller.cursor,
                      _focused,
                      _model.version,
                      snap: options.snap,
                      tooltip: builder == null,
                    )
                  : SliderPainter(
                      model: _model,
                      slider: slider,
                      cursor: _controller.cursor,
                      active: _onSlider,
                      focused: _focused,
                      reveal: _reveal,
                      version: _model.version,
                      showValues: slider.showValues && builder == null,
                    ),
            ),
          ),
        if (options.crosshair && builder != null)
          Positioned.fill(
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: Listenable.merge([_model, _controller.cursor]),
                builder: (context, _) {
                  final x = _controller.cursor.value ?? _sliderStart, frame = _model.frame;
                  if (x == null || frame == null) return const SizedBox.shrink();
                  final selection = _model.select(_resolve(x));
                  if (selection == null) return const SizedBox.shrink();
                  return CustomSingleChildLayout(
                    delegate: _TooltipLayout(_anchor(_model, frame, selection.x), isRow: _isHorizontal),
                    child: builder(context, selection),
                  );
                },
              ),
            ),
          ),
      ],
    );

    if (options.crosshair || options.zoom) {
      chart = RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          PlotGestureRecognizer: GestureRecognizerFactoryWithHandlers<PlotGestureRecognizer>(
            () => PlotGestureRecognizer(debugOwner: this),
            (r) => r
              ..axis = (_isHorizontal ? Axis.vertical : Axis.horizontal)
              ..canDrag = (() => widget.interaction.crosshair || _model.isZoomed)
              // Until there is something to pan to, a page should scroll instead.
              ..takesTouch = (() => !_isHorizontal || _model.isZoomed)
              ..canPinch = (() => widget.interaction.zoom)
              ..onDown = _onDown
              ..onTap = _onTap
              ..onDoubleTap = ((at) => _model.isZoomed ? _controller.reset() : _zoom(3, _along(at), animate: true))
              ..onDrag = _onDrag
              ..onDragEnd = _onDragEnd
              ..onPinch = (focus, scale, distance) {
                _zoom(scale, _along(focus));
                _pan(distance);
              },
          ),
          if (_isHorizontal && options.zoom)
            TrackpadPanRecognizer: GestureRecognizerFactoryWithHandlers<TrackpadPanRecognizer>(
              () => TrackpadPanRecognizer(debugOwner: this),
              (r) => r
                ..canPan = (() => _model.isZoomed)
                ..onStart = ((_) => _fling.stop())
                ..onUpdate = ((d) => _pan(d.delta.dy))
                ..onEnd = ((d) => _onDragEnd(d.velocity.pixelsPerSecond.dy)),
            ),
        },
        child: chart,
      );
      chart = Listener(
        onPointerSignal: _onSignal,
        onPointerPanZoomStart: (_) => _panZoomScale = 1,
        onPointerPanZoomUpdate: options.zoom ? _onTrackpad : null,
        child: ValueListenableBuilder(
          valueListenable: _onSlider,
          builder: (context, onSlider, child) => MouseRegion(
            cursor: onSlider ? SystemMouseCursors.resizeLeftRight : MouseCursor.defer,
            onHover: (e) => _onHover(e.localPosition),
            onExit: (_) => _hideCrosshair(),
            child: child,
          ),
          child: TapRegion(onTapOutside: (_) => _hideCrosshair(), child: chart),
        ),
      );
      chart = Focus(
        focusNode: _focus,
        onKeyEvent: _onKey,
        onFocusChange: (has) {
          _focused.value = has && !_pointerFocus;
          _pointerFocus = false;
        },
        child: chart,
      );
    }
    chart = LimitedBox(maxWidth: 480, maxHeight: 300, child: chart);
    if (slider == null || !options.crosshair) {
      return Semantics(container: true, image: true, label: widget.semanticLabel, child: chart);
    }
    return ValueListenableBuilder(
      valueListenable: _controller.cursor,
      builder: (context, cursor, child) {
        final x = cursor ?? _sliderStart!;
        void step(bool forward) => _controller.cursor.value = _model.step(x, forward: forward);
        return Semantics(
          container: true,
          slider: true,
          label: widget.semanticLabel,
          value: _describe(x),
          increasedValue: _describe(_model.step(x, forward: true)),
          decreasedValue: _describe(_model.step(x, forward: false)),
          onIncrease: () => step(true),
          onDecrease: () => step(false),
          child: child,
        );
      },
      child: chart,
    );
  }

  String _describe(double x) {
    final selection = _model.select(x);
    if (selection == null) return _model.formatX(x);
    return [
      selection.title,
      for (final (readout, text) in selection.readouts) '${readout.label} $text'.trim(),
    ].join(', ');
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.model, this.reveal, this.version) : super(repaint: Listenable.merge([model, reveal]));

  final PlotModel model;
  final Animation<double> reveal;
  final int version;

  @override
  void paint(Canvas canvas, Size size) => model.paint(canvas, size, Curves.easeInOutCubic.transform(reveal.value));

  @override
  bool shouldRepaint(_ChartPainter old) => old.model != model || old.version != version;
}

class _CrosshairPainter extends CustomPainter {
  _CrosshairPainter(this.model, this.cursor, this.focused, this.version, {required this.snap, required this.tooltip})
    : super(repaint: Listenable.merge([model, cursor, focused]));

  final PlotModel model;
  final ValueListenable<double?> cursor;
  final ValueListenable<bool> focused;
  final int version;
  final bool snap, tooltip;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final frame = model.frameFor(size), theme = frame.theme;
    if (focused.value) {
      canvas.drawRRect(
        RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(4)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = theme.palette.first,
      );
    }
    final x = cursor.value;
    if (x == null) return;
    final selection = model.select(snap ? model.snap(x) : x);
    if (selection == null) return;
    canvas.save();
    frame.turn(canvas);
    final px = frame.xToPx(selection.x), column = model.columnRect(selection.x, frame);
    if (column != null) {
      canvas.drawRect(column, Paint()..color = theme.text.withValues(alpha: 0.07));
    } else {
      canvas.drawLine(
        Offset(px, frame.plot.top),
        Offset(px, frame.plot.bottom),
        Paint()
          ..color = theme.axis
          ..strokeWidth = 1,
      );
    }
    for (final (readout, _) in selection.readouts) {
      if (!readout.marker) continue;
      final at = Offset(px, frame.scale(readout.axis).toPx(readout.dotAt ?? readout.value));
      canvas
        ..drawCircle(at, 6, Paint()..color = theme.surface)
        ..drawCircle(at, 4, Paint()..color = readout.color ?? theme.palette.first);
    }
    canvas.restore();
    if (!tooltip) return;
    paintTooltip(
      canvas,
      anchor: _anchor(model, frame, selection.x),
      isRow: frame.isHorizontal,
      chart: frame.size,
      theme: theme,
      labels: frame.labels,
      title: selection.title,
      readouts: selection.readouts,
    );
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.model != model ||
      old.version != version ||
      old.cursor != cursor ||
      old.snap != snap ||
      old.tooltip != tooltip;
}

/// Area on the screen a tooltip for [x] is placed beside.
Rect _anchor(PlotModel model, PlotFrame frame, double x) {
  final px = frame.xToPx(x);
  return frame.rectToScreen(model.columnRect(x, frame) ?? Rect.fromLTRB(px, frame.plot.top, px, frame.plot.bottom));
}

class _TooltipLayout extends SingleChildLayoutDelegate {
  _TooltipLayout(this.anchor, {required this.isRow});

  final Rect anchor;
  final bool isRow;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => tooltipOffset(anchor, size, childSize, isRow: isRow);

  @override
  bool shouldRelayout(_TooltipLayout old) => old.anchor != anchor || old.isRow != isRow;
}
