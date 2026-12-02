import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = FireflyMotion;

/// Firefly Swarm: a dusk meadow drawn in layered grass silhouettes under a crescent moon, with 150
/// fireflies flocking over it as boids and blinking with an additive glow. Touching gathers the
/// swarm round the finger, where it orbits; a fast flick scatters it; holding still makes the
/// blinking roll out from the finger in a wave. The grass sways and bends where the swarm passes low.
///
/// Autoplay (20 s): the swarm rests on its spots, a finger traces a figure eight, flicks the swarm
/// apart, holds still to sync the blinking, and the swarm is called home. A touch pauses it; it
/// comes back 3 s after the finger lifts (as in Swift). The swarm is a fixed 60 Hz simulation, so
/// [previewTime] replays a fresh one from rest. Reduce Motion: the resting meadow, still; a touch
/// still gathers the swarm, which then flies home and the meadow stands still again.
class FireflySwarm extends StatefulWidget {
  const FireflySwarm({
    super.key,
    this.autoPlay = true,
    this.hint = const ['Touch to gather', 'Flick to scatter', 'Hold to sync'],
    this.previewTime,
  });

  final bool autoPlay;

  /// The line of hints along the bottom edge.
  final List<String> hint;

  /// Freezes the block at this loop time (seconds, taken `% loop`).
  final double? previewTime;

  @override
  State<FireflySwarm> createState() => FireflySwarmState();
}

class FireflySwarmState extends State<FireflySwarm>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _FireflyPainter(this, _frame);
  FireflyEngine engine = FireflyEngine();
  Size _size = Size.zero;
  bool _settling = false;
  VelocityTracker? _tracker;
  int? _pointer;
  Offset _last = Offset.zero;

  // previewTime: a fresh engine replayed to t, cached by (t, size).
  FireflyEngine? _preview;
  double? _previewAt;
  Size _previewSize = Size.zero;

  /// The engine the frame shows.
  FireflyEngine get shown {
    final t = widget.previewTime;
    if (t == null || _size.isEmpty) return engine;
    final at = t % _M.loop;
    if (_preview == null || _previewAt != at || _previewSize != _size) {
      final e = FireflyEngine()
        ..prime(_size.width, _size.height, autoPlay: true);
      final steps = (at / _M.step).round();
      for (var i = 0; i < steps; i++) {
        e.step(
          0,
          _M.step,
          _size.width,
          _size.height,
          autoPlay: true,
          reducedMotion: false,
        );
      }
      _preview = e;
      _previewAt = at;
      _previewSize = _size;
    }
    return _preview!;
  }

  bool get _plays => widget.autoPlay && !reducedMotion;

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_size.isEmpty) return true; // no engine yet: the first layout makes it
    if (!reducedMotion) return true;
    return engine.fingerDown || engine.hold > 0 || _settling;
  }

  void _rest(Size size) {
    engine = FireflyEngine()..prime(size.width, size.height, autoPlay: _plays);
    _settling = false;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (!_size.isEmpty && widget.previewTime == null) _rest(_size);
    _frame.value++;
  }

  @override
  void didUpdateWidget(FireflySwarm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay && !_size.isEmpty) _rest(_size);
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null || _size.isEmpty) return;
    final holdBefore = engine.hold;
    final cue = engine.step(
      now,
      dt,
      _size.width,
      _size.height,
      autoPlay: _plays || _settling,
      reducedMotion: reducedMotion,
    );
    if (cue == FireflyCue.sync) HapticFeedback.mediumImpact();
    if (reducedMotion) {
      if (holdBefore > 0 && engine.hold <= 0) _settling = true;
      if (_settling && engine.wrapped) _rest(_size);
    }
    _frame.value++;
  }

  void _layout(Size size) {
    if (size == _size) return;
    final first = _size.isEmpty;
    _size = size;
    if (first || reducedMotion) {
      _rest(size);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null || _size.isEmpty) return;
    _pointer = e.pointer;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _last = e.localPosition;
    _settling = false;
    engine.touchDown(now, e.localPosition.dx, e.localPosition.dy);
    HapticFeedback.lightImpact();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    _last = e.localPosition;
    engine.touchMoved(e.localPosition.dx, e.localPosition.dy);
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _tracker = null;
    final flung = engine.touchUp(
      _last.dx,
      _last.dy,
      v.dx,
      v.dy,
      reducedMotion: reducedMotion,
    );
    if (flung) HapticFeedback.mediumImpact();
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _tracker = null;
    engine.touchCancelled();
    wake();
  }

  @override
  void dispose() {
    _painter.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final ink = rgb(0xe8e2c8, .5);
    final style = typeStyle(12, ink, weight: FontWeight.w500, kerning: .2);
    final row = <Widget>[];
    for (var i = 0; i < widget.hint.length; i++) {
      if (i > 0) {
        row.add(
          Container(
            width: 3,
            height: 3,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: rgb(0xe8e2c8, .3),
              shape: BoxShape.circle,
            ),
          ),
        );
      }
      row.add(
        Flexible(
          child: Text(
            widget.hint[i],
            style: style,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
          ),
        ),
      );
    }
    return ColoredBox(
      color: rgb(0x070a1d),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _layout(constraints.biggest);
          return Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                label: 'Firefly swarm',
                hint:
                    'Touch to gather the fireflies, flick to scatter them, hold still to sync their blinking',
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _cancel,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _painter, size: Size.infinite),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: insets.bottom + 14,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: row,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The still pictures: the dusk backdrop (sky, moon, tree lines, meadow floor) and the two glow sprites.
class _FireflyArt {
  static ui.Image? _sprites;

