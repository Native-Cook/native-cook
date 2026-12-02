import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'frame.dart';
import 'motion.dart';

typedef _P = PluckStringHarpPhysics;
typedef _C = PluckStringHarpPalette;

/// A harp of eight glowing strings on a carved wooden frame, in a dark room. Drag across the
/// strings to pluck them: each one is caught by the finger, pulled aside, and slips free into a
/// ringing standing wave whose glow brightens with its swing. Neighbours shimmer in sympathy, note
/// names float up and fade, and a quick strum leaves a trail of light. Autoplay plays an
/// arpeggio, a strum down and a strum up on a 9.5 s loop; a touch holds it for 3 s after the hand
/// leaves. Reduce Motion stops the loop and the strings' swing; plucks still glow.
class PluckStringHarp extends StatefulWidget {
  const PluckStringHarp({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.title = 'Eight strings · C major',
    this.hint = 'Drag across the strings',
  });

  static const loop = _P.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  /// The small line above the harp, and the hint below it.
  final String title, hint;

  @override
  State<PluckStringHarp> createState() => PluckStringHarpState();
}

class PluckStringHarpState extends State<PluckStringHarp>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late PluckStringHarpSim sim;
  PluckStringHarpLayout? _layout;
  (Size, EdgeInsets)? _layoutKey;
  ui.Picture? _frame;
  ({double at, (Size, EdgeInsets) layout})? _previewKey;
  PluckStringHarpSim? _preview;
  int _answered = 0;

  bool get _previewing => widget.previewTime != null;

  /// Where the strings are, once laid out.
  PluckStringHarpGeometry? get geometry => _layout?.geometry;

  /// The sim the painter draws: the frozen preview or the live one.
  PluckStringHarpSim get shown => _previewing ? (_preview ?? sim) : sim;

  @override
  bool get moving => !_previewing && (_layout == null || sim.active);

  @override
  void initState() {
    super.initState();
    sim = PluckStringHarpSim(looping: widget.autoPlay, still: false);
  }

  void _configureSim() {
    final looping = widget.autoPlay && !reducedMotion;
    if (sim.looping != looping || sim.still != reducedMotion) {
      sim
        ..looping = looping
        ..still = reducedMotion
        ..clock = 0;
    }
  }

  @override
  void onReducedMotion(bool reduced) => _configureSim();

  @override
  void didUpdateWidget(PluckStringHarp oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configureSim();
    _present();
    wake();
  }

  void _setLayout(Size size, EdgeInsets insets) {
    final key = (size, insets);
    if (key == _layoutKey) return;
    final first = _layoutKey == null;
    _layoutKey = key;
    _layout = PluckStringHarpLayout(
      size.width,
      size.height,
      insets.top,
      insets.bottom,
    );
    _frame?.dispose();
    _frame = PluckStringHarpFrame.record(_layout!, size);
    if (first) WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  /// Builds the frozen frame: a fresh harp played one whole loop and then up to t at 60 Hz, so
  /// t = 0 is the frame every later loop starts on.
  void _present() {
    final layout = _layout;
    final preview = widget.previewTime;
    if (layout == null || preview == null) {
      _repaint.value++;
      return;
    }
    final at = preview % _P.loop;
    final key = (at: at, layout: _layoutKey!);
    if (_previewKey != key) {
      _previewKey = key;
      final s = PluckStringHarpSim(looping: true, still: false);
      final steps = ((_P.loop + at) * 60).round();
      for (var i = 0; i < steps; i++) {
        s.step(layout.geometry, 1 / 60);
      }
      _preview = s;
    }
    _repaint.value++;
  }

  @override
  void onTick(double now, double dt) {
    final layout = _layout;
    if (layout == null) return;
    sim.step(layout.geometry, dt);
    if (sim.userPlucks > _answered) {
      _answered = sim.userPlucks;
      HapticFeedback.selectionClick();
    }
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (_previewing) return;
    sim.fingerDown(e.localPosition.dx, e.localPosition.dy);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (_previewing) return;
    sim.fingerMove(e.localPosition.dx, e.localPosition.dy);
    wake();
  }

  void _up(PointerEvent e) {
    if (_previewing) return;
    final layout = _layout;
    // A tap that went down and up inside one frame: let the sim see the finger once.
    if (layout != null && sim.justDown && !sim.scripted) {
      sim.step(layout.geometry, 1 / 60);
    }
    sim.fingerUp();
    wake();
  }

  @override
  void dispose() {
    _frame?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'A harp with eight strings. Drag across the strings to play.',
      hint: widget.hint,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            _setLayout(size, insets);
            if (_previewing) _present();
            return ClipRect(
              child: Stack(
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      size: size,
                      painter: _StillPainter(
                        _frame!,
                        insets,
                        widget.title.toUpperCase(),
                        widget.hint,
                      ),
                    ),
                  ),
                  CustomPaint(
                    size: size,
                    painter: _LivePainter(this, _layout!, _repaint),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The recorded frame and the two lines of text.
class _StillPainter extends CustomPainter {
  _StillPainter(this.frame, this.insets, this.title, this.hint)
    : super(repaint: PaintingBinding.instance.systemFonts);

  final ui.Picture frame;
  final EdgeInsets insets;
  final String title, hint;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawColor(rgb(_C.room[2]), BlendMode.src)
      ..drawPicture(frame);
    final head = textPainter(
      title,
      typeStyle(12, rgb(_C.label), weight: FontWeight.w600, kerning: 2.4),
    );
    head.paint(canvas, Offset((size.width - head.width) / 2, insets.top + 22));
    final foot = textPainter(
      hint,
      TextStyle(
        fontFamily: 'Georgia',
        fontFamilyFallback: const ['Georgia', 'serif'],
        fontStyle: FontStyle.italic,
        fontSize: 15,
        color: rgb(_C.label, 0.75),
      ),
    );
    foot.paint(
      canvas,
      Offset(
        (size.width - foot.width) / 2,
        size.height - insets.bottom - 26 - foot.height,
      ),
    );
  }

  @override
  bool shouldRepaint(_StillPainter old) =>
      old.frame != frame ||
      old.insets != insets ||
      old.title != title ||
      old.hint != hint;
}

/// Every string, its glow and its vibration, the floating notes and the finger's light.
class _LivePainter extends CustomPainter {
  _LivePainter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);

  final PluckStringHarpState state;
  final PluckStringHarpLayout layout;

  // Thickness of the lowest and highest string (pt).
  static const gaugeLow = 2.6, gaugeHigh = 1.35;
  // Points sampled along each string when it is drawn.
  static const samples = 30;
  // Glow around a sounding string: a wide haze and a tight core.
  static const hazeWidth = 16.0, hazeBlur = 11.0;
  static const coreWidth = 5.0, coreBlur = 3.5;
  // Note names rise this far (pt) over their life.
  static const noteRise = 74.0, noteSize = 26.0;

  static final _envelope = Float64List(samples + 1);
  static final _path = Path(), _band = Path();
  static final _warm = Paint();
  static final _bandPaint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  static final _haze = _stroke(hazeWidth)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, hazeBlur);
  static final _core = _stroke(coreWidth)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, coreBlur);
  static final _string = _stroke(1);
  static final _hair = _stroke(0.7);
  static final _trail = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  static final _fingerGlow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _fingerCore = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  static final _layerPaint = Paint();
  static const _noteStyle = TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: ['Georgia', 'serif'],
    fontStyle: FontStyle.italic,
    fontSize: noteSize,
  );
  static final _haloStyle = _noteStyle.copyWith(color: rgb(_C.glow));
  static final _inkStyle = _noteStyle.copyWith(color: rgb(_C.noteInk));
  static final _haloBlur = ui.ImageFilter.blur(
    sigmaX: 6,
    sigmaY: 6,
    tileMode: TileMode.decal,
  );

  static Paint _stroke(double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static ui.Gradient? _warmShader;
  static Offset? _warmAt;

  /// The string's colour between idle and hot, mixed per channel and rounded.
  static Color mix(int a, int b, double t) {
    int channel(int shift) {
      final x = (a >> shift) & 0xff, y = (b >> shift) & 0xff;
      return (x + (y - x) * t).round();
    }

    return Color(0xFF000000 | channel(16) << 16 | channel(8) << 8 | channel(0));
  }

  static double easeOut(double t) => 1 - (1 - t) * (1 - t) * (1 - t);

  @override
  void paint(Canvas canvas, Size size) {
    final sim = state.shown;
    final still = sim.still;
    final g = layout.geometry;

    // The room warms with the music.
    var energy = 0.0;
    for (var i = 0; i < _P.strings; i++) {
      energy += sim.heat[i];
    }
    energy = math.min(1, energy / 3);
    if (energy > 0.005) {
      final c = Offset(layout.centreX, layout.centreY);
      if (_warmAt != c) {
        _warmAt = c;
        _warmShader = ui.Gradient.radial(c, 300, [
          const Color.fromRGBO(255, 170, 80, 0.16),
          const Color.fromRGBO(255, 170, 80, 0),
        ]);
      }
      _warm
        ..shader = _warmShader
        ..color = Color.fromRGBO(255, 255, 255, energy);
      canvas.drawCircle(c, 300, _warm);
    }

    for (var i = 0; i < _P.strings; i++) {
      final x = g.x[i], y0 = g.top[i];
      final length = g.bottom[i] - y0;
      final heat = sim.heat[i];
      _path.reset();
      var widest = 0.0;
      for (var k = 0; k <= samples; k++) {
        final s = k / samples;
        final px = x + sim.displacement(i, s), py = y0 + length * s;
        k == 0 ? _path.moveTo(px, py) : _path.lineTo(px, py);
        final e = sim.envelope(i, s);
        _envelope[k] = e;
        if (e > widest) widest = e;
      }

      // The blur of a vibrating string: the whole width it sweeps, faintly lit.
      if (widest > 0.5) {
        _band.reset();
        for (var k = 0; k <= samples; k++) {
          final y = y0 + length * (k / samples);
          k == 0
              ? _band.moveTo(x + _envelope[k], y)
              : _band.lineTo(x + _envelope[k], y);
        }
        for (var k = samples; k >= 0; k--) {
          _band.lineTo(x - _envelope[k], y0 + length * (k / samples));
        }
        _band.close();
        canvas.drawPath(
          _band,
          _bandPaint..color = rgb(_C.glow, 0.2 * math.min(1, widest / 5)),
        );
      }
      if (heat > 0.01) {
        canvas
          ..drawPath(_path, _haze..color = rgb(_C.glow, 0.3 * heat))
          ..drawPath(_path, _core..color = rgb(_C.glowCore, 0.8 * heat));
      }
      final gauge = gaugeLow + ((gaugeHigh - gaugeLow) * i) / (_P.strings - 1);
      canvas.drawPath(
        _path,
        _string
          ..strokeWidth = gauge
          ..color = mix(_C.stringIdle, _C.stringHot, math.min(1, heat * 1.15)),
      );
      // A hairline of light along the string's lit side.
      canvas
        ..save()
        ..translate(-gauge * 0.22, 0)
        ..drawPath(_path, _hair..color = rgb(0xfff6e6, 0.18 + 0.55 * heat))
        ..restore();
    }

    // Note names drifting up from where each string was plucked.
    for (var n = 0; n < _P.notePool; n++) {
      final age = sim.noteAge[n];
      if (age < 0) continue;
      final t = age / _P.noteLife;
      final alpha =
          math.min(1.0, age / 0.12) *
          math.pow(math.max(0.0, 1 - t), 1.5).toDouble();
      if (alpha <= 0.002) continue;
      final string = sim.noteString[n];
      final name = _P.noteNames[string];
      final rise = still ? 0.0 : noteRise * easeOut(t);
      final nx = sim.noteX[n] + 16 + (still ? 0 : math.sin(t * 3 + string) * 5);
      final ny = sim.noteY[n] - 10 - rise;
      final halo = textPainter(name, _haloStyle);
      final ink = textPainter(name, _inkStyle);
      final baseline = ink.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final origin = Offset(nx - ink.width / 2, ny - baseline);
      final box = (origin & ink.size).inflate(24);
      canvas.saveLayer(
        box,
        _layerPaint
          ..color = Color.fromRGBO(255, 255, 255, alpha * 0.7)
          ..imageFilter = _haloBlur,
      );
      halo.paint(canvas, origin);
      canvas
        ..restore()
        ..saveLayer(
          box,
          _layerPaint
            ..imageFilter = null
            ..color = Color.fromRGBO(255, 255, 255, alpha),
        );
      ink.paint(canvas, origin);
      canvas.restore();
    }

    // The finger's light, and a short trail behind it.
    for (var k = 0; k < _P.trail; k++) {
      final age = sim.time - sim.trailT[k];
      if (age > _P.trailLife || age < 0) continue;
      final t = age / _P.trailLife;
      canvas.drawCircle(
        Offset(sim.trailX[k], sim.trailY[k]),
        10 * (1 - t * 0.5),
        _trail..color = rgb(_C.glowCore, 0.32 * (1 - t) * (1 - t)),
      );
    }
    if (sim.down) {
      final f = Offset(sim.fx, sim.fy);
      canvas
        ..drawCircle(f, 20, _fingerGlow..color = rgb(_C.glow, 0.4))
        ..drawCircle(f, 5, _fingerCore..color = rgb(0xfff4e2, 0.85));
    }
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.state != state || old.layout != layout;
}
