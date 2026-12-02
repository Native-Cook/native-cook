import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'sheet.dart';

typedef _M = BubbleWrapPopMetrics;
typedef _P = BubbleWrapPopPhysics;

abstract final class BubbleWrapPopStyle {
  static const ink = 0x2A2433;
  static const inkSoft = 0x7A6F86;
  static const paper = 0xFBF3EA;
  // The collapse from dome to flat film after a pop, s.
  static const collapse = .12;
  // The air rings: `airRings` per pop, thrown at `airSpeed` pt/s and slowed with `airDrag` s.
  static const airRings = 7;
  static const airSpeed = 170.0;
  static const airDrag = .15;
  static const shockTime = .24;

  static Color white(double a) =>
      Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0));
  static Color plum(double a) =>
      Color.from(alpha: a.clamp(0.0, 1.0), red: .25, green: .16, blue: .36);

  static double hash(double a, double b) {
    final v = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// The counter's digits and its "/ total": Helvetica Neue at weight 400 (Regular).
  static final bigFont = TextStyle(
    fontFamily: 'Helvetica Neue',
    fontFamilyFallback: const ['CupertinoSystemDisplay'],
    fontSize: 46,
    color: rgb(ink),
  );
  static final smallFont = TextStyle(
    fontFamily: 'Helvetica Neue',
    fontFamilyFallback: const ['CupertinoSystemText'],
    fontSize: 15,
    color: rgb(inkSoft),
  );
  static final label = typeStyle(
    11,
    rgb(inkSoft),
    weight: FontWeight.w700,
    kerning: 2.4,
  );
  static final hint = typeStyle(
    12,
    rgb(inkSoft),
    weight: FontWeight.w500,
    kerning: .3,
  );
}

typedef _S = BubbleWrapPopStyle;

/// What the painter reads each frame.
class BubbleWrapPopFrame {
  BubbleWrapPopSheet? sheet;
  double elapsed = 0;
  double insetTop = 0, insetBottom = 0;
  ui.FragmentShader? backdrop, crinkle;
}

/// Shapes that only depend on the sheet's size (gradients in sheet space, wrinkles about each
/// bubble's centre); made once per sheet.
class _SheetArt {
  _SheetArt(BubbleWrapPopSheet s) : sheet = s {
    final w = s.right - s.left, h = s.bottom - s.top, r = s.radius;
    final rect = Rect.fromLTWH(0, 0, w, h);
    film = ui.Gradient.linear(
      rect.topLeft,
      rect.bottomRight,
      [_S.white(.2), _S.white(.1), _S.white(.18)],
      [0, .55, 1],
    );
    sheen = ui.Gradient.linear(
      Offset(w * .3 - 90, 0),
      Offset(w * .3 + 90, h * .6),
      [_S.white(0), _S.white(.16), _S.white(0)],
      [0, .5, 1],
    );
    edge = ui.Gradient.linear(Offset.zero, Offset(0, h), [
      _S.white(.85),
      _S.white(.35),
    ]);
    wrinkleFill = ui.Gradient.radial(Offset(-r * .2, -r * .25), r * 1.2, [
      _S.white(.34),
      _S.white(.12),
    ]);
    for (var i = 0; i < s.count; i++) {
      final seed = i * 1.7 + .3;
      wrinkles.add(_wrinkle(r, seed));
      creases.add(_creases(r, seed));
    }
  }

  final BubbleWrapPopSheet sheet;
  late final ui.Gradient film, sheen, edge, wrinkleFill;
  final wrinkles = <Path>[], creases = <Path>[];