  /// Halo in cell 0, core in cell 1, each 128 px (64 pt at 2 px per point), tinted, on clear.
  static ui.Image get sprites {
    final cached = _sprites;
    if (cached != null) return cached;
    const px = _M.sprite * 2;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    void sprite(
      double x0,
      List<double> color,
      List<double> alphas,
      List<double> stops,
    ) {
      final c = Offset(x0 + px / 2, px / 2);
      final colors = [
        for (final a in alphas)
          Color.from(alpha: a, red: color[0], green: color[1], blue: color[2]),
      ];
      canvas.drawRect(
        Rect.fromLTWH(x0, 0, px, px),
        Paint()..shader = ui.Gradient.radial(c, px / 2, colors, stops),
      );
    }

    sprite(
      0,
      _M.halo,
      const [1, 0.62, 0.3, 0.1, 0],
      const [0, 0.12, 0.3, 0.55, 1],
    );
    sprite(px, _M.core, const [1, 0.9, 0.35, 0], const [0, 0.22, 0.5, 1]);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((px * 2).round(), px.round());
    picture.dispose();
    return _sprites = image;
  }

  /// A tree line along [base]: rounded crowns with now and then a tall pointed conifer.
  static Path treeLine(double w, double base, double scale, int seed) {
    final line = FireflyStars.treeLine;
    double pick(int k) => line[(seed + k) % line.length];
    final p = Path()
      ..moveTo(-10, base + 12)
      ..lineTo(-10, base - 6 * scale);
    var x = -10.0;
    var n = 0;
    while (x < w + 20) {
      if (pick(n) < 0.22) {
        // A conifer: narrow, tall, pointed, its sides gently concave.
        final wide = (13 + pick(n + 1) * 10) * scale;
        final tall = (24 + pick(n + 2) * 22) * scale;
        p.quadraticBezierTo(
          x + wide * 0.42,
          base - tall * 0.45,
          x + wide * 0.5,
          base - tall,
        );
        p.quadraticBezierTo(
          x + wide * 0.58,
          base - tall * 0.45,
          x + wide,
          base - 6 * scale,
        );
        x += wide;
      } else {
        final crown = (12 + pick(n + 1) * 24) * scale;
        final top = base - (12 + pick(n + 2) * 22) * scale;
        p.cubicTo(
          x,
          top,
          x + crown,
          top,
          x + crown,
          base - (4 + pick(n + 3) * 6) * scale,
        );
        x += crown * 0.8;
      }
      n += 4;
    }
    p
      ..lineTo(w + 20, base + 12)
      ..close();
    return p;
  }

