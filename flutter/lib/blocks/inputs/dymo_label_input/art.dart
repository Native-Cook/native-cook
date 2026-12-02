import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DymoLabelInputMotion;

/*
 Dymo Label Input — what is drawn per frame: the jars where the swap has them, the wheel image at
 its angle (its gloss stays put), the trigger, the tape with its embossed letters, the cutter, and
 the strip in flight. Letters are pressed in: a dark lower-right edge, a bright upper-left edge and
 a stress-whitened face that turns from the tape's colour to near white. Wall, jar, body and wheel
 are recorded once per layout and turned into images at the device's pixel ratio.
 */

class DymoLabelInputGeo {
  DymoLabelInputGeo(this.w, this.h, Rect hero)
    : shelfY = hero.top + hero.height * .43,
      jarW = math.min(146.0, hero.width * .4),
      wheelR = [76.0, hero.width * .2, hero.height * .175].reduce(math.min),
      wheelX = hero.left + hero.width * .4,
      wheelY = hero.top + hero.height * .8,
      cx = hero.center.dx,
      labelX = hero.center.dx,
      swap = w * .62 + math.min(146.0, hero.width * .4) {
    jarH = math.min(jarW * 1.18, hero.height * .37);
    labelY = shelfY - jarH * .42;
    tapeY = wheelY - wheelR - 17;
    headX = wheelX;
  }

  final double w, h, cx, shelfY, jarW, wheelX, wheelY, wheelR, labelX, swap;
  late final double jarH, labelY, tapeY, headX;
  final double tapeH = 24;
  final double pitch = 15;

  /// Side of the body image (pt), centred on the wheel.
  double get bodySide => wheelR * 3.6;
  double get wheelSide => wheelR * 2 + 8;
  Offset get wheel => Offset(wheelX, wheelY);
}

/// Seeded gradient noise baked into grey images, standing in for Skia's turbulence and fractal noise.
abstract final class DymoLabelInputNoise {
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
    final a = n00 + (n10 - n00) * u;
    final b = n01 + (n11 - n01) * u;
    return a + (b - a) * v;
  }

  /// A grey image [w] × [h] px of fractal noise around mid grey; (fx, fy) per px.
  static Future<ui.Image> image(
    int w,
    int h,
    double fx,
    double fy,
    int octaves,
    int seed,
  ) async {
    final px = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var sum = 0.0, amp = 1.0, f = 1.0;
        for (var o = 0; o < octaves; o++) {
          sum += noise(x * fx * f, y * fy * f, seed + o * 31) * amp;
          amp *= .5;
          f *= 2;
        }
        final v = ((.5 + sum * .7) * 255).clamp(0, 255).toInt();
        final i = (y * w + x) * 4;
        px[i] = v;
        px[i + 1] = v;
        px[i + 2] = v;
        px[i + 3] = 255;
      }
    }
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

/// The three noise tiles, made once.
abstract final class DymoLabelInputResources {
  static ui.Image? grain, wood, counterGrain;
  static Future<void>? _loading;
  static bool get ready => counterGrain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    grain = await DymoLabelInputNoise.image(128, 128, .8, .8, 3, 2);
    wood = await DymoLabelInputNoise.image(400, 28, .01, .35, 3, 6);
    counterGrain = await DymoLabelInputNoise.image(128, 128, .6, .6, 3, 8);
  }
}

final _identity = Float64List(16)
  ..[0] = 1
  ..[5] = 1
  ..[10] = 1
  ..[15] = 1;

Color _ui(int hex, [double a = 1]) => rgb(hex, a);

ui.Gradient _vertical(double y0, double y1, List<Color> c, List<double> s) =>
    ui.Gradient.linear(Offset(0, y0), Offset(0, y1), c, s);

