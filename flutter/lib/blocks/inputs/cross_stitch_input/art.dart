import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

typedef _M = CrossStitchInputMotion;

/// An sRGB triple 0...1.
typedef StitchRGB = (double, double, double);

Color stitchColor(StitchRGB c, [double a = 1]) => Color.from(
  alpha: a.clamp(0, 1),
  red: c.$1.clamp(0, 1),
  green: c.$2.clamp(0, 1),
  blue: c.$3.clamp(0, 1),
);

/// The screen's geometry (pt): hoop centre, outer hoop and fabric radius, grid cell, needle rest.
class StitchGeo {
  StitchGeo(this.w, this.h, Rect hero)
    : hoopR = math.min(math.min(hero.width - 36, hero.height - 20), 380) / 2,
      cx = hero.center.dx,
      cy = hero.center.dy {
    fabricR = hoopR - 15;
    cell = 2 * fabricR / cells;
    parkX = cx + fabricR * .55;
    parkY = cy + fabricR * .36;
  }

  static const cells = 30.0;
  final double w, h, hoopR, cx, cy;
  late final double fabricR, cell, parkX, parkY;

  bool same(StitchGeo? o) =>
      o != null &&
      o.w == w &&
      o.h == h &&
      o.hoopR == hoopR &&
      o.cx == cx &&
      o.cy == cy;
}

/// The skeins, the border's sage and the drawing of stitches and needle (Swift's `CrossStitchInputArt`).
abstract final class StitchArt {
  static const threads = <(String, StitchRGB)>[
    ('Madder', (.66, .23, .2)),
    ('Indigo', (.2, .28, .5)),
    ('Marigold', (.83, .55, .15)),
    ('Moss', (.36, .48, .28)),
    ('Plum', (.46, .26, .43)),
  ];
  static const StitchRGB borderRGB = (.5, .6, .47);

  /// k < 0 darkens towards a warm brown-black, k > 0 lightens towards warm cream.
  static StitchRGB shade(StitchRGB c, double k) {
    if (k < 0)
      return (
        c.$1 * (1 + k) + .08 * -k,
        c.$2 * (1 + k) + .05 * -k,
        c.$3 * (1 + k) + .04 * -k,
      );
    return (
      c.$1 + (.99 - c.$1) * k,
      c.$2 + (.96 - c.$2) * k,
      c.$3 + (.9 - c.$3) * k,
    );
  }

  static StitchRGB mix(StitchRGB a, StitchRGB b, double t) => (
    a.$1 + (b.$1 - a.$1) * t,
    a.$2 + (b.$2 - a.$2) * t,
    a.$3 + (b.$3 - a.$3) * t,
  );

  /// Where the needle's point is while a stitch is at fraction f (pt).
  static (double, double) needlePoint(double x, double y, double h, double f) {
    if (f < .42) {
      final a = f / .42;
      return (x - h + 2 * h * a, y + h - 2 * h * a);
    }
    if (f < .5) {
      final a = (f - .42) / .08;
      return (x + h, y - h + 2 * h * a);
    }
    if (f < .92) {
      final a = (f - .5) / .42;
      return (x + h - 2 * h * a, y + h - 2 * h * a);
    }
    return (x - h, y - h);
  }

  /// The needle's point on stitch `present` of a layout, and the hole its thread comes from.
  static (double, double, double, double) _workPoint(
    StitchGeo g,
    CrossStitchLayout l,
    double present,
  ) {
    if (l.total == 0) return (g.parkX, g.parkY, g.parkX, g.parkY);
    final h = g.cell * .4;
    final k = math.min(l.total - 1, math.max(0, present.floor()));
    final f = math.min(1.0, math.max(0.0, present - k));
    final x = g.cx + l.cx[k] * g.cell, y = g.cy + l.cy[k] * g.cell;
    final p = needlePoint(x, y, h, f);
    return (p.$1, p.$2, x - h, y + h);
  }

