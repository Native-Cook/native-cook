import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

/// The cradle's geometry for one screen size (the whole screen, under the system bars).
class NewtonCradleSwingGeo {
  NewtonCradleSwingGeo(this.w, this.h)
    : r = math.min(math.max(w * .066, 22.0), 30.0),
      l = math.min(math.max(w * .5, 170.0), 200.0),
      baseTop = h * .68 {
    restY = baseTop - 30 - r;
    pivotY = restY - l;
    cx = w / 2;
    for (var i = 0; i < NewtonCradleSwingMotion.balls; i++) {
      xs[i] = w / 2 + (i - 2) * 2 * r;
    }
    yF = pivotY + 7;
    yB = pivotY + 7 - 14;
    baseFront = baseTop + 16;
    baseBottom = baseTop + 30;
    deskY = baseTop - 22;
  }

  final double w, h;

  /// Ball radius and string length (pivot to ball centre), pt.
  final double r, l;
  final double baseTop;
  late final double restY, pivotY, cx, yF, yB, baseFront, baseBottom, deskY;
  final xs = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  static const frontX = 8.0;
  static const backX = 22.0;

  bool same(double w, double h) => w == this.w && h == this.h;
}

Color _c(int hex, [double a = 1, double dim = 1]) {
  final r = ((hex >> 16) & 0xFF) * dim, g = ((hex >> 8) & 0xFF) * dim;
  final b = (hex & 0xFF) * dim;
  return Color.fromARGB(
    (a.clamp(0.0, 1.0) * 255).round(),
    r.round(),
    g.round(),
    b.round(),
  );
}

ui.Gradient _linear(
  double x0,
  double y0,
  double x1,
  double y1,
  List<(int, double, double)> stops, [
  double dim = 1,
]) => ui.Gradient.linear(
  Offset(x0, y0),
  Offset(x1, y1),
  [for (final s in stops) _c(s.$1, s.$2, dim)],
  [for (final s in stops) s.$3],
);

ui.Gradient _radial(
  double x,
  double y,
  double r,
  List<(int, double, double)> stops, [
  double dim = 1,
]) => ui.Gradient.radial(
  Offset(x, y),
  r,
  [for (final s in stops) _c(s.$1, s.$2, dim)],
  [for (final s in stops) s.$3],
);