/// The art baked per layout and pixel ratio: wall, jar, body and wheel as images, the letters'
/// white glyph atlas, and the shaders whose geometry does not move.
class DymoLabelInputArt {
  DymoLabelInputArt(this.g, this.dpr) {
    wall = _bake(g.w, g.h, _wall);
    jar = _bake(g.jarW + 60, g.jarH + 50, _jar);
    body = _bake(g.bodySide, g.bodySide, _body);
    wheel = _bake(g.wheelSide, g.wheelSide, _wheel);
    glyphs = _bake(_cell * _M.wheelChars.length, _cellH, _glyphs);
    final ty = g.wheelY + g.wheelR * .62;
    triggerShader = _vertical(
      ty - 11,
      ty + 11,
      [
        dymoColor((.36, .38, .42)),
        dymoColor((.22, .23, .26)),
        dymoColor((.12, .12, .14)),
      ],
      const [0, .5, 1],
    );
    gloss = ui.Gradient.radial(
      Offset(g.wheelX - g.wheelR * .35, g.wheelY - g.wheelR * .45),
      g.wheelR * 1.1,
      [rgb(0xFFFFFF, .22), rgb(0xFFFFFF, .05), rgb(0xFFFFFF, 0)],
      const [0, .5, 1],
    );
    guideShader = _vertical(
      g.tapeY - 18,
      g.tapeY + 18,
      [
        dymoColor((.92, .9, .86)),
        dymoColor((.8, .77, .72)),
        dymoColor((.62, .59, .55)),
      ],
      const [0, .5, 1],
    );
    headShader = ui.Gradient.linear(
      Offset(g.headX - 10, 0),
      Offset(g.headX + 10, 0),
      [
        dymoColor((.62, .64, .67)),
        dymoColor((.93, .94, .95)),
        dymoColor((.55, .57, .6)),
      ],
      const [0, .45, 1],
    );
  }

  final DymoLabelInputGeo g;
  final double dpr;
  late final ui.Image wall, jar, body, wheel, glyphs;
  late final Shader triggerShader, gloss, guideShader, headShader;

  static const double _cell = 24, _cellH = 28, _base = 20;

