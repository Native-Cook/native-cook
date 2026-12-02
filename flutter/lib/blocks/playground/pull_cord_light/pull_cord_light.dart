import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PullCordLightMetrics;

/// The room photo (bundled: the source fetches it from Unsplash at run time), loaded once.
abstract final class PullCordLightResources {
  static ui.Image? room;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    final data = await rootBundle.load(
      'lib/blocks/playground/pull_cord_light/assets/room.jpg',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    room = frame.image;
  }();
}

/// A dark bedroom at dusk with a pendant lamp hanging from the ceiling and its pull cord, a chain of
/// links simulated as a rope. Pulling the cord down stretches it; letting go past the click switches
/// the lamp: the bulb glows, a warm cone of light fades in under the shade and the room comes up in
/// lamplight with a soft flicker, while the cord bounces and swings. Pull again to switch it off.
/// The lamp itself can be grabbed and swung, and the cone sweeps the room with it.
///
/// [autoPlay] is a 10 s loop: pull on, swing the lamp, pull off, rest. A touch takes over; 4 s after
/// it the loop starts again. Reduce Motion: no loop, the light comes up without flicker and the
/// lamp barely swings. The room photo is bundled (the source loads it from the network).
class PullCordLight extends StatefulWidget {
  const PullCordLight({
    super.key,
    this.initiallyOn = false,
    this.autoPlay = true,
    this.onToggle,
    this.previewTime,
  });

  /// Starts with the light on.
  final bool initiallyOn;
  final bool autoPlay;

  /// Called when a pull switches the light.
  final ValueChanged<bool>? onToggle;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<PullCordLight> createState() => _PullCordLightState();
}

