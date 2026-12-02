import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/*
 Crayon Box Picker — what is drawn. Baked once at 2x: the desk with the paper and the open box's
 back, the box's printed front, each of the twelve crayons, and the paper's tooth. Per frame: the
 swatches (wax strokes with paper tooth knocked out of them), the crayons at their poses, the box
 front over them, and the crayon in flight on top.
 */

typedef _M = CbpMotion;

class CbpGeo {
  CbpGeo(this.w, this.h, Rect hero)
    : u = math.min(1.0, hero.height / 470),
      boxW = math.min(330.0, hero.width - 16),
      cx = hero.center.dx,
      sx = hero.center.dx + 8,
      rx = math.min(112.0, hero.width * .3) {
    // Everything scales with the hero's height (designed for 470 pt) so a pulled crayon always
    // stays inside it: a crayon comes fully out of the box at the top of the hero.
    frontH = 92 * u;
    showFront = 84 * u;
    rimY = hero.top + 182 * u;
    pitch = (boxW - 28) / 6;
    paperY = rimY + frontH + 22 * u;
    paperH = math.max(80, hero.bottom - paperY - 6);
    boxX = hero.left + (hero.width - boxW) / 2;
    cw = pitch * .6;
    cl = frontH - 8 + showFront;
    showBack = showFront + 24 * u;
    sy = paperY + paperH * .5;
    ry = math.min(44, paperH * .3);
  }

  final double w, h, u, boxW, cx, sx, rx;
  late final double frontH,
      showFront,
      rimY,
      pitch,
      paperY,
      paperH,
      boxX,
      cw,
      cl,
      showBack,
      sy,
      ry;

  String get key => [w, h, rimY, boxX, boxW, paperH, rx].join(',');

  /// A crayon's slot: centre x, centre y, row (0 back, 1 front), visible length.
  (double, double, int, double) slot(int i) {
    final back = i < 6;
    final k = (back ? i : i - 6).toDouble();
    final x =
        boxX + 14 + (k + .5) * pitch + (back ? -pitch * .22 : pitch * .22);
    final show = back ? showBack : showFront;
    return (x, rimY - show + cl / 2, back ? 0 : 1, show);
  }

  /// Vector from a crayon's centre to its tip for a rotation of `deg`.
  (double, double) tipOffset(double deg) {
    final a = deg * math.pi / 180;
    return (cl / 2 * math.sin(a), -(cl / 2) * math.cos(a));
  }

  /// Which crayon a point is on, front row first; -1 for none.
  int crayonAt(double x, double y) {
    for (final row in const [1, 0]) {
      for (var k = 0; k < 6; k++) {
        final i = row == 0 ? k : 6 + k;
        final s = slot(i);
        final top = rimY - s.$4 - 12;
        if ((x - s.$1).abs() < pitch * .5 &&
            y > top &&
            y < rimY + (row == 1 ? frontH * .6 : 0))
          return i;
      }
    }
    return -1;
  }
}

/// The scribble's path on the paper, sampled (points flat, running lengths), plus a jittered copy
/// for the wax (Skia's discrete path effect: 5 pt segments, 1.1 pt deviation).
class CbpScribble {
  CbpScribble(CbpGeo g) {
    const rows = 15;
    var seed = 3;
    double rnd() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    var side = -1.0;
    final slant = math.tan(14 * math.pi / 180);
    for (var k = 0; k < rows; k++) {
      final v = -1 + 2 * k / (rows - 1);
      final y = v * g.ry * .92;
      final hw =
          g.rx * math.sqrt(math.max(.05, 1 - v * v)) * (.86 + rnd() * .16);
      final x0 = side * hw, x1 = -side * hw;
      for (var s = 0; s <= 10; s++) {
        final u = s / 10;
        final x = x0 + (x1 - x0) * u;
        final yy =
            y +
            math.sin(u * math.pi) * (2 + rnd() * 1.5) +
            x * slant * .3 +
            g.ry * 1.85 / (rows - 1) * (u - .5) * .5;
        pts.add(g.sx + x);
        pts.add(g.sy + yy);
      }
      side = -side;
    }
    var run = 0.0;
    for (var i = 0; i < pts.length; i += 2) {
      if (i > 0)
        run += math.sqrt(
          math.pow(pts[i] - pts[i - 2], 2) +
              math.pow(pts[i + 1] - pts[i - 1], 2),
        );
      len.add(run);
    }
    var jseed = 4;
    double jr() {
      jseed = (jseed * 48271) % 2147483647;
      return jseed / 2147483647 * 2 - 1;
    }

    var d = 0.0;
    while (d <= run) {
      final p = point(pts, len, d);
      final edge = d == 0;
      // Both offsets drawn in order, x first, as in Swift.
      final jx = edge ? 0.0 : jr() * 1.1;
      final jy = edge ? 0.0 : jr() * 1.1;
      wax.add(p.$1 + jx);
      wax.add(p.$2 + jy);
      waxLen.add(d);
      d += 5;
    }
    final end = point(pts, len, run);
    wax.add(end.$1);
    wax.add(end.$2);
    waxLen.add(run);
  }

