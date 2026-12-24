import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:boltplot/boltplot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws widgets frame by frame while moving a mouse over them, and saves the
/// frames as a GIF, or one of them as a PNG.
class Recorder {
  Recorder(this.tester, this.size, {this.ratio = 1.5});

  final WidgetTester tester;
  final Size size;

  /// Pixels of the image per logical pixel.
  final double ratio;

  // GIFs count time in hundredths of a second.
  static const _frame = Duration(milliseconds: 30);

  final _key = GlobalKey();
  final _pointer = ValueNotifier<(Offset, bool)?>(null);
  late final TestGesture _mouse;
  bool _hasMouse = false;
  Process? _encoder;

  static Future<void> loadFonts() async {
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      roboto.addFont(File('$fonts/Roboto-$weight.ttf').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await roboto.load();
  }

  /// Shows [child], and keeps the state of widgets it has in common with the last one.
  Future<void> show(Widget child, {BoltThemeData charts = BoltThemeData.light, bool dark = false}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        themeAnimationDuration: Duration.zero,
        theme: ThemeData(brightness: dark ? Brightness.dark : Brightness.light, fontFamily: 'Roboto'),
        home: RepaintBoundary(
          key: _key,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Material(
                type: MaterialType.transparency,
                child: BoltTheme(light: charts, dark: charts, child: child),
              ),
              IgnorePointer(child: CustomPaint(painter: _PointerPainter(_pointer))),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> start(String path) async {
    final width = (size.width * ratio).round(), height = (size.height * ratio).round();
    _encoder = await tester.runAsync(
      () => Process.start('ffmpeg', [
        ...['-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${width}x$height'],
        ...['-r', '100/3', '-i', '-', '-c:v', 'libx264rgb', '-crf', '0', '-preset', 'ultrafast', '$path.mkv'],
      ]),
    );
    unawaited(_encoder!.stderr.pipe(stderr));
  }

  Future<void> stop() async {
    await tester.runAsync(() async {
      await _encoder!.stdin.close();
      if (await _encoder!.exitCode != 0) throw StateError('ffmpeg failed');
    });
    if (_hasMouse) await _mouse.removePointer();
  }

  /// Records [seconds]. Moves the mouse to [to] and calls [each] on the way.
  Future<void> run(double seconds, {Offset? to, FutureOr<void> Function(double t)? each}) async {
    final frames = (seconds * 1000 / _frame.inMilliseconds).round(), from = _pointer.value?.$1 ?? to;
    for (var i = 1; i <= frames; i++) {
      if (to != null) await _moveTo(Offset.lerp(from, to, Curves.easeInOutCubic.transform(i / frames))!);
      await each?.call(i / frames);
      await tester.pump(_frame);
      await _capture();
    }
  }

  Future<void> _moveTo(Offset at) async {
    if (!_hasMouse) {
      _hasMouse = true;
      _mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await _mouse.addPointer(location: at);
    }
    await _mouse.moveTo(at);
    _pointer.value = (at, _pointer.value?.$2 ?? false);
  }

  Future<void> press() async {
    await _mouse.down(_pointer.value!.$1);
    _pointer.value = (_pointer.value!.$1, true);
  }

  Future<void> release() async {
    await _mouse.up();
    _pointer.value = (_pointer.value!.$1, false);
  }

  Future<void> click() async {
    await press();
    await run(0.09);
    await release();
  }

  Future<void> scroll(Offset delta) => tester.sendEventToBinding(
    PointerScrollEvent(kind: PointerDeviceKind.mouse, position: _pointer.value!.$1, scrollDelta: delta),
  );

  Future<ui.Image> _image() =>
      (_key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: ratio);

  Future<void> _capture() => tester.runAsync(() async {
    final image = await _image(), bytes = await image.toByteData();
    image.dispose();
    _encoder!.stdin.add(bytes!.buffer.asUint8List());
    await _encoder!.stdin.flush();
  });

  Future<void> savePng(String path) => tester.runAsync(() async {
    final image = await _image(), bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
  });
}

class _PointerPainter extends CustomPainter {
  _PointerPainter(this.pointer) : super(repaint: pointer);

  final ValueNotifier<(Offset, bool)?> pointer;

  static final _arrow = Path()
    ..addPolygon(const [
      Offset.zero, Offset(0, 16.5), Offset(3.9, 12.9), Offset(6.4, 18.6), Offset(9, 17.5), Offset(6.5, 11.9), //
      Offset(11.7, 11.7),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    if (pointer.value case (final at, final pressed)?) {
      if (pressed) canvas.drawCircle(at, 15, Paint()..color = const Color(0x33257DE0));
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..drawPath(
          _arrow.shift(const Offset(0, 1.5)),
          Paint()
            ..color = const Color(0x55000000)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        )
        ..drawPath(
          _arrow,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeJoin = StrokeJoin.round,
        )
        ..drawPath(_arrow, Paint()..color = const Color(0xFF111111))
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.pointer != pointer;
}