class _PullCordLightState extends State<PullCordLight>
    with SingleTickerProviderStateMixin, EngineClock {
  late PullCordLightEngine engine = PullCordLightEngine(
    initiallyOn: widget.initiallyOn,
  );
  PullCordLightEngine? _preview;
  (double, double, double)? _previewKey;
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  EdgeInsets insets = EdgeInsets.zero;
  int _pointers = 0;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// What is drawn: the live engine, or the frozen preview.
  PullCordLightEngine get view => _previewing ? (_preview ?? engine) : engine;

  @override
  void initState() {
    super.initState();
    PullCordLightResources.load().then((_) {
      if (mounted) _repaint.value++;
    });
  }

  @override
  bool get moving =>
      !_previewing && (!engine.hasRope || !engine.still || _pointers > 0);

  @override
  void onReducedMotion(bool reduced) => _configure();

  @override
  void didUpdateWidget(PullCordLight old) {
    super.didUpdateWidget(old);
    _configure();
    _repaint.value++;
    wake();
  }

  void _configure() {
    if (engine.width > 0) {
      engine.configure(
        engine.width,
        engine.height,
        autoPlay: _auto,
        reduced: reducedMotion,
      );
    }
  }

  void _layout(Size size) {
    final first = !engine.hasRope;
    engine.configure(
      size.width,
      size.height,
      autoPlay: _auto,
      reduced: reducedMotion,
    );
    final t = widget.previewTime;
    if (t != null) {
      final key = (t % _M.loop, size.width, size.height);
      if (key != _previewKey) {
        _previewKey = key;
        _preview = _replay(key.$1, size);
      }
    }
    if (first) SchedulerBinding.instance.addPostFrameCallback((_) => wake());
  }

  /// A fresh engine played at 60 Hz up to [t]: every loop starts from the same rest.
  static PullCordLightEngine _replay(double t, Size size) {
    final e = PullCordLightEngine()
      ..configure(size.width, size.height, autoPlay: true, reduced: false);
    final steps = (t * 60).round();
    for (var i = 0; i < steps; i++) {
      e.step(1 / 60);
    }
    return e;
  }

  @override
  void onTick(double now, double dt) {
    if (_previewing) return;
    engine.step(dt);
    _drain();
    _repaint.value++;
  }

  void _drain() {
    for (final h in engine.haptics) {
      if (h == PullCordLightHaptic.click) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
    engine.haptics.clear();
    if (engine.toggles.isNotEmpty) {
      final toggles = List.of(engine.toggles);
      engine.toggles.clear();
      final cb = widget.onToggle;
      if (cb != null) scheduleMicrotask(() => toggles.forEach(cb));
    }
  }

  void _down(PointerDownEvent e) {
    if (_previewing) return;
    _pointers++;
    if (_pointers == 1)
      engine.touchBegan(e.localPosition.dx, e.localPosition.dy);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (_previewing || _pointers == 0) return;
    engine.touchMoved(e.localPosition.dx, e.localPosition.dy);
  }

  void _up(PointerEvent e) {
    if (_previewing || _pointers == 0) return;
    _pointers--;
    if (_pointers == 0) engine.touchEnded();
    wake();
  }

  void _toggle() {
    engine.toggle();
    _drain();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'Pendant lamp. Pull the cord to switch the light.',
      button: true,
      onTap: _toggle,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: LayoutBuilder(
          builder: (context, c) {
            _layout(c.biggest);
            return ClipRect(
              child: CustomPaint(size: c.biggest, painter: _painter),
            );
          },
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _PullCordLightState state;

  final _fill = Paint();
  final _layer = Paint();
  final _cordPath = Path();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2.2;
  final _wirePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..color = rgb(0x2a2e38);

  static final _night = ColorFilter.matrix(_scaled(_M.night));
  static final _lit = ColorFilter.matrix(_scaled(_M.lamp));
  static final _dome = _domePath();
  static final _bead = _beadPath();

  static List<double> _scaled(List<double> m) => [
    for (var i = 0; i < 20; i++) i % 5 == 4 ? m[i] * 255 : m[i],
  ];

  static Path _domePath() => Path()
    ..moveTo(-11, 10)
    ..cubicTo(-38, 12, -_M.shadeRim + 2, 40, -_M.shadeRim, _M.shadeDepth)
    ..lineTo(_M.shadeRim, _M.shadeDepth)
    ..cubicTo(_M.shadeRim - 2, 40, 38, 12, 11, 10)
    ..close();

  static Path _beadPath() => Path()
    ..moveTo(0, -2)
    ..cubicTo(5, -2, 7.5, 10, 7, 17)
    ..cubicTo(6.5, 25, 3.5, 28, 0, 28)
    ..cubicTo(-3.5, 28, -6.5, 25, -7, 17)
    ..cubicTo(-7.5, 10, -5, -2, 0, -2)
    ..close();

  Color _c(int argb) => Color(argb);

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.view;
    if (!e.hasRope) return;
    final width = size.width, height = size.height;
    final pivotX = width / 2;
    final wire = height * _M.wireShare;
    final glow = e.glow;
    final full = Offset.zero & size;
    final room = PullCordLightResources.room;

    if (room != null) {
      final rw = room.width.toDouble(), rh = room.height.toDouble();
      final scale = math.max(width / rw, height / rh);
      final fill = Rect.fromLTWH(
        (width - rw * scale) / 2,
        (height - rh * scale) / 2,
        rw * scale,
        rh * scale,
      );
      final src = Rect.fromLTWH(0, 0, rw, rh);
      canvas.drawImageRect(
        room,
        src,
        fill,
        Paint()
          ..colorFilter = _night
          ..filterQuality = FilterQuality.medium,
      );
      if (glow > .001) {
        // The lit room: brightest where the cone lands, so it sweeps the room as the lamp swings.
        final d = wire + _M.shadeDepth + height * .42;
        final pool = Offset(
          pivotX - d * math.sin(e.angle),
          _M.pivotY + d * math.cos(e.angle),
        );
        canvas.saveLayer(
          full,
          _layer..color = Color.fromRGBO(255, 255, 255, clamp01(glow)),
        );
        canvas.drawImageRect(
          room,
          src,
          fill,
          Paint()
            ..colorFilter = _lit
            ..filterQuality = FilterQuality.medium,
        );
        canvas.drawRect(
          full,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..shader = ui.Gradient.radial(
              pool,
              height * .8,
              const [Color(0xFFFFFFFF), Color(0x80FFFFFF), Color(0x1FFFFFFF)],
              const [0, .45, 1],
            ),
        );
        canvas.restore();
      }
    } else {
      canvas.drawRect(full, _fill..color = rgb(0x07090d));
    }
    // A vignette that keeps the corners of the room in shadow.
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(width / 2, height * .42),
          height * .72,
          [rgb(0, 0), rgb(0, .25), rgb(0, .72)],
          const [0, .55, 1],
        ),
    );

    final filament = e.filament;
    final halo = [
      rgb(0xffd696, pullCordAlpha(.75 * filament)),
      rgb(0xffbe78, 0),
    ];

    // The lamp's frames: `lamp` turns about the ceiling point, `shade` sits at the end of the wire.
    void lampFrame() {
      canvas
        ..translate(pivotX, _M.pivotY)
        ..rotate(e.angle);
    }

    void shadeFrame() {
      lampFrame();
      canvas.translate(0, wire);
    }

    void haloOval(double cy, double r) {
      canvas.drawOval(
        Rect.fromCircle(center: Offset(0, cy), radius: r),
        Paint()
          ..blendMode = BlendMode.screen
          ..shader = ui.Gradient.radial(Offset(0, cy), r, halo),
      );
    }

    // The cone of light, which turns with the lamp.
    if (glow > .001) {
      const coneTop = _M.shadeDepth + 4;
      final coneEnd = height * _M.coneLength;
      final coneHalf = width * _M.coneSpread;
      final cone = Path()
        ..moveTo(-_M.shadeRim * .86, coneTop)
        ..lineTo(_M.shadeRim * .86, coneTop)
        ..lineTo(coneHalf, coneEnd)
        ..lineTo(-coneHalf, coneEnd)
        ..close();
      final core = Path()
        ..moveTo(-_M.shadeRim * .5, coneTop)
        ..lineTo(_M.shadeRim * .5, coneTop)
        ..lineTo(coneHalf * .42, coneEnd * .8)
        ..lineTo(-coneHalf * .42, coneEnd * .8)
        ..close();
      canvas.save();
      shadeFrame();
      final blur = Paint()
        ..blendMode = BlendMode.screen
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _sigma,
          sigmaY: _sigma,
          tileMode: TileMode.decal,
        );
      canvas.saveLayer(cone.getBounds().inflate(_sigma * 3), blur);
      canvas.drawPath(
        cone,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, coneTop),
            Offset(0, coneEnd),
            [
              rgb(0xffdca0, pullCordAlpha(.5 * glow)),
              rgb(0xffc478, pullCordAlpha(.2 * glow)),
              rgb(0xffb46e, 0),
            ],
            const [0, .35, 1],
          ),
      );
      canvas.restore();
      haloOval(_M.shadeDepth + 10, 150);
      canvas.saveLayer(core.getBounds().inflate(_sigma * 3), blur);
      canvas.drawPath(
        core,
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, coneTop),
            Offset(0, coneEnd * .8),
            [rgb(0xffeecd, pullCordAlpha(.4 * glow)), rgb(0xffdcaa, 0)],
          ),
      );
      canvas.restore();
      canvas.restore();
    } else if (filament > .001) {
      // The halo outlives the cone while the filament cools.
      canvas.save();
      shadeFrame();
      haloOval(_M.shadeDepth + 10, 150);
      canvas.restore();
    }

    final p = e.rope;
    _cordPath.reset();
    _cordPath.moveTo(p[0], p[1]);
    for (var i = 1; i < _M.segments; i++) {
      final o = i * 4;
      _cordPath.quadraticBezierTo(
        p[o],
        p[o + 1],
        (p[o] + p[o + 4]) / 2,
        (p[o + 1] + p[o + 5]) / 2,
      );
    }
    const last = _M.segments * 4;
    _cordPath.lineTo(p[last], p[last + 1]);

    // The cord's shadow on the wall.
    if (glow > .003) {
      canvas.save();
      canvas.translate(5 * glow, 4 * glow);
      canvas.saveLayer(
        _cordPath.getBounds().inflate(12),
        _layer
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 1.25,
            sigmaY: 1.25,
            tileMode: TileMode.decal,
          ),
      );
      _layer.imageFilter = null;
      canvas.drawPath(
        _cordPath,
        _stroke..color = rgb(0, pullCordAlpha(.38 * glow)),
      );
      canvas.restore();
      canvas.restore();
    }

    // The wire and the shade.
    final roomLight = .16 + .84 * glow;
    canvas.save();
    lampFrame();
    canvas.drawLine(Offset.zero, Offset(0, wire + 4), _wirePaint);
    canvas.translate(0, wire);
    canvas.drawRect(
      const Rect.fromLTWH(-9, -2, 18, 14),
      _fill..color = rgb(0x1d1a16),
    );
    canvas.drawPath(
      _dome,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-_M.shadeRim, 0),
          const Offset(_M.shadeRim, 0),
          [
            _c(pullCordMix(0x0a0c11, 0x2a2622, roomLight)),
            _c(pullCordMix(0x2c3243, 0x5d564d, roomLight)),
            _c(pullCordMix(0x3c4660, 0x3b352f, roomLight)),
            _c(pullCordMix(0x1a1f2c, 0x1d1a17, roomLight)),
          ],
          const [0, .32, .7, 1],
        ),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-_M.shadeRim, _M.shadeDepth - 6, _M.shadeRim * 2, 12),
      _fill..color = _c(pullCordMix(0x05060a, 0xffd9a0, glow)),
    );
    canvas.restore();

    // The cord and its bead.
    canvas.drawPath(
      _cordPath,
      _stroke..color = _c(pullCordMix(0x80869a, 0xefe2cc, roomLight)),
    );
    const o = _M.segments * 4;
    final turn = math.atan2(p[o + 1] - p[o - 3], p[o] - p[o - 4]) - math.pi / 2;
    canvas.save();
    canvas.translate(p[o], p[o + 1]);
    canvas.rotate(turn);
    canvas.drawPath(
      _bead,
      Paint()
        ..shader = ui.Gradient.linear(const Offset(-7, 0), const Offset(7, 0), [
          _c(pullCordMix(0x6c5847, 0xd49a62, roomLight)),
          _c(pullCordMix(0x2a2019, 0x7a4b28, roomLight)),
        ]),
    );
    canvas.restore();

    // The bulb and its glow.
    canvas.save();
    shadeFrame();
    if (filament > .001) haloOval(_M.shadeDepth + 2, 34);
    canvas.drawCircle(
      const Offset(0, _M.shadeDepth + 1),
      _M.bulbR,
      _fill
        ..color = _c(pullCordMix3(0x4d525e, 0xffb36b, 0xfff6e2, .35, filament)),
    );
    canvas.drawCircle(
      const Offset(-4.5, _M.shadeDepth - 3),
      3.2,
      _fill..color = rgb(0xffffff, .35),
    );
    canvas.restore();

    _caption(canvas, size, e);
  }

  /// SwiftUI's `.blur(radius: 16)` on the cone layers, as a sigma.
  static const _sigma = 16.0;

  void _caption(Canvas canvas, Size size, PullCordLightEngine e) {
    final label = textPainter(
      'LINEN ROOM · PENDANT',
      const TextStyle(
        fontFamily: 'Avenir Next',
        fontFamilyFallback: ['AvenirNext-DemiBold', 'CupertinoSystemText'],
        fontWeight: FontWeight.w600,
        fontSize: 11,
        letterSpacing: 2,
        color: Color(0x99FFF0DC),
      ),
    );
    const titleStyle = TextStyle(
      fontFamily: 'Avenir Next',
      fontFamilyFallback: ['AvenirNext-DemiBold', 'CupertinoSystemDisplay'],
      fontWeight: FontWeight.w600,
      fontSize: 34,
      letterSpacing: -.5,
      color: Color(0xFFFFF3E2),
    );
    final off = textPainter('Lights off', titleStyle);
    final onText = textPainter('Lights on', titleStyle);
    final hint = textPainter(
      'Pull the cord · Swing the lamp',
      const TextStyle(
        fontFamily: 'Avenir Next',
        fontFamilyFallback: ['AvenirNext-Medium', 'CupertinoSystemText'],
        fontWeight: FontWeight.w500,
        fontSize: 13,
        color: Color(0xFFF3E6D4),
      ),
    );
    const x = 28.0;
    final bottom = size.height - state.insets.bottom - 26;
    final hintTop = bottom - hint.height;
    final titleTop = hintTop - 4 - 44;
    final labelTop = titleTop - 4 - label.height;
    label.paint(canvas, Offset(x, labelTop));
    final w = size.width;
    paintGroup(canvas, Rect.fromLTWH(0, titleTop - 10, w, 64), 1 - e.level, () {
      off.paint(canvas, Offset(x, titleTop));
    });
    paintGroup(canvas, Rect.fromLTWH(0, titleTop - 10, w, 64), e.glow, () {
      onText.paint(canvas, Offset(x, titleTop));
    });
    paintGroup(
      canvas,
      Rect.fromLTWH(0, hintTop - 4, w, hint.height + 8),
      .45 + .25 * e.level,
      () {
        hint.paint(canvas, Offset(x, hintTop));
      },
    );
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
