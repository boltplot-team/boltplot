import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/formats.dart';
import '../../plot/bolt_theme.dart';
import '../../plot/plot_legend.dart';
import '../center_text.dart';
import 'donut_model.dart';
import 'donut_options.dart';

/// Builds the middle of a donut. [selection] is null when no slice is highlighted.
typedef DonutCenterBuilder = Widget Function(BuildContext context, DonutSelection? selection);

/// Parts of a whole, as a ring, a pie or half a ring.
///
/// ```dart
/// DonutChart(slices: const [
///   DonutSlice(24, label: 'Mason'),
///   DonutSlice(18, label: 'Steel fixer'),
/// ])
/// ```
class DonutChart extends StatefulWidget {
  /// Creates a donut chart.
  const DonutChart({
    super.key,
    required this.slices,
    this.variant = DonutVariant.donut,
    this.style = const DonutStyle(),
    this.format,
    this.totalLabel = 'Total',
    this.centerBuilder,
    this.interactive = true,
    this.selected,
    this.onSelectionChanged,
    this.onTap,
    this.theme,
    this.legend = LegendPosition.right,
    this.hidden,
    this.onToggleSlice,
    this.animationDuration = const Duration(milliseconds: 700),
    this.semanticLabel,
  });

  /// Parts of the whole, clockwise.
  final List<DonutSlice> slices;

  /// Shape of the chart.
  final DonutVariant variant;

  /// Thickness, gaps and corners.
  final DonutStyle style;

  /// Formats values. See [compactFormat].
  final ValueFormat? format;

  /// Text under the total in the middle.
  final String totalLabel;

  /// Replaces the text in the middle.
  final DonutCenterBuilder? centerBuilder;

  /// Whether slices respond to hovering, tapping and arrow keys.
  final bool interactive;

  /// Index of the highlighted slice. Pass your own to read or change it.
  final ValueNotifier<int?>? selected;

  /// Called when another slice is highlighted, and with null when none is.
  final ValueChanged<DonutSelection?>? onSelectionChanged;

  /// Called when a slice is tapped or clicked.
  final ValueChanged<DonutSelection>? onTap;

  /// Colors and text. Defaults to [BoltThemeData.of].
  final BoltThemeData? theme;

  /// Where the legend goes. It includes the share of every slice.
  final LegendPosition legend;

  /// Labels of hidden slices. Leave null to let the chart keep track.
  final Set<String>? hidden;

  /// Called with the label of a tapped legend entry.
  final ValueChanged<String>? onToggleSlice;

  /// Length of the entry animation. Skipped when the system asks for less motion.
  final Duration animationDuration;

  /// Description for screen readers. Defaults to the value and share of every slice.
  final String? semanticLabel;

  @override
  State<DonutChart> createState() => _DonutChartState();
}

