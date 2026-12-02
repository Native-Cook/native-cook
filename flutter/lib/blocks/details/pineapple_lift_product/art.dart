import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PineappleLiftProductMotion;

const _dir = 'lib/blocks/details/pineapple_lift_product/assets';

/// Palette (PineappleLiftProductArt).
abstract final class PineappleColors {
  static const ink = 0x2A1803, ink2 = 0x3A2304, cream = 0xFFF4D6;
  static const skyTop = 0xFFCB2E,
      skyMid = 0xFFB506,
      skyLow = 0xF7A100,
      haze = 0xFFE27A;
  static const glowTint = 0xFFF1B8,
      juice = 0xFFE58A,
      juiceRim = 0xB86A00,
      shade = 0x7A4100,
      petal = 0xC8361E;
}

typedef _C = PineappleColors;

/// The bundled artwork and the grain tile.
abstract final class PineappleLiftResources {
  static ui.Image? top, bottom, flower, bottle, grain;
  static Future<void>? _loading;
  static bool get ready => grain != null;

  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/$name.webp');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  static Future<void> _load() async {
    top = await _image('pineapple-top');
    bottom = await _image('pineapple-bottom');
    flower = await _image('hibiscus');
    bottle = await _image('bottle');
    // A static, seeded 128 px grain tile.
    const n = 128;
    final bytes = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final v = (_M.hash(i * .731 + .5) * 255).toInt();
      bytes[i * 4] = bytes[i * 4 + 1] = bytes[i * 4 + 2] = v;
      bytes[i * 4 + 3] = 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: n,
      height: n,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    grain = (await codec.getNextFrame()).image;
    descriptor.dispose();
    codec.dispose();
  }
}

/// Layout in the 393 pt wide design space.
class PineappleLayout {
  PineappleLayout(this.height, this.top, this.bottom);
  final double height, top, bottom;

  double get ctaTop => height - bottom - 12 - 56;
  double get heroBase => ctaTop - 132;
  double get barY => top + 26;
  double get captionY => ctaTop - 106;
  double get titleY => ctaTop - 76;
  double get descY => ctaTop - 38;

  /// Centre of the bottom half's cut face.
  Offset get face => Offset(
    196.5,
    heroBase -
        PineappleArt.bottomSize.height * PineappleArt.pine +
        PineappleArt.bottomFace.dy * PineappleArt.pine,
  );
  double get rx => PineappleArt.faceRx * PineappleArt.pine;
  double get ry => PineappleArt.faceRy * PineappleArt.pine;

  bool same(PineappleLayout o) =>
      o.height == height && o.top == top && o.bottom == bottom;
}

class _Flower {
  const _Flower(
    this.x,
    this.y,
    this.fromTop,
    this.size,
    this.rot,
    this.dx,
    this.dy,
    this.drot,
    this.phase,
  );
  final double x, y, size, rot, dx, dy, drot, phase;
  final bool fromTop;
}

/// Drawing of the scene (PineappleLiftProductArt).
class PineappleArt {
  static const pine = .345; // pt per px of the pineapple halves
  static const topSize = Size(632, 837);
  static const topPivot = Offset(229.6, 748);
  static const topTilt = 16.7 * math.pi / 180;
  static const bottomSize = Size(488, 366);
  static const bottomFace = Offset(242.4, 66);
  static const faceRx = 218.0, faceRy = 53.0;
  static const bottleSize = Size(276, 716);
  static const bottleH = 200.0;
  static const bottleScale = bottleH / 716;
  static const flowerSize = Size(400, 392);

  static const _flowers = [
    _Flower(64, 150, true, 128, -18, -16, -26, 14, 0),
    _Flower(8, -190, false, 104, 28, -18, -14, -12, 2.1),
    _Flower(388, -150, false, 112, -36, 20, -24, 16, 4.2),
  ];

  ui.Image? _label;

  void drop() {
    _label?.dispose();
    _label = null;
  }

  void dispose() => drop();