  final pts = <double>[];
  final len = <double>[];
  final wax = <double>[];
  final waxLen = <double>[];
  double get total => len.last;

  static (double, double) point(List<double> pts, List<double> len, double d) {
    final n = len.length;
    for (var k = 1; k < n; k++) {
      if (len[k] >= d) {
        final f = (d - len[k - 1]) / math.max(.0001, len[k] - len[k - 1]);
        return (
          pts[k * 2 - 2] + (pts[k * 2] - pts[k * 2 - 2]) * f,
          pts[k * 2 - 1] + (pts[k * 2 + 1] - pts[k * 2 - 1]) * f,
        );
      }
    }
    return (pts[n * 2 - 2], pts[n * 2 - 1]);
  }

  (double, double) at(double d) => point(pts, len, d);

  /// The first `upto` pt of a sampled polyline.
  static Path prefix(List<double> pts, List<double> len, double upto) {
    final p = Path()..moveTo(pts[0], pts[1]);
    for (var k = 1; k < len.length; k++) {
      if (len[k] <= upto) {
        p.lineTo(pts[k * 2], pts[k * 2 + 1]);
      } else {
        final q = point(pts, len, upto);
        p.lineTo(q.$1, q.$2);
        break;
      }
    }
    return p;
  }
}

/// Seeded gradient noise, standing in for Skia's turbulence and fractal noise.
abstract final class CbpNoise {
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

  /// Gradient noise in about -0.7...0.7.
  static double noise(double x, double y, int seed) {
    final x0 = x.floor(), y0 = y.floor();
    final fx = x - x0, fy = y - y0;
    final u = fx * fx * fx * (fx * (fx * 6 - 15) + 10);
    final v = fy * fy * fy * (fy * (fy * 6 - 15) + 10);
    final n00 = _grad(x0, y0, seed, fx, fy);
    final n10 = _grad(x0 + 1, y0, seed, fx - 1, fy);
    final n01 = _grad(x0, y0 + 1, seed, fx, fy - 1);
    final n11 = _grad(x0 + 1, y0 + 1, seed, fx - 1, fy - 1);
    final a = n00 + (n10 - n00) * u;
    final b = n01 + (n11 - n01) * u;
    return a + (b - a) * v;
  }

  /// A grey 128 × 128 px tile of fractal noise around mid grey ((f, f) per px).
  static ui.Image tile(double f, int octaves, int seed) {
    const n = 128;
    final grey = Uint8List(n * n);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        var sum = 0.0, amp = 1.0, fr = 1.0;
        for (var o = 0; o < octaves; o++) {
          sum += noise(x * f * fr, y * f * fr, seed + o * 31) * amp;
          amp *= .5;
          fr *= 2;
        }
        grey[y * n + x] = ((.5 + sum * .7).clamp(0.0, 1.0) * 255).round();
      }
    }
    return _pixels(n, n, grey, grey: true);
  }

  /// The paper's tooth over the swatch: opaque where the wax skips (noise × 5 − 3.1), clear elsewhere,
  /// sampled in screen space at 2 px per point so it stays put on the paper.
  static ui.Image tooth(Rect rect) {
    const scale = 2.0;
    final w = math.max(2, (rect.width * scale).toInt()),
        h = math.max(2, (rect.height * scale).toInt());
    final a = Uint8List(w * h);
    const f = .55 / scale;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0, amp = 1.0, fr = 1.0;
        for (var o = 0; o < 2; o++) {
          final sx = (x + rect.left * scale) * f * fr;
          final sy = (y + rect.top * scale) * f * fr;
          sum += noise(sx, sy, 9 + o * 31) * amp;
          amp *= .5;
          fr *= 2;
        }
        a[y * w + x] = ((5 * (.5 + sum * .7) - 3.1).clamp(0.0, 1.0) * 255)
            .round();
      }
    }
    return _pixels(w, h, a, grey: false);
  }

  /// An image from one byte per pixel (grey, or black with that alpha), drawn as points level by
  /// level so it is made synchronously.
  static ui.Image _pixels(int w, int h, Uint8List v, {required bool grey}) {
    const levels = 64;
    final buckets = List.generate(levels, (_) => <double>[]);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final b = v[y * w + x];
        if (!grey && b == 0) continue;
        buckets[(b * (levels - 1) / 255).round()]
          ..add(x + .5)
          ..add(y + .5);
      }
    }
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = false;
    for (var l = 0; l < levels; l++) {
      if (buckets[l].isEmpty) continue;
      final k = l / (levels - 1);
      paint.color = grey
          ? Color.from(alpha: 1, red: k, green: k, blue: k)
          : Color.from(alpha: k, red: 0, green: 0, blue: 0);
      c.drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(buckets[l]),
        paint,
      );
    }
    final pic = rec.endRecording();
    final img = pic.toImageSync(w, h);
    pic.dispose();
    return img;
  }
}