class _DonutChartState extends State<DonutChart>
    with SingleTickerProviderStateMixin, LegendToggles<DonutChart, String> {
  final _model = DonutModel();
  final _focused = ValueNotifier(false);
  late final _motion = AnimationController(vsync: this)..addListener(_onMotion);
  ValueNotifier<int?>? _ownSelected;
  late ValueNotifier<int?> _selected;
  late BoltThemeData _theme;
  DonutSelection? _reported;
  bool _entering = true;

  ValueFormat get _format => widget.format ?? defaultValueFormat;

  @override
  Set<String>? get givenHidden => widget.hidden;

  @override
  ValueChanged<String>? get onToggle => widget.onToggleSlice;

  @override
  void onHiddenChanged() => _configure();

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() => _selected = (widget.selected ?? (_ownSelected ??= ValueNotifier(null)))..addListener(_onSelected);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(DonutChart old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) {
      _selected.removeListener(_onSelected);
      _connect();
    }
    _configure();
  }

  void _configure() {
    _theme = widget.theme ?? BoltThemeData.of(context);
    final moved = _model.configure(
      slices: widget.slices,
      hidden: hidden,
      variant: widget.variant,
      style: widget.style,
      theme: _theme,
      format: _format,
      textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
      textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
    );
    final raised = _model.raise(_model.select(_selected.value)?.index);
    if (moved || raised || _entering) {
      _move(_entering ? widget.animationDuration : const Duration(milliseconds: 280));
      _entering = false;
    }
  }

  void _move(Duration duration) {
    final still = duration == Duration.zero || widget.animationDuration == Duration.zero;
    if (still || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
      _motion.value = 1;
      // Already at 1, the controller would not report a change.
      _model.advance(1);
    } else {
      _motion
        ..duration = duration
        ..forward(from: 0);
    }
  }

  void _onMotion() => _model.advance(Curves.easeOutCubic.transform(_motion.value));

  void _onSelected() {
    final selection = _model.select(_selected.value);
    if (_model.raise(selection?.index)) _move(const Duration(milliseconds: 160));
    if (selection?.index == _reported?.index) return;
    _reported = selection;
    widget.onSelectionChanged?.call(selection);
  }

  @override
  void dispose() {
    _selected.removeListener(_onSelected);
    _ownSelected?.dispose();
    _motion.dispose();
    _focused.dispose();
    _model.dispose();
    super.dispose();
  }

  void _onTapUp(TapUpDetails details) {
    final at = _model.sliceAt(details.localPosition), selection = _model.select(at);
    // A mouse already highlights what is under it.
    if (details.kind != PointerDeviceKind.mouse) _selected.value = at == _selected.value ? null : at;
    if (selection != null) widget.onTap?.call(selection);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey, n = widget.slices.length, current = _selected.value;
    if (key == LogicalKeyboardKey.escape && current != null) {
      _selected.value = null;
      return KeyEventResult.handled;
    }
    final forward = key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.arrowDown;
    if (!forward && key != LogicalKeyboardKey.arrowLeft && key != LogicalKeyboardKey.arrowUp) {
      if (key == LogicalKeyboardKey.enter && widget.onTap != null) {
        if (_model.select(current) case final selection?) widget.onTap!(selection);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    var i = current ?? (forward ? -1 : n);
    for (var tries = 0; tries < n; tries++) {
      i = (i + (forward ? 1 : -1)) % n;
      if (_model.select(i) == null) continue;
      _selected.value = i;
      break;
    }
    return KeyEventResult.handled;
  }

  String get _summary {
    final parts = [
      for (var i = 0; i < widget.slices.length; i++)
        if (_model.select(i) case final s?) '${s.slice.label} ${_format(s.slice.value, null)}, ${percentText(s.share)}',
    ];
    return '${widget.totalLabel} ${_format(_model.total, null)}. ${parts.join('. ')}';
  }

  @override
  Widget build(BuildContext context) {
    final isPie = widget.variant == DonutVariant.pie;
    Widget chart = LayoutBuilder(
      builder: (context, constraints) {
        final hole = _model.layOut(constraints.biggest);
        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DonutPainter(
                    _model,
                    _selected,
                    _focused,
                    _model.version,
                    tooltip: isPie && widget.interactive,
                  ),
                ),
              ),
            ),
            if (!isPie)
              Positioned.fromRect(
                rect: hole,
                child: IgnorePointer(
                  ignoring: widget.centerBuilder == null,
                  child: Align(
                    alignment: widget.variant == DonutVariant.half ? Alignment.bottomCenter : Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: ValueListenableBuilder(
                        valueListenable: _selected,
                        builder: (context, index, _) {
                          final selection = _model.select(index);
                          return widget.centerBuilder?.call(context, selection) ??
                              CenterText(
                                value: _format(selection?.slice.value ?? _model.total, null),
                                label: selection == null
                                    ? widget.totalLabel
                                    : '${selection.slice.label}, ${percentText(selection.share)}',
                                theme: _theme,
                              );
                        },
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    if (widget.interactive) {
      chart = Focus(
        onKeyEvent: _onKey,
        onFocusChange: (has) => _focused.value = has,
        child: TapRegion(
          onTapOutside: (_) => _selected.value = null,
          child: MouseRegion(
            onHover: (e) => _selected.value = _model.sliceAt(e.localPosition),
            onExit: (_) => _selected.value = null,
            child: GestureDetector(behavior: HitTestBehavior.opaque, onTapUp: _onTapUp, child: chart),
          ),
        ),
      );
    }
    return LegendFrame(
      position: widget.legend,
      legend: PlotLegend(
        theme: _theme,
        hidden: hidden,
        direction: widget.legend == LegendPosition.right ? Axis.vertical : Axis.horizontal,
        items: [
          for (var i = 0; i < widget.slices.length; i++)
            LegendItem.block(
              id: widget.slices[i].label,
              label: widget.slices[i].label,
              color: widget.slices[i].color ?? _theme.seriesColor(i),
              value: percentText(_model.share(i)),
            ),
        ],
        onToggle: widget.interactive ? toggle : null,
      ),
      child: Semantics(
        container: true,
        image: true,
        label: widget.semanticLabel ?? _summary,
        child: ExcludeSemantics(
          excluding: widget.centerBuilder == null,
          child: LimitedBox(maxWidth: 300, maxHeight: 300, child: chart),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.model, this.selected, this.focused, this.version, {required this.tooltip})
    : super(repaint: Listenable.merge([model, selected, focused]));

  final DonutModel model;
  final ValueNotifier<int?> selected;
  final ValueNotifier<bool> focused;
  final int version;
  final bool tooltip;

  @override
  void paint(Canvas canvas, Size size) =>
      model.paint(canvas, size, selected.value, focused: focused.value, tooltip: tooltip);

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.model != model || old.version != version || old.selected != selected || old.tooltip != tooltip;
}
