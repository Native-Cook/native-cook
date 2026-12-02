import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CheeseDripMotion;

/// The photo and the grain tile (Swift's `CheeseDripBurgerArt.burger` / `.grain`).
abstract final class CheeseDripBurgerResources {
  static ui.Image? burger, grain;
  static Future<void>? _loading;
  static bool get ready => burger != null && grain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data = await rootBundle.load(
      'lib/blocks/splash/cheese_drip_burger/assets/burger.webp',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    burger = (await codec.getNextFrame()).image;
    codec.dispose();

    // A static 128 px grain tile (seeded), drawn tiled at 5 %.
    const n = 128;
    final bytes = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final v = (_M.hash(i * .731 + .5) * 255).toInt();
      bytes[i * 4] = v;
      bytes[i * 4 + 1] = v;
      bytes[i * 4 + 2] = v;
      bytes[i * 4 + 3] = 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: n,
      height: n,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final grainCodec = await descriptor.instantiateCodec();
    grain = (await grainCodec.getNextFrame()).image;
    grainCodec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

abstract final class CheeseArt {
  // MARK: palette

  static const red = 0xAF0002;
  static const redGlow = 0xC70D08;
  static const redDeep = 0x6E0002;
  static const rowFaint = 0xBC0805;
  static const yellow = 0xF9C93C;
  static const cream = 0xFFF2D6;
  static const sand = 0xFFE9C2;
  static const rim = 0xC86A04;
  static const shade = 0xD9730A;
  static const shadow = 0x3B1200;
  static const gloss = 0xFFFBEA;

  static const anton = 'CheeseDripBurgerAntonRegular';

  /// Baseline below a line's centre, in em: Anton's (ascent − descent) / 2, like a SwiftUI Text frame.
  static const antonMid = .42359;

  static const wordSize = 128.0;
  static const rowSize = 150.0;
  static const rowPitch = 133.0;
  static const imageDraw = 350.0;
  static const burgerScale = imageDraw / _M.imageSize;
  static const center = 196.5;
}

/// Design-point layout, 393 wide (Swift's `CheeseDripBurgerArt.Layout`).
class CheeseLayout {
  CheeseLayout(this.width, this.height, this.top, this.bottom)
    : brandY = top + 22,
      topWordY = top + 101,
      productY = height - math.max(bottom, 16) - 20 {
    labelY = productY - 40;
    bottomWordY = labelY - 76;
    burgerCY = (topWordY + bottomWordY) / 2 + 6;
  }

  final double width, height, top, bottom;
  final double brandY, topWordY, productY;
  late final double labelY, bottomWordY, burgerCY;

  Offset get imageOrigin => Offset(
    CheeseArt.center - CheeseArt.imageDraw / 2,
    burgerCY - CheeseArt.imageDraw / 2,
  );

  /// The bottom of the bun, where the squash pivots and the floor shadow sits.
  double get baseY => imageOrigin.dy + _M.puddleY * CheeseArt.burgerScale;

  bool same(CheeseLayout o) =>
      o.width == width &&
      o.height == height &&
      o.top == top &&
      o.bottom == bottom;
}

/// Paints the poster; everything per frame reuses the same paints and paths.
class CheesePainterKit {
  // MARK: static layers

  /// Background (red, glows, grain) and the faint word rows, recorded once per layout.
  ui.Picture recordBack(CheeseLayout l) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final rect = Rect.fromLTWH(0, 0, l.width, l.height);
    c.drawRect(rect, Paint()..color = rgb(CheeseArt.red));
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(CheeseArt.center, l.burgerCY),
          330,
          [rgb(CheeseArt.redGlow), rgb(CheeseArt.redGlow, 0)],
        ),
    );
    c.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(CheeseArt.center, l.height * .48),
          math.max(l.height * .62, 420),
          [rgb(CheeseArt.redDeep, 0), rgb(CheeseArt.redDeep, .6)],
          [.55, 1],
        ),
    );
    final grain = CheeseDripBurgerResources.grain;
    if (grain != null) {
      c.drawRect(
        rect,
        Paint()
          ..shader = ImageShader(
            grain,
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.identity().storage,
            filterQuality: FilterQuality.none,
          )
          ..color = const Color(0x0D000000)
          ..blendMode = BlendMode.overlay,
      );
    }
    final faint = textPainter(
      'MELTY',
      typeStyle(
        CheeseArt.rowSize,
        rgb(CheeseArt.rowFaint),
        family: CheeseArt.anton,
      ),
    );
    for (var i = 0; i < _M.rows; i++) {
      final cy = l.burgerCY + (i - 1) * CheeseArt.rowPitch;
      paintBaseline(
        c,
        faint,
        CheeseArt.center,
        cy + CheeseArt.antonMid * CheeseArt.rowSize,
        anchor: .5,
      );
    }
    return recorder.endRecording();
  }

  /// The copy over everything (Swift's `texts`), recorded once per layout.
  ui.Picture recordCopy(CheeseLayout l) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final sand = rgb(CheeseArt.sand);

    // Brand: the mark and COPPER BUN in an HStack (spacing 8), centred at brandY.
    final brand = textPainter(
      'COPPER BUN',
      typeStyle(15, sand, kerning: 2.4, family: CheeseArt.anton),
    );
    final left = CheeseArt.center - (22 + 8 + brand.width) / 2;
    c
      ..save()
      ..translate(left, l.brandY - 7.5);
    drawMark(c, sand);
    c.restore();
    paintBaseline(c, brand, left + 30, l.brandY + CheeseArt.antonMid * 15);

    final word = textPainter(
      'MELTY',
      typeStyle(
        CheeseArt.wordSize,
        rgb(CheeseArt.cream),
        family: CheeseArt.anton,
      ),
    );
    for (final y in [l.topWordY, l.bottomWordY]) {
      paintBaseline(
        c,
        word,
        CheeseArt.center,
        y + CheeseArt.antonMid * CheeseArt.wordSize,
        anchor: .5,
      );
    }

    final label = textPainter(
      'BURGER',
      typeStyle(22, sand, kerning: 9, family: CheeseArt.anton),
    );
    paintBaseline(
      c,
      label,
      CheeseArt.center + 4.5,
      l.labelY + CheeseArt.antonMid * 22,
      anchor: .5,
    );

    final product = textPainter(
      'Double Melt  ·  2 patties, 2 slices  ·  \$8.90',
      typeStyle(14, rgb(CheeseArt.sand, .85), weight: FontWeight.w600),
    );
    product.paint(
      c,
      Offset(
        CheeseArt.center - product.width / 2,
        l.productY - product.height / 2,
      ),
    );
    return recorder.endRecording();
  }

  // MARK: per frame

  /// The yellow rows that slide in when lit.
  void drawLitRows(
    Canvas c,
    CheeseLayout l,
    List<double> lit,
    List<double> slide,
  ) {
    for (var i = 0; i < _M.rows; i++) {
      if (lit[i] <= .002) continue;
      final painter = textPainter(
        'MELTY',
        typeStyle(
          CheeseArt.rowSize,
          rgb(CheeseArt.yellow, (lit[i] * 100).round() / 100),
          family: CheeseArt.anton,
        ),
      );
      final cy = l.burgerCY + (i - 1) * CheeseArt.rowPitch;
      paintBaseline(
        c,
        painter,
        CheeseArt.center + slide[i],
        cy + CheeseArt.antonMid * CheeseArt.rowSize,
        anchor: .5,
      );
    }
  }

  final _shadowFloor = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1, [
      rgb(0x3A0000, .9),
      rgb(0x3A0000, 0),
    ]);

  /// A soft floor shadow under the bun; it shrinks and fades as the burger lifts.
  void drawFloorShadow(Canvas c, CheeseLayout l, double lift) {
    final f = _M.clamp(1 - lift / 420);
    if (f <= 0) return;
    final w = 300 * (.55 + .45 * f);
    _shadowFloor.color = Color.fromRGBO(0, 0, 0, .55 * f);
    c
      ..save()
      ..translate(CheeseArt.center, l.baseY + 8)
      ..scale(w / 2, .16 * w / 2)
      ..drawOval(const Rect.fromLTRB(-1, -1, 1, 1), _shadowFloor)
      ..restore();
  }

  // MARK: steam

  final _wisps = [Path(), Path(), Path()];
  final _wispPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
    ..shader = ui.Gradient.linear(
      const Offset(0, 34),
      const Offset(0, -86),
      [
        const Color(0x00FFFFFF),
        const Color(0xFFFFFFFF),
        const Color(0x00FFFFFF),
      ],
      [0, .35, 1],
    );

  /// Three soft wisps rising from the bun (burger space), periodic in the loop.
  void drawSteam(Canvas c, double ambient, double strength) {
    for (var i = 0; i < 3; i++) {
      final x0 = 140.0 + i * 46;
      final k = (i + 1).toDouble();
      final phase = 2 * math.pi * k * ambient / _M.loop;
      final p = _wisps[i]..reset();
      for (var j = 0; j <= 22; j++) {
        final s = j / 22;
        final y = 34 - s * 120;
        final x = x0 + (4 + 10 * s) * math.sin(s * 5.2 - phase + i * 1.9);
        if (j == 0) {
          p.moveTo(x, y);
        } else {
          p.lineTo(x, y);
        }
      }
      final breathe =
          .6 + .4 * math.sin(2 * math.pi * ambient / _M.loop * 2 + i * 2.1);
      _wispPaint
        ..color = Color.fromRGBO(0, 0, 0, _M.clamp(.22 * breathe * strength))
        ..strokeWidth = 11 - i * 1.5;
      c.drawPath(p, _wispPaint);
    }
  }

  // MARK: cheese

  static double bumpAt(CheeseFrame f, int layer, double x) {
    var s = 0.0;
    for (var i = 0; i < f.bumpCount; i++) {
      final b = f.bumps[i];
      if (b.layer != layer) continue;
      final d = (x - b.x) / 14;
      s += b.amp * math.exp(-d * d);
    }
    return s;
  }

  /// Band thickness below the slice edge at x.
  static double bandThick(int li, double x, CheeseFrame f) {
    final layer = _M.layers[li];
    final u = ((x - layer.cx) / layer.half).abs();
    final taper = .3 + .7 * math.sqrt(_M.clamp((1 - u) * 10));
    final wave =
        1.6 * math.sin(x * .11 + li * 1.7) + 1.0 * math.sin(x * .27 + li);
    return (layer.band * (1 + .45 * f.melt) + wave) * taper + bumpAt(f, li, x);
  }

  /// The drape: from just above the slice edge (it covers the hard edge of the photo) down.
  static void addBand(Path p, int li, CheeseFrame f) {
    final layer = _M.layers[li];
    final x0 = layer.cx - layer.half, x1 = layer.cx + layer.half;
    const steps = 48;
    p.moveTo(x0, layer.edge(x0) - 6);
    for (var s = 1; s <= steps; s++) {
      final x = x0 + (x1 - x0) * s / steps;
      p.lineTo(x, layer.edge(x) - 6);
    }
    for (var s = steps; s >= 0; s--) {
      final x = x0 + (x1 - x0) * s / steps;
      p.lineTo(x, layer.edge(x) + bandThick(li, x, f));
    }
    p.close();
  }

  /// One drip: a filleted skirt into the band, a column that narrows to a neck, a round bulb.
  /// Every subpath of the goo runs clockwise on screen, so the nonzero fill unites them.
  static void addDrip(Path p, _DripGeometry g) {
    final x = g.x, hw = g.w / 2, hn = g.wn / 2, r = g.r, yb = g.yb;
    final yn = g.yn, y1 = g.y1, top = g.top, fr = g.fillet;
    p
      ..moveTo(x + hw + fr, top)
      ..cubicTo(x + hw + fr * .35, top, x + hw, top + fr * .4, x + hw, y1)
      ..cubicTo(
        x + hw,
        _M.lerp(y1, yn, .5),
        x + hn,
        _M.lerp(y1, yn, .55),
        x + hn,
        yn,
      )
      ..cubicTo(x + hn, yn + r * .22, x + r, yb - r * .5, x + r, yb)
      ..cubicTo(x + r, yb + r * .552, x + r * .552, yb + r, x, yb + r)
      ..cubicTo(x - r * .552, yb + r, x - r, yb + r * .552, x - r, yb)
      ..cubicTo(x - r, yb - r * .5, x - hn, yn + r * .22, x - hn, yn)
      ..cubicTo(
        x - hn,
        _M.lerp(y1, yn, .55),
        x - hw,
        _M.lerp(y1, yn, .5),
        x - hw,
        y1,
      )
      ..cubicTo(x - hw, top + fr * .4, x - hw - fr * .35, top, x - hw - fr, top)
      ..close();
  }

  /// An ellipse drawn clockwise on screen (see [addDrip]).
  static void addBlob(Path p, double x, double y, double rx, double ry) {
    const k = .552;
    p
      ..moveTo(x, y - ry)
      ..cubicTo(x + rx * k, y - ry, x + rx, y - ry * k, x + rx, y)
      ..cubicTo(x + rx, y + ry * k, x + rx * k, y + ry, x, y + ry)
      ..cubicTo(x - rx * k, y + ry, x - rx, y + ry * k, x - rx, y)
      ..cubicTo(x - rx, y - ry * k, x - rx * k, y - ry, x, y - ry)
      ..close();
  }

  static double puddleHalfWidth(CheeseFrame f) =>
      4 + 94 * f.melt + bumpAt(f, 2, _M.puddleCX) * 2;

  /// The pool at the base: a low, lumpy blob that spreads with the melt and swells where drops land.
  static void addPuddle(Path p, CheeseFrame f) {
    final hw = puddleHalfWidth(f);
    final h = 1.5 + 8.5 * f.melt;
    const steps = 40;
    double lump(double x) {
      final a = (x - (_M.puddleCX - hw * .45)) / 16;
      final b = (x - (_M.puddleCX + hw * .4)) / 20;
      return 2.4 * math.exp(-a * a) + 1.8 * math.exp(-b * b);
    }

    for (var s = 0; s <= steps; s++) {
      final q = s / steps;
      final x = _M.puddleCX - hw + 2 * hw * q;
      final e = math.sqrt(math.max(0, 1 - math.pow(2 * q - 1, 2)));
      final y =
          _M.puddleY -
          (h * math.pow(e, .7) + lump(x) * e + bumpAt(f, 2, x) * e);
      if (s == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    for (var s = steps; s >= 0; s--) {
      final q = s / steps;
      final x = _M.puddleCX - hw + 2 * hw * q;
      final e = math.sqrt(math.max(0, 1 - math.pow(2 * q - 1, 2)));
      p.lineTo(x, _M.puddleY + h * .75 * math.pow(e, .8));
    }
    p.close();
  }

  final _goo = Path();
  final _line = Path();
  final _geos = [
    for (final l in _M.layers) [for (final _ in l.drips) _DripGeometry()],
  ];
  final _gooShadow = Paint()
    ..color = rgb(CheeseArt.shadow, .45)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
  final _rimPaint = Paint()..color = rgb(CheeseArt.rim);
  final _bodies = [
    for (final l in _M.layers)
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, l.y - 6),
          Offset(0, l.y + 110),
          [rgb(0xF0A010), rgb(0xFFB71A), rgb(0xFFCB30), rgb(0xFFDA5C)],
          [0, .22, .6, 1],
        ),
  ];
  final _shadePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = rgb(CheeseArt.shade, .38)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4);
  final _crescentLayer = Paint()
    ..imageFilter = ui.ImageFilter.blur(sigmaX: .7, sigmaY: .7);
  final _glossFill = Paint()..color = rgb(CheeseArt.gloss, .7);
  final _cut = Paint()..blendMode = BlendMode.dstOut;
  final _glossStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6);
  final _glossDot = Paint()
    ..color = rgb(CheeseArt.gloss, .9)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6);

  /// Draws both slices, lower first so the upper one runs over it. [c] is in burger space.
  /// One path per slice, always filled (never stroked), so overlapping parts read as one goo.
  void drawCheese(Canvas c, CheeseFrame f) {
    for (var li = 0; li < _M.layers.length; li++) {
      final layer = _M.layers[li];
      final goo = _goo..reset();
      addBand(goo, li, f);
      final shapes = f.drips[li];
      final geos = _geos[li];
      for (var di = 0; di < shapes.length; di++) {
        final d = shapes[di];
        final g = geos[di]..set(d, layer.edge(d.x) + bandThick(li, d.x, f));
        addDrip(goo, g);
      }
      if (li == 0) {
        if (f.melt > .02) addPuddle(goo, f);
        for (var i = 0; i < f.dropCount; i++) {
          final d = f.drops[i];
          addBlob(goo, d.x, d.y, d.rx, d.ry);
        }
      }

      // Soft shadow on the patty below.
      c
        ..save()
        ..translate(2, 4)
        ..drawPath(goo, _gooShadow)
        ..restore();
      // The rim colour, then the body nudged up-left over it: a darker lower-right edge.
      c.drawPath(goo, _rimPaint);
      c
        ..save()
        ..clipPath(goo)
        ..save()
        ..translate(-1.1, -1.7)
        ..drawPath(goo, _bodies[li])
        ..restore();
      // Each drip is rounder on its right side.
      for (final g in geos) {
        if (g.yb + g.r <= g.top + 10) continue;
        _line
          ..reset()
          ..moveTo(g.x + g.w * .36, g.y1)
          ..lineTo(g.x + g.wn * .32, g.yn)
          ..lineTo(g.x + g.r * .6, g.yb + g.r * .25);
        c.drawPath(_line, _shadePaint..strokeWidth = math.max(2, g.w * .26));
      }
      // A thin light crescent on every upper-left edge.
      c
        ..saveLayer(goo.getBounds().inflate(4), _crescentLayer)
        ..drawPath(goo, _glossFill)
        ..translate(1.2, 1.8)
        ..drawPath(goo, _cut)
        ..restore()
        ..restore();
      _drawGloss(c, li, geos, f);
    }
  }

  void _drawGloss(Canvas c, int li, List<_DripGeometry> geos, CheeseFrame f) {
    for (final g in geos) {
      final len = g.yb - g.y1;
      if (len > 8) {
        _line
          ..reset()
          ..moveTo(g.x - g.w * .22, g.y1 + 1)
          ..quadraticBezierTo(
            g.x - g.wn * .28,
            g.yn,
            g.x - g.r * .5,
            g.yb - g.r * .45,
          );
        c.drawPath(
          _line,
          _glossStroke
            ..color = rgb(CheeseArt.gloss, .62)
            ..strokeWidth = math.max(1.2, g.w * .1),
        );
      }
      final gw = g.r * .4, gh = g.r * .55;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(g.x - g.r * .48, g.yb - g.r * .34),
          width: gw,
          height: gh,
        ),
        _glossDot,
      );
    }
    if (li != 0) return;
    for (var i = 0; i < f.dropCount; i++) {
      final d = f.drops[i];
      if (d.rx <= 1) continue;
      c.drawOval(
        Rect.fromCenter(
          center: Offset(d.x - d.rx * .46, d.y - d.ry * .38),
          width: d.rx * .42,
          height: d.ry * .5,
        ),
        _glossDot,
      );
    }
    if (f.melt > .15) {
      final hw = puddleHalfWidth(f);
      final m = f.melt;
      _line
        ..reset()
        ..moveTo(_M.puddleCX - hw * .7, _M.puddleY - 2 - 2 * m)
        ..quadraticBezierTo(
          _M.puddleCX - hw * .4,
          _M.puddleY - 6 - 4 * m,
          _M.puddleCX - hw * .05,
          _M.puddleY - 3.5 - 3 * m,
        );
      c.drawPath(
        _line,
        _glossStroke
          ..color = rgb(CheeseArt.gloss, .6)
          ..strokeWidth = 1.8,
      );
    }
  }

  // MARK: brand mark

  /// A tiny burger glyph: bun dome, patty, bun base (22 × 15).
  static void drawMark(Canvas c, Color tint) {
    final paint = Paint()..color = tint;
    c
      ..drawPath(
        Path()
          ..moveTo(1, 7)
          ..cubicTo(1, -1.5, 21, -1.5, 21, 7)
          ..close(),
        paint,
      )
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(0, 8.4, 22, 2.6),
          const Radius.circular(1.3),
        ),
        paint,
      )
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(1.5, 12, 19, 3),
          const Radius.circular(1.5),
        ),
        paint,
      );
    final seed = Paint()..color = rgb(CheeseArt.red);
    for (final (x, y) in const [(7.0, 3.6), (11.0, 2.4), (15.0, 3.6)]) {
      c.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: 1.8, height: 1.2),
        seed,
      );
    }
  }
}

class _DripGeometry {
  double x = 0, w = 0, wn = 0, r = 0, yb = 0, yn = 0, y1 = 0, top = 0;
  double fillet = 0;

  void set(DripShape d, double bandBottom) {
    x = d.x;
    w = d.w;
    wn = _M.lerp(d.w * .8, d.w * .18, d.neck);
    r = math.max(d.r, wn * .5 + .5);
    yb = d.y0 + d.length;
    top = bandBottom - 5;
    fillet = .35 * d.w + 3;
    yn = math.max(yb - r * .72, top + 1);
    y1 = math.min(top + fillet * .9, yn);
  }
}
