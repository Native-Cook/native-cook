import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CraneMotion;

/// The film grain Swift lays over the whole scene: a 192 x 384 LCG noise raster, built once.
abstract final class ChromeSmileCraneResources {
  static ui.Image? grain;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _build();

  static Future<void> _build() async {
    const width = 192, height = 384;
    final data = Uint8List(width * height * 4);
    var seed = 41389;
    for (var index = 0; index < width * height; index++) {
      seed = (1664525 * seed + 1013904223) & 0xFFFFFFFF;
      final shade = 96 + (seed >> 24) % 80;
      data[index * 4] = shade;
      data[index * 4 + 1] = shade;
      data[index * 4 + 2] = shade;
      data[index * 4 + 3] = 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(data);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    grain = frame.image;
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

Path _poly(List<double> xy, {bool close = true}) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  if (close) p.close();
  return p;
}

// Swift's path table, by the same SVG strings.
final _smileA = Path()
  ..moveTo(-12, 11)
  ..quadraticBezierTo(0, 25, 13, 11)
  ..quadraticBezierTo(1, 19, -12, 11)
  ..close();
final _smileB = Path()
  ..moveTo(-12, 12)
  ..quadraticBezierTo(0, 25, 13, 11)
  ..quadraticBezierTo(1, 19, -12, 12)
  ..close();
final _fingerOuter = _poly([-15, 4, -31, 31, -25, 47, -19, 34, -5, 10]);
final _fingerEdge = _poly([-15, 5, -27, 31], close: false);
final _fingerMid = _poly([-15, 5, -27, 31, -23, 38, -18, 31, -7, 10]);
final _fingerLit = _poly([-15, 5, -27, 31, -24, 32, -11, 7]);
final _centreOuter = _poly([-5, 5, -7, 32, -1, 41, 4, 30, 6, 5]);
final _centreLit = _poly([-5, 5, -7, 32, -3, 34, 0, 5]);
final _windowLeft = _poly([124, 654, 136, 664, 136, 730, 124, 743]);
final _windowFloor = _poly([136, 730, 256, 730, 270, 743, 124, 743]);
final _windowRight = _poly([270, 654, 256, 664, 256, 730, 270, 743]);
final _glassRight = _poly([296, 304, 307, 307, 307, 496, 301, 516]);
final _sideRight = _poly([338, 262, 326, 277, 321, 610, 333, 606]);
final _sideLeft = _poly([55, 262, 67, 277, 72, 610, 61, 606]);
final _deckRim = _poly([58, 558, 333, 558, 351, 585, 42, 585]);
final _deckTop = _poly([63, 562, 329, 562, 341, 582, 52, 582]);
final _bandShine = _poly([75, 304, 317, 304, 303, 316, 81, 311]);
final _glassLeft = _poly([89, 299, 106, 299, 86, 432, 86, 365]);

const _letters = ['S', 'M', 'I', 'L', 'E'];
const _xs = <double>[128, 244, 203, 285, 166, 221, 262];
const _ys = <double>[510, 457, 474, 490, 495, 514, 525];
const _radii = <double>[31, 34, 33, 32, 31, 34, 33];

/// Paints Swift's `drawScene` into the letterboxed 393 x 852 design canvas.
class ChromeSmileCranePainter extends CustomPainter {
  ChromeSmileCranePainter(this.frame, Listenable repaint)
    : super(repaint: repaint);

  final CraneFrame frame;

  static final _fill = Paint()..isAntiAlias = true;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shaders = <int, Shader>{};
  static final _layer = Paint();
  late Canvas _c;

  // --- Swift's painter primitives -----------------------------------------------------------

  static bool _round(double w, double h, double r) =>
      r * 2 >= math.min(w, h) - 1e-6;

  void _shape(
    double x,
    double y,
    double w,
    double h,
    double radius,
    Paint paint,
  ) {
    w = math.max(0, w);
    h = math.max(0, h);
    final rect = Rect.fromLTWH(x, y, w, h);
    if (radius <= 0) {
      _c.drawRect(rect, paint);
    } else if (_round(w, h, radius)) {
      _c.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(radius)),
        paint,
      );
    } else {
      _c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
        paint,
      );
    }
  }

  void _r(
    double x,
    double y,
    double w,
    double h,
    int color, [
    double radius = 0,
    double alpha = 1,
  ]) {
    _fill
      ..shader = null
      ..color = rgb(color, alpha);
    _shape(x, y, w, h, radius, _fill);
  }

  void _e(
    double x,
    double y,
    double rx,
    double ry,
    int color, [
    double alpha = 1,
  ]) {
    _fill
      ..shader = null
      ..color = rgb(color, alpha);
    _c.drawOval(Rect.fromLTRB(x - rx, y - ry, x + rx, y + ry), _fill);
  }

  void _line(
    double x,
    double y,
    double xx,
    double yy,
    int color, [
    double width = 1,
    double alpha = 1,
  ]) {
    _stroke
      ..shader = null
      ..strokeWidth = width
      ..color = rgb(color, alpha);
    _c.drawLine(Offset(x, y), Offset(xx, yy), _stroke);
  }

  /// A three-stop linear gradient over a rounded rect (top to bottom, or left to right).
  void _grad(
    double x,
    double y,
    double w,
    double h,
    int a,
    int b,
    int d, [
    double radius = 0,
    bool horizontal = false,
    double alpha = 1,
  ]) {
    final key = Object.hash(1, x, y, w, h, a, b, d, horizontal);
    final shader = _shaders[key] ??= ui.Gradient.linear(
      Offset(x, y),
      Offset(horizontal ? x + w : x, horizontal ? y : y + h),
      [rgb(a), rgb(b), rgb(d)],
      const [0, .5, 1],
    );
    _fill
      ..color = rgb(0xFFFFFF, alpha)
      ..shader = shader;
    _shape(x, y, w, h, radius, _fill);
    _fill.shader = null;
  }

  /// A radial glow from colour `a` at `alpha` to `b` at 0.
  void _radial(
    double x,
    double y,
    double radius,
    int a,
    int b, [
    double alpha = 1,
  ]) {
    final key = Object.hash(2, x, y, radius, a, b);
    final shader = _shaders[key] ??= ui.Gradient.radial(Offset(x, y), radius, [
      rgb(a),
      rgb(b, 0),
    ]);
    _fill
      ..color = rgb(0xFFFFFF, alpha)
      ..shader = shader;
    _c.drawOval(Rect.fromCircle(center: Offset(x, y), radius: radius), _fill);
    _fill.shader = null;
  }

  void _clip(double x, double y, double w, double h, [double radius = 0]) {
    final rect = Rect.fromLTWH(x, y, w, h);
    if (radius <= 0) {
      _c.clipRect(rect);
    } else if (_round(w, h, radius)) {
      _c.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    } else {
      _c.clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(rect, Radius.circular(radius)),
      );
    }
  }

  void _path(Path path, int color, [double width = 0, double alpha = 1]) {
    if (width > 0) {
      _stroke
        ..shader = null
        ..strokeWidth = width
        ..color = rgb(color, alpha);
      _c.drawPath(path, _stroke);
    } else {
      _fill
        ..shader = null
        ..color = rgb(color, alpha);
      _c.drawPath(path, _fill);
    }
  }

  /// `c.draw(Text, at:, anchor: .top)`: the line box's top centre at (x, y).
  void _text(String value, double x, double y, double size, int color) {
    final painter = textPainter(
      value,
      typeStyle(size, rgb(color), weight: FontWeight.w900),
    );
    painter.paint(_c, Offset(x - painter.width / 2, y));
  }

  void _scaleAbout(double x, double y, double sx, double sy) {
    _c
      ..translate(x, y)
      ..scale(sx, sy)
      ..translate(-x, 0);
  }

  // --- The scene ------------------------------------------------------------------------------

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    _r(0, 0, size.width, size.height, 0x08ACCB);
    final scale = math.min(size.width / _M.width, size.height / _M.height);
    canvas
      ..save()
      ..translate(
        (size.width - _M.width * scale) / 2,
        (size.height - _M.height * scale) / 2,
      )
      ..scale(scale);
    _scene(frame.t, frame.tx, frame.touching);
    canvas.restore();
  }

  void _scene(double t, double tx, bool touching) {
    final seg = _M.seg;
    final descend = seg(t, 2, 3) * (1 - seg(t, 3.4, 4.5));
    final grip = seg(t, 3, 3.4) * (1 - seg(t, 5.4, 5.8));
    var clawX = 260 - 132 * seg(t, 1, 2) + 132 * seg(t, 4.5, 5.4);
    if (touching) clawX = math.min(287.0, math.max(105.0, tx));
    final clawY = 337 + 149 * descend;
    var ballX = 128.0, ballY = 510.0, ballAlpha = 1.0;
    if (t >= 3 && t < 5.4) {
      ballX = 128 + (clawX - 128) * seg(t, 3, 3.15);
      ballY = 510 + (clawY + 32 - 510) * seg(t, 3, 3.15);
    }
    if (t >= 5.4 && t < 6.2) {
      final fall = clamp01((t - 5.4) / .8);
      ballX = 260 - 63 * fall;
      ballY = 369 + 335 * fall * fall;
    }
    if (t >= 6.2 && t < 7) {
      ballX = 197;
      ballY = 704;
      ballAlpha = 1 - seg(t, 6.3, 6.8);
    }
    if (t >= 7) ballAlpha = seg(t, 7, 7.4);

    final c = _c;
    _grad(0, 0, 393, 852, 0x04BADD, 0x1888AD, 0x126B8B);
    _radial(192, 270, 410, 0x1BD7E3, 0x137D9E, .42);
    // The narrow upper case tapers into the wide, forward-projecting deck.
    _grad(53, 222, 287, 402, 0x47515C, 0xCCD0C7, 0x707D84, 22, true);
    _path(_sideLeft, 0x293B48);
    _path(_sideRight, 0x273746);
    _grad(66, 297, 261, 314, 0xA1A4A0, 0xC6C8C1, 0xA0AAA8, 3, true);

    // Marquee.
    c.save();
    _scaleAbout(196.5, 68, .92, .85);
    _grad(47, 187, 299, 91, 0x778B95, 0x354452, 0x152C43, 20);
    _r(56, 196, 281, 70, 0xC6CFCE, 13);
    _r(59, 199, 275, 63, 0x13233E, 11);
    _grad(63, 203, 267, 53, 0x07122D, 0x133C88, 0x0A1739, 8);
    _radial(197, 229, 148, 0x2D73DC, 0x172F68, .6);
    _layer.imageFilter = ui.ImageFilter.blur(
      sigmaX: 3,
      sigmaY: 3,
      tileMode: TileMode.decal,
    );
    c.saveLayer(const Rect.fromLTWH(60, 190, 290, 70), _layer);
    for (var i = 0; i < 5; i++) {
      _text(_letters[i], 112 + 42.0 * i, 207, 32, 0x6BAFFF);
    }
    c.restore();
    for (var i = 0; i < 5; i++) {
      _text(_letters[i], 112 + 42.0 * i, 207, 32, 0xE8FFF8);
    }
    c.restore();

    // Reflected smiles live behind a shallow upper glass band, as in the source.
    _grad(69, 298, 255, 49, 0x9FA5A5, 0xD3D5CE, 0x969F9E, 3);
    c.save();
    _clip(74, 304, 245, 34, 4);
    _grad(74, 304, 245, 34, 0x737C81, 0xADB3AE, 0x696E76, 4);
    _layer.imageFilter = ui.ImageFilter.blur(
      sigmaX: 2,
      sigmaY: 2,
      tileMode: TileMode.decal,
    );
    c.saveLayer(const Rect.fromLTWH(74, 304, 245, 34), _layer);
    for (var i = 0; i < 3; i++) {
      _e(128 + 65.0 * i, 326, 25, 12, 0xE7C64B, .32);
      _e(120 + 65.0 * i, 324, 2, 3, 0x7E6248, .27);
      _e(134 + 65.0 * i, 324, 2, 3, 0x7E6248, .27);
    }
    c.restore();
    c.restore();
    _path(_bandShine, 0xF5F2DF, 0, .14);
    _line(70, 347, 322, 347, 0xF8F5E4, 1.3, .7);

    // The glass cabinet with the smiles and the claw.
    c.save();
    _scaleAbout(196.5, 119, .92, .86);
    _r(73, 287, 247, 256, 0x546B7B, 35);
    _r(76, 289, 241, 251, 0xECF0DF, 32);
    _r(79, 292, 235, 245, 0x7E96AE, 30);
    _r(82, 295, 229, 239, 0x0B2697, 28);
    c.save();
    _clip(83, 296, 227, 237, 27);
    _grad(83, 296, 227, 237, 0x1247D2, 0x1628A3, 0x121F87);
    _radial(194, 318, 158, 0x2B8BF4, 0x182B9B, .85);
    _grad(83, 513, 227, 20, 0x2C3CB7, 0x3151CC, 0x6383E3);
    for (var idx = 0; idx < 7; idx++) {
      final index = idx == 6 ? 0 : idx + 1;
      final i = index.toDouble();
      final radius = _radii[index];
      var bx = _xs[index], by = _ys[index], alpha = 1.0;
      if (index == 0) {
        bx = ballX;
        by = ballY;
        alpha = ballAlpha;
      }
      if (index > 0) {
        by =
            by +
            .6 *
                math.sin(2 * math.pi * t / 8 + i) *
                seg(t, .8, 1.1) *
                (1 - seg(t, 7, 7.4));
      }
      _e(bx + 3, by + 6, radius + 1, radius, 0x070F4B, .22 * alpha);
      c
        ..save()
        ..translate(bx, by);
      _ball(index, radius, alpha);
      c.restore();
    }
    // A twisted cable with bright and dark facets; the fingers close around the ball.
    _line(clawX, 301, clawX, clawY - 9, 0x1D3766, 5, .55);
    for (var i = 0; i < 15; i++) {
      final cy = 304 + (clawY - 317) * i / 14;
      _line(clawX - 3, cy, clawX + 3, cy + 4, 0xD4DFD4, 1.6);
      _line(clawX + 3, cy + 4, clawX - 3, cy + 8, 0x6E8DAD, 1.2);
    }
    c
      ..save()
      ..translate(clawX, clawY);
    _grad(-20, -10, 40, 17, 0x526D81, 0xF3F4DD, 0x738B9C, 2, true);
    _line(-20, -10, 20, -10, 0xF8F9E8, 1.2);
    for (var side = 0; side < 2; side++) {
      c
        ..save()
        ..scale(side == 0 ? 1.0 : -1.0, 1)
        ..rotate(22 * (1 - grip) * math.pi / 180);
      _path(_fingerOuter, 0x526D81);
      _path(_fingerMid, 0xD2D9D0);
      _path(_fingerLit, 0xF5F5DC);
      _path(_fingerEdge, 0xFCFAE7, .65, .75);
      c.restore();
    }
    _path(_centreOuter, 0xC7D1D0);
    _path(_centreLit, 0xF6F4DB);
    c.restore();
    _path(_glassLeft, 0xD3F7FF, 0, .12);
    _path(_glassRight, 0xA7D2FF, 0, .08);
    c.restore();
    _line(87, 532, 307, 532, 0xDFE7DA, 1.1, .8);
    c.restore();

    // The base continues into the lower crop; the prize window remains fully visible.
    c.save();
    _scaleAbout(196.5, -33.755, 1.08, 1.145);
    _grad(49, 619, 295, 155, 0x86979F, 0xC6CFCA, 0x9BA8A9, 2, true);
    _line(56, 620, 56, 771, 0xD7E1D8, 1, .5);
    _grad(62, 625, 24, 140, 0xB6C5C4, 0xDAE4DA, 0xADBEBF, 1, true, .28);
    _grad(315, 625, 14, 140, 0x667C8B, 0x91A4AB, 0xA3B3B6, 1, true, .28);
    _line(337, 620, 337, 771, 0x344E61, 1, .6);
    _r(115, 646, 164, 105, 0x597B8F, 8);
    _r(119, 649, 156, 99, 0xC8D9D6, 6);
    _r(123, 653, 148, 91, 0x0C286B, 4);
    c.save();
    _clip(124, 654, 146, 89, 3);
    _grad(124, 654, 146, 89, 0x1238B5, 0x244DCF, 0x5F84D4);
    _radial(202, 686, 81, 0x6B9DF2, 0x122C8B, .5);
    _path(_windowLeft, 0x072777);
    _path(_windowRight, 0x204AB6);
    _path(_windowFloor, 0x91AED9);
    if (ballY > 630) {
      c
        ..save()
        ..translate(ballX, ballY);
      _e(3, 25, 28, 5, 0x071B5F, .35 * ballAlpha);
      _e(0, 0, 29, 29, 0xE8B81B, ballAlpha);
      c.save();
      _clip(-29, -29, 58, 58, 29);
      _radial(-9, -14, 44, 0xFFF58C, 0xE9BE17, .9 * ballAlpha);
      _r(-23, -7, 20, 13, 0x29303C, 5, ballAlpha);
      _r(3, -7, 20, 13, 0x29303C, 5, ballAlpha);
      _line(-23, -8, 23, -8, 0x202939, 1.8, ballAlpha);
      _line(-3, -3, 3, -3, 0x202939, 2, ballAlpha);
      _path(_smileA, 0x693F22, 0, ballAlpha);
      c.restore();
      c.restore();
    }
    c.restore();
    _line(122, 747, 273, 747, 0xEBF0DB, 1.5, .8);
    c.restore();

    // The control deck: two buttons and the joystick that leans with the claw.
    c.save();
    _scaleAbout(196.5, 123, 1.045, .9);
    _path(_deckRim, 0xD8DFD9);
    _path(_deckTop, 0x1B3E99);
    _grad(43, 584, 307, 35, 0xAEBFC3, 0x7F929C, 0xD6E2DF, 3, true);
    _line(46, 586, 346, 586, 0xF5F8ED, 1.1);
    for (var i = 0; i < 24; i++) {
      _line(59, 625 + 6.0 * i, 332, 625 + 6.0 * i, 0xFFFFFF, .45, .035);
    }
    final press = seg(t, 2.8, 3) * (1 - seg(t, 3.2, 3.45));
    for (var i = 0; i < 2; i++) {
      _e(91 + 45.0 * i, 574, 20, 6.5, 0x17315A, .7);
      _e(91 + 45.0 * i, 571 + press, 18, 6, 0x465765);
      _e(91 + 45.0 * i, 569 + press * 2, 17, 5, 0xD9DDD4);
      _e(89 + 45.0 * i, 568 + press * 2, 12, 2.3, 0xFAFBEC, .9);
    }
    final lever = (clawX - 196.5) / 75;
    _e(281, 575, 25, 8, 0x0F2A52, .45);
    _e(281, 573, 22, 8, 0x6C899E);
    _e(281, 571, 18, 6, 0xD7E0D2);
    _line(281, 568, 281 + lever * 8, 548, 0x3A4E5B, 10);
    _line(279, 567, 279 + lever * 8, 548, 0xD3E1D6, 3);
    _e(281 + lever * 8, 542, 10, 11, 0x202C33);
    c
      ..save()
      ..translate(lever * 8, 0);
    _radial(278, 537, 12, 0x7C8984, 0x1C2D36, .5);
    c.restore();
    c.restore();

    final grain = ChromeSmileCraneResources.grain;
    if (grain != null) {
      _layer
        ..imageFilter = null
        ..color = rgb(0xFFFFFF, .035)
        ..filterQuality = FilterQuality.low;
      c.drawImageRect(
        grain,
        const Rect.fromLTWH(0, 0, 192, 384),
        const Rect.fromLTWH(0, 0, 393, 852),
        _layer,
      );
      _layer
        ..color = const Color(0xFFFFFFFF)
        ..filterQuality = FilterQuality.none;
    }
  }

  /// One smile in the cabinet, drawn about its centre (Swift's clip to the ball's circle).
  void _ball(int index, double radius, double alpha) {
    final c = _c;
    c.save();
    _clip(-radius, -radius, radius * 2, radius * 2, radius);
    _grad(
      -radius,
      -radius,
      radius * 2,
      radius * 2,
      0xFFE96D,
      0xF8C82A,
      0xAD7414,
      0,
      true,
      alpha,
    );
    _radial(
      -radius * .32,
      -radius * .48,
      radius * 1.35,
      0xFFFFAE,
      0xFFD332,
      .84 * alpha,
    );
    _e(
      -radius * .4,
      -radius * .64,
      radius * .16,
      radius * .07,
      0xFFFBD2,
      .5 * alpha,
    );
    if (index == 0) {
      _r(-24, -8, 21, 14, 0x27303B, 5, alpha);
      _r(3, -8, 21, 14, 0x27303B, 5, alpha);
      _line(-24, -9, 24, -9, 0x1A2230, 2, alpha);
      _line(-3, -4, 3, -4, 0x1A2230, 2, alpha);
      _line(-21, -5, -13, -7, 0x8496A4, 1.5, alpha * .65);
      _line(6, -5, 14, -7, 0x8496A4, 1.5, alpha * .65);
      _path(_smileB, 0x673E1E, 0, alpha);
    }
    if (index > 0 && index < 3) {
      _line(-15, -5, -8, -7, 0x86661C, 2, alpha);
      _line(8, -7, 15, -5, 0x86661C, 2, alpha);
      _e(-18, 5, 6, 3, 0xF8A160, .6 * alpha);
      _e(18, 5, 6, 3, 0xF8A160, .6 * alpha);
      _e(0, 8, 8, 6, 0xA46B20, alpha);
      _e(0, 5, 8, 4, 0xFFDD53, alpha);
    }
    if (index >= 3 && index < 6) {
      _e(-11, -5, 3, 5, 0x5C481F, alpha);
      _e(11, -5, 3, 5, 0x5C481F, alpha);
      _e(0, 10, 14, 9, 0x8E4E22, alpha);
      _e(0, 6, 12, 4, 0xFFFADE, alpha);
      _e(0, 15, 6, 3, 0xF19263, alpha);
    }
    if (index >= 6) {
      _e(-11, -5, 3, 4, 0x604624, alpha);
      _line(7, -5, 15, -5, 0x604624, 2, alpha);
      _e(0, 10, 9, 5, 0x9E6227, alpha);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(ChromeSmileCranePainter old) => old.frame != frame;
}