  /// The bottle with its label printed once (3x), so a frame draws one bitmap.
  ui.Image? _labelled() {
    final cached = _label;
    if (cached != null) return cached;
    final bottle = PineappleLiftResources.bottle;
    if (bottle == null) return null;
    const w = 276 * bottleScale, h = bottleH;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(3);
    _draw(
      c,
      bottle,
      const Rect.fromLTWH(0, 0, w, h),
      Paint()..filterQuality = FilterQuality.high,
    );
    const cx = w / 2;
    void line(
      String text,
      TextStyle style,
      double cy,
      double alpha, [
      double kern = 0,
    ]) {
      final p = TextPainter(
        text: TextSpan(
          text: text,
          style: style.copyWith(
            color: rgb(_C.ink2, alpha),
            letterSpacing: kern,
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      // Centre the ink, not the trailing kern.
      p.paint(c, Offset(cx - (p.width - kern) / 2, cy - p.height / 2));
      p.dispose();
    }

    line(
      'ISLA BLOOM',
      const TextStyle(
        fontFamily: 'CupertinoSystemText',
        fontSize: 5.5,
        fontWeight: FontWeight.w600,
      ),
      88,
      .9,
      1.3,
    );
    c.drawLine(
      const Offset(cx - 12, 94.5),
      const Offset(cx + 12, 94.5),
      Paint()
        ..color = rgb(_C.ink2, .5)
        ..strokeWidth = .5,
    );
    const georgia = TextStyle(
      fontFamily: 'Georgia',
      fontFamilyFallback: ['Times New Roman', 'serif'],
    );
    line(
      'PINEAPPLE',
      georgia.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700),
      108,
      1,
      .4,
    );
    line(
      'body oil',
      georgia.copyWith(fontSize: 9, fontStyle: FontStyle.italic),
      121,
      1,
    );
    final petal = Paint()..color = rgb(_C.petal, .9);
    for (var i = 0; i < 5; i++) {
      final a = i / 5 * 2 * math.pi - math.pi / 2;
      c.drawCircle(
        Offset(cx + math.cos(a) * 2.6, 136 + math.sin(a) * 2.6),
        2.2,
        petal,
      );
    }
    c.drawCircle(const Offset(cx, 136), 1, Paint()..color = rgb(0xF2C230));
    line(
      '100 ml  ·  3.4 fl oz',
      const TextStyle(
        fontFamily: 'CupertinoSystemText',
        fontSize: 5,
        fontWeight: FontWeight.w500,
      ),
      152,
      .75,
      .3,
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync((w * 3).round(), (h * 3).round());
    picture.dispose();
    return _label = image;
  }

  static void _draw(Canvas c, ui.Image image, Rect dst, Paint paint) =>
      c.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        dst,
        paint,
      );

  static (double, double, double) topPose(
    PineappleLayout l,
    double o,
    double squash,
  ) {
    final f = l.face;
    return (f.dx + 76 * o, f.dy + 34 - 226 * o + squash, -topTilt * (1 - o));
  }

  static (double, double, double, double) bottlePose(
    PineappleLayout l,
    double r,
    double ambient,
  ) {
    final f = l.face;
    final hover = _M.clamp(r);
    final wave = 2 * math.pi * 3 * ambient / _M.loop;
    final y = f.dy + 135 - 243 * r + 4 * math.sin(wave) * hover;
    final angle = (-9 * r + 1.5 * math.sin(wave + 1.3) * hover) * math.pi / 180;
    return (196.5 - 10.5 * r, y, angle, .92 + .08 * hover);
  }

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _layer = Paint();
  final _clip = Path();

  void _softEllipse(
    Canvas c,
    double x,
    double y,
    double rx,
    double ry,
    int hex,
    double alpha,
  ) {
    c.save();
    c.translate(x, y);
    c.scale(1, ry / rx);
    _fill.shader = ui.Gradient.radial(
      Offset.zero,
      rx,
      [rgb(hex, alpha), rgb(hex, alpha * .45), rgb(hex, 0)],
      const [0, .5, 1],
    );
    c.drawCircle(Offset.zero, rx, _fill);
    _fill.shader = null;
    c.restore();
  }

  /// Everything above the bottom half's front rim: what comes out of the fruit is drawn there.
  Path _rimClip(PineappleLayout l, double sink) {
    final f = l.face;
    _clip
      ..reset()
      ..moveTo(-60, -2000)
      ..lineTo(453, -2000)
      ..lineTo(453, f.dy);
    const n = 36;
    for (var i = 0; i <= n; i++) {
      final a = i / n * math.pi;
      _clip.lineTo(
        f.dx + math.cos(a) * l.rx * .98,
        f.dy + math.sin(a) * (l.ry + sink),
      );
    }
    _clip
      ..lineTo(-60, f.dy)
      ..close();
    return _clip;
  }

  void drawBackground(Canvas c, PineappleLayout l) {
    final full = Rect.fromLTWH(0, 0, 393, l.height);
    _fill.shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, l.height),
      [rgb(_C.skyTop), rgb(_C.skyMid), rgb(_C.skyLow)],
      const [0, .6, 1],
    );
    c.drawRect(full, _fill);
    final f = l.face;
    _fill.shader = ui.Gradient.radial(Offset(f.dx, f.dy - 70), 280, [
      rgb(_C.haze, .55),
      rgb(_C.haze, 0),
    ]);
    c.drawRect(full, _fill);
    final grain = PineappleLiftResources.grain;
    if (grain != null) {
      _fill
        ..shader = ImageShader(
          grain,
          TileMode.repeated,
          TileMode.repeated,
          Float64List.fromList([
            .5,
            0,
            0,
            0,
            0,
            .5,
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
          ]),
          filterQuality: FilterQuality.none,
        )
        ..color = const Color.fromRGBO(255, 255, 255, .045)
        ..blendMode = BlendMode.overlay;
      c.drawRect(full, _fill);
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..blendMode = BlendMode.srcOver;
    }
    _fill.shader = null;
  }

