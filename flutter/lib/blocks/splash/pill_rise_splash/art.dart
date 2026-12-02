import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = PillRiseMotion;
typedef _J = PillRiseJars;

/// The bundled photos (Swift downloads them from Unsplash at run time): the iridescent swirl that
/// fills the capsule and the three glazes.
abstract final class PillRiseSplashResources {
  static ui.Image? reveal;
  static final glazes = <ui.Image?>[null, null, null];
  static Future<void>? _loading;
  static bool get ready => reveal != null && glazes.every((g) => g != null);
  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/splash/pill_rise_splash/assets/$name.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }

  static Future<void> _load() async {
    reveal = await _image('reveal');
    for (var i = 0; i < 3; i++) {
      glazes[i] = await _image('glaze$i');
    }
  }
}

/// Swift's colours and copy.
abstract final class PillRiseStyle {
  static final lime = rgb(0xa3eb6e);
  static final ink = rgb(0x173300);
  static final night = rgb(0x161a14);
  static const headline = ['90 countries,', '30 currencies.', 'One wallet'];
  static const link = 'See our rates';
  static const cta = 'Get started';
}

final _mark = Path()
  ..moveTo(14, 16)
  ..lineTo(44, 16)
  ..lineTo(54, 24.5)
  ..lineTo(44, 33)
  ..lineTo(14, 33)
  ..close()
  ..moveTo(50, 37)
  ..lineTo(20, 37)
  ..lineTo(10, 45.5)
  ..lineTo(20, 54)
  ..lineTo(50, 54)
  ..close();

final _arrow = Path()
  ..moveTo(0, 9)
  ..lineTo(0, -9)
  ..moveTo(-7, -2)
  ..lineTo(0, -9)
  ..lineTo(7, -2);

final _skew = Float64List(16)
  ..[0] = 1
  ..[1] = math.tan(_M.markSkew)
  ..[5] = 1
  ..[10] = 1
  ..[15] = 1;

Rect _cover(ui.Image image, Rect rect) {
  final w0 = image.width.toDouble(), h0 = image.height.toDouble();
  final scale = math.max(rect.width / w0, rect.height / h0);
  return Rect.fromCenter(
    center: rect.center,
    width: w0 * scale,
    height: h0 * scale,
  );
}

Rect _src(ui.Image image) =>
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());

Paint _alpha(double a) =>
    Paint()..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0));

/// Draws one frame: the splash (mark, capsule, arrow button), the board over it and the way back.
class PillRisePainter extends CustomPainter {
  PillRisePainter(this.engine, Listenable repaint) : super(repaint: repaint);
  PillRiseEngine engine;