  static void drawBackdrop(Canvas c, Size size) {
    final w = size.width;
    final h = size.height;
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h * 0.6),
          [
            rgb(0x070a1d),
            rgb(0x121741),
            rgb(0x2b2a5e),
            rgb(0x6b4a76),
            rgb(0xc97a5c),
          ],
          const [0, 0.32, 0.6, 0.82, 1],
        ),
    );
    // The moon: a thin crescent with a soft halo (SwiftUI blur radius 68, about sigma 34).
    final mx = w * 0.78;
    final my = h * 0.13;
    c.drawCircle(
      Offset(mx, my),
      48,
      Paint()
        ..color = const Color.fromRGBO(214, 208, 255, 0.13)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 34),
    );
    final disc = Path()
      ..addOval(Rect.fromCircle(center: Offset(mx, my), radius: 15));
    final bite = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(mx + 6.5, my - 4), radius: 13.5),
      );
    c.drawPath(
      Path.combine(PathOperation.difference, disc, bite),
      Paint()..color = rgb(0xf2ead6),
    );
    // Two tree lines, the far one paler in the haze, mist lying between them, then the meadow.
    final base = h * 0.6;
    c.drawPath(treeLine(w, base - 12, 0.7, 0), Paint()..color = rgb(0x3a2f5e));
    c.drawRect(
      Rect.fromLTWH(0, base - 40, w, 50),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, base - 40),
          Offset(0, base + 10),
          const [
            Color.fromRGBO(196, 128, 140, 0),
            Color.fromRGBO(176, 118, 146, 0.35),
            Color.fromRGBO(120, 90, 140, 0.1),
          ],
          const [0, 0.7, 1],
        ),
    );
    c.drawPath(treeLine(w, base, 1, 97), Paint()..color = rgb(_M.meadowTop));
    c.drawRect(
      Rect.fromLTWH(0, base + 6, w, h - base - 6),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, base + 6),
          Offset(0, h),
          [rgb(_M.meadowTop), rgb(0x0c0e22), rgb(0x04050b)],
          const [0, 0.45, 1],
        ),
    );
  }
}

class _FireflyPainter extends CustomPainter {
  _FireflyPainter(this.state, Listenable frame) : super(repaint: frame);
  final FireflySwarmState state;

  ui.Image? _backdrop;
  Size _backdropSize = Size.zero;
  double _backdropScale = 0;

  final _starPaint = Paint();
  final _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final _grassPaint = Paint();
  final _shaders = <ui.Shader?>[null, null, null];
  double _shaderHeight = -1;
  final _grassPath = Path();
  final _glowPaint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  static const _max = FireflyEngine.n * 2;
  final _transforms = Float32List(_max * 4);
  final _rects = Float32List(_max * 4);
  final _colors = Int32List(_max);

  void dispose() {
    _backdrop?.dispose();
    _backdrop = null;
  }

  ui.Image _backdropFor(Size size) {
    final scale =
        ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
    final cached = _backdrop;
    if (cached != null && _backdropSize == size && _backdropScale == scale)
      return cached;
    cached?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    _FireflyArt.drawBackdrop(canvas, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * scale).ceil(),
      (size.height * scale).ceil(),
    );
    picture.dispose();
    _backdropSize = size;
    _backdropScale = scale;
    return _backdrop = image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final engine = state.shown;
    if (!engine.ready) return;
    final now = engine.elapsed;
    final backdrop = _backdropFor(size);
    canvas.drawImageRect(
      backdrop,
      Rect.fromLTWH(
        0,
        0,
        backdrop.width.toDouble(),
        backdrop.height.toDouble(),
      ),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.low,
    );

    // Stars, each twinkling a whole number of times per loop.
    final stars = FireflyStars.field;
    for (var i = 0; i < _M.stars; i++) {
      final a =
          0.35 +
          0.65 * (0.5 + 0.5 * math.sin(stars.k[i] * _M.w0 * now + stars.p[i]));
      _starPaint.color = Color.from(
        alpha: a * 0.8,
        red: 0.92,
        green: 0.9,
        blue: 1,
      );
      canvas.drawCircle(
        Offset(stars.x[i] * size.width, stars.y[i] * size.height),
        stars.size[i],
        _starPaint,
      );
    }