  /// A soft, lumpy outline: two seeded waves around the circle, joined with smooth curves.
  static Path _wrinkle(double r, double seed) {
    const n = 18;
    final ph1 = _S.hash(seed, 1) * math.pi * 2;
    final ph2 = _S.hash(seed, 2) * math.pi * 2;
    final px = <double>[], py = <double>[];
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      final rr =
          r *
          (.86 +
              .07 * math.sin(a * 3 + ph1) +
              .05 * math.sin(a * 5 + ph2) +
              .03 * (_S.hash(i.toDouble(), seed) - .5));
      px.add(math.cos(a) * rr);
      py.add(math.sin(a) * rr);
    }
    final film = Path()
      ..moveTo((px[n - 1] + px[0]) / 2, (py[n - 1] + py[0]) / 2);
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      film.quadraticBezierTo(
        px[i],
        py[i],
        (px[i] + px[j]) / 2,
        (py[i] + py[j]) / 2,
      );
    }
    return film..close();
  }

  /// Creases: a few bent lines from near the centre outwards.
  static Path _creases(double r, double seed) {
    final lines = Path();
    for (var k = 0; k < 5; k++) {
      final kd = k.toDouble();
      final a = _S.hash(seed + kd, 3.1) * math.pi * 2;
      final from = r * (.05 + .25 * _S.hash(kd, seed + 1));
      final to = r * (.5 + .3 * _S.hash(seed + 2, kd));
      final bend = (_S.hash(seed, kd + 9) - .5) * .5;
      lines
        ..moveTo(math.cos(a) * from, math.sin(a) * from)
        ..lineTo(
          math.cos(a + bend) * (from + to) * .55,
          math.sin(a + bend) * (from + to) * .55,
        )
        ..lineTo(math.cos(a) * to, math.sin(a) * to);
    }
    return lines;
  }
}

// One dome's plastic in a unit space (radius 1): thicker toward the rim, lit on the upper left.
final _domeFill = ui.Gradient.radial(
  Offset.zero,
  1,
  [_S.white(.03), _S.white(.06), _S.white(.34), _S.white(.1)],
  [0, .6, .93, 1],
);
final _domeRim = ui.Gradient.linear(
  const Offset(-1, -1),
  const Offset(1, 1),
  [_S.white(.75), _S.white(.12), _S.plum(.16)],
  [0, .6, 1],
);

class BubbleWrapPopPainter extends CustomPainter {
  BubbleWrapPopPainter(this.frame, Listenable repaint)
    : super(repaint: repaint);

  final BubbleWrapPopFrame frame;
  _SheetArt? _art;