/// The baked images.
class CbpImages {
  CbpImages(this.desk, this.front, this.crayons, this.tooth, this.toothRect);
  final ui.Image desk, front, tooth;
  final List<ui.Image> crayons;
  final Rect toothRect;

  void dispose() {
    desk.dispose();
    front.dispose();
    tooth.dispose();
    for (final c in crayons) {
      c.dispose();
    }
  }
}

/// A crayon's pose: x, y, rotation (deg), scale, lift, drawn on top of the box.
class CbpPose {
  double x = 0, y = 0, deg = 0, scale = 1, lift = 0;
  bool top = false;
}

abstract final class CbpBake {
  static const _scale = 2.0;
  static const _sf = 'CupertinoSystemText';
  static const _sfd = 'CupertinoSystemDisplay';

  static Color _tone(CbpCrayon c, double k) {
    if (k < 0)
      return Color.from(
        alpha: 1,
        red: c.r * (1 + k),
        green: c.g * (1 + k),
        blue: c.b * (1 + k),
      );
    return Color.from(
      alpha: 1,
      red: c.r + (1 - c.r) * k,
      green: c.g + (1 - c.g) * k,
      blue: c.b + (1 - c.b) * k,
    );
  }

  static Paint _grad(
    Offset a,
    Offset b,
    List<Color> colors,
    List<double> stops,
  ) => Paint()..shader = ui.Gradient.linear(a, b, colors, stops);