  void drawFlowers(Canvas c, PineappleLayout l, double drift, double ambient) {
    final image = PineappleLiftResources.flower;
    if (image == null) return;
    for (final fl in _flowers) {
      final a = 2 * math.pi * ambient / _M.loop + fl.phase;
      final x = fl.x + fl.dx * drift + 3 * math.sin(a);
      final y =
          (fl.fromTop ? l.top : l.heroBase) +
          fl.y +
          fl.dy * drift +
          2.5 * math.cos(a);
      final rot =
          (fl.rot + fl.drot * drift + 3 * math.sin(a + .7)) * math.pi / 180;
      c.save();
      c.translate(x, y);
      c.rotate(rot);
      final h = fl.size * flowerSize.height / flowerSize.width;
      _draw(c, image, Rect.fromLTWH(-fl.size / 2, -h / 2, fl.size, h), _image);
      c.restore();
    }
  }

  void drawHero(
    Canvas c,
    PineappleLayout l,
    PineappleLiftFrame fr,
    double ambient,
  ) {
    final f = l.face;
    const p = pine;
    _softEllipse(c, 196.5, l.heroBase - 2, 96, 13, _C.shade, .38);

    final (bx0, by0, bAngle, bScale) = bottlePose(l, fr.rise, ambient);
    if (fr.glow > .001) {
      _fill.shader = ui.Gradient.radial(Offset(bx0, by0), 170, [
        rgb(_C.glowTint, .6 * fr.glow),
        rgb(_C.glowTint, 0),
      ]);
      c.drawCircle(Offset(bx0, by0), 170, _fill);
      _fill.shader = null;
    }

    final bottom = PineappleLiftResources.bottom;
    if (bottom != null) {
      final bx = f.dx - bottomFace.dx * p,
          by = l.heroBase - bottomSize.height * p;
      _draw(
        c,
        bottom,
        Rect.fromLTWH(bx, by, bottomSize.width * p, bottomSize.height * p),
        _image,
      );
    }

    final hover = _M.clamp(fr.rise);
    if (hover > .001) {
      c.save();
      c.clipPath(
        Path()..addOval(
          Rect.fromCenter(center: f, width: 2 * l.rx, height: 2 * l.ry),
        ),
      );
      _softEllipse(
        c,
        f.dx - 10,
        f.dy + 1.5,
        38 - 7 * hover,
        8,
        _C.shade,
        .34 * hover,
      );
      c.restore();
    }

    final bottle = _labelled();
    if (fr.rise > -.2 && bottle != null) {
      c.save();
      c.clipPath(_rimClip(l, -2));
      c.translate(bx0, by0);
      c.rotate(bAngle);
      c.scale(bScale);
      const w = 276 * bottleScale;
      const rect = Rect.fromLTWH(-w / 2, -bottleH / 2, w, bottleH);
      if (fr.sheen >= 0) {
        c.saveLayer(rect.inflate(2), _layer);
        _draw(c, bottle, rect, _image);
        _drawSheen(c, rect, fr.sheen);
        c.restore();
      } else {
        _draw(c, bottle, rect, _image);
      }
      c.restore();
    }

    final top = PineappleLiftResources.top;
    if (top != null) {
      final (tx, ty, ta) = topPose(l, fr.open, fr.squash);
      c.save();
      c.clipPath(_rimClip(l, 1));
      c.translate(tx, ty);
      c.rotate(ta);
      c.scale(p);
      _draw(
        c,
        top,
        Rect.fromLTWH(
          -topPivot.dx,
          -topPivot.dy,
          topSize.width,
          topSize.height,
        ),
        _image,
      );
      c.restore();
    }
  }

  /// A soft diagonal band of light crossing the glass from left to right.
  void _drawSheen(Canvas c, Rect rect, double progress) {
    final alpha = .55 * math.sin(math.pi * progress);
    final x = rect.left - 50 + (rect.width + 100) * progress;
    final band = Path()
      ..moveTo(x - 14, rect.bottom)
      ..lineTo(x + 10, rect.bottom)
      ..lineTo(x + 50, rect.top)
      ..lineTo(x + 26, rect.top)
      ..close();
    _fill
      ..shader = ui.Gradient.linear(
        Offset(x - 14, rect.center.dy),
        Offset(x + 50, rect.center.dy),
        [rgb(0xFFFFFF, 0), rgb(0xFFFFFF, alpha), rgb(0xFFFFFF, 0)],
        const [0, .5, 1],
      )
      ..blendMode = BlendMode.srcATop;
    c.drawPath(band, _fill);
    _fill
      ..shader = null
      ..blendMode = BlendMode.srcOver;
  }