    // Faint rings show the sync wave rolling out, one per pulse.
    final s = engine.sync;
    if (s > 0.01) {
      final phase = (_M.syncRate * now) % 1;
      canvas.saveLayer(
        Offset.zero & size,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 4,
            sigmaY: 4,
            tileMode: TileMode.decal,
          ),
      );
      for (var k = 0; k < 3; k++) {
        final r = (phase + k) * _M.waveSpeed;
        _ringPaint.color = Color.from(
          alpha: 0.1 * s * (1 - (phase + k) / 3),
          red: 0.85,
          green: 1,
          blue: 0.55,
        );
        canvas.drawCircle(Offset(engine.syncX, engine.syncY), r, _ringPaint);
      }
      canvas.restore();
    }

    _drawGrass(canvas, 0, size, engine, now);
    _drawFlies(canvas, engine, now, false);
    _drawGrass(canvas, 1, size, engine, now);
    _drawGrass(canvas, 2, size, engine, now);
    _drawFlies(canvas, engine, now, true);
  }

  /// One layer of grass: each blade a tapered curve bent by the wind and the swarm.
  void _drawGrass(
    Canvas canvas,
    int index,
    Size size,
    FireflyEngine engine,
    double now,
  ) {
    final layer = _M.grass[index];
    final blades = FireflyBlades.layers[index];
    final bend = engine.bend;
    final w = size.width;
    final y0 = layer.base * size.height;
    if (_shaderHeight != size.height) {
      _shaderHeight = size.height;
      for (var k = 0; k < 3; k++) {
        final l = _M.grass[k];
        final b = l.base * size.height;
        _shaders[k] = ui.Gradient.linear(
          Offset(0, b - l.high),
          Offset(0, b),
          [rgb(l.tip), rgb(l.color)],
          const [0, 0.75],
        );
      }
    }
    final path = _grassPath..reset();
    for (var i = 0; i < blades.x.length; i++) {
      final x0 = blades.x[i] * w;
      final height = blades.h[i];
      final half = blades.w[i] / 2;
      // Wind: two gusts that repeat per loop, travelling across the meadow.
      final wind =
          0.07 * math.sin(3 * _M.w0 * now - x0 * 0.011 + blades.p[i] * 0.3) +
          0.035 * math.sin(7 * _M.w0 * now + blades.p[i]);
      final k = math.min(
        bend.length - 1,
        math.max(0, (x0 / _M.bucket).floor()),
      );
      final angle =
          blades.lean[i] + wind + (bend.isEmpty ? 0 : bend[k]) * layer.give;
      final tipX = x0 + math.sin(angle) * height;
      final tipY = y0 - math.cos(angle) * height;
      final midX = x0 + math.sin(angle * 0.45) * height * 0.55;
      final midY = y0 - math.cos(angle * 0.45) * height * 0.55;
      path
        ..moveTo(x0 - half, y0)
        ..quadraticBezierTo(midX - half * 0.7, midY, tipX, tipY)
        ..quadraticBezierTo(midX + half * 0.7, midY, x0 + half, y0)
        ..close();
    }
    // The bank the blades stand on, then the blades lit faintly from the sky at their tips.
    path.addRect(Rect.fromLTWH(-10, y0 - 1, w + 20, size.height - y0 + 12));
    _grassPaint.shader = _shaders[index];
    canvas.drawPath(path, _grassPaint);
  }

  /// Glows: halos and cores of one depth layer, added onto the scene in one pass.
  void _drawFlies(Canvas canvas, FireflyEngine engine, double now, bool near) {
    final t = FireflyTraits.shared;
    const px = _M.sprite * 2;
    var n = 0;
    for (var i = 0; i < FireflyEngine.n; i++) {
      final depth = t.depth[i];
      if ((depth >= 0.85) != near) continue;
      final own = t.blinkP[i] + (t.blinkK[i] / _M.loop) * now;
      final glow = _M.flash(own + engine.drift[i]);
      final haloSize = (14 + 62 * glow) * depth;
      final coreSize = (4 + 6 * glow) * depth;
      final fade = 0.55 + 0.45 * _M.clamp01((depth - 0.55) / 0.6);
      final hot = math.min(1.0, (0.3 + glow) * fade);
      final warm = math.min(1.0, glow * 0.85 * fade);
      // The sprites are already tinted; their brightness is the opacity, added with `plus`.
      n = _sprite(n, engine.x[i], engine.y[i], haloSize / px, 0, warm);
      n = _sprite(n, engine.x[i], engine.y[i], coreSize / px, px, hot);
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      _FireflyArt.sprites,
      Float32List.sublistView(_transforms, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      _glowPaint,
    );
  }

  int _sprite(int n, double x, double y, double k, double cell, double alpha) {
    if (alpha <= 0.002 || !x.isFinite || !y.isFinite) return n;
    const half = _M.sprite;
    final o = n * 4;
    _transforms[o] = k;
    _transforms[o + 1] = 0;
    _transforms[o + 2] = x - k * half;
    _transforms[o + 3] = y - k * half;
    _rects[o] = cell;
    _rects[o + 1] = 0;
    _rects[o + 2] = cell + _M.sprite * 2;
    _rects[o + 3] = _M.sprite * 2;
    final a = (alpha.clamp(0.0, 1.0) * 255).round();
    _colors[n] = a << 24 | 0xFFFFFF;
    return n + 1;
  }

  @override
  bool shouldRepaint(_FireflyPainter old) => false;
}
