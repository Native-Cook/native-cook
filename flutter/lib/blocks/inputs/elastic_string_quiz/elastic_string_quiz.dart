import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = ElasticStringQuizMotion;

/// The backdrop shader and the halo sprite, loaded once.
abstract final class ElasticStringQuizResources {
  static ui.FragmentProgram? program;
  static ui.Image? halo;
  static Future<void>? _loading;
  static bool get ready => program != null && halo != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/elastic_string_quiz/field.frag',
    );
    final data = await rootBundle.load(
      'lib/blocks/inputs/elastic_string_quiz/assets/halo.png',
    );
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    halo = (await codec.getNextFrame()).image;
    codec.dispose();
  }
}

abstract final class _Art {
  static const words = [
    'drift',
    'muster',
    'roam',
    'moor',
    'amass',
    'stray',
    'fix',
    'collect',
  ];
  static const answers = ['anchor', 'gather', 'wander'];
  static const correct = [2.0, 1, 2, 0, 1, 2, 0, 1];
  static const cords = [0x9C3A7E, 0xA8396B, 0xB83A5E];
  static const beads = [0xBC4388, 0xC0437A, 0xBC4269];
  static const semi = 'ElasticStringQuizBarlowSemiBold';
  static const bold = 'ElasticStringQuizBarlowBold';
  static const medium = 'ElasticStringQuizBarlowMedium';

  static TextStyle style(double size, Color color, String family) =>
      TextStyle(fontFamily: family, fontSize: size, color: color, height: 1);

  /// Each character's advance, as CoreText gives them (no kerning between glyphs).
  static double advance(String ch, double size, String family) =>
      textPainter(ch, style(size, const Color(0xFFFFFFFF), family)).width;

  static double width(String text, double size, String family) {
    var w = 0.0;
    for (var i = 0; i < text.length; i++) {
      w += advance(text[i], size, family);
    }
    return w;
  }

  static Script script() {
    final centers = <double>[];
    for (final word in words) {
      var x = 201 - width(word, 52, semi) / 2;
      for (var k = 0; k < 10; k++) {
        if (k < word.length) {
          final w = advance(word[k], 52, semi);
          centers.add(x + w / 2);
          x += w;
        } else {
          centers.add(201);
        }
      }
    }
    return Script(
      n: 8,
      answers: Vs(List.of(correct.map((e) => e.toDouble()))),
      lens: Vs([for (final w in words) w.length.toDouble()]),
      cx: Vs(centers),
      cA: 2,
      cB: 1,
      cW: 0,
      score: 6412,
      top: 0,
      arm: 44,
    );
  }

  static Color blend(int a, int b, double k, [double alpha = 1]) {
    double ch(int s) =>
        _M.mix(((a >> s) & 255).toDouble(), ((b >> s) & 255).toDouble(), k) /
        255;
    return Color.from(
      alpha: _M.clamp01(alpha),
      red: ch(16).clamp(0.0, 1.0),
      green: ch(8).clamp(0.0, 1.0),
      blue: ch(0).clamp(0.0, 1.0),
    );
  }
}