  /// Quartz "shadow only" with blur 2 × sigma: a blurred fill.
  static void _blurFill(
    Canvas c,
    Path p,
    Color color,
    double sigma,
    Offset shift,
  ) {
    c.drawPath(
      p.shift(shift),
      Paint()
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  static void _multiply(Canvas c, ui.Image img, double alpha, Path clip) {
    c.save();
    c.clipPath(clip);
    c.drawPath(
      clip,
      Paint()
        ..shader = ImageShader(
          img,
          TileMode.repeated,
          TileMode.repeated,
          _identity,
        )
        ..blendMode = BlendMode.multiply
        ..color = Color.from(alpha: alpha, red: 0, green: 0, blue: 0)
        ..filterQuality = FilterQuality.low,
    );
    c.restore();
  }

  static ui.Image _bake(double w, double h, void Function(Canvas c) draw) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(_scale);
    draw(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync((w * _scale).ceil(), (h * _scale).ceil());
    pic.dispose();
    return img;
  }

  static CbpImages all(CbpGeo g) {
    final toothRect = Rect.fromLTWH(
      g.sx - g.rx - 12,
      g.sy - g.ry - 16,
      (g.rx + 12) * 2,
      (g.ry + 16) * 2,
    );
    final grain = CbpNoise.tile(.8, 3, 5);
    final paperTooth = CbpNoise.tile(.9, 2, 13);
    final frontTooth = CbpNoise.tile(.7, 3, 6);
    final images = CbpImages(
      desk(g, grain, paperTooth),
      front(g, frontTooth),
      [for (var i = 0; i < _M.crayons.length; i++) crayon(g, i)],
      CbpNoise.tooth(toothRect),
      toothRect,
    );
    grain.dispose();
    paperTooth.dispose();
    frontTooth.dispose();
    return images;
  }

  /// The desk, the sheet of paper, and the open box's back and inside.
  static ui.Image desk(
    CbpGeo g,
    ui.Image grain,
    ui.Image tooth,
  ) => _bake(g.w, g.h, (c) {
    final w = g.w, h = g.h;
    final all = Path()..addRect(Rect.fromLTWH(0, 0, w, h));
    c.drawPath(
      all,
      _grad(
        Offset.zero,
        Offset(w * .3, h),
        [rgb(0xBFD8D2), rgb(0xA9C9C2), rgb(0x93B5AE)],
        [0, .55, 1],
      ),
    );
    _multiply(c, grain, .06, all);
    // Paper with two shadows and a slight tooth.
    final pw = w - 24;
    final px = g.cx - pw / 2;
    final paper = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(px, g.paperY, pw, g.paperH),
          const Radius.circular(6),
        ),
      );
    _blurFill(c, paper, rgb(0x2F4A44, .22), 12, const Offset(0, 8));
    _blurFill(c, paper, rgb(0x2F4A44, .3), 2, const Offset(0, 1.5));
    c.drawPath(
      paper,
      _grad(
        Offset(0, g.paperY),
        Offset(0, g.paperY + g.paperH),
        [rgb(0xFFFDF8), rgb(0xFBF6EC), rgb(0xF3ECDF)],
        [0, .6, 1],
      ),
    );
    _multiply(c, tooth, .06, paper);
    // The box: its back flap, open and leaning away, and the dark inside above the feet.
    final boxX = g.boxX, boxW = g.boxW, rimY = g.rimY;
    final backTop = rimY - g.showBack - 18;
    final flap = Path()
      ..moveTo(boxX + 4, rimY)
      ..lineTo(boxX + 14, backTop)
      ..lineTo(boxX + boxW - 14, backTop)
      ..lineTo(boxX + boxW - 4, rimY)
      ..close();
    _blurFill(c, flap, rgb(0x2F4A44, .25), 10, const Offset(0, 6));
    c.drawPath(
      flap,
      _grad(
        Offset(0, backTop),
        Offset(0, rimY),
        [rgb(0x2F6B52), rgb(0x245641), rgb(0x173B2C)],
        [0, .5, 1],
      ),
    );
    final dot = Paint()..color = rgb(0xF4C64E, .22);
    for (var k = 0; k < 9; k++) {
      final x = boxX + 36 + k * ((boxW - 72) / 8);
      c.drawCircle(Offset(x, backTop + 12), 3, dot);
    }
    c.drawRect(
      Rect.fromLTWH(boxX + 6, rimY - 46, boxW - 12, 50),
      _grad(
        Offset(0, rimY - 46),
        Offset(0, rimY + 4),
        [rgb(0x173B2C, 0), rgb(0x0F271D, .7), rgb(0x0B1D16, .9)],
        [0, .6, 1],
      ),
    );
  });