  /// The needle in the loop: (x, y, angle, lift, fromX, fromY).
  static (double, double, double, double, double, double) autoNeedle(
    double t,
    StitchGeo g,
    CrossStitchLayout rest,
    CrossStitchLayout second,
  ) {
    final w = _M.needleScript(t);
    const angle = -.95;
    final rn = rest.total.toDouble(), sn = second.total.toDouble();
    final a = _workPoint(g, rest, math.min(rn - .001, _M.restPresent(t, rn)));
    final b = _workPoint(
      g,
      second,
      math.min(sn - .001, _M.secondPresent(t, sn)),
    );
    final kr = g.cell * .9 * math.sin(math.pi * w.$4);
    final ka = w.$4 * math.pi * 2;
    final bx = b.$1 + kr * math.cos(ka), by = b.$2 + kr * math.sin(ka);
    final work = w.$2 + w.$3;
    final x = g.parkX * w.$1 + a.$1 * w.$2 + bx * w.$3;
    final y = g.parkY * w.$1 + a.$2 * w.$2 + by * w.$3;
    final restOn = _M.restPresent(t, rn) > .5;
    final tail = restOn ? a : b;
    final fromX = work > .5 ? (w.$2 > w.$3 ? a.$3 : b.$3) : tail.$3;
    final fromY = work > .5 ? (w.$2 > w.$3 ? a.$4 : b.$4) : tail.$4;
    final bob = work * .25 * (1 + math.sin(t * 2 * math.pi * 9));
    final wob = .06 * math.sin(t / _M.loop * 2 * math.pi * 4) * work;
    return (x, y, angle + wob, w.$5 + bob, fromX, fromY);
  }
}

/// Per-glyph data for stitches worked letter by letter (the user's name).
class StitchGlyphs {
  StitchGlyphs(
    this.shiftX,
    this.shiftY,
    this.glyphOf,
    this.present,
    this.first,
  );
  final List<double> shiftX, shiftY, present;
  final List<int> glyphOf, first;
}