  ui.Image _bake(double w, double h, void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      math.max(1, (w * dpr).ceil()),
      math.max(1, (h * dpr).ceil()),
    );
    picture.dispose();
    return image;
  }

  void dispose() {
    for (final i in [wall, jar, body, wheel, glyphs]) {
      i.dispose();
    }
  }

  static final _blurPaint = Paint();

  /// Core Graphics' "shadow only" fill: the path blurred by [sigma] in [color].
  static void blurFill(Canvas c, Path path, Color color, double sigma) {
    c.drawPath(
      path,
      _blurPaint
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  static void _noise(
    Canvas c,
    Rect rect,
    ui.Image? img,
    double alpha,
    bool tile,
  ) {
    if (img == null) return;
    c.save();
    c.clipRect(rect);
    final paint = Paint()
      ..blendMode = BlendMode.multiply
      ..color = Color.fromRGBO(0, 0, 0, alpha)
      ..filterQuality = FilterQuality.low;
    if (tile) {
      paint.shader = ImageShader(
        img,
        TileMode.repeated,
        TileMode.repeated,
        _identity,
      );
      c.drawRect(rect, paint);
    } else {
      c.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        rect,
        paint,
      );
    }
    c.restore();
  }

  void _wall(Canvas c) {
    final w = g.w, h = g.h, shelfY = g.shelfY;
    final all = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      all,
      Paint()
        ..shader = _vertical(
          0,
          shelfY,
          [_ui(0xF2EADF), _ui(0xEADFD0), _ui(0xDFD1BE)],
          const [0, .6, 1],
        ),
    );
    _noise(c, all, DymoLabelInputResources.grain, .05, true);
    // The shelf: a thick oak plank with a lit front edge, and the counter below it.
    blurFill(
      c,
      Path()..addRect(Rect.fromLTWH(-20, shelfY + 12, w + 40, 18)),
      _ui(0x5B3D22, .28),
      12,
    );
    final plank = Rect.fromLTWH(0, shelfY - 8, w, 28);
    c.drawRect(
      plank,
      Paint()
        ..shader = _vertical(
          shelfY - 10,
          shelfY + 22,
          [_ui(0xD2A574), _ui(0xB88653), _ui(0x8E6238)],
          const [0, .4, 1],
        ),
    );
    _noise(c, plank, DymoLabelInputResources.wood, .22, false);
    c.drawRect(
      Rect.fromLTWH(0, shelfY - 8, w, 1.2),
      Paint()..color = _ui(0xF3D3A7, .7),
    );
    c.drawRect(
      Rect.fromLTWH(0, shelfY + 1, w, 1),
      Paint()..color = _ui(0x6E4826, .6),
    );
    // The counter where the embosser sits: warm linen-grey with a soft light pool.
    final counter = Rect.fromLTWH(0, shelfY + 20, w, h);
    c.drawRect(
      counter,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(g.wheelX, g.wheelY - 20),
          w * .9,
          [_ui(0xE7DDCF), _ui(0xD9CCBA), _ui(0xC5B59F)],
          const [0, .55, 1],
        ),
    );
    _noise(c, counter, DymoLabelInputResources.counterGrain, .06, true);
  }

  /// A fresh jar of oats on its own: (jarW + 60) × (jarH + 50) pt, the base 20 pt above the bottom.
  void _jar(Canvas c) {
    final jarW = g.jarW, jarH = g.jarH;
    const x0 = 30.0;
    final base = 30 + jarH;
    const top = 30.0 + 22;
    final bodyRect = Rect.fromLTWH(x0, top, jarW, base - top);
    final body = RRect.fromRectAndRadius(bodyRect, const Radius.circular(18));
    blurFill(
      c,
      Path()..addOval(Rect.fromLTWH(x0 - 4, base - 6, jarW + 8, 12)),
      _ui(0x4A301A, .32),
      6,
    );
    // Oats inside, up to 80 %: a warm base with hundreds of flakes.
    c.save();
    c.clipRRect(body);
    final fillTop = top + (base - top) * .2;
    c.drawRect(
      Rect.fromLTWH(x0, fillTop, jarW, base - fillTop),
      Paint()
        ..shader = _vertical(
          fillTop,
          base,
          [_ui(0xE2CB9E), _ui(0xCDAE7A), _ui(0xB08F5D)],
          const [0, .5, 1],
        ),
    );
    var seed = 7;
    double rnd() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    final flake = Paint();
    for (var i = 0; i < 520; i++) {
      final fx = x0 + rnd() * jarW;
      final fy = fillTop - 2 + rnd() * (base - fillTop + 2);
      final fw = 4 + rnd() * 5;
      final fh = 2.4 + rnd() * 2.6;
      final shade = rnd();
      final color = shade > .7
          ? _ui(0xF4E3BF, .9)
          : shade > .35
          ? _ui(0xD8BC8A, .9)
          : _ui(0xA9875A, .85);
      final rot = rnd() * math.pi;
      c
        ..save()
        ..translate(fx, fy)
        ..rotate(rot)
        ..drawOval(
          Rect.fromLTWH(-fw / 2, -fh / 2, fw, fh),
          flake..color = color,
        )
        ..restore();
    }
    // Glass: faint tint, thick base, edges and two tall highlights.
    c.drawRect(
      Rect.fromLTWH(x0, top, jarW, base - top),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(x0, 0),
          Offset(x0 + jarW, 0),
          [
            _ui(0x6E8A86, .28),
            _ui(0xFFFFFF, .02),
            _ui(0xFFFFFF, 0),
            _ui(0x5E7A76, .3),
          ],
          const [0, .25, .7, 1],
        ),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + jarW * .12, top + 10, 5, base - top - 26),
        const Radius.circular(2.5),
      ),
      Paint()..color = _ui(0xFFFFFF, .5),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0 + jarW * .82, top + 14, 3, base - top - 40),
        const Radius.circular(1.5),
      ),
      Paint()..color = _ui(0xFFFFFF, .25),
    );
    c.restore();
    c.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = _ui(0x8FA6A2, .55),
    );
    // Screw lid: brushed brass with ridges.
    final lid = RRect.fromRectAndRadius(
      Rect.fromLTWH(x0 + 6, 30, jarW - 12, 24),
      const Radius.circular(5),
    );
    c.drawRRect(
      lid,
      Paint()
        ..shader = _vertical(
          30,
          54,
          [_ui(0xF3DEA4), _ui(0xC7A15A), _ui(0x8F6E33), _ui(0xB89250)],
          const [0, .35, .75, 1],
        ),
    );
    final ridge = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var x = x0 + 10; x < x0 + jarW - 10; x += 3.2) {
      ridge.color = _ui(x.round() % 2 == 0 ? 0xFFF1C8 : 0x7C5C28, .45);
      c.drawLine(Offset(x, 33), Offset(x, 51), ridge);
    }
  }

  /// The embosser's body, centred on the wheel: an image of side wheelR × 3.6 pt.
  void _body(Canvas c) {
    final o = g.bodySide / 2;
    final r = g.wheelR;
    final path = Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: Offset(o, o), radius: r + 18)),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(o, o - r * .35, r * 2.9, r * 1.05),
          Radius.circular(r * .5),
        ),
      ),
    );
    blurFill(c, path.shift(const Offset(4, 14)), _ui(0x3D2A18, .28), 14);
    blurFill(c, path.shift(const Offset(1, 3)), _ui(0x2E1F12, .35), 3);
    c.save();
    c.clipPath(path);
    c.drawRect(
      Rect.fromLTWH(0, 0, o * 2, o * 2),
      Paint()
        ..shader = _vertical(
          o - r - 18,
          o + r + 18,
          [_ui(0x4E6C66), _ui(0x3B5752), _ui(0x2B403C), _ui(0x22332F)],
          const [0, .35, .75, 1],
        ),
    );
    final sc = Offset(o - r * .4, o - r * .8);
    c.drawRect(
      Rect.fromLTWH(0, 0, o * 2, o * 2),
      Paint()
        ..shader = ui.Gradient.radial(
          sc,
          r * 2.2,
          [_ui(0xFFFFFF, .2), _ui(0xFFFFFF, .04), _ui(0xFFFFFF, 0)],
          const [0, .5, 1],
          TileMode.decal,
        ),
    );
    c.restore();
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _ui(0x9FC1BA, .45),
    );
    // The wheel's well.
    c.drawCircle(
      Offset(o, o),
      r + 5,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(o, o),
          r + 6,
          [_ui(0x101816), _ui(0x18231F), _ui(0x0C1210)],
          const [0, .85, 1],
        ),
    );
    // A small embossed plate on the handle.
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o + r * 1.45, o - r * .08, r * 1.1, r * .32),
        Radius.circular(r * .16),
      ),
      Paint()..color = _ui(0xC9D6D2, .18),
    );
  }

  /// The character wheel: a dark disc with raised white characters round the rim, slot 0 at the top.
  void _wheel(Canvas c) {
    final o = g.wheelSide / 2;
    final r = g.wheelR;
    final centre = Offset(o, o);
    void disc(
      double radius,
      List<Color> colors,
      List<double> locs,
      Offset center,
      double gr,
    ) {
      c.drawCircle(
        centre,
        radius,
        Paint()..shader = ui.Gradient.radial(center, gr, colors, locs),
      );
    }

    disc(
      r,
      [_ui(0x3A3E45), _ui(0x2A2D33), _ui(0x1B1D21)],
      const [0, .75, 1],
      centre,
      r,
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _ui(0xFFFFFF, .12);
    c.drawCircle(centre, r - .8, ring);
    c.drawCircle(centre, r * .62, ring);
    final shadowStyle = typeStyle(
      12,
      _ui(0x000000, .5),
      weight: FontWeight.w700,
    );
    final faceStyle = typeStyle(12, _ui(0xECE8E0), weight: FontWeight.w700);
    for (var j = 0; j < _M.wheelChars.length; j++) {
      final ch = _M.wheelChars[j];
      if (ch == ' ') continue;
      final a = j * _M.step * math.pi / 180;
      c
        ..save()
        ..translate(o, o)
        ..rotate(a)
        ..translate(-o, -o);
      final baseY = o - r * .73;
      final shadow = textPainter(ch, shadowStyle);
      final face = textPainter(ch, faceStyle);
      paintBaseline(c, shadow, o + .5, baseY + .8, anchor: .5);
      paintBaseline(c, face, o, baseY, anchor: .5);
      c.restore();
    }
    // Grip cut-outs in the hub.
    disc(
      r * .5,
      [_ui(0x5A5F68), _ui(0x33363C), _ui(0x202226)],
      const [0, .6, 1],
      Offset(o - 6, o - 8),
      r * .55,
    );
    final hole = Paint()..color = _ui(0x16181B);
    for (var k = 0; k < 6; k++) {
      final a = k / 6 * math.pi * 2;
      c.drawCircle(
        Offset(o + math.cos(a) * r * .32, o + math.sin(a) * r * .32),
        r * .075,
        hole,
      );
    }
    c.drawCircle(centre, r * .1, ring);
  }

  /// White glyphs of the tape's letters (17 pt bold), one 24 × 28 pt cell each, baseline at 20.
  void _glyphs(Canvas c) {
    final style = typeStyle(17, _ui(0xFFFFFF), weight: FontWeight.w700);
    for (var j = 0; j < _M.wheelChars.length; j++) {
      final ch = _M.wheelChars[j];
      if (ch == ' ') continue;
      paintBaseline(
        c,
        textPainter(ch, style),
        j * _cell + _cell / 2,
        _base,
        anchor: .5,
      );
    }
  }

  // MARK: per frame

  final _paint = Paint();
  final _shadow = Paint();
  final _glyphPaint = Paint()..filterQuality = FilterQuality.medium;
  final _index = Path();
  DymoRGB? _tapeKeyRGB, _stripKeyRGB;
  double _stripKeyLen = -1;
  Shader? _tapeShader, _stripShader, _wrapShader;

  static DymoRGB tone(DymoRGB c, double k) {
    if (k < 0) return (c.$1 * (1 + k), c.$2 * (1 + k), c.$3 * (1 + k));
    return (
      c.$1 + (1 - c.$1) * k,
      c.$2 + (1 - c.$2) * k,
      c.$3 + (1 - c.$3) * k,
    );
  }

  static RRect _rr(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  Shader _tapeGradient(double y, double h, DymoRGB rgb) => _vertical(
    y - h / 2,
    y + h / 2,
    [
      dymoColor(tone(rgb, .22)),
      dymoColor(rgb),
      dymoColor(tone(rgb, -.12)),
      dymoColor(tone(rgb, -.32)),
    ],
    const [0, .3, .75, 1],
  );

  /// A run of glossy tape from x0 to x1 on centre line y.
  void _drawTape(
    Canvas c,
    double x0,
    double x1,
    double y,
    double h,
    Shader fill,
  ) {
    if (x1 <= x0) return;
    final r = _rr(x0, y - h / 2, x1 - x0, h, 2.5);
    c.drawRRect(
      r.shift(const Offset(.6, 1.6)),
      _shadow
        ..color = dymoColor((.1, .06, .04), .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
    );
    c.drawRRect(r, _paint..shader = fill);
    _paint.shader = null;
    // The gloss: a bright band near the top edge and a hairline on the lower edge.
    c.drawRRect(
      _rr(x0 + 1.5, y - h / 2 + 2, x1 - x0 - 3, 2.6, 1.3),
      _paint..color = rgb(0xFFFFFF, .32),
    );
    c.drawRect(
      Rect.fromLTWH(x0 + 1, y + h / 2 - 1.6, x1 - x0 - 2, .8),
      _paint..color = rgb(0xFFFFFF, .12),
    );
    _paint.color = const Color(0xFFFFFFFF);
  }

  void _glyph(Canvas c, int slot, double dx, double dy, Color color) {
    _glyphPaint.colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    c.drawImageRect(
      glyphs,
      Rect.fromLTWH(slot * _cell * dpr, 0, _cell * dpr, _cellH * dpr),
      Rect.fromLTWH(dx - _cell / 2, 6 - _base + dy, _cell, _cellH),
      _glyphPaint,
    );
  }

  /// One embossed letter centred at (x, y): w = how white it has become, s = scale.
  void _drawLetter(
    Canvas c,
    String ch,
    double x,
    double y,
    DymoRGB rgb,
    double w,
    double s,
  ) {
    if (w <= .01 || ch == ' ') return;
    final slot = _M.slotOf(ch);
    c
      ..save()
      ..translate(x, y)
      ..scale(.84 * s, s);
    _glyph(c, slot, .9, 1.1, dymoColor(tone(rgb, -.55), .7 * w));
    _glyph(c, slot, -.55, -.65, Color.fromRGBO(255, 255, 255, .75 * w));
    _glyph(c, slot, 0, 0, dymoColor(_M.mix(rgb, (.97, .95, .93), .88 * w)));
    c.restore();
  }

  static double stripLength(DymoLabelInputGeo g, int n) => 2 * 14 + n * g.pitch;

  /// The whole scene for a pose.
  void drawScene(Canvas canvas, DymoLabelInputPose pose) {
    final c = canvas;
    _paint
      ..color = const Color(0xFFFFFFFF)
      ..filterQuality = FilterQuality.medium;
    c.drawImageRect(wall, _src(wall), Rect.fromLTWH(0, 0, g.w, g.h), _paint);

    // Jars: the one on the shelf (labelled once the strip lands) and, during the swap, the next one.
    final jarSide = g.jarW + 60;
    final jarTop = g.shelfY - g.jarH - 30;
    final oldX = g.cx - pose.slide * g.swap;
    final newX = g.cx + (1 - pose.slide) * g.swap;
    if (pose.slide < 1) {
      c.drawImageRect(
        jar,
        _src(jar),
        Rect.fromLTWH(oldX - jarSide / 2, jarTop, jarSide, g.jarH + 50),
        _paint,
      );
    }
    if (pose.slide > 0) {
      c.drawImageRect(
        jar,
        _src(jar),
        Rect.fromLTWH(newX - jarSide / 2, jarTop, jarSide, g.jarH + 50),
        _paint,
      );
    }

    // The embosser.
    final bs = g.bodySide;
    c.drawImageRect(
      body,
      _src(body),
      Rect.fromLTWH(g.wheelX - bs / 2, g.wheelY - bs / 2, bs, bs),
      _paint,
    );
    // The trigger lever under the handle, pivoting at its left end.
    final tx = g.wheelX + g.wheelR * .45;
    final ty = g.wheelY + g.wheelR * .62;
    c
      ..save()
      ..translate(tx, ty)
      ..rotate(-7 * pose.trigger * math.pi / 180)
      ..translate(-tx, -ty);
    final lr = _rr(tx - 6, ty - 10, g.wheelR * 2.55, 22, 11);
    c.drawRRect(
      lr.shift(const Offset(1, 4)),
      _shadow
        ..color = dymoColor((.1, .06, .03), .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.drawRRect(lr, _paint..shader = triggerShader);
    _paint
      ..shader = null
      ..color = rgb(0xFFFFFF, .1);
    for (var k = 0; k < 7; k++) {
      c.drawRect(
        Rect.fromLTWH(tx + g.wheelR * 1.1 + k * 7, ty - 6, 2, 12),
        _paint,
      );
    }
    _paint.color = const Color(0xFFFFFFFF);
    c.restore();

    // Wheel, turned; its gloss and the head's index stay put.
    final ws = g.wheelSide;
    c
      ..save()
      ..translate(g.wheelX, g.wheelY)
      ..rotate(pose.wheel * math.pi / 180)
      ..drawImageRect(
        wheel,
        _src(wheel),
        Rect.fromLTWH(-ws / 2, -ws / 2, ws, ws),
        _paint,
      )
      ..restore();
    c.drawCircle(g.wheel, g.wheelR, _paint..shader = gloss);
    _paint.shader = null;
    final iy = g.wheelY - g.wheelR - 2;
    _index
      ..reset()
      ..moveTo(g.headX - 5, iy - 6)
      ..lineTo(g.headX + 5, iy - 6)
      ..lineTo(g.headX, iy + 1)
      ..close();
    c.drawPath(_index, _paint..color = dymoColor((.85, .2, .2)));
    _paint.color = const Color(0xFFFFFFFF);

    // Tape: blank lead, then the pressed letters; the newest sits under the head and pops as it is
    // struck, then the tape steps one pitch to the left.
    final half = g.pitch / 2;
    final leading = g.headX - pose.advance * g.pitch - half - pose.lead;
    if (_tapeKeyRGB != pose.tapeRGB) {
      _tapeKeyRGB = pose.tapeRGB;
      _tapeShader = _tapeGradient(g.tapeY, g.tapeH, pose.tapeRGB);
    }
    _drawTape(c, leading, g.headX + 70, g.tapeY, g.tapeH, _tapeShader!);
    for (var i = 0; i < pose.count; i++) {
      final x = g.headX - (pose.advance - i) * g.pitch;
      _drawLetter(
        c,
        pose.tape[i],
        x,
        g.tapeY,
        pose.tapeRGB,
        pose.whiten[i],
        1 + .12 * pose.pop[i],
      );
    }
    // Tape guide over the tape inside the machine, the punch head and the cutter.
    final guide = _rr(g.headX + 11, g.tapeY - 17, 92, 34, 9);
    c.drawRRect(
      guide.shift(const Offset(-1.5, 2.5)),
      _shadow
        ..color = dymoColor((.1, .06, .03), .28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    c.drawRRect(guide, _paint..shader = guideShader);
    final hy = g.tapeY - 19 + 3 * pose.trigger;
    c.drawRRect(_rr(g.headX - 9, hy, 18, 9, 2.5), _paint..shader = headShader);
    final px = g.headX - 30, py = g.tapeY - 24;
    c
      ..save()
      ..translate(px, py)
      ..rotate(-16 * pose.cutter * math.pi / 180)
      ..translate(-px, -py)
      ..drawRRect(_rr(g.headX - 46, g.tapeY - 30, 30, 9, 4.5), _paint)
      ..restore();
    _paint.shader = null;

    // The cut strip: from where it was cut, along an arc with a turn and a lift, onto the jar.
    if (pose.strip.isNotEmpty) _drawStrip(c, pose, half);
  }

  void _drawStrip(Canvas c, DymoLabelInputPose pose, double half) {
    final n = pose.strip.length;
    final len = stripLength(g, n);
    final sx = g.headX - half - 4 - len / 2;
    final sy = g.tapeY;
    final ex = g.labelX - pose.slide * g.swap;
    final ey = g.labelY;
    final f = pose.fly;
    final mx = (sx + ex) / 2;
    final my = math.min(sy, ey) - 120;
    final x = (1 - f) * (1 - f) * sx + 2 * f * (1 - f) * mx + f * f * ex;
    final y = (1 - f) * (1 - f) * sy + 2 * f * (1 - f) * my + f * f * ey;
    final lift = math.sin(math.pi * f);
    final rot = (-18 * lift - 2 * f) * math.pi / 180;
    final scale = 1 + .16 * lift;
    final body = _rr(-len / 2, -g.tapeH / 2, len, g.tapeH, 3);
    c
      ..save()
      ..translate(x + 4 + 16 * lift, y + 5 + 26 * lift)
      ..rotate(rot)
      ..drawRRect(
        body,
        _shadow
          ..color = dymoColor((.1, .06, .03), .25 - .1 * lift)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 + 8 * lift),
      )
      ..restore();
    c
      ..save()
      ..translate(x, y)
      ..rotate(rot)
      ..scale(scale * (1 + .05 * pose.squash), scale * (1 - .1 * pose.squash));
    final x0 = -len / 2;
    const lead = 14.0;
    if (_stripKeyRGB != pose.stripRGB) {
      _stripKeyRGB = pose.stripRGB;
      _stripShader = _tapeGradient(0, g.tapeH, pose.stripRGB);
    }
    _drawTape(c, x0, x0 + lead * 2 + n * g.pitch, 0, g.tapeH, _stripShader!);
    for (var i = 0; i < n; i++) {
      _drawLetter(
        c,
        pose.strip[i],
        x0 + lead + (i + .5) * g.pitch,
        0,
        pose.stripRGB,
        1,
        1,
      );
    }
    // On the jar the strip wraps round the glass: darker toward its ends.
    if (f > .9) {
      if (_stripKeyLen != len) {
        _stripKeyLen = len;
        _wrapShader = ui.Gradient.linear(
          Offset(-len / 2, 0),
          Offset(len / 2, 0),
          [rgb(0, .3), rgb(0, 0), rgb(0xFFFFFF, .08), rgb(0, .32)],
          const [0, .3, .55, 1],
        );
      }
      final a = (f - .9) / .1;
      c.drawRRect(
        _rr(-len / 2, -g.tapeH / 2, len, g.tapeH, 2.5),
        _paint
          ..shader = _wrapShader
          ..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0)),
      );
      _paint
        ..shader = null
        ..color = const Color(0xFFFFFFFF);
    }
    c.restore();
  }

  static Rect _src(ui.Image i) =>
      Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());
}