  /// The printed box front: an image of (boxW + 40) × (frontH + 40) pt drawn at (boxX − 20, rimY − 20).
  static ui.Image front(CbpGeo g, ui.Image toothImg) {
    final boxW = g.boxW, frontH = g.frontH;
    return _bake(boxW + 40, frontH + 40, (c) {
      final rect = Rect.fromLTWH(20, 20, boxW, frontH);
      final card = Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(6)));
      _blurFill(c, card, rgb(0x2F4A44, .3), 9, const Offset(0, 8));
      c.drawPath(
        card,
        _grad(
          const Offset(0, 20),
          Offset(0, 20 + frontH),
          [rgb(0xFAD465), rgb(0xF2C04A), rgb(0xDFA834)],
          [0, .5, 1],
        ),
      );
      c.save();
      c.clipPath(card);
      // A green band, a row of printed colour bars, the brand.
      c.drawRect(
        Rect.fromLTWH(20, 20 + frontH * .42, boxW, frontH * .4),
        _grad(
          Offset(0, 20 + frontH * .42),
          Offset(0, 20 + frontH * .82),
          [rgb(0x2F7356), rgb(0x24604A), rgb(0x1B4E3B)],
          [0, .5, 1],
        ),
      );
      final barW = (boxW - 40) / 12;
      for (var i = 0; i < 12; i++) {
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              40 + i * barW + 1.5,
              20 + frontH * .16,
              barW - 3,
              frontH * .14,
            ),
            const Radius.circular(2),
          ),
          Paint()..color = _M.crayons[i].color,
        );
      }
      const title = 'DOODLEBUG';
      final shade = textPainter(
        title,
        TextStyle(
          fontFamily: _sfd,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: 2.5,
          color: rgb(0x0F2C21, .5),
        ),
      );
      final brand = textPainter(
        title,
        TextStyle(
          fontFamily: _sfd,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: 2.5,
          color: rgb(0xFFF4D6),
        ),
      );
      final tw = brand.width - 2.5;
      final x = 20 + (boxW - tw) / 2;
      final by = 20 + frontH * .62 + 24 * .36;
      paintBaseline(c, shade, x + 1, by + 1.5);
      paintBaseline(c, brand, x, by);
      final line = textPainter(
        '12 WAX CRAYONS · WASHABLE',
        TextStyle(
          fontFamily: _sf,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: rgb(0x6B4A12, .85),
        ),
      );
      paintBaseline(c, line, 20 + (boxW - line.width) / 2, 20 + frontH * .93);
      _multiply(c, toothImg, .08, Path()..addRect(rect));
      // The folds into the side panels and the lit top edge.
      c.drawRect(
        rect,
        _grad(
          const Offset(20, 0),
          Offset(20 + boxW, 0),
          [
            rgb(0x7A5410, .28),
            rgb(0x7A5410, 0),
            rgb(0x7A5410, 0),
            rgb(0x7A5410, .3),
          ],
          [0, .06, .94, 1],
        ),
      );
      c.restore();
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(21, 20.5, boxW - 2, 2),
          const Radius.circular(1),
        ),
        Paint()..color = rgb(0xFFF5D2, .85),
      );
    });
  }

  static double _fract(double x) => x - x.truncateToDouble();

  /// Crayon i, standing, tip up: an image of cw × cl pt.
  static ui.Image crayon(CbpGeo g, int i) {
    final W = g.cw, H = g.cl;
    final cr = _M.crayons[i];
    return _bake(W, H, (c) {
      // Each tip is worn its own way: height, flat top and lean.
      final h1 = _fract(math.sin(i * 12.9898) * 43758.5453);
      final h2 = _fract(math.sin(i * 78.233) * 43758.5453);
      final tipH = W * (.95 + .35 * h1.abs());
      final flat = W * (.12 + .22 * h2.abs());
      final lean = W * .12 * (h1 > 0 ? 1 : -1) * h2.abs();
      final wax = Paint()..color = _tone(cr, 0);
      final tip = Path()
        ..moveTo(W / 2 - flat / 2 + lean, 1.2)
        ..quadraticBezierTo(W / 2 + lean, 0, W / 2 + flat / 2 + lean, 1.2)
        ..lineTo(W * .9, tipH)
        ..lineTo(W * .1, tipH)
        ..close();
      c.drawPath(tip, wax);
      c.drawRect(Rect.fromLTWH(W * .04, tipH - .5, W * .92, H - tipH - 2), wax);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(W * .04, H - 8, W * .92, 8),
          const Radius.circular(2),
        ),
        wax,
      );
      // Wrapper: printed paper in the crayon's colour with two black bands and the name.
      final top = tipH + W * .4;
      final bottom = H - W * .5;
      c.drawRect(
        Rect.fromLTWH(0, top, W, bottom - top),
        Paint()..color = _tone(cr, .12),
      );
      final band = Paint()..color = rgb(0x16120E, .85);
      for (final y in [top + 4, top + 8.5, bottom - 10, bottom - 5.5]) {
        c.drawRect(Rect.fromLTWH(0, y, W, 1.6), band);
      }
      final name = textPainter(
        cr.name.toUpperCase(),
        TextStyle(
          fontFamily: _sf,
          fontSize: 8,
          fontWeight: FontWeight.w700,
          color: rgb(0x16120E, .9),
        ),
      );
      c.save();
      c.translate(W / 2 + 8 * .36, top + 16 + name.width);
      c.rotate(-math.pi / 2);
      paintBaseline(c, name, 0, 0);
      c.restore();
      // Round it: dark edges, a soft highlight a third of the way across, a crisp specular line.
      c.drawRect(
        Rect.fromLTWH(0, tipH * .4, W, H - tipH * .4),
        _grad(
          Offset.zero,
          Offset(W, 0),
          [rgb(0, .42), rgb(0, 0), rgb(0xFFFFFF, .22), rgb(0, .05), rgb(0, .5)],
          [0, .18, .34, .62, 1],
        ),
      );
      c.drawPath(
        tip,
        _grad(
          Offset.zero,
          Offset(W, 0),
          [rgb(0, .35), rgb(0xFFFFFF, .25), rgb(0, .4)],
          [0, .35, 1],
        ),
      );
      c.drawRect(
        Rect.fromLTWH(W * .3, tipH + 2, W * .06, H - tipH - 6),
        Paint()..color = rgb(0xFFFFFF, .4),
      );
    });
  }
}