/// Draws stitches and the needle with reused paths and paints.
class StitchPainter {
  final _path = Path(), _plyA = Path(), _plyB = Path(), _thread = Path();
  final _shadow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .9);
  final _floss = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _ply = Paint()..style = PaintingStyle.stroke;
  final _fill = Paint();
  final _needleShadow = Paint();
  static final _needlePath = () {
    const l = _needleL;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(l - 8, -1.8)
      ..quadraticBezierTo(l + 1.5, -2.1, l + 1.5, 0)
      ..quadraticBezierTo(l + 1.5, 2.1, l - 8, 1.8)
      ..close();
  }();
  static const _needleL = 58.0;
  static final _eye = Rect.fromLTWH(_needleL - 8, -.7, 6.5, 1.4);
  ui.Gradient? _steel;
  double _steelA = -1;

  /// A dashed copy of the straight leg from (x0, y0) along (dx, dy) for [len] points, dash 1.5 / 1.3
  /// starting [phase] into the pattern (Core Graphics restarts the pattern at every leg).
  static void _dash(
    Path into,
    double x0,
    double y0,
    double dx,
    double dy,
    double len,
    double phase,
  ) {
    const on = 1.5, period = 2.8;
    var s = -phase;
    while (s < len) {
      final a = math.max(0.0, s), b = math.min(len, s + on);
      if (b > a) {
        into
          ..moveTo(x0 + dx * a, y0 + dy * a)
          ..lineTo(x0 + dx * b, y0 + dy * b);
      }
      s += period;
    }
  }

  void _leg(double x0, double y0, double x1, double y1, double width) {
    _path
      ..moveTo(x0, y0)
      ..lineTo(x1, y1);
    final ex = x1 - x0, ey = y1 - y0, len = math.sqrt(ex * ex + ey * ey);
    if (len <= 0) return;
    final dx = ex / len, dy = ey / len, o = width * .16;
    _dash(_plyA, x0 - o, y0 - o, dx, dy, len, 0);
    _dash(_plyB, x0 + o, y0 + o, dx, dy, len, 1.4);
  }

  /// Adds one X stitch at cell centre (x, y); f = 0..1 how far it is worked.
  void _stitch(double x, double y, double h, double f, double width) {
    final a = math.min(1.0, math.max(0.0, f / .42));
    if (a > 0) _leg(x - h, y + h, x - h + 2 * h * a, y + h - 2 * h * a, width);
    final c = math.min(1.0, math.max(0.0, (f - .5) / .42));
    if (c > 0) _leg(x + h, y + h, x + h - 2 * h * c, y + h - 2 * h * c, width);
  }

  /// A set of stitches: cells (xs, ys) around the fabric centre, the first [present] of them worked,
  /// or per glyph through [glyphs]. A soft shadow, the floss, and two dashed plies on top.
  void stitches(
    Canvas canvas,
    StitchGeo g,
    List<double> xs,
    List<double> ys, {
    required double present,
    required StitchRGB rgb,
    required double alpha,
    StitchGlyphs? glyphs,
  }) {
    if (present <= 0 || alpha <= .002) return;
    _path.reset();
    _plyA.reset();
    _plyB.reset();
    final h = g.cell * .4, width = g.cell * .33;
    final n = math.min(xs.length, present.ceil());
    for (var k = 0; k < n; k++) {
      double f;
      var x = xs[k], y = ys[k];
      if (glyphs != null) {
        final gi = glyphs.glyphOf[k];
        f = math.min(
          1.0,
          math.max(0.0, glyphs.present[gi] - (k - glyphs.first[gi])),
        );
        x += glyphs.shiftX[gi];
        y += glyphs.shiftY[gi];
      } else {
        f = math.min(1.0, present - k);
      }
      if (f <= 0) continue;
      _stitch(g.cx + x * g.cell, g.cy + y * g.cell, h, f, width);
    }
    canvas
      ..save()
      ..translate(.45, .85)
      ..drawPath(
        _path,
        _shadow
          ..strokeWidth = width * 1.15
          ..color = Color.from(
            alpha: .32 * alpha,
            red: .24,
            green: .16,
            blue: .1,
          ),
      )
      ..restore();
    canvas.drawPath(
      _path,
      _floss
        ..strokeWidth = width
        ..color = stitchColor(rgb, alpha),
    );
    _ply.strokeWidth = width * .34;
    canvas.drawPath(
      _plyA,
      _ply..color = stitchColor(StitchArt.shade(rgb, .45), .7 * alpha),
    );
    canvas.drawPath(
      _plyB,
      _ply..color = stitchColor(StitchArt.shade(rgb, -.35), .55 * alpha),
    );
  }

  /// The needle (point at x, y, lying along [angle]) and its thread, sagging from the eye down to
  /// (fromX, fromY), where it last went into the cloth.
  void needle(
    Canvas canvas, {
    required double x,
    required double y,
    required double angle,
    required double lift,
    required double fromX,
    required double fromY,
    required StitchRGB rgb,
    required double alpha,
  }) {
    if (alpha <= .002) return;
    const l = _needleL;
    final eyeX = x + math.cos(angle) * (l - 4),
        eyeY = y + math.sin(angle) * (l - 4);
    final midX = (eyeX + fromX) / 2;
    final dxy = math.sqrt(
      (eyeX - fromX) * (eyeX - fromX) + (eyeY - fromY) * (eyeY - fromY),
    );
    final midY = math.max(eyeY, fromY) + 10 + dxy * .18;
    _thread
      ..reset()
      ..moveTo(fromX, fromY)
      ..quadraticBezierTo(midX, midY, eyeX, eyeY);
    canvas
      ..save()
      ..translate(1, 3)
      ..drawPath(
        _thread,
        _shadow
          ..strokeWidth = 2.6
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4)
          ..color = Color.from(
            alpha: .18 * alpha,
            red: .2,
            green: .13,
            blue: .08,
          ),
      )
      ..restore();
    _shadow.maskFilter = const MaskFilter.blur(BlurStyle.normal, .9);
    canvas.drawPath(
      _thread,
      _floss
        ..strokeWidth = 2.2
        ..color = stitchColor(rgb, alpha),
    );
    canvas
      ..save()
      ..translate(-.5, -.5)
      ..drawPath(
        _thread,
        _floss
          ..strokeWidth = .8
          ..color = stitchColor(StitchArt.shade(rgb, .4), .6 * alpha),
      )
      ..restore();

    // The shaft's shadow falls further away the higher it is lifted.
    canvas
      ..save()
      ..translate(x + 1.5 + lift * 5, y + 2.5 + lift * 7)
      ..rotate(angle)
      ..drawPath(
        _needlePath,
        _needleShadow
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 + lift * 2)
          ..color = Color.from(
            alpha: .3 * alpha,
            red: .22,
            green: .15,
            blue: .08,
          ),
      )
      ..restore();
    if (_steelA != alpha) {
      _steelA = alpha;
      _steel = ui.Gradient.linear(
        const Offset(0, -2.1),
        const Offset(0, 2.1),
        [
          Color.from(alpha: alpha, red: .97, green: .97, blue: .96),
          Color.from(alpha: alpha, red: .62, green: .65, blue: .68),
          Color.from(alpha: alpha, red: .4, green: .42, blue: .45),
          Color.from(alpha: alpha, red: .8, green: .82, blue: .83),
        ],
        const [0, .35, .7, 1],
      );
    }
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(angle)
      ..drawPath(
        _needlePath,
        _fill
          ..shader = _steel
          ..color = const Color(0xFFFFFFFF),
      )
      ..drawOval(
        _eye,
        _fill
          ..shader = null
          ..color = Color.from(alpha: alpha, red: .3, green: .28, blue: .27),
      )
      ..restore();
  }

  /// One frame of the loop's cloth: both names at their stitch counts, and the needle.
  void loopFrame(
    Canvas canvas,
    StitchGeo g, {
    required double t,
    required double alpha,
    required bool withNeedle,
    required CrossStitchLayout rest,
    required CrossStitchLayout second,
  }) {
    final restRGB = StitchArt.threads[_M.restThread].$2,
        secondRGB = StitchArt.threads[_M.secondThread].$2;
    stitches(
      canvas,
      g,
      rest.cx,
      rest.cy,
      present: _M.restPresent(t, rest.total.toDouble()),
      rgb: restRGB,
      alpha: alpha,
    );
    stitches(
      canvas,
      g,
      second.cx,
      second.cy,
      present: _M.secondPresent(t, second.total.toDouble()),
      rgb: secondRGB,
      alpha: alpha,
    );
    if (withNeedle) {
      final n = StitchArt.autoNeedle(t, g, rest, second);
      needle(
        canvas,
        x: n.$1,
        y: n.$2,
        angle: n.$3,
        lift: n.$4,
        fromX: n.$5,
        fromY: n.$6,
        rgb: StitchArt.mix(restRGB, secondRGB, _M.threadBlend(t)),
        alpha: alpha,
      );
    }
  }
}