RRect _rr(double x, double y, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

double _hash(double i) {
  final s = math.sin(i * 12.9898) * 43758.5453;
  return s - s.floorToDouble();
}

Paint _blur(double sigma, Color color) => Paint()
  ..color = color
  ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

/// The room and the back of the frame as an image, the front of the frame as a picture, one chrome
/// ball as an image (drawn five times). Rebuilt when the size or the pixel ratio changes.
class NewtonCradleSwingArt {
  NewtonCradleSwingArt(this.geo, this.dpr) {
    back = _image(geo.w, geo.h, (c) => _drawBack(c, geo));
    final rec = ui.PictureRecorder();
    _drawFront(Canvas(rec), geo);
    front = rec.endRecording();
    side = 2 * geo.r + 8;
    ball = _image(side, side, (c) {
      c.translate(side / 2, side / 2);
      _drawBall(c, geo.r);
    });
  }

  final NewtonCradleSwingGeo geo;
  final double dpr;
  late final ui.Image back, ball;
  late final ui.Picture front;
  late final double side;

  ui.Image _image(double w, double h, void Function(Canvas) draw) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(dpr);
    draw(c);
    final picture = rec.endRecording();
    final image = picture.toImageSync((w * dpr).ceil(), (h * dpr).ceil());
    picture.dispose();
    return image;
  }

  void dispose() {
    back.dispose();
    ball.dispose();
    front.dispose();
  }

  static const _steel = [
    (0x3C4047, 1.0, 0.0),
    (0xDFE3E8, 1.0, .28),
    (0xA7ADB5, 1.0, .5),
    (0x6B7078, 1.0, .78),
    (0x2C2F34, 1.0, 1.0),
  ];

  /// A brushed-steel bar: a cylinder lit from the upper left, along x or y.
  static void _steelBar(
    Canvas c,
    double x,
    double y,
    double w,
    double h, {
    required bool vertical,
    required double dim,
  }) {
    final shader = vertical
        ? _linear(x, 0, x + w, 0, _steel, dim)
        : _linear(0, y, 0, y + h, _steel, dim);
    c.drawRRect(_rr(x, y, w, h, math.min(w, h) / 2), Paint()..shader = shader);
    for (var k = 0; k < 3; k++) {
      final f = .3 + k * .18;
      final paint = Paint()
        ..color = _c(0xFFFFFF, .06 + .04 * k)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .5;
      if (vertical) {
        c.drawLine(
          Offset(x + w * f, y + 2),
          Offset(x + w * f, y + h - 2),
          paint,
        );
      } else {
        c.drawLine(
          Offset(x + 2, y + h * f),
          Offset(x + w - 2, y + h * f),
          paint,
        );
      }
    }
  }

  static void _joint(Canvas c, double x, double y, double r, double dim) {
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..shader = _radial(x - r * .4, y - r * .45, r * 1.6, const [
          (0xF4F6F8, 1, 0),
          (0x9AA0A8, 1, .45),
          (0x2A2D32, 1, 1),
        ], dim),
    );
  }

  /// The wall, the desk, the base, and the back half of the frame.
  static void _drawBack(Canvas c, NewtonCradleSwingGeo g) {
    final w = g.w, h = g.h, deskY = g.deskY;
    final wall = Rect.fromLTWH(0, 0, w, deskY);
    c.drawRect(
      wall,
      Paint()
        ..shader = _linear(0, 0, 0, deskY, const [
          (0x221B16, 1, 0),
          (0x18130F, 1, .55),
          (0x100D0B, 1, 1),
        ]),
    );
    c.drawRect(
      wall,
      Paint()
        ..shader = _radial(w * .06, h * .1, w * 1.05, const [
          (0xFFC184, .2, 0),
          (0xFFA860, .07, .45),
          (0xFF9A50, 0, 1),
        ]),
    );

    // Walnut desk: darker far away, grain lines spreading out toward the viewer.
    final desk = Rect.fromLTWH(0, deskY, w, h - deskY);
    c.drawRect(
      desk,
      Paint()
        ..shader = _linear(0, deskY, 0, h, const [
          (0x24160E, 1, 0),
          (0x3A2417, 1, .18),
          (0x4A2E1C, 1, .45),
          (0x3B2416, 1, .75),
          (0x1F130C, 1, 1),
        ]),
    );
    const lines = 72;
    for (var k = 0; k < lines; k++) {
      final kk = k.toDouble();
      final f = math.pow(kk / lines, 1.55).toDouble();
      final y0 = deskY + 3 + f * (h - deskY);
      final a = _hash(kk + 1) * 6.28;
      final b = _hash(kk + 31) * 6.28;
      final path = Path();
      for (var x = -10.0; x <= w + 10; x += 14) {
        final y =
            y0 +
            math.sin(x * .012 + a) * (1 + f * 2.5) +
            math.sin(x * .047 + b) * (.4 + f);
        if (x == -10) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final col = k % 3 == 0
          ? _c(0xB07A4C, .08 + .05 * f)
          : _c(0x120904, .22 + .18 * _hash(kk + 3));
      c.drawPath(
        path,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5 + f * 1.4 * _hash(kk + 7),
      );
    }
    // The lamp's pool on the desk, and the shade where the desk meets the wall.
    c.drawRect(
      desk,
      Paint()
        ..shader = _radial(w * .22, deskY + 40, w * .9, const [
          (0xFFC28A, .17, 0),
          (0xFFB070, .05, .5),
          (0xFFB070, 0, 1),
        ]),
    );
    c.drawRect(
      Rect.fromLTWH(0, deskY, w, 18),
      Paint()
        ..shader = _linear(0, deskY, 0, deskY + 18, const [
          (0, .4, 0),
          (0, 0, 1),
        ]),
    );

    // Base: a smoked-steel slab with a soft shadow on the desk.
    const left = 6.0;
    final right = w - 6;
    c.drawRRect(
      _rr(left + 6, g.baseBottom - 6, right - left - 12, 16, 8),
      _blur(9, _c(0, .55)),
    );
    c.drawRRect(
      _rr(left + 2, g.baseBottom - 3, right - left - 4, 5, 3),
      _blur(2, _c(0, .6)),
    );
    c.drawRRect(
      _rr(left, g.baseTop, right - left, g.baseBottom - g.baseTop, 5),
      Paint()
        ..shader = _linear(0, g.baseTop, 0, g.baseBottom, const [
          (0x2B2D31, 1, 0),
          (0x3A3D43, 1, .4),
          (0x33363B, 1, .53),
          (0x1A1B1E, 1, .56),
          (0x121315, 1, 1),
        ]),
    );
    final hair = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    c.drawLine(
      Offset(left + 4, g.baseFront + .5),
      Offset(right - 4, g.baseFront + .5),
      hair..color = _c(0xFFFFFF, .16),
    );
    c.drawLine(
      Offset(left + 5, g.baseTop + .5),
      Offset(right - 5, g.baseTop + .5),
      hair..color = _c(0xFFFFFF, .08),
    );

    // Back posts and rail (dimmer: further from the lamp).
    const bx = NewtonCradleSwingGeo.backX;
    for (final x in [bx, w - bx]) {
      _steelBar(
        c,
        x - 2.5,
        g.yB,
        5,
        g.baseTop + 4 - g.yB,
        vertical: true,
        dim: .72,
      );
    }
    _steelBar(
      c,
      bx - 2.5,
      g.yB - 2.5,
      w - 2 * bx + 5,
      5,
      vertical: false,
      dim: .72,
    );
    _joint(c, bx, g.yB, 3.6, .72);
    _joint(c, w - bx, g.yB, 3.6, .72);

    // Film grain over everything, as two batches of tiny specks.
    final light = Path(), dark = Path();
    final n = (w * h / 18).floor();
    for (var i = 0; i < n; i++) {
      final ii = i.toDouble();
      final r = Rect.fromLTWH(
        _hash(ii * 1.37 + .5) * w,
        _hash(ii * 2.11 + 7.3) * h,
        1.1,
        1.1,
      );
      if (_hash(ii * .73 + 3.1) > .5) {
        light.addRect(r);
      } else {
        dark.addRect(r);
      }
    }
    c.drawPath(light, Paint()..color = _c(0xFFFFFF, .04));
    c.drawPath(dark, Paint()..color = _c(0, .05));
    // Vignette.
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = _radial(
          w * .45,
          h * .45,
          math.sqrt(w * w + h * h) * .62,
          const [(0, 0, 0), (0, 0, .6), (0, .45, 1)],
        ),
    );
  }

  /// The front posts and rail, drawn over the strings.
  static void _drawFront(Canvas c, NewtonCradleSwingGeo g) {
    final w = g.w;
    const fx = NewtonCradleSwingGeo.frontX;
    for (final x in [fx, w - fx]) {
      c.drawOval(
        Rect.fromLTWH(x - 7, g.baseFront - 4, 14, 6),
        _blur(1.5, _c(0, .45)),
      );
      _steelBar(c, x - 3, g.yF, 6, g.baseFront - g.yF, vertical: true, dim: 1);
    }
    _steelBar(c, fx - 3, g.yF - 3, w - 2 * fx + 6, 6, vertical: false, dim: 1);
    _joint(c, fx, g.yF, 4.4, 1);
    _joint(c, w - fx, g.yF, 4.4, 1);
  }

  /// One chrome ball centred on the origin.
  static void _drawBall(Canvas c, double r) {
    final disc = Rect.fromCircle(center: Offset.zero, radius: r);
    // The room reflected: lit ceiling and wall above, the dark horizon, the walnut desk below.
    c.drawOval(
      disc,
      Paint()
        ..shader = _linear(0, -r, 0, r, const [
          (0xF3F5F7, 1, 0),
          (0xD2D7DD, 1, .2),
          (0x8D939B, 1, .38),
          (0x3E3D3C, 1, .47),
          (0x221C18, 1, .52),
        ]),
    );
    c.save();
    c.clipPath(Path()..addOval(disc));
    // The desk's reflection is bounded by a curved horizon.
    c.drawOval(
      Rect.fromLTWH(-r * 1.3, r * .02, r * 2.6, r * 2.1),
      Paint()
        ..shader = _linear(0, r * .02, 0, r, const [
          (0x2A1B12, 1, 0),
          (0x6C4630, 1, .14),
          (0x8A5A3A, 1, .32),
          (0x3A2416, 1, .7),
          (0x150D08, 1, 1),
        ]),
    );
    // Rim: the reflection compresses and darkens toward the edge.
    c.drawOval(
      disc,
      Paint()
        ..shader = _radial(-r * .08, -r * .1, r * 1.08, const [
          (0, 0, 0),
          (0, 0, .68),
          (0x0A0806, .42, .9),
          (0x050403, .7, 1),
        ]),
    );
    // Warm bounce from the desk along the lower right rim.
    c.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r * .9),
      10 * math.pi / 180,
      70 * math.pi / 180,
      false,
      Paint()
        ..color = _c(0xFFBF8A, .32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .13
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .06),
    );
    c.restore();
    // The window: a soft glow, then four sharp panes, tilted with the sphere's curvature.
    c.save();
    c.translate(-r * .36, -r * .44);
    c.rotate(-26 * math.pi / 180);
    c.drawRRect(
      _rr(-r * .3, -r * .2, r * .6, r * .42, r * .12),
      _blur(r * .14, _c(0xFFFFFF, .42)),
    );
    final pw = r * .2, ph = r * .14;
    final panes = Path();
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 2; col++) {
        panes.addRRect(
          _rr(
            -r * .22 + col * (pw + r * .04),
            -r * .16 + row * (ph + r * .04),
            pw,
            ph,
            r * .03,
          ),
        );
      }
    }
    c.drawPath(panes, _blur(.45, _c(0xFFFDF8, .95)));
    c.restore();
    // A pin-point of the lamp itself.
    c.drawCircle(
      Offset(-r * .12, -r * .66),
      r * .05,
      _blur(.6, _c(0xFFFFFF, .85)),
    );
    // A hairline where the ball meets the dark.
    c.drawCircle(
      Offset.zero,
      r - .35,
      Paint()
        ..color = _c(0, .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7,
    );
  }

  final _bx = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  final _by = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  final _ax = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  final _ay = List<double>.filled(NewtonCradleSwingMotion.balls, 0);
  final _shadow = Paint();
  final _string = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .8;
  final _fill = Paint();
  final _imagePaint = Paint()..filterQuality = FilterQuality.medium;
  final _strings = Path();
  late final _near = Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: geo.r * .97));
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  late final _eyelet = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(-2.5, 0),
      const Offset(2.5, 0),
      [_c(0x5A5F66), _c(0xEEF0F3), _c(0x7D838B)],
      const [0, .4, 1],
    );

  /// Draws one frame. [angles] are the five balls' angles from the vertical (radians); [finger]
  /// (0–1) shows the scripted fingertip on ball 1.
  void draw(Canvas c, List<double> angles, double finger) {
    final g = geo;
    c.drawImageRect(
      back,
      Rect.fromLTWH(0, 0, back.width.toDouble(), back.height.toDouble()),
      Rect.fromLTWH(0, 0, g.w, g.h),
      _imagePaint,
    );
    final r = g.r;
    const n = NewtonCradleSwingMotion.balls;
    for (var i = 0; i < n; i++) {
      _bx[i] = g.xs[i] + g.l * math.sin(angles[i]);
      _by[i] = g.pivotY + g.l * math.cos(angles[i]);
    }

    // Contact shadows on the base's top face: softer and fainter the higher the ball.
    for (var i = 0; i < n; i++) {
      final lift = math.max(0.0, g.baseTop - (_by[i] + r));
      final sigma = 2.2 + lift * .09;
      final alpha = .5 * math.min(1.0, 34 / (lift + 4));
      _shadow
        ..color = _c(0, alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
      c.drawOval(
        Rect.fromLTWH(
          _bx[i] - r * 1.02 + lift * .25,
          g.baseTop + 4,
          r * 2.04,
          8,
        ),
        _shadow,
      );
    }

    // Strings: two per ball, to the back rail (behind) and the front rail (in front).
    for (var i = 0; i < n; i++) {
      final ux = g.xs[i] - _bx[i], uy = g.pivotY - _by[i];
      final ul = math.sqrt(ux * ux + uy * uy);
      _ax[i] = _bx[i] + ux / ul * (r + 2);
      _ay[i] = _by[i] + uy / ul * (r + 2);
    }
    _strings.reset();
    for (var i = 0; i < n; i++) {
      _strings
        ..moveTo(_ax[i], _ay[i])
        ..lineTo(g.cx + (g.xs[i] - g.cx) * .93, g.yB);
    }
    c.drawPath(_strings, _string..color = _c(0xB9B2A6, .42));

    // Balls, with a dark mirrored neighbour where another ball is close, and the eyelet.
    final side = this.side;
    final src = Rect.fromLTWH(
      0,
      0,
      ball.width.toDouble(),
      ball.height.toDouble(),
    );
    final dst = Rect.fromLTWH(-side / 2, -side / 2, side, side);
    for (var i = 0; i < n; i++) {
      c.save();
      c.translate(_bx[i], _by[i]);
      c.drawImageRect(ball, src, dst, _imagePaint);
      for (var s = -1; s <= 1; s += 2) {
        final j = i + s;
        if (j < 0 || j >= n) continue;
        final dx = _bx[j] - _bx[i], dy = _by[j] - _by[i];
        final d = math.sqrt(dx * dx + dy * dy);
        final k = ((3.4 * r - d) / (1.4 * r)).clamp(0.0, 1.0);
        if (k <= .01) continue;
        c.save();
        c.clipPath(_near);
        c.rotate(math.atan2(dy, dx));
        c.drawOval(
          Rect.fromLTWH(r * .68, -r * .34, r * .3, r * .68),
          _fill..color = _c(0x14100D, .72 * k),
        );
        c.drawCircle(
          Offset(r * .8, -r * .12),
          r * .045 + .3,
          _fill..color = _c(0xFFFFFF, .55 * k),
        );
        c.restore();
      }
      // Eyelet, along the string: rotate so the local −y axis points at the pivot.
      c.rotate(math.atan2(g.xs[i] - _bx[i], _by[i] - g.pivotY));
      c.drawRRect(
        _rr(-r * .11, -r - r * .2, r * .22, r * .26, r * .06),
        _eyelet,
      );
      c.restore();
    }

    _strings.reset();
    for (var i = 0; i < n; i++) {
      _strings
        ..moveTo(_ax[i], _ay[i])
        ..lineTo(g.xs[i], g.yF);
    }
    c.drawPath(_strings, _string..color = _c(0xD9D2C6, .58));
    c.drawPicture(front);

    // The scripted fingertip on ball 1.
    if (finger > .001) {
      final tr = r * 1.1 * (1.12 - .12 * finger);
      final centre = Offset(_bx[0] - 2, _by[0]);
      c.drawCircle(centre, tr, _fill..color = _c(0xFFF1E2, .16 * finger));
      c.drawCircle(centre, tr, _ring..color = _c(0xFFF1E2, .5 * finger));
    }
  }
}