  final _fill = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _blurred = Paint();
  final _mask = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);
  final _srcIn = Paint()
    ..blendMode = BlendMode.srcIn
    ..filterQuality = FilterQuality.medium;
  final Map<double, Shader> _bodyShaders = {};
  ui.Gradient? _revealGradient;
  Size? _gradientSize;

  @override
  void paint(Canvas canvas, Size size) {
    final e = engine;
    canvas.drawRect(Offset.zero & size, _fill..color = PillRiseStyle.lime);
    _splash(canvas, size);
    if (e.board.value > 0) _board(canvas);
    _exit(canvas);
  }

  void _splash(Canvas canvas, Size size) {
    final e = engine;
    final l = e.layout;
    final w = l.width, h = l.height;
    final full = Rect.fromLTWH(0, 0, w, h);
    final reduced = e.reduced;
    final s = e.s.value;
    final shape = reduced ? math.min(s, _M.peek) : s;
    final pillTop = _M.lerp(
      shape,
      const [0, _M.peek, .48, .68, 1],
      [h + 2, l.peekTop, h * .3, 0, 0],
    );

    final mid = h / 2;
    final push = math.max(0.0, mid + _M.markSize / 2 + 24 - pillTop);
    final logoIn = e.logoIn.value;
    final markAlpha =
        logoIn *
        (1 - _M.seg(push, 20, 150)) *
        (1 - _M.seg(s, _M.peek, .6) * (reduced ? 1 : 0));
    if (markAlpha > 0) {
      canvas
        ..save()
        ..translate(w / 2, mid - push * (reduced ? 0 : .85));
      final grow = (.92 + .08 * _M.easeOut(logoIn)) * _M.markScale;
      canvas
        ..scale(grow)
        ..transform(_skew)
        ..translate(-_M.markSize / 2, -_M.markSize / 2)
        ..drawPath(
          _mark,
          _fill
            ..color = PillRiseStyle.ink.withValues(
              alpha: markAlpha.clamp(0.0, 1.0),
            ),
        );
      canvas.restore();
    }

    final reveal = PillRiseSplashResources.reveal;
    if (s > .001) {
      final g = shape;
      final pw = _M.lerp(
        g,
        const [0, .48, .68, 1],
        [_M.pillWidth, _M.pillWidth, _M.pillWidth * 1.8, w],
      );
      final r = math.min(
        pw / 2,
        _M.lerp(
          g,
          const [0, .48, .68, .9, 1],
          const [_M.pillWidth / 2, _M.pillWidth / 2, _M.pillWidth * .9, 46, 0],
        ),
      );
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH((w - pw) / 2, pillTop, pw, h - pillTop + 80),
        Radius.circular(r),
      );
      canvas
        ..save()
        ..clipRRect(pill);
      if (_gradientSize != size) {
        _gradientSize = size;
        _revealGradient = ui.Gradient.linear(
          Offset.zero,
          Offset(w, h),
          [rgb(0xf25fb4), rgb(0x8b5cf6), rgb(0x38bdf8)],
          const [0, .5, 1],
        );
      }
      canvas.drawRect(full, _fill..shader = _revealGradient);
      _fill.shader = null;
      if (reveal != null) {
        final k = _M.lerp(g, const [_M.peek, 1], const [1.2, 1]);
        canvas
          ..save()
          ..clipRect(full)
          ..translate(w / 2, h / 2)
          ..scale(k)
          ..translate(-w / 2, -h / 2)
          ..drawImageRect(
            reveal,
            _src(reveal),
            _cover(reveal, full),
            _image..color = const Color(0xFFFFFFFF),
          )
          ..restore();
      }
      final cap = 1 - _M.seg(g, _M.peek + .04, .46);
      if (cap > 0) {
        final night = PillRiseStyle.night;
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h + 80),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, pillTop + 40),
              Offset(0, pillTop + 150),
              [night.withValues(alpha: cap), night.withValues(alpha: 0)],
            ),
        );
      }
      canvas.restore();
    }
    if (reduced && reveal != null) {
      final fade = _M.seg(s, _M.peek, 1);
      if (fade > 0) {
        canvas.drawImageRect(
          reveal,
          _src(reveal),
          _cover(reveal, full),
          _image..color = Color.fromRGBO(255, 255, 255, fade),
        );
        _image.color = const Color(0xFFFFFFFF);
      }
    }

    final buttonAlpha =
        _M.seg(shape, .03, _M.peek * .9) * (1 - _M.seg(shape, .52, .68));
    if (buttonAlpha > 0) {
      final lift = _M.lerp(shape, const [.48, .7], const [0, -110]);
      final grow =
          _M.lerp(shape, const [.02, _M.peek], const [.55, 1]) *
          _M.lerp(shape, const [.5, .7], const [1, .85]);
      final cx = w / 2, cy = pillTop + _M.pillWidth / 2 + lift;
      final layered = buttonAlpha < .999;
      if (layered) {
        canvas.saveLayer(
          Rect.fromCircle(center: Offset(cx, cy), radius: 40 * grow),
          _alpha(buttonAlpha),
        );
      } else {
        canvas.save();
      }
      canvas
        ..translate(cx, cy)
        ..scale(grow);
      const ring = _M.buttonRadius + 4;
      canvas
        ..drawCircle(
          Offset.zero,
          ring,
          _stroke
            ..strokeWidth = 1.5
            ..color = PillRiseStyle.lime.withValues(alpha: .45),
        )
        ..drawCircle(
          Offset.zero,
          _M.buttonRadius,
          _fill..color = PillRiseStyle.lime,
        );
      final at = 1 - _M.seg((shape - _M.peek).abs(), 0, .04);
      final nudge = reduced
          ? 0.0
          : -3 * at * (.5 - .5 * math.cos(math.pi * 2 * e.time / 1.5));
      canvas
        ..translate(0, nudge)
        ..drawPath(
          _arrow,
          _round
            ..strokeWidth = 2.4
            ..color = PillRiseStyle.ink,
        )
        ..restore();
    }
  }

  void _board(Canvas canvas) {
    final e = engine;
    final l = e.layout;
    final w = l.width;
    final board = e.board.value;
    final reduced = e.reduced;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, l.height),
      _fill
        ..color = PillRiseStyle.night.withValues(alpha: _M.seg(board, 0, .5)),
    );

    final barAlpha = _M.seg(board, .35, .6);
    if (barAlpha > 0) {
      final track = (w - 48 - 12) / 3;
      final bars = Rect.fromLTWH(20, l.barTop - 2, w - 40, 7);
      if (barAlpha < .999) canvas.saveLayer(bars, _alpha(barAlpha));
      for (var step = 0; step < 3; step++) {
        final rect = Rect.fromLTWH(24 + step * (track + 6), l.barTop, track, 3);
        final shape = RRect.fromRectAndRadius(rect, const Radius.circular(1.5));
        canvas.drawRRect(
          shape,
          _fill..color = const Color.fromRGBO(255, 255, 255, .14),
        );
        if (step == 0) {
          final p = _M.easeOut(_M.seg(board, .5, 1));
          canvas
            ..save()
            ..clipRRect(shape)
            ..drawRect(
              Rect.fromLTWH(rect.left, rect.top, rect.width * p, 3),
              _fill..color = PillRiseStyle.lime,
            )
            ..restore();
        }
      }
      if (barAlpha < .999) canvas.restore();
    }

    final jars = l.jars;
    for (var i = 0; i < jars.length; i++) {
      _jar(canvas, jars[i], i);
    }

    final headline = PillRiseStyle.headline;
    final style = TextStyle(
      fontFamily: 'Futura-CondensedExtraBold',
      fontFamilyFallback: const ['Futura', 'Avenir Next Condensed'],
      fontSize: _M.headlineSize,
      fontWeight: FontWeight.w800,
      letterSpacing: .3,
      color: rgb(0xf2f5ec),
    );
    for (var index = 0; index < headline.length; index++) {
      final from = .1 + index * .08;
      final p = _M.easeOut(_M.seg(board, from, from + .38));
      final alpha = reduced ? p : _M.seg(board, from, from + .2);
      if (alpha <= 0) continue;
      final top = l.headlineTop + index * _M.headlineLine;
      final painter = textPainter(headline[index].toUpperCase(), style);
      final rise = reduced ? 0.0 : (1 - p) * _M.headlineLine * 1.1;
      final box = top - 4;
      final baseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      final y =
          box + (_M.headlineLine + 4 - painter.height) / 2 + baseline + rise;
      final clip = Rect.fromLTWH(24, top, w - 48, _M.headlineLine);
      canvas
        ..save()
        ..clipRect(clip);
      if (alpha < .999) canvas.saveLayer(clip, _alpha(alpha));
      paintBaseline(canvas, painter, w / 2, y, anchor: .5);
      if (alpha < .999) canvas.restore();
      canvas.restore();
    }

    final linkAlpha = _M.seg(board, .55, .85);
    if (linkAlpha > 0) {
      final painter = textPainter(
        PillRiseStyle.link,
        typeStyle(15, PillRiseStyle.lime, weight: FontWeight.w600).copyWith(
          decoration: TextDecoration.underline,
          decorationColor: PillRiseStyle.lime,
        ),
      );
      final rect = Rect.fromLTWH(
        w / 2 - painter.width / 2,
        l.linkTop,
        painter.width,
        painter.height,
      );
      if (linkAlpha < .999)
        canvas.saveLayer(rect.inflate(2), _alpha(linkAlpha));
      painter.paint(canvas, rect.topLeft);
      if (linkAlpha < .999) canvas.restore();
    }

    final ctaAlpha = _M.seg(board, .42, .6);
    if (ctaAlpha > 0) {
      final p = _M.easeOut(_M.seg(board, .42, .85));
      final rect = l.ctaRect;
      canvas
        ..save()
        ..translate(
          rect.center.dx,
          rect.center.dy + (reduced ? 0 : (1 - p) * 90),
        );
      final scale = 1 - e.press.value * .03;
      canvas.scale(scale);
      final local = Rect.fromCenter(
        center: Offset.zero,
        width: rect.width,
        height: rect.height,
      );
      if (ctaAlpha < .999) canvas.saveLayer(local, _alpha(ctaAlpha));
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          local,
          Radius.circular(rect.height / 2),
        ),
        _fill..color = PillRiseStyle.lime,
      );
      final label = textPainter(
        PillRiseStyle.cta,
        typeStyle(17, PillRiseStyle.ink, weight: FontWeight.w600, kerning: -.2),
      );
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      if (ctaAlpha < .999) canvas.restore();
      canvas.restore();
    }
  }

  void _exit(Canvas canvas) {
    final e = engine;
    final x = e.exit.value;
    if (x <= 0) return;
    final l = e.layout;
    if (e.reduced) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, l.width, l.height),
        _fill..color = PillRiseStyle.lime.withValues(alpha: x.clamp(0.0, 1.0)),
      );
      return;
    }
    final rect = Rect.fromLTWH(
      _M.ctaLeft * (1 - x),
      l.ctaTop * (1 - x),
      l.ctaWidth + (l.width - l.ctaWidth) * x,
      _M.ctaHeight + (l.height - _M.ctaHeight) * x,
    );
    final radius = math.max(
      0.0,
      math.min(
        (_M.ctaHeight / 2) * (1 - x) +
            46 * math.sin(math.pi * math.min(x, .5)) * (1 - x),
        math.min(rect.width, rect.height) / 2,
      ),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _fill..color = PillRiseStyle.lime,
    );
  }

  // MARK: jars

  void _jar(Canvas canvas, PillRisePlacedJar jar, int index) {
    final e = engine;
    final spec = jar.spec;
    final g = jar.geometry;
    final t = e.time;
    final reduced = e.reduced;
    final board = e.board.value;
    final from = _J.appearFrom + index * _J.appearLag;
    final appear = _M.easeOut(_M.seg(board, from, from + _J.appearSpan));
    final opacity = _M.seg(board, from, from + _J.appearSpan * .6);
    if (opacity <= 0) return;
    final bobY = reduced
        ? 0.0
        : _J.bob * math.sin(math.pi * 2 * t / spec.period + spec.phase);
    final sway = reduced
        ? 0.0
        : _J.wobble *
              math.sin(math.pi * 2 * t / (spec.period * 1.3) + spec.phase * 2);
    final since = t - e.landed[index];
    final dipY = reduced || since < 0 || since > 1.4
        ? 0.0
        : _J.dip *
              math.exp(-since * _J.dipDecay) *
              math.sin(since * _J.dipFreq);
    final tilt = (e.speedX[index] * _J.tiltPerSpeed).clamp(
      -_J.tiltMax,
      _J.tiltMax,
    );
    final rise = reduced ? 0.0 : (1 - appear) * 46;
    final grow = reduced ? 1.0 : .84 + .16 * appear;

    canvas
      ..save()
      ..translate(
        jar.x + e.offsetX[index],
        jar.y + e.offsetY[index] + bobY + dipY + rise + g.height / 2,
      )
      ..rotate(spec.tilt + sway + tilt)
      ..scale(grow * (1 + dipY * .005), grow * (1 - dipY * .008))
      ..translate(0, -g.height / 2);
    if (opacity < 1) canvas.saveLayer(null, _alpha(opacity));
    _drawJar(canvas, jar, index);
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  Shader _bodyShader(PillRiseJarGeometry g) =>
      _bodyShaders[g.half * 1000 + g.height] ??= ui.Gradient.linear(
        Offset(g.bounds.left, 0),
        Offset(g.bounds.right, 0),
        const [
          Color.fromRGBO(6, 4, 12, .85),
          Color.fromRGBO(6, 4, 12, .35),
          Color.fromRGBO(255, 255, 255, .14),
          Color.fromRGBO(255, 255, 255, 0),
          Color.fromRGBO(6, 4, 12, .45),
          Color.fromRGBO(6, 4, 12, .9),
        ],
        const [0, .1, .32, .6, .86, 1],
      );

  final Map<double, Shader> _shadeShaders = {};
  final Map<double, Shader> _openingShaders = {};

  void _drawJar(Canvas canvas, PillRisePlacedJar jar, int index) {
    final g = jar.geometry;
    final b = g.bounds;
    final glazeRect = Rect.fromLTWH(
      b.left - b.width * (_J.glazeZoom - 1) / 2,
      b.top - b.height * (_J.glazeZoom - 1) / 2,
      b.width * _J.glazeZoom,
      b.height * _J.glazeZoom,
    );
    final image = PillRiseSplashResources.glazes[index];
    final fallback = ui.Gradient.linear(
      Offset(b.left, 0),
      Offset(b.right, 0),
      [rgb(0xc2352b), rgb(0xf0a63a), rgb(0x2f8fd6)],
      const [0, .5, 1],
    );
    final dest = image == null ? glazeRect : _cover(image, glazeRect);

    void glaze(void Function() clip) {
      canvas.save();
      clip();
      if (image != null) {
        canvas.drawImageRect(
          image,
          _src(image),
          dest,
          _image..color = const Color(0xFFFFFFFF),
        );
      } else {
        canvas.drawRect(glazeRect, Paint()..shader = fallback);
      }
      canvas.restore();
    }

    // A bloom of the jar's own colours behind it: the glaze seen through a blurred silhouette.
    canvas
      ..saveLayer(glazeRect.inflate(60), _alpha(.22))
      ..drawPath(g.body, _mask);
    if (image != null) {
      canvas.drawImageRect(image, _src(image), dest, _srcIn);
    } else {
      canvas.drawRect(
        glazeRect,
        Paint()
          ..shader = fallback
          ..blendMode = BlendMode.srcIn,
      );
    }
    canvas.restore();

    // The far side of the lip, then the dark inside of the jar.
    glaze(() => canvas.clipPath(Path()..addOval(g.back)));
    canvas.drawOval(
      g.back,
      _fill..color = const Color.fromRGBO(255, 255, 255, .16),
    );
    canvas.drawOval(
      g.opening,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = _openingShaders[g.opening.height] ??= ui.Gradient.linear(
          Offset(0, g.opening.top),
          Offset(0, g.opening.bottom),
          [rgb(0x040405), rgb(0x2b2420)],
        ),
    );
    _fill.shader = null;
    for (var slot = 0; slot < _J.coinSlots; slot++) {
      _coin(canvas, slot, index, jar.drop);
    }
    glaze(() => canvas.clipPath(g.body));

    canvas
      ..save()
      ..clipPath(g.body)
      ..drawPath(
        g.body,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = _bodyShader(g),
      )
      ..drawPath(
        g.body,
        _fill
          ..shader = _shadeShaders[g.height] ??= ui.Gradient.linear(
            Offset.zero,
            Offset(0, g.height),
            const [
              Color.fromRGBO(0, 0, 0, .42),
              Color.fromRGBO(0, 0, 0, 0),
              Color.fromRGBO(0, 0, 0, 0),
              Color.fromRGBO(0, 0, 0, .38),
            ],
            const [0, .16, .7, 1],
          ),
      );
    _fill.shader = null;
    final half = g.half, h = g.height;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-half * .6, h * .27, half * .17, h * .5),
          Radius.circular(half * .085),
        ),
        _blurred
          ..color = const Color.fromRGBO(255, 255, 255, .5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      )
      ..drawOval(
        Rect.fromCircle(center: Offset(-half * .42, h * .25), radius: 4.5),
        _blurred
          ..color = const Color.fromRGBO(255, 255, 255, .85)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.25),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(half * .74, h * .3, half * .1, h * .46),
          Radius.circular(half * .05),
        ),
        _blurred
          ..color = const Color.fromRGBO(200, 225, 255, .3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      )
      ..restore()
      ..drawPath(
        g.lipFront,
        _stroke
          ..strokeWidth = 1.2
          ..color = const Color.fromRGBO(0, 0, 0, .3),
      )
      ..drawPath(
        g.rimFront,
        _stroke
          ..strokeWidth = 1.4
          ..color = const Color.fromRGBO(255, 255, 255, .55),
      );
  }

  void _coin(Canvas canvas, int slot, int jar, double drop) {
    final e = engine;
    final coin = e.coins[slot];
    final t = e.time - coin.t0;
    if (coin.jar != jar || t < 0 || t > 2) return;
    var x = 0.0, y = 0.0, spinAngle = 0.0, alpha = 0.0, scale = 1.0;
    if (e.reduced) {
      y = -14;
      alpha = _M.seg(t, 0, .15) * (1 - _M.seg(t, .45, .7));
    } else {
      final land = _J.landingTime(drop) - _J.coinHover;
      final tf = math.max(0.0, t - _J.coinHover);
      y = t < _J.coinHover
          ? -drop + _J.coinSink * _M.easeOut(t / _J.coinHover)
          : -drop + _J.coinSink + .5 * _J.coinGravity * tf * tf;
      alpha = _M.seg(t, 0, .14) * (y > _J.coinRadius * 3 ? 0 : 1);
      x = coin.dx * (1 - _M.easeInOut(math.min(1, tf / math.max(land, .01))));
      spinAngle = _J.spin * t + _J.spinFall * tf;
      scale = .7 + .3 * _M.easeOut(_M.seg(t, 0, .25));
    }
    if (alpha <= 0) return;
    const r = _J.coinRadius;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(scale);
    if (alpha < .999)
      canvas.saveLayer(
        const Rect.fromLTRB(-r - 2, -r - 2, r + 2, r + 6),
        _alpha(alpha),
      );
    final flat = math.max(.07, math.cos(spinAngle).abs());
    const disc = Rect.fromLTRB(-r, -r, r, r);
    canvas
      ..save()
      ..translate(0, _J.coinEdge * math.sin(spinAngle).abs())
      ..scale(1, flat)
      ..drawOval(disc, _fill..color = rgb(0x94600f))
      ..restore()
      ..save()
      ..scale(1, flat)
      ..drawOval(
        disc,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = _coinShader,
      );
    _fill.shader = null;
    const ring = r * .68;
    const glint = r * .22;
    canvas
      ..drawCircle(
        Offset.zero,
        ring,
        _stroke
          ..strokeWidth = 1.3
          ..color = rgb(0xc48a1d, .85),
      )
      ..drawCircle(
        const Offset(-r * .3, -r * .35),
        glint,
        _fill..color = rgb(0xfffbe6, .8),
      )
      ..restore();
    if (alpha < .999) canvas.restore();
    canvas.restore();
  }

  static final _coinShader = ui.Gradient.linear(
    const Offset(-_J.coinRadius, -_J.coinRadius),
    const Offset(_J.coinRadius, _J.coinRadius),
    [rgb(0xfff4bf), rgb(0xf5c64f), rgb(0xc58a1e)],
    const [0, .5, 1],
  );

  @override
  bool shouldRepaint(covariant PillRisePainter oldDelegate) =>
      oldDelegate.engine != engine;
}