  final _fill = Paint();
  final _shaderPaint = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _blurA = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
  final _blurB = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
  final _band = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
  final _spec = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .9);
  final _glint = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
  final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);
  final _ink = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .9
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_S.paper));
    final s = frame.sheet;
    if (s != null) {
      if (_art?.sheet != s) _art = _SheetArt(s);
      final phase = (frame.elapsed % _M.loop) / _M.loop * math.pi * 2;
      canvas
        ..save()
        ..translate(s.shakeX, s.shakeY);
      // The backdrop overhangs the screen for the shake.
      _backdrop(
        canvas,
        Rect.fromLTWH(-12, -12, size.width + 24, size.height + 24),
        size,
        phase,
      );
      if (s.swap > 0) {
        final e = _M.easeInOut(s.swap);
        final away = size.width * 1.1;
        _sheet(canvas, s, size, phase, -e * away, 0, 1);
        _sheet(canvas, s, size, phase, (1 - e) * away, 0, 2);
      } else {
        _sheet(canvas, s, size, phase, s.tugX, s.tugY, 0);
      }
      _counter(canvas, s, 24, frame.insetTop + 92);
      canvas.restore();
    }
    // The labels stay still over the shake.
    final top = frame.insetTop + 18;
    textPainter('POPPED', _S.label).paint(canvas, Offset(24, top));
    final right = textPainter('BUBBLE WRAP · A4', _S.label);
    right.paint(canvas, Offset(size.width - 24 - right.width, top));
    final hint = textPainter(
      'Press to pop · Slide across a row · Tug the edge',
      _S.hint,
      width: math.max(0, size.width - 48),
      align: TextAlign.center,
    );
    hint.paint(
      canvas,
      Offset(24, size.height - frame.insetBottom - 26 - hint.height),
    );
  }

  void _backdrop(
    Canvas canvas,
    Rect rect,
    Size size,
    double phase, {
    double lx = 0,
    double ly = 0,
    double lz = 1,
  }) {
    final shader = frame.backdrop;
    if (shader == null) {
      canvas.drawRect(rect, _fill..color = rgb(_S.paper));
      return;
    }
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, phase)
      ..setFloat(3, lx)
      ..setFloat(4, ly)
      ..setFloat(5, lz);
    canvas.drawRect(
      rect,
      _shaderPaint
        ..color = const Color(0xFFFFFFFF)
        ..shader = shader,
    );
  }

  /// The sheet: 1 draws every bubble popped long ago, 2 every bubble whole; 0 the sheet as it is.
  void _sheet(
    Canvas canvas,
    BubbleWrapPopSheet s,
    Size size,
    double phase,
    double ox,
    double oy,
    int look,
  ) {
    final art = _art!;
    final l = s.left + ox, t = s.top + oy;
    final w = s.right - s.left, h = s.bottom - s.top;
    final rect = Rect.fromLTWH(l, t, w, h);
    final rounded = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_M.sheetRadius),
    );
    canvas.drawRRect(
      rounded.shift(const Offset(0, 14)),
      _shadow..color = _S.plum(.16),
    );
    // Clear film over the backdrop: a little whitening, the backdrop redrawn so the shadow above
    // only shows around the edges.
    canvas
      ..save()
      ..clipRRect(rounded);
    _backdrop(canvas, rect, size, phase);
    final r = s.radius;

    // Under every intact dome: its shadow and the light it focuses onto what is behind it.
    for (var i = 0; i < s.count; i++) {
      if (!_whole(s, i, look)) continue;
      final squash = look == 0 ? _M.clamp01(s.pressure[i]) : 0.0;
      canvas.drawCircle(
        Offset(l + s.bx[i] + r * .12, t + s.by[i] + r * .2),
        r * (.96 + squash * .12),
        _blurA..color = _S.plum(.13 * (1 - squash * .5)),
      );
    }
    for (var i = 0; i < s.count; i++) {
      if (!_whole(s, i, look)) continue;
      final squash = look == 0 ? _M.clamp01(s.pressure[i]) : 0.0;
      final x = l + s.bx[i], y = t + s.by[i];
      canvas.drawOval(
        Rect.fromLTWH(x + r * .05, y + r * .32, r * .7, r * .34),
        _blurB..color = _S.white(.42 * (1 - squash)),
      );
    }
    canvas
      ..save()
      ..translate(l, t);
    final local = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      local,
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = art.film,
    );
    final crinkle = frame.crinkle;
    if (crinkle != null) {
      crinkle
        ..setFloat(0, .13)
        ..setFloat(1, 0)
        ..setFloat(2, 0);
      canvas.drawRect(local, _shaderPaint..shader = crinkle);
    }
    // A broad sheen across the film that slides as the film is tugged.
    canvas
      ..save()
      ..translate(s.tugX * 2.2, 0)
      ..drawRect(
        local.shift(Offset(-s.tugX * 2.2, 0)),
        _fill..shader = art.sheen,
      )
      ..restore();
    _fill.shader = null;
    canvas.restore();

    _domes(canvas, s, size, phase, l, t, look);
    for (var i = 0; i < s.count; i++) {
      if (_whole(s, i, look)) continue;
      final age = look == 1 ? 10.0 : s.popAge[i];
      _wrinkle(
        canvas,
        art,
        i,
        l + s.bx[i],
        t + s.by[i],
        _M.clamp01(age / _S.collapse),
      );
    }

    // The film's edge.
    canvas
      ..save()
      ..translate(l, t)
      ..drawRRect(
        RRect.fromRectAndRadius(
          local.deflate(.6),
          const Radius.circular(_M.sheetRadius - .6),
        ),
        _stroke
          ..strokeWidth = 1.2
          ..color = const Color(0xFFFFFFFF)
          ..shader = art.edge,
      )
      ..restore();
    _stroke.shader = null;
    canvas.restore();
    // Bursts fly past the film's edge.
    if (look == 0) {
      for (var i = 0; i < s.count; i++) {
        if (s.popped[i] && s.popAge[i] >= 0 && s.popAge[i] < _P.popLife) {
          _burst(canvas, l + s.bx[i], t + s.by[i], r, s.popAge[i], i * 3.3 + 1);
        }
      }
    }
  }

  static bool _whole(BubbleWrapPopSheet s, int i, int look) =>
      look == 2 || (look == 0 && !s.popped[i]);

  // Each dome as drawn: where it is, how squashed, which way it leans, how opaque. A popped one
  // collapses for `collapse` s first. Laid out into these fields one at a time.
  double _x = 0,
      _y = 0,
      _r = 0,
      _squash = 0,
      _leanX = 0,
      _leanY = 0,
      _alpha = 0;
  double _cx = 0, _cy = 0, _rx = 0, _ry = 0, _height = 0;

  /// Sets the dome fields for bubble [i]; false when it is not drawn as a dome.
  bool _dome(BubbleWrapPopSheet s, int i, double l, double t, int look) {
    _x = l + s.bx[i];
    _y = t + s.by[i];
    _leanX = s.leanX[i];
    _leanY = s.leanY[i];
    if (_whole(s, i, look)) {
      var squash = look == 0 ? _M.clamp01(s.pressure[i]) : 0.0;
      // Close to bursting it trembles.
      if (squash > .7 && !s.calm)
        squash += math.sin(s.time * 95 + i) * .04 * ((squash - .7) / .3);
      _r = s.radius;
      _squash = squash;
      _alpha = 1;
    } else {
      final age = look == 1 ? 10.0 : s.popAge[i];
      final k = _M.clamp01(age / _S.collapse);
      if (k >= 1) return false;
      _r = s.radius * (1 - .25 * k);
      _squash = 1;
      _alpha = 1 - k;
    }
    // Squashed, the dome flattens and bulges out, away from the finger.
    _height = 1 - .6 * _squash;
    final grow = 1 + .17 * _squash;
    _cx = _x - _leanX * _r * .14 * _squash;
    _cy = _y - _leanY * _r * .14 * _squash;
    _rx = _r * grow * (1 + _leanY.abs() * .05 * _squash);
    _ry = _r * grow * (1 + _leanX.abs() * .05 * _squash);
    return true;
  }

  void _domes(
    Canvas canvas,
    BubbleWrapPopSheet s,
    Size size,
    double phase,
    double l,
    double t,
    int look,
  ) {
    for (var i = 0; i < s.count; i++) {
      if (!_dome(s, i, l, t, look)) continue;
      final oval = Rect.fromLTRB(_cx - _rx, _cy - _ry, _cx + _rx, _cy + _ry);
      // Through the dome the backdrop is magnified and pushed toward the light.
      final shader = frame.backdrop;
      if (shader != null) {
        shader
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, phase)
          ..setFloat(3, _cx + _r * .18)
          ..setFloat(4, _cy + _r * .22)
          ..setFloat(5, 1 + .26 * _height);
        canvas.drawOval(
          oval,
          _shaderPaint
            ..color = _S.white(_alpha)
            ..shader = shader,
        );
      }
      // The plastic and its rim, in a unit space about the centre.
      final m = math.max(_rx, _ry);
      canvas
        ..save()
        ..translate(_cx, _cy)
        ..scale(m)
        ..drawOval(
          Rect.fromLTRB(-_rx / m, -_ry / m, _rx / m, _ry / m),
          _fill
            ..color = _S.white(_alpha)
            ..shader = _domeFill,
        )
        ..drawOval(
          Rect.fromLTRB(
            (.6 - _rx) / m,
            (.6 - _ry) / m,
            (_rx - .6) / m,
            (_ry - .6) / m,
          ),
          _stroke
            ..strokeWidth = 1.1 / m
            ..color = _S.white(_alpha)
            ..shader = _domeRim,
        )
        ..restore();
      _fill.shader = null;
      _stroke.shader = null;
    }
    // Pressure shows as a tight bright band along the rim.
    for (var i = 0; i < s.count; i++) {
      if (!_dome(s, i, l, t, look) || _squash <= .02) continue;
      canvas.drawOval(
        Rect.fromLTRB(
          _cx - _rx + 2,
          _cy - _ry + 2,
          _cx + _rx - 2,
          _cy + _ry - 2,
        ),
        _band..color = _S.white(.4 * _squash * _alpha),
      );
    }
    // Specular: a sharp window on the upper left that flattens and slides as the dome squashes.
    for (var i = 0; i < s.count; i++) {
      if (!_dome(s, i, l, t, look)) continue;
      final sw = _r * (.42 + .2 * _squash);
      final shh = _r * .2 * _height;
      canvas
        ..save()
        ..translate(
          _cx - _rx * (.36 + .12 * _squash),
          _cy - _ry * (.4 - .1 * _squash),
        )
        ..rotate(-36 * math.pi / 180)
        ..drawOval(
          Rect.fromLTWH(-sw / 2, -shh / 2, sw, shh),
          _spec..color = _S.white(.9 * _alpha * (.55 + .45 * _height)),
        )
        ..restore();
    }
    // And a small glint low on the right.
    for (var i = 0; i < s.count; i++) {
      if (!_dome(s, i, l, t, look)) continue;
      canvas.drawCircle(
        Offset(_cx + _rx * .4, _cy + _ry * .42),
        _r * .08,
        _glint..color = _S.white(.55 * _alpha * _height),
      );
    }
  }

  /// A popped bubble: the film it leaves, crumpled flat with a few creases.
  void _wrinkle(
    Canvas canvas,
    _SheetArt art,
    int i,
    double x,
    double y,
    double alpha,
  ) {
    if (alpha < .01) return;
    canvas
      ..save()
      ..translate(x, y)
      ..drawPath(
        art.wrinkles[i],
        _fill
          ..color = _S.white(alpha)
          ..shader = art.wrinkleFill,
      )
      ..drawPath(art.wrinkles[i], _outline..color = _S.white(.7 * alpha));
    _fill.shader = null;
    // Creases: a light line with a faint shadow beside it.
    canvas
      ..translate(.6, .7)
      ..drawPath(art.creases[i], _ink..color = _S.plum(.14 * alpha))
      ..translate(-.6, -.7)
      ..drawPath(art.creases[i], _ink..color = _S.white(.85 * alpha))
      ..restore();
  }

  /// The burst: a shock ring and small rings of air thrown out and fading.
  void _burst(
    Canvas canvas,
    double x,
    double y,
    double r,
    double age,
    double seed,
  ) {
    final k = age / _S.shockTime;
    if (k < 1) {
      final e = 1 - (1 - k) * (1 - k);
      canvas.drawCircle(
        Offset(x, y),
        r * (.85 + 1.25 * e),
        _stroke
          ..strokeWidth = 2.4 * (1 - k) + .4
          ..color = _S.white(.7 * (1 - k)),
      );
    }
    final life = _M.clamp01(age / _P.popLife);
    if (life >= 1) return;
    final fade = math.pow(1 - life, 1.4).toDouble();
    _stroke
      ..strokeWidth = 1.1
      ..color = _S.white(.85 * fade);
    for (var j = 0; j < _S.airRings; j++) {
      final jd = j.toDouble();
      final a = jd / _S.airRings * math.pi * 2 + _S.hash(seed, jd) * .8;
      final v = _S.airSpeed * (.6 + .8 * _S.hash(jd, seed));
      final d = r * .7 + v * _S.airDrag * (1 - math.exp(-age / _S.airDrag));
      final rr = 1.2 + 3.2 * life * (.6 + .6 * _S.hash(seed + jd, 2));
      canvas.drawCircle(
        Offset(x + math.cos(a) * d, y + math.sin(a) * d - 10 * life),
        rr,
        _stroke,
      );
    }
  }

  /// The count, as an odometer: each digit rolls through to the next.
  void _counter(
    Canvas canvas,
    BubbleWrapPopSheet s,
    double x,
    double baseline,
  ) {
    final cell = textPainter('0', _S.bigFont).width;
    const lineH = 50.0;
    final shown = math.max(0.0, s.shown);
    final places = s.count >= 100 ? 3 : 2;
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(
          x - 4,
          baseline - lineH + 6,
          cell * places + 8,
          lineH + 2,
        ),
      );
    for (var place = 0; place < places; place++) {
      final unit = math.pow(10, places - 1 - place).toDouble();
      // A higher digit turns only while the digit below rolls from 9 to 10.
      final below = shown % unit;
      final pos =
          (shown / unit).floorToDouble() +
          (unit > 1 ? math.max(0.0, below - (unit - 1)) : 0.0);
      final whole = pos.floorToDouble();
      final frac = pos - whole;
      for (var k = 0; k < 2; k++) {
        if (frac == 0 && k == 1) continue;
        final digit = ((whole.toInt() + k) % 10 + 10) % 10;
        final y = baseline - (frac - k) * lineH;
        final glyph = textPainter('$digit', _S.bigFont);
        paintBaseline(
          canvas,
          glyph,
          x + place * cell + (cell - glyph.width) / 2,
          y,
        );
      }
    }
    canvas.restore();
    paintBaseline(
      canvas,
      textPainter('/ ${s.count}', _S.smallFont),
      x + cell * places + 10,
      baseline,
    );
  }

  @override
  bool shouldRepaint(BubbleWrapPopPainter oldDelegate) => false;
}