/// An identity matrix for the noise tiles' image shader (one tile pixel is one point under the bake's 2x).
final _identity = Float64List.fromList([
  1,
  0,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  1,
]);

abstract final class CbpArt {
  static final _wax = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 12
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _hi = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = rgb(0xFFFFFF, .14);
  static final _img = Paint()..filterQuality = FilterQuality.medium;
  static final _shadow = Paint();
  static final _dstOut = Paint()..blendMode = BlendMode.dstOut;
  static final _poses = List.generate(12, (_) => CbpPose());

  /// One swatch: the first `upto` pt of the scribble in crayon `c`, at `alpha`.
  static void drawSwatch(
    Canvas canvas,
    CbpScribble s,
    CbpImages art,
    int c,
    double upto,
    double alpha,
  ) {
    if (upto <= 0 || alpha <= .003) return;
    final cr = _M.crayons[c];
    final wax = CbpScribble.prefix(s.wax, s.waxLen, upto);
    final line = CbpScribble.prefix(s.pts, s.len, upto);
    final bounds = art.toothRect.inflate(12);
    canvas.saveLayer(
      bounds,
      Paint()
        ..color = Color.from(
          alpha: alpha.clamp(0.0, 1.0),
          red: 0,
          green: 0,
          blue: 0,
        ),
    );
    _wax.color = Color.from(alpha: .9, red: cr.r, green: cr.g, blue: cr.b);
    canvas.drawPath(wax, _wax);
    canvas.drawPath(line.shift(const Offset(-1.5, -2)), _hi);
    // Paper tooth: the wax skips over the grain, so speckles of paper show through.
    canvas.saveLayer(art.toothRect, _dstOut);
    canvas.drawImageRect(
      art.tooth,
      Rect.fromLTWH(
        0,
        0,
        art.tooth.width.toDouble(),
        art.tooth.height.toDouble(),
      ),
      art.toothRect,
      _img,
    );
    canvas.restore();
    canvas.restore();
  }