/// Seeded gradient noise baked into grey images (Swift's `CrossStitchInputNoise`).
abstract final class StitchNoise {
  static double _hash(int x, int y, int seed) {
    var h = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    h ^= h >> 16;
    return (h & 0xFFFF) / 65535;
  }

  static double _grad(int ix, int iy, int seed, double dx, double dy) {
    final a = _hash(ix, iy, seed) * 2 * math.pi;
    return math.cos(a) * dx + math.sin(a) * dy;
  }

  static double noise(double x, double y, int seed) {
    final x0 = x.floor(), y0 = y.floor();
    final fx = x - x0, fy = y - y0;
    final u = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
    final v = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
    final n00 = _grad(x0, y0, seed, fx, fy);
    final n10 = _grad(x0 + 1, y0, seed, fx - 1, fy);
    final n01 = _grad(x0, y0 + 1, seed, fx, fy - 1);
    final n11 = _grad(x0 + 1, y0 + 1, seed, fx - 1, fy - 1);
    final a = n00 + (n10 - n00) * u, b = n01 + (n11 - n01) * u;
    return a + (b - a) * v;
  }

  /// Fractal noise around mid grey, `w` x `h` px, (fx, fy) per px.
  static Future<ui.Image> image(
    int w,
    int h,
    double fx,
    double fy,
    int octaves,
    int seed,
  ) {
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0, amp = 1.0, f = 1.0;
        for (var o = 0; o < octaves; o++) {
          sum += noise(x * fx * f, y * fy * f, seed + o * 31) * amp;
          amp *= .5;
          f *= 2;
        }
        final v = (math.max(0.0, math.min(1.0, .5 + sum * .7)) * 255).floor();
        final j = (y * w + x) * 4;
        px[j] = px[j + 1] = px[j + 2] = v;
        px[j + 3] = 255;
      }
    }
    return _decode(px, w, h);
  }

  static Future<ui.Image> _decode(Uint8List px, int w, int h) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(px);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return frame.image;
  }
}