/// Elastic String Quiz: a synonym quiz on three elastic cords hanging from a hub. Pull a cord's
/// bead down past the arm line and let go: a pulse runs up the cord, and the word above either rolls
/// on (right) or the cord snaps and the others twang (wrong). A sideways swipe strums the cords.
/// The twelve-second film answers two words and misses one; touch takes it over, and 2 s after the
/// last touch it eases back. Sounds of the native versions are not played here (no audio plugin);
/// the haptics are. Reduced motion: the rest frame, still; answers land at once.
class ElasticStringQuiz extends StatefulWidget {
  const ElasticStringQuiz({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [ElasticStringQuizMotion.LOOP]).
  final double? previewTime;

  @override
  State<ElasticStringQuiz> createState() => ElasticStringQuizState();
}

enum _Grab { bead, recap, strum }

class ElasticStringQuizState extends State<ElasticStringQuiz>
    with SingleTickerProviderStateMixin, EngineClock {
  late ElasticStringQuizEngine engine;
  final _repaint = ValueNotifier(0);
  ui.FragmentShader? shader;
  EdgeInsets insets = EdgeInsets.zero;
  Frame? _preview;
  double? _previewAt;

  _Grab? _grab;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    engine = ElasticStringQuizEngine(_Art.script(), _Art.words)
      ..onHaptic = _haptic
      ..configure(autoPlay: widget.autoPlay, reduced: false);
    if (ElasticStringQuizResources.ready) {
      shader = ElasticStringQuizResources.program!.fragmentShader();
    } else {
      ElasticStringQuizResources.load().then((_) {
        if (!mounted) return;
        shader = ElasticStringQuizResources.program!.fragmentShader();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    engine.script = _Art.script();
    engine.publish();
    _preview = null;
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    shader?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ElasticStringQuiz oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      engine.configure(autoPlay: widget.autoPlay, reduced: reducedMotion);
    }
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.configure(autoPlay: widget.autoPlay, reduced: reduced);
    _repaint.value++;
  }

  void _haptic(int kind) {
    switch (kind) {
      case 0:
      case 1:
        HapticFeedback.lightImpact();
      case 2:
        HapticFeedback.mediumImpact();
      default:
        HapticFeedback.selectionClick();
    }
  }

  @override
  bool get moving => widget.previewTime == null && engine.moving;

  @override
  void onTick(double now, double dt) {
    engine.advance(dt <= 0 ? 0 : math.min(dt, .05));
    _repaint.value++;
  }

  /// The frame drawn.
  Frame get frame {
    final t = widget.previewTime;
    if (t == null) return engine.frame;
    if (_preview == null || _previewAt != t) {
      _previewAt = t;
      _preview = _M.frameAt(t, engine.script);
    }
    return _preview!;
  }

  // MARK: canvas mapping

  double scaleFor(Size size) => size.width / 402;
  double dyFor(Size size) => (size.height / scaleFor(size) - 874) / 2;
  Offset toCanvas(Offset p, Size size) =>
      Offset(p.dx / scaleFor(size), p.dy / scaleFor(size) - dyFor(size));

  void _down(PointerDownEvent e, Size size) {
    if (widget.previewTime != null || _grab != null) return;
    final p = toCanvas(e.localPosition, size);
    _start = p;
    _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    if (engine.frame.recapA > .5) {
      _grab = _Grab.recap;
    } else {
      int? bead;
      if (p.dy >= 618 && p.dy <= 728) {
        for (final (i, x) in const [(0, 81.0), (1, 201.0), (2, 321.0)]) {
          if ((p.dx - x).abs() <= 44) {
            bead = i;
            break;
          }
        }
      }
      if (bead != null) {
        _grab = _Grab.bead;
        engine.begin(bead);
      } else {
        _grab = _Grab.strum;
        engine.strumBegin(p.dx, p.dy);
      }
    }
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e, Size size) {
    final p = toCanvas(e.localPosition, size);
    _velocity?.addPosition(e.timeStamp, p);
    final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    switch (_grab) {
      case _Grab.bead:
        engine.move(p.dx - _start.dx, p.dy - _start.dy, v.dy);
      case _Grab.strum:
        engine.strumMove(p.dx, p.dy, v.dx);
      case _Grab.recap:
      case null:
        break;
    }
    _repaint.value++;
  }

  void _up(PointerEvent e, Size size, {required bool cancelled}) {
    switch (_grab) {
      case _Grab.bead:
        if (!cancelled) {
          final p = toCanvas(e.localPosition, size);
          final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
          engine.move(p.dx - _start.dx, p.dy - _start.dy, v.dy);
        }
        engine.end(cancelled: cancelled);
      case _Grab.strum:
        engine.strumEnd();
      case _Grab.recap:
        if (!cancelled) engine.continueRound();
      case null:
        break;
    }
    _grab = null;
    _repaint.value++;
    wake();
  }

  void answer(int i) {
    engine
      ..begin(i)
      ..end();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: rgb(0x2B112C),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          return ValueListenableBuilder(
            valueListenable: _repaint,
            builder: (context, _, child) => Semantics(
              label:
                  'Synonym quiz. ${_Art.words[frame.w.toInt() % _Art.words.length]}',
              value: 'Choose anchor, gather, or wander',
              customSemanticsActions: {
                for (var i = 0; i < 3; i++)
                  CustomSemanticsAction(label: _Art.answers[i]): () =>
                      answer(i),
                const CustomSemanticsAction(label: 'Continue round'): () {
                  engine.continueRound();
                  wake();
                },
              },
              child: child,
            ),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _down(e, size),
              onPointerMove: (e) => _move(e, size),
              onPointerUp: (e) => _up(e, size, cancelled: false),
              onPointerCancel: (e) => _up(e, size, cancelled: true),
              child: CustomPaint(
                painter: _Painter(this, dpr, _repaint),
                size: Size.infinite,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// One cord's drawing for this frame: reused paths and colours.
class _Cord {
  final a = Path(), b = Path();
  final pulses = [Path(), Path(), Path()];
  bool hasA = false, hasPulses = false;
  double x = 0, y = 0, px = 0, py = 0, pulse = 0, bloom = 0;
  Color aColor = const Color(0x00000000), bColor = const Color(0x00000000);
  Color aBody = const Color(0x00000000), bBody = const Color(0x00000000);
}

class _Painter extends CustomPainter {
  _Painter(this.s, this.dpr, Listenable repaint) : super(repaint: repaint);
  final ElasticStringQuizState s;
  final double dpr;
  final _cords = [_Cord(), _Cord(), _Cord()];
  final _paint = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _haloPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = ColorFilter.mode(rgb(0xFD5082), BlendMode.modulate);
  final _layer = Paint();
  final _bloomLayer = Paint()
    ..blendMode = BlendMode.plus
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 4,
      sigmaY: 4,
      tileMode: TileMode.decal,
    );
  final _arcs = Path();
  final _tally = Path();

  static final _ink = rgb(0xFFF6FA);
  static final _tint = rgb(0xE8476F);

  void _sub(Path path, Pts p, double a, double b) {
    path.reset();
    if (b - a < .05) return;
    final first = _M.pointAt(p, a), last = _M.pointAt(p, b);
    path.moveTo(first.x, first.y);
    for (var k = 0; k < p.x.v.length; k++) {
      if (p.s[k] > a && p.s[k] < b) path.lineTo(p.x[k], p.y[k]);
    }
    path.lineTo(last.x, last.y);
  }

  void _geo(Frame f, int i, _Cord g) {
    final base = _Art.cords[i], line = f.cordA[i];
    g
      ..x = f.bx[i]
      ..y = f.by[i]
      ..pulse = 0
      ..bloom = 0
      ..hasA = false
      ..hasPulses = false;
    if (f.ropeTau[i] >= 0) {
      final r = _M.ropeAt(_M.ROPE[i], f.ropeTau[i], f.e.snapS[i], f.e.snapB[i]);
      final n = r.x.v.length;
      g.b
        ..reset()
        ..moveTo(r.x[0], r.y[0]);
      for (var k = 1; k < n - 1; k++) {
        g.b.quadraticBezierTo(
          r.x[k],
          r.y[k],
          (r.x[k] + r.x[k + 1]) / 2,
          (r.y[k] + r.y[k + 1]) / 2,
        );
      }
      g.b.lineTo(r.x.last, r.y.last);
      g
        ..bColor = _Art.blend(
          base,
          0xFFF8FC,
          .35 * (1 - _M.seg(f.ropeTau[i], 0, .3)),
          .8 * line,
        )
        ..bBody = _Art.blend(base, base, 0, .2 * line)
        ..x = r.x.last
        ..y = r.y.last;
      return;
    }
    final p = _M.cordPoints(
      i.toDouble(),
      f.hx,
      f.hy,
      f.by[i],
      f.bend[i],
      f.e.pl,
      f.t,
      f.waveFrom,
    );
    final length = p.total * f.draw[i];
    var split = 0.0;
    if (f.pulseFrac[i] >= 0) {
      split = p.total * (1 - f.pulseFrac[i]);
      _M.addBump(p, split, f.pulseAmp[i] * _M.seg(split, 0, 30));
      final center = _M.pointAt(p, split);
      g
        ..px = center.x
        ..py = center.y
        ..pulse = f.pulseAmp[i] * line
        ..hasPulses = true;
      _sub(g.pulses[0], p, split - 18, split + 18);
      _sub(g.pulses[1], p, split - 12, split + 12);
      _sub(g.pulses[2], p, split - 6, split + 6);
    }
    final hot = f.heatHot[i], heat = f.heat[i];
    g.bloom = .35 * math.max(hot, heat) * line;
    if (split > 0) {
      _sub(g.a, p, 0, math.min(split, length));
      g.hasA = true;
    }
    _sub(g.b, p, math.min(split, length), length);
    g
      ..aColor = _Art.blend(base, 0xFFF8FC, hot, (.8 + .2 * hot) * line)
      ..bColor = _Art.blend(base, 0xFFF8FC, heat, (.8 + .2 * heat) * line)
      ..aBody = _Art.blend(base, 0xFFF8FC, hot, .2 * line)
      ..bBody = _Art.blend(base, 0xFFF8FC, heat, .2 * line);
    if (f.tip == 1) {
      final end = _M.pointAt(p, length);
      g
        ..x = end.x
        ..y = end.y;
    }
  }

  void _strokeCord(Canvas c, _Cord g, double width, Color a, Color b) {
    _stroke.strokeWidth = width;
    if (g.hasA) c.drawPath(g.a, _stroke..color = a);
    c.drawPath(g.b, _stroke..color = b);
  }

  void _halo(Canvas c, double x, double y, double r, double alpha) {
    final img = ElasticStringQuizResources.halo;
    if (img == null || r <= 0 || alpha <= 0) return;
    _haloPaint.color = Color.fromRGBO(255, 255, 255, alpha.clamp(0.0, 1.0));
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTRB(x - r, y - r, x + r, y + r),
      _haloPaint,
    );
  }

  /// Text set glyph by glyph from the font's advances, as the source does.
  void _text(
    Canvas c,
    String value,
    double x,
    double baseline,
    double size,
    Color tint,
    String family, {
    bool center = false,
    double tracking = 0,
  }) {
    final style = _Art.style(size, tint, family);
    if (center) {
      x -=
          (_Art.width(value, size, family) +
              tracking * math.max(0, value.length - 1)) /
          2;
    }
    for (var i = 0; i < value.length; i++) {
      final p = textPainter(value[i], style);
      paintBaseline(c, p, x, baseline);
      x += p.width + tracking;
    }
  }

  void _group(Canvas c, double opacity, void Function() draw) {
    if (opacity <= .001) return;
    if (opacity >= .999) {
      draw();
      return;
    }
    c.saveLayer(null, _layer..color = Color.fromRGBO(255, 255, 255, opacity));
    draw();
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame;
    final scale = s.scaleFor(size), dy = s.dyFor(size);
    final top = -dy, bottom = size.height / scale - dy;
    final hudY = (math.max(s.insets.top, 20) + 12) / scale - dy;
    canvas
      ..save()
      ..scale(scale)
      ..translate(0, dy);
    final field = Rect.fromLTRB(0, top, 402, bottom);
    final shader = s.shader;
    if (shader != null) {
      shader
        ..setFloat(0, f.fx)
        ..setFloat(1, f.fy)
        ..setFloat(2, f.gain)
        ..setFloat(3, f.cool)
        ..setFloat(4, scale * dpr)
        ..setFloat(5, top)
        ..setFloat(6, bottom);
      canvas.drawRect(field, _paint..shader = shader);
      _paint.shader = null;
    } else {
      canvas.drawRect(field, _paint..color = rgb(0x2B112C));
    }
    for (var i = 0; i < 3; i++) {
      _geo(f, i, _cords[i]);
    }
    for (var i = 0; i < 3; i++) {
      final g = _cords[i];
      _strokeCord(canvas, g, f.bodyW[i], g.aBody, g.bBody);
      if (g.bloom > .001) {
        canvas.saveLayer(
          null,
          _bloomLayer
            ..color = Color.fromRGBO(255, 255, 255, g.bloom.clamp(0.0, 1.0)),
        );
        _strokeCord(canvas, g, 14, g.aColor, g.bColor);
        canvas.restore();
      }
      _strokeCord(canvas, g, f.width[i], g.aColor, g.bColor);
      _halo(canvas, g.px, g.py, 18, .6 * g.pulse);
      if (g.hasPulses && g.pulse > 0) {
        for (var j = 0; j < 3; j++) {
          _stroke
            ..strokeWidth = j + 2.0
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              (const [.3, .6, 1.0][j] * g.pulse).clamp(0.0, 1.0),
            );
          canvas.drawPath(g.pulses[j], _stroke);
        }
      }
    }
    for (var i = 0; i < 3; i++) {
      final g = _cords[i];
      final h = f.halo[i], sc = f.beadSc[i], r = 10 * sc;
      _group(canvas, f.beadA[i], () {
        _halo(canvas, g.x, g.y, _M.mix(10, 30, h) * sc, .55 * h);
        if (r > 0) {
          final col = _Art.blend(_Art.beads[i], 0xFD5082, h);
          canvas.drawCircle(
            Offset(g.x, g.y),
            r,
            _paint
              ..shader = ui.Gradient.radial(
                Offset(g.x, g.y),
                r,
                [col, col, _Art.blend(_Art.beads[i], 0xFD5082, h, 0)],
                const [0, .74, 1],
              ),
          );
          _paint.shader = null;
        }
        final core = 5 * h * sc;
        if (core > 0)
          canvas.drawCircle(
            Offset(g.x, g.y),
            core,
            _paint..color = const Color(0xFFFFFFFF),
          );
      });
      final riding = f.mode == 6;
      final bx = G.bx[i];
      final dx = (f.ropeTau[i] >= 0 || riding) ? g.x - bx : f.bend[i] * .85;
      final ly = riding
          ? g.y - 640 + 52 * (f.labelSc[i] - 1)
          : f.ropeTau[i] >= 0
          ? g.y - 640
          : f.labelDy[i];
      final ls = math.max(f.labelSc[i], .001);
      _group(canvas, f.labelA[i], () {
        canvas
          ..save()
          ..translate(bx + dx, 692 + ly)
          ..scale(ls)
          ..translate(-bx, -692);
        _text(
          canvas,
          _Art.answers[i],
          bx,
          700,
          24,
          _ink,
          _Art.semi,
          center: true,
          tracking: .4,
        );
        canvas.restore();
      });
    }
    final word = _Art.words[f.w.toInt() % _Art.words.length];
    var x = 201 - _Art.width(word, 52, _Art.semi) / 2;
    canvas.save();
    if (f.roll == 1)
      canvas.clipRect(Rect.fromLTWH(0, top - 10, 402, 283 - top));
    for (var k = 0; k < word.length; k++) {
      final w = _Art.advance(word[k], 52, _Art.semi);
      final cx = x + w / 2;
      final ls = math.max(f.ls[k], .01);
      final lx = f.lx[k], ly = f.ly[k];
      final lx0 = x;
      _group(canvas, f.la[k], () {
        canvas
          ..save()
          ..translate(cx + lx, 239 + ly)
          ..scale(ls)
          ..translate(-cx, -239);
        _text(canvas, word[k], lx0, 257, 52, _ink, _Art.semi);
        canvas.restore();
      });
      x += w;
    }
    canvas.restore();
    _group(canvas, f.hubA, () {
      final center = Offset(f.hx, f.hy);
      _stroke
        ..strokeWidth = 2
        ..color = Color.fromRGBO(255, 255, 255, f.shockA.clamp(0.0, 1.0));
      if (f.shockR > 0) canvas.drawCircle(center, f.shockR, _stroke);
      final r = f.ballR + 8;
      final oval = Rect.fromCircle(center: center, radius: r);
      _arcs
        ..reset()
        ..addArc(
          oval,
          -150 * math.pi / 180 + f.arcRot,
          110 * f.arcSweep * math.pi / 180,
        )
        ..addArc(
          oval,
          40 * math.pi / 180 - f.arcRot,
          70 * f.arcSweep * math.pi / 180,
        );
      if (f.arcA > 0 && f.arcSweep > 0) {
        canvas.drawPath(
          _arcs,
          _stroke
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              (.7 * f.arcA).clamp(0.0, 1.0),
            ),
        );
      }
      canvas.drawCircle(
        center,
        f.ballR,
        _paint..color = const Color(0xFFFFFFFF),
      );
    });
    _hud(canvas, f, hudY);
    if (f.recapA > .001) _recap(canvas, f.recapA, hudY);
    canvas.restore();
  }

  void _hud(Canvas c, Frame f, double y) {
    _group(c, f.scoreA, () {
      _tally
        ..reset()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(16.875, y - 6.125, 12.25, 12.25),
            const Radius.circular(2.625),
          ),
        );
      for (final x in const [19.85, 23.0, 26.15]) {
        _tally
          ..moveTo(x, y - 2.45)
          ..lineTo(x, y + 2.45);
      }
      _stroke
        ..strokeWidth = 2.03
        ..color = _tint;
      c.drawPath(_tally, _stroke);
      const slot = .544 * 15;
      for (var k = 0; k < 4; k++) {
        final place = (3 - k).toDouble();
        final p = math.pow(10, place).toDouble();
        final from = (math.min(f.sF, 9999) / p).floorToDouble() % 10;
        final to = (math.min(f.sTo, 9999) / p).floorToDouble() % 10;
        final delta = (to - from + 10) % 10;
        final q = f.sDur > 0
            ? _M.easeOut(_M.seg(f.t, f.sT0 + .05 * place, f.sT0 + f.sDur))
            : f.t >= f.sT0
            ? 1.0
            : 0.0;
        final pos = from + delta * q;
        final d0 = pos.floor() % 10;
        final frac = pos - pos.floorToDouble();
        final x = 36 + k * slot;
        c
          ..save()
          ..clipRect(Rect.fromLTWH(x - 1, y - 10, slot + 2, 21));
        _text(
          c,
          _digits[d0],
          x + slot / 2,
          y + 5.3 - frac * 18,
          15,
          _tint,
          _Art.bold,
          center: true,
        );
        if (frac > .001) {
          _text(
            c,
            _digits[(d0 + 1) % 10],
            x + slot / 2,
            y + 5.3 + (1 - frac) * 18,
            15,
            _tint,
            _Art.bold,
            center: true,
          );
        }
        c.restore();
      }
    });
    _group(c, f.hudA, () {
      final w = _Art.width(':41', 15, _Art.bold);
      _text(c, ':41', 386 - w, y + 5.3, 15, _tint, _Art.bold);
    });
  }

  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  void _recap(Canvas c, double alpha, double hudY) {
    final matched = s.engine.matched;
    _group(c, alpha, () {
      _text(
        c,
        'WORDS MATCHED',
        201,
        207,
        20,
        _ink,
        _Art.bold,
        center: true,
        tracking: .8,
      );
      for (var i = 0; i < 3; i++) {
        final x = const [99.0, 201.0, 302.0][i];
        final y = const [304.0, 492.0, 304.0][i];
        final ly = const [360.0, 549.0, 360.0][i];
        c.drawCircle(Offset(x, y), 7, _paint..color = rgb(_Art.beads[i]));
        _text(
          c,
          _Art.answers[i],
          x,
          ly + 7,
          22,
          _ink,
          _Art.medium,
          center: true,
        );
        for (var j = 0; j < matched[i].length; j++) {
          _text(
            c,
            matched[i][j],
            x,
            ly + 49 + j * 21,
            13,
            rgb(0x8E6F86),
            _Art.medium,
            center: true,
          );
        }
      }
      _text(
        c,
        'TAP TO CONTINUE',
        201,
        767,
        14,
        rgb(0x7A5670),
        _Art.semi,
        center: true,
        tracking: .84,
      );
      final w = _Art.width('PAUSED', 13, _Art.bold);
      _text(c, 'PAUSED', 386 - w, hudY + 23, 13, rgb(0xE8476F, .8), _Art.bold);
    });
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => oldDelegate.dpr != dpr;
}
