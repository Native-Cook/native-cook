import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = ZsgMetrics;

/// The block's shader, loaded once.
abstract final class ZenSandGardenResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/zen_sand_garden/zen_sand_light.frag',
    );
  }();
}

/// A raked sand garden seen from above under a low warm sun. Dragging pulls a wooden rake through
/// the sand, leaving five grooves that bend round three mossy stones; tapping a stone sends rings
/// of grooves out round it; a two-finger swipe sweeps the sand level again. The sand's shape is a
/// height map drawn into a strip at a time and lit every frame by a fragment shader.
///
/// [autoPlay] rakes a spiral and three rows of waves, rings the three stones, then sweeps the sand
/// smooth, on an 18 s loop; 4 s after a touch it starts again. Reduce Motion: no script, rings and
/// sweeps land at once, the light holds still.
class ZenSandGarden extends StatefulWidget {
  const ZenSandGarden({
    super.key,
    this.autoPlay = true,
    this.hint = const ['Drag to rake', 'Tap a stone', 'Two fingers to smooth'],
    this.previewTime,
  });

  final bool autoPlay;

  /// The line of hints along the bottom edge.
  final List<String> hint;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<ZenSandGarden> createState() => ZenSandGardenState();
}

class ZenSandGardenState extends State<ZenSandGarden>
    with SingleTickerProviderStateMixin, EngineClock {
  ZsgEngine engine = ZsgEngine();
  final _repaint = ValueNotifier(0);
  Size _size = Size.zero;

  // A preview is a fresh engine stepped to the moment at 60 Hz.
  ZsgEngine? _preview;
  (double, Size)? _previewKey;

  // Pointers: the first one is the rake's finger; the first two make the two-finger swipe.
  final _pointers = <int, Offset>{};
  final _order = <int>[];
  int? _primary;
  Offset _primaryStart = Offset.zero;
  Offset? _twoStart;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _loadResources();
  }

  /// The block loads its own shader: without this only tests (which preload it) ever draw the art.
  void _loadResources() {
    if (ZenSandGardenResources.program != null) return;
    ZenSandGardenResources.load().then(
      (_) {
        if (mounted) _repaint.value++;
      },
      onError: (Object e, StackTrace s) => FlutterError.reportError(
        FlutterErrorDetails(exception: e, stack: s, library: 'zen_sand_garden'),
      ),
    );
  }

  @override
  void didUpdateWidget(ZenSandGarden oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    engine.dispose();
    _preview?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion ||
          engine.map == null ||
          engine.busy ||
          _pointers.isNotEmpty);

  @override
  void onTick(double now, double dt) {
    if (_size.isEmpty) return;
    engine.step(dt, _size, autoPlay: _auto, reducedMotion: reducedMotion);
    engine.map?.commit();
    _repaint.value++;
  }

  /// The engine to draw: the live one, or the preview's, replayed when its moment or size changes.
  ZsgEngine engineFor(Size size) {
    final t = widget.previewTime;
    if (t == null) return engine;
    final key = (t % _M.loop, size);
    if (_previewKey != key || _preview == null) {
      _preview?.dispose();
      final e = _preview = ZsgEngine()..haptics = false;
      _previewKey = key;
      e.step(0, size, autoPlay: true, reducedMotion: false);
      final steps = (key.$1 * 60).round();
      for (var i = 0; i < steps; i++) {
        e.step(1 / 60, size, autoPlay: true, reducedMotion: false);
      }
      e.map?.commit();
    }
    return _preview!;
  }

  // MARK: touch

  double _stamp(PointerEvent e) => e.timeStamp == Duration.zero
      ? engine.elapsed
      : e.timeStamp.inMicroseconds / 1e6;

  Offset? _centroid() {
    if (_order.length < 2) return null;
    final a = _pointers[_order[0]]!, b = _pointers[_order[1]]!;
    return Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _pointers[e.pointer] = e.localPosition;
    _order.add(e.pointer);
    if (_primary == null) {
      _primary = e.pointer;
      _primaryStart = e.localPosition;
      engine.touchChanged(_primaryStart, e.localPosition, _stamp(e));
    }
    if (_twoStart == null && _order.length >= 2) {
      _twoStart = _centroid();
      engine.twoFingersBegan();
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (e.pointer == _primary)
      engine.touchChanged(_primaryStart, e.localPosition, _stamp(e));
    final start = _twoStart, c = _centroid();
    if (start != null && c != null) engine.twoFingersMoved(c - start);
    wake();
  }

  void _up(PointerEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    final index = _order.indexOf(e.pointer);
    if (_twoStart != null && index < 2) {
      _twoStart = null;
      engine.twoFingersEnded();
    }
    if (e.pointer == _primary) {
      engine.touchEnded(e.localPosition, _stamp(e));
      _primary = null;
    }
    _pointers.remove(e.pointer);
    _order.remove(e.pointer);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'Zen sand garden',
      hint: widget.hint.join(', '),
      child: ColoredBox(
        color: rgb(0xd9cdb8),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: LayoutBuilder(
            builder: (context, box) {
              _size = box.biggest;
              return Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(painter: _GardenPainter(this, _repaint)),
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _HintPainter(widget.hint, padding.bottom),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _GardenPainter extends CustomPainter {
  _GardenPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final ZenSandGardenState state;
  ui.FragmentShader? _shader;
  static final _sand = Paint();
  static final _shadow = Paint();
  static final _wood = Paint();
  static final _pin = Paint();
  static final _handle = ui.Gradient.linear(
    const Offset(0, -_M.handleThick / 2),
    const Offset(0, _M.handleThick / 2),
    const [
      Color.fromARGB(255, 196, 160, 112),
      Color.fromARGB(255, 150, 108, 66),
      Color.fromARGB(255, 104, 70, 40),
    ],
    const [0, .55, 1],
  );
  static final _bar = ui.Gradient.linear(
    const Offset(-_M.barThick / 2, 0),
    const Offset(_M.barThick / 2, 0),
    const [
      Color.fromARGB(255, 112, 76, 44),
      Color.fromARGB(255, 206, 168, 118),
      Color.fromARGB(255, 150, 106, 62),
      Color.fromARGB(255, 92, 60, 34),
    ],
    const [0, .3, .7, 1],
  );
  static final _handleShape = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(
      -_M.handleLength,
      -_M.handleThick / 2,
      _M.handleLength - 2,
      _M.handleThick,
    ),
    const Radius.circular(3),
  );
  static final _barShape = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(
      -_M.barThick / 2,
      -_M.barLength / 2,
      _M.barThick,
      _M.barLength,
    ),
    const Radius.circular(3),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final program = ZenSandGardenResources.program;
    final engine = state.engineFor(size);
    final map = engine.map;
    if (program == null || map == null || size.isEmpty) return;

    final (sx, sy, sz, cr, cg, cb, bearing, rise) = _M.sunAt(engine.elapsed);
    final shader = _shader ??= program.fragmentShader();
    var i = 0;
    void f(double v) => shader.setFloat(i++, v);
    f(size.width);
    f(size.height);
    f(map.pw / _M.heightScale);
    f(map.ph / _M.heightScale);
    f(sx);
    f(sy);
    f(sz);
    f(cr);
    f(cg);
    f(cb);
    f(_M.sky[0]);
    f(_M.sky[1]);
    f(_M.sky[2]);
    for (final s in _M.stones) {
      final c = s.centre(size);
      f(c.dx);
      f(c.dy);
      f(s.r);
      f(s.h);
      f(s.a2);
      f(s.p2);
      f(s.a3);
      f(s.p3);
      f(s.a5);
      f(s.p5);
      f(s.tint[0]);
      f(s.tint[1]);
      f(s.tint[2]);
      f(s.moss);
    }
    f(engine.elapsed * _M.twinkle);
    shader.setImageSampler(0, map.image, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, _sand..shader = shader);

    // The rake, standing a little above the sand, its shadow cast away from the sun.
    final alpha = engine.rakeAlpha;
    if (alpha <= .01) return;
    final reach = _M.rakeLift / math.max(.2, math.tan(rise));
    final o = Offset(math.cos(bearing) * reach, math.sin(bearing) * reach);
    _rake(canvas, engine.head - o, engine.heading, alpha, true);
    _rake(canvas, engine.head, engine.heading, alpha, false);
  }

  void _rake(Canvas canvas, Offset p, double angle, double alpha, bool shadow) {
    canvas
      ..save()
      ..translate(p.dx, p.dy)
      ..rotate(angle);
    if (shadow) {
      // SwiftUI blur radii 7 and 6 (Skia sigmas 3.5 and 3 in the other stacks).
      _shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5)
        ..color = Color.fromRGBO(40, 26, 12, .3 * alpha);
      canvas.drawRSuperellipse(_handleShape, _shadow);
      _shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
        ..color = Color.fromRGBO(40, 26, 12, .34 * alpha);
      canvas.drawRSuperellipse(_barShape, _shadow);
    } else {
      _wood
        ..color = Color.fromRGBO(255, 255, 255, alpha)
        ..shader = _handle;
      canvas.drawRSuperellipse(_handleShape, _wood);
      _wood.shader = _bar;
      canvas.drawRSuperellipse(_barShape, _wood);
      _pin.color = Color.fromRGBO(70, 46, 26, .8 * alpha);
      canvas.drawCircle(Offset.zero, 1.6, _pin);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GardenPainter old) => false;
}

/// The hints along the bottom edge: 12 pt medium, 10 pt apart, small dots between them.
class _HintPainter extends CustomPainter {
  _HintPainter(this.hint, this.bottom);
  final List<String> hint;
  final double bottom;
  static final _dot = Paint()..color = rgb(0x5a4a3a, .35);

  @override
  void paint(Canvas canvas, Size size) {
    final style = typeStyle(
      12,
      rgb(0x5a4a3a, .62),
      weight: FontWeight.w500,
      kerning: .2,
    );
    final painters = [for (final h in hint) textPainter(h, style, maxLines: 1)];
    if (painters.isEmpty) return;
    var width = 0.0, height = 0.0;
    for (final p in painters) {
      width += p.width;
      height = math.max(height, p.height);
    }
    width += (painters.length - 1) * (3 + 20);
    final rowBottom = size.height - bottom - 14;
    final top = rowBottom - height;
    var x = (size.width - width) / 2;
    for (var i = 0; i < painters.length; i++) {
      if (i > 0) {
        canvas.drawCircle(Offset(x + 10 + 1.5, top + height / 2), 1.5, _dot);
        x += 23;
      }
      final p = painters[i];
      p.paint(canvas, Offset(x, top + (height - p.height) / 2));
      x += p.width;
    }
  }

  @override
  bool shouldRepaint(_HintPainter old) =>
      old.bottom != bottom || old.hint != hint;
}