  void drawDrops(Canvas c, PineappleLayout l, PineappleLiftFrame fr) {
    final f = l.face;
    final rx = l.rx, ry = l.ry;
    for (var bi = 0; bi < fr.bursts; bi++) {
      final age = fr.burstAge[bi], strength = fr.burstStrength[bi];
      // A bright ring flashes off the rim as the burst leaves it.
      if (age < .35) {
        final e = _M.easeOutCubic(age / .35);
        final s = 1 + .7 * e;
        _stroke
          ..color = rgb(0xFFF6C8, .6 * (1 - e) * strength)
          ..strokeWidth = 2.5;
        c.drawOval(
          Rect.fromCenter(center: f, width: 2 * rx * s, height: 2 * ry * s),
          _stroke,
        );
      }
      const total = _M.dropCount + _M.globCount;
      for (var i = 0; i < total; i++) {
        final fi = i.toDouble();
        final glob = i >= _M.dropCount;
        final h1 = _M.hash(fi * 1.37 + .11), h2 = _M.hash(fi * 2.71 + .37);
        final h3 = _M.hash(fi * .93 + .53), h4 = _M.hash(fi * 3.17 + .71);
        final h5 = _M.hash(fi * 1.91 + .29);
        final life =
            (glob ? 1.25 + .35 * h5 : .95 + .6 * h5) *
            (strength < .7 ? .72 : 1);
        if (age > life) continue;
        final n = (glob ? _M.globCount : _M.dropCount).toDouble();
        final k = glob ? fi - _M.dropCount : fi;
        final th = 2 * math.pi * (k + .6 * h1) / n + (glob ? .4 : 0);
        final sx = math.cos(th) * rx * .92, sy = math.sin(th) * ry * .92;
        final speed = strength * (glob ? .62 : 1);
        final vx = math.cos(th) * (70 + 190 * h2) * speed;
        final vy0 = -(250 + 330 * h3) * speed * (.8 + .2 * math.cos(th).abs());
        final x = sx + vx * age;
        final y = sy + vy0 * age + .5 * _M.gravity * age * age;
        final vy = vy0 + _M.gravity * age;
        final r =
            (glob ? 5.5 + 3.5 * h4 : 2.0 + 3.8 * h4 * h4) *
            (.75 + .25 * strength);
        final alpha = math.min(1, age / .05) * (1 - math.pow(age / life, 3));
        if (alpha <= .01) continue;
        final stretch = 1 + math.min(math.sqrt(vx * vx + vy * vy) / 900, 1.2);
        final len = r * stretch, wid = r / math.sqrt(stretch);
        c.save();
        c.translate(f.dx + x, f.dy + y);
        c.rotate(math.atan2(vy, vx));
        final shape = Rect.fromLTRB(-len, -wid, len, wid);
        _fill.color = rgb(_C.juice, .88 * alpha);
        c.drawOval(shape, _fill);
        _stroke
          ..color = rgb(_C.juiceRim, .7 * alpha)
          ..strokeWidth = 1;
        c.drawOval(shape, _stroke);
        c.restore();
        _fill.color = rgb(0xFFFDF0, .9 * alpha);
        c.drawCircle(
          Offset(f.dx + x - .28 * r, f.dy + y - .3 * r),
          .38 * r,
          _fill,
        );
      }
    }
    _fill.color = const Color(0xFFFFFFFF);
  }

  void drawBag(Canvas c, Offset o) {
    _fill.color = rgb(_C.ink2, .1);
    c.drawCircle(o, 20, _fill);
    _stroke
      ..color = rgb(_C.ink2)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(o.dx - 7.5, o.dy - 3.5, 15, 12.5),
        const Radius.circular(2.5),
      ),
      _stroke,
    );
    c.drawPath(
      Path()
        ..moveTo(o.dx - 4, o.dy - 3.5)
        ..cubicTo(
          o.dx - 4,
          o.dy - 10,
          o.dx + 4,
          o.dy - 10,
          o.dx + 4,
          o.dy - 3.5,
        ),
      _stroke,
    );
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    _fill.color = rgb(_C.ink);
    c.drawCircle(Offset(o.dx + 14, o.dy - 8), 8, _fill);
    _fill.color = const Color(0xFFFFFFFF);
  }
}