  /// A crayon image centred at (x, y), turned by `deg`, lifted by `lift` (bigger shadow).
  static void drawCrayon(
    Canvas canvas,
    CbpGeo g,
    ui.Image img,
    CbpPose q,
    double lift,
  ) {
    final rect = Rect.fromLTWH(-g.cw / 2, -g.cl / 2, g.cw, g.cl);
    if (lift > .001) {
      canvas.save();
      canvas.translate(q.x + 6 + 16 * lift, q.y + 8 + 22 * lift);
      canvas.rotate(q.deg * math.pi / 180);
      _shadow
        ..color = Color.from(
          alpha: .28 - .1 * lift,
          red: .2,
          green: .13,
          blue: .06,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 3 + 9 * lift);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(g.cw / 2)),
        _shadow,
      );
      canvas.restore();
    }
    canvas.save();
    canvas.translate(q.x, q.y);
    canvas.rotate(q.deg * math.pi / 180);
    canvas.scale(q.scale);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      rect,
      _img,
    );
    canvas.restore();
  }

  /// Poses for the box with crayon `active` in `phase`. `pen0`/`pen`/`penEnd` are the scribble's
  /// start, the pen's current point and the scribble's end.
  static List<CbpPose> poses(
    CbpGeo g,
    int active,
    CbpPhase phase,
    (double, double) pen0,
    (double, double) pen,
    (double, double) penEnd,
  ) {
    const write = -120.0;
    final ph = phase.phase;
    final a = phase.amount;
    var lean = 0.0;
    if (ph == 1) {
      lean = math.min(1, a);
    } else if (ph >= 2 && ph <= 4) {
      lean = 1;
    } else if (ph == 5) {
      lean = a;
    }
    for (var i = 0; i < 12; i++) {
      final s = g.slot(i);
      final q = _poses[i]
        ..x = s.$1
        ..y = s.$2
        ..deg = 0
        ..scale = 1
        ..lift = 0
        ..top = false;
      final out0 = g.cl - s.$4 + 6;
      if (i == active) {
        final px = s.$1, py = s.$2 - out0;
        if (ph == 1 || ph == 5) {
          q.y = s.$2 - out0 * a;
          q.deg = 4 * phase.wobble;
        } else {
          final tw = g.tipOffset(write);
          final tipFrom = ph == 4 ? penEnd : pen0;
          final wx = tipFrom.$1 - tw.$1, wy = tipFrom.$2 - tw.$2;
          if (ph == 3) {
            final d = write + 3 * math.sin(a * math.pi * 22);
            final tip = g.tipOffset(d);
            q.x = pen.$1 - tip.$1;
            q.y = pen.$2 - tip.$2;
            q.deg = d;
          } else {
            // ph 2 flies to the paper, ph 4 flies home: same arc, reversed.
            final f = ph == 2 ? a : 1 - a;
            final mx = (px + wx) / 2 + 30;
            final my = math.min(py, wy) - 50;
            q.x = (1 - f) * (1 - f) * px + 2 * f * (1 - f) * mx + f * f * wx;
            q.y = (1 - f) * (1 - f) * py + 2 * f * (1 - f) * my + f * f * wy;
            q.deg = write * _M.easeInOut(f);
            q.lift = math.sin(math.pi * f);
            q.scale = 1 + .08 * q.lift;
          }
          q.top = true;
        }
      } else if (active >= 0 && lean > 0) {
        // Neighbours in the same row lean a little into the gap (pivoting at their foot).
        final sameRow = (active < 6) == (i < 6);
        final d = i - active;
        if (sameRow && d.abs() == 1) {
          q.deg = -d * 3.2 * lean;
          final r = q.deg * math.pi / 180;
          final foot = g.cl / 2;
          q.x += foot * math.sin(r);
          q.y += foot * (1 - math.cos(r));
        }
      }
    }
    return _poses;
  }

  static void drawBox(
    Canvas canvas,
    CbpGeo g,
    CbpImages art,
    List<CbpPose> poses,
    CbpSwatch swatch,
    CbpScribble s,
  ) {
    canvas.drawImageRect(
      art.desk,
      Rect.fromLTWH(
        0,
        0,
        art.desk.width.toDouble(),
        art.desk.height.toDouble(),
      ),
      Rect.fromLTWH(0, 0, g.w, g.h),
      _img,
    );
    drawSwatch(canvas, s, art, swatch.$1, s.total, swatch.$2);
    drawSwatch(canvas, s, art, swatch.$3, s.total * swatch.$4, 1);
    // Crayons inside the box are clipped to above its floor; the front panel covers their feet.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, g.w, g.rimY + g.frontH - 6));
    for (var i = 0; i < 12; i++) {
      if (!poses[i].top) drawCrayon(canvas, g, art.crayons[i], poses[i], 0);
    }
    canvas.restore();
    canvas.drawImageRect(
      art.front,
      Rect.fromLTWH(
        0,
        0,
        art.front.width.toDouble(),
        art.front.height.toDouble(),
      ),
      Rect.fromLTWH(g.boxX - 20, g.rimY - 20, g.boxW + 40, g.frontH + 40),
      _img,
    );
    for (var i = 0; i < 12; i++) {
      if (poses[i].top)
        drawCrayon(canvas, g, art.crayons[i], poses[i], poses[i].lift);
    }
  }

  static void drawPick(
    Canvas canvas,
    CbpGeo g,
    CbpImages art,
    CbpScribble s,
    int crayon,
    CbpPhase phase,
    CbpSwatch swatch,
  ) {
    final pen0 = (s.pts[0], s.pts[1]);
    final penEnd = (s.pts[s.pts.length - 2], s.pts[s.pts.length - 1]);
    final pen = phase.phase == 3 ? s.at(s.total * phase.amount) : pen0;
    drawBox(
      canvas,
      g,
      art,
      poses(g, crayon, phase, pen0, pen, penEnd),
      swatch,
      s,
    );
  }

  static void drawLoopFrame(
    Canvas canvas,
    CbpGeo g,
    CbpImages art,
    CbpScribble s,
    double t,
  ) {
    final p = _M.loopPick(t);
    drawPick(canvas, g, art, s, p.$1, p.$2, _M.loopSwatch(t));
  }
}
