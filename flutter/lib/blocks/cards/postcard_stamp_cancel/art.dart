import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PostcardStampCancelMotion;

/// The block's static resources: the photo, four grain tiles (fractal value noise made once),
/// the rubber face the ink shader reads (baked at 3x) and the ink shader itself.
abstract final class PostcardStampCancelResources {
  static ui.Image? photo, weave, weft, fibres, woodGrain, mask;
  static ui.FragmentProgram? ink;
  static Future<void>? _loading;

  static bool get ready => mask != null && ink != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    ink = await ui.FragmentProgram.fromAsset(
      'lib/blocks/cards/postcard_stamp_cancel/ink.frag',
    );
    final data = await rootBundle.load(
      'lib/blocks/cards/postcard_stamp_cancel/assets/lisbon.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    photo = (await codec.getNextFrame()).image;
    weave = await _noise(100, 100, .9, .08, 2, 3);
    weft = await _noise(100, 100, .08, .9, 2, 5);
    fibres = await _noise(140, 140, .7, .7, 3, 41);
    woodGrain = await _noise(112, 72, .006, .28, 3, 17);
    mask = bakeMask();
  }

  /// The rubber face at 3x, white on clear. Remade when the system font arrives.
  static ui.Image bakeMask() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(3);
    PostcardStampCancelArt.drawMask(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (_M.inkBox.width * 3).round(),
      (_M.inkBox.height * 3).round(),
    );
    picture.dispose();
    return image;
  }

  static double _hash(int x, int y, int seed) {
    var h = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF;
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
    h ^= h >> 16;
    return (h & 0xFFFF) / 65535;
  }

  /// Grey fractal value noise, 1 px per point, tiling where each octave's cells fit the size.
  static Future<ui.Image> _noise(
    int w,
    int h,
    double fx,
    double fy,
    int octaves,
    int seed,
  ) {
    final bytes = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        var v = 0.0, a = .5, total = 0.0;
        for (var o = 0; o < octaves; o++) {
          final f = (1 << o).toDouble();
          final px = math.max(1, (w * fx * f).round()),
              py = math.max(1, (h * fy * f).round());
          final gx = x / w * px, gy = y / h * py;
          final ix = gx.floor(), iy = gy.floor();
          final ux = gx - ix, uy = gy - iy;
          final sx = ux * ux * (3 - 2 * ux), sy = uy * uy * (3 - 2 * uy);
          final s = seed + o * 101;
          final a00 = _hash(ix % px, iy % py, s),
              a10 = _hash((ix + 1) % px, iy % py, s);
          final a01 = _hash(ix % px, (iy + 1) % py, s),
              a11 = _hash((ix + 1) % px, (iy + 1) % py, s);
          final top = a00 + (a10 - a00) * sx;
          v += a * (top + ((a01 + (a11 - a01) * sx) - top) * sy);
          total += a;
          a *= .5;
        }
        final g = (.5 + (v / total - .5) * 1.7).clamp(0.0, 1.0);
        final b = (g * 255).floor();
        final i = (y * w + x) * 4;
        bytes[i] = bytes[i + 1] = bytes[i + 2] = b;
        bytes[i + 3] = 255;
      }
    }
    return _decode(bytes, w, h);
  }

  static Future<ui.Image> _decode(Uint8List bytes, int w, int h) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: w,
      height: h,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    descriptor.dispose();
    buffer.dispose();
    return image;
  }
}

/// Static art: the desk, the rubber face, the handstamp seen from above, the stamp, the two sides
/// of the card. Each is recorded once into a picture by the block.
abstract final class PostcardStampCancelArt {
  static final _p = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;

  static Path circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  static Paint _blurred(double sigma, Color color) => Paint()
    ..color = color
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

  static Paint _linear(
    Offset a,
    Offset b,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..shader = ui.Gradient.linear(a, b, colors, stops ?? _even(colors.length));

  static Paint _radial(
    Offset c,
    double r,
    List<Color> colors, [
    List<double>? stops,
  ]) => Paint()
    ..shader = ui.Gradient.radial(c, r, colors, stops ?? _even(colors.length));

  static List<double> _even(int n) => [
    for (var i = 0; i < n; i++) i / math.max(1, n - 1),
  ];

  static ImageShader _tile(ui.Image image) => ImageShader(
    image,
    TileMode.repeated,
    TileMode.repeated,
    Matrix4Identity.storage,
    filterQuality: FilterQuality.low,
  );

  /// Indigo linen with a weave, a lamp, a spare card under the postcard, the ink pad in its tin.
  static void drawDesk(
    Canvas canvas,
    Size size,
    double ox,
    double oy,
    double k,
  ) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      _linear(
        Offset.zero,
        Offset(w * .4, h),
        [rgb(0x1E3150), rgb(0x18263F), rgb(0x101A2C)],
        [0, .5, 1],
      ),
    );
    final weave = PostcardStampCancelResources.weave,
        weft = PostcardStampCancelResources.weft;
    if (weave != null && weft != null) {
      for (final image in [weave, weft]) {
        canvas.drawRect(
          all,
          Paint()
            ..shader = _tile(image)
            ..blendMode = BlendMode.softLight
            ..color = const Color.fromRGBO(255, 255, 255, .35),
        );
      }
    }
    canvas.drawRect(
      all,
      _radial(
        Offset(w * .62, oy + 200 * k),
        w,
        [
          const Color.fromRGBO(255, 214, 160, .14),
          const Color.fromRGBO(255, 214, 160, .04),
          const Color.fromRGBO(255, 214, 160, 0),
        ],
        [0, .5, 1],
      ),
    );

    canvas
      ..save()
      ..translate(ox, oy)
      ..scale(k);
    // A spare card peeking out under the postcard, turned a little.
    const cw = 345.0, ch = 230.0;
    canvas
      ..save()
      ..translate(_M.card.center.dx, _M.card.center.dy + 10)
      ..rotate(-3.2 * math.pi / 180)
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-cw / 2 + 2, -ch / 2 + 8, cw, ch),
          const Radius.circular(8),
        ),
        _blurred(10, const Color.fromRGBO(0, 0, 0, .45)),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-cw / 2, -ch / 2, cw, ch),
          const Radius.circular(6),
        ),
        _linear(const Offset(0, -ch / 2), const Offset(0, ch / 2), [
          rgb(0xE7DCC4),
          rgb(0xDCCDB0),
        ]),
      )
      ..restore();

    // The ink pad: the lid set aside, the tin rim, a felt pad soaked in ultramarine, a sheen.
    const x = _M.padX, y = _M.padY, r = _M.padR;
    canvas
      ..drawPath(
        circle(x + 64, y + 52, r - 2),
        _blurred(9, const Color.fromRGBO(0, 0, 0, .5)),
      )
      ..drawPath(
        circle(x + 62, y + 48, r - 4),
        _radial(
          const Offset(x + 44, y + 30),
          r * 1.3,
          [rgb(0xD9DEE6), rgb(0x8E97A6), rgb(0x566072)],
          [0, .55, 1],
        ),
      )
      ..drawPath(
        circle(x + 62, y + 48, r - 12),
        _stroke
          ..strokeWidth = 1.2
          ..color = const Color.fromRGBO(255, 255, 255, .35),
      )
      ..drawPath(
        circle(x + 3, y + 8, r + 2),
        _blurred(10, const Color.fromRGBO(0, 0, 0, .55)),
      )
      ..drawPath(
        circle(x, y + 1.5, r + 1),
        _blurred(1.5, const Color.fromRGBO(0, 0, 0, .6)),
      )
      ..drawPath(
        circle(x, y, r),
        Paint()
          ..shader = ui.Gradient.sweep(
            const Offset(x, y),
            [
              rgb(0xC8CFDA),
              rgb(0x6E7889),
              rgb(0xE8ECF2),
              rgb(0x596374),
              rgb(0xC8CFDA),
            ],
            [0, .25, .5, .75, 1],
          ),
      );
    final felt = circle(x, y, r - 7);
    canvas
      ..drawPath(
        felt,
        _radial(
          const Offset(x - 14, y - 16),
          r * 1.1,
          [rgb(0x34479A), rgb(0x22306E), rgb(0x151D45)],
          [0, .55, 1],
        ),
      )
      ..save()
      ..clipPath(felt);
    final fibres = PostcardStampCancelResources.fibres;
    if (fibres != null) {
      canvas.drawImageRect(
        fibres,
        Rect.fromLTWH(0, 0, fibres.width.toDouble(), fibres.height.toDouble()),
        const Rect.fromLTWH(x - r, y - r, r * 2, r * 2),
        Paint()
          ..color = const Color.fromRGBO(255, 255, 255, .55)
          ..filterQuality = FilterQuality.low,
      );
    }
    canvas
      ..drawPath(
        circle(x - 18, y - 22, 26),
        _radial(const Offset(x - 18, y - 22), 26, [
          const Color.fromRGBO(190, 205, 255, .35),
          const Color.fromRGBO(190, 205, 255, 0),
        ]),
      )
      ..drawPath(
        felt,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..color = const Color.fromRGBO(0, 0, 0, .45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..restore()
      ..restore();

    canvas.drawRect(
      all,
      _radial(
        Offset(w / 2, h * .45),
        h * .75,
        [
          const Color(0x00000000),
          const Color(0x00000000),
          const Color.fromRGBO(3, 6, 14, .6),
        ],
        [0, .55, 1],
      ),
    );
  }

  /// Glyphs set on a circle, centred on [mid] (radians), upright for the reader.
  static void _ringText(
    Canvas canvas,
    String text,
    double cx,
    double cy,
    double r,
    double mid,
    bool bottom,
  ) {
    final style = typeStyle(
      8.4,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w700,
    );
    final glyphs = [for (final ch in text.split('')) _ownPainter(ch, style)];
    const track = 1.4;
    final total = glyphs.fold(0.0, (s, g) => s + g.width + track) - track;
    final dir = bottom ? -1.0 : 1.0;
    var a = mid - dir * total / 2 / r;
    for (final g in glyphs) {
      final w = g.width;
      final at = a + dir * w / 2 / r;
      canvas
        ..save()
        ..translate(cx + math.cos(at) * r, cy + math.sin(at) * r)
        ..rotate(at + (bottom ? -math.pi / 2 : math.pi / 2));
      g.paint(canvas, Offset(-w / 2, -g.height / 2));
      canvas.restore();
      g.dispose();
      a += dir * (w + track) / r;
    }
  }

  static TextPainter _ownPainter(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  /// The postmark's rubber face in white on clear: a date ring "LISBOA · 24 OCT" and five wavy bars.
  static void drawMask(Canvas canvas) {
    const white = Color(0xFFFFFFFF);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = white;
    canvas
      ..drawCircle(
        const Offset(_M.ringX, _M.ringY),
        _M.ringR,
        stroke..strokeWidth = 2.2,
      )
      ..drawCircle(
        const Offset(_M.ringX, _M.ringY),
        _M.ringInner,
        stroke..strokeWidth = 1.5,
      );
    const mid = (_M.ringR + _M.ringInner) / 2;
    _ringText(canvas, 'LISBOA', _M.ringX, _M.ringY, mid, -math.pi / 2, false);
    _ringText(
      canvas,
      '24 · OCT · 26',
      _M.ringX,
      _M.ringY,
      mid,
      math.pi / 2,
      true,
    );
    final fill = Paint()..color = white;
    for (final side in [-1.0, 1.0]) {
      final sx = _M.ringX + side * mid, sy = _M.ringY;
      final star = Path();
      for (var k = 0; k < 10; k++) {
        final rr = k.isEven ? 2.6 : 1.1;
        final a = -math.pi / 2 + k * math.pi / 5;
        final p = Offset(sx + math.cos(a) * rr, sy + math.sin(a) * rr);
        k == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(star..close(), fill);
    }
    // The hour, centred on the ring (its baseline 3.6 pt below the centre).
    final hour = _ownPainter(
      '13·40',
      typeStyle(10, white, weight: FontWeight.w700),
    );
    hour.paint(
      canvas,
      Offset(
        _M.ringX - hour.width / 2,
        _M.ringY + 3.6 - 10 * .36 - hour.height / 2,
      ),
    );
    hour.dispose();
    stroke.strokeWidth = 2.3;
    for (var i = 0; i < 5; i++) {
      final y0 = _M.ringY + (i - 2) * 9.4;
      final reach = math.sqrt(
        math.max(0, _M.ringR * _M.ringR - (y0 - _M.ringY) * (y0 - _M.ringY)),
      );
      final x0 = _M.ringX + reach + 4;
      final path = Path();
      for (var x = x0; x <= _M.inkBox.width - 4; x += 1.5) {
        final y = y0 + math.sin((x - x0) / 18 * math.pi * 2) * 2.6;
        x == x0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, stroke);
    }
  }

  /// The handstamp from above (with its 6 pt pad): a rubber-faced block on a walnut mount, a turned
  /// knob, its edges lit. The grain (like the felt's fibres) is drawn in its own transparent layer in
  /// Swift, where `.overlay` has nothing under it: it lands as a plain translucent draw.
  static void drawTool(Canvas canvas) {
    canvas
      ..save()
      ..translate(_M.toolPad, _M.toolPad);
    const tw = _M.toolW, th = _M.toolH;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, tw, th),
        const Radius.circular(12),
      ),
      _linear(Offset.zero, const Offset(0, th), [
        rgb(0x2B2E3A),
        rgb(0x1B1D26),
        rgb(0x11131A),
      ]),
    );
    final mount = RRect.fromRectAndRadius(
      const Rect.fromLTWH(4, 3, tw - 8, th - 8),
      const Radius.circular(10),
    );
    canvas
      ..drawRRect(
        mount,
        _linear(
          Offset.zero,
          const Offset(tw, th),
          [rgb(0x9A6740), rgb(0x7A4D2D), rgb(0x5E3A21), rgb(0x7C5132)],
          [0, .4, .75, 1],
        ),
      )
      ..save()
      ..clipRRect(mount);
    final grain = PostcardStampCancelResources.woodGrain;
    if (grain != null) {
      canvas.drawImageRect(
        grain,
        Rect.fromLTWH(0, 0, grain.width.toDouble(), grain.height.toDouble()),
        const Rect.fromLTWH(0, 0, tw, th),
        Paint()
          ..color = const Color.fromRGBO(255, 255, 255, .7)
          ..filterQuality = FilterQuality.low,
      );
    }
    canvas
      ..drawRect(
        const Rect.fromLTWH(0, 3, tw, 11),
        _linear(const Offset(0, 3), const Offset(0, 14), [
          const Color.fromRGBO(255, 226, 190, .45),
          const Color.fromRGBO(255, 226, 190, 0),
        ]),
      )
      ..restore()
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(12, th - 26, 36, 12),
          const Radius.circular(2),
        ),
        _linear(const Offset(12, th - 24), const Offset(52, th - 12), [
          rgb(0xF1D592),
          rgb(0xB98A3E),
          rgb(0xE3C27A),
        ]),
      );
    const kx = tw / 2 + 6, ky = th / 2 - 2, kr = _M.knob;
    canvas
      ..drawPath(
        circle(kx + 2, ky + 4, kr),
        _blurred(5, const Color.fromRGBO(0, 0, 0, .5)),
      )
      ..drawPath(
        circle(kx, ky, kr),
        _radial(
          const Offset(kx - 9, ky - 11),
          kr * 1.5,
          [rgb(0xE3B07A), rgb(0xA86D3E), rgb(0x6E4223), rgb(0x4A2B16)],
          [0, .35, .75, 1],
        ),
      );
    for (final rr in [kr * .42, kr * .7, kr - 1.5]) {
      canvas.drawPath(
        circle(kx, ky, rr),
        _stroke
          ..strokeWidth = 1
          ..color = rgb(0x3A2212, .45),
      );
    }
    canvas
      ..drawPath(
        circle(kx - 10, ky - 12, 12),
        _radial(const Offset(kx - 10, ky - 12), 12, [
          const Color.fromRGBO(255, 240, 215, .75),
          const Color.fromRGBO(255, 240, 215, 0),
        ]),
      )
      ..restore();
  }

  static Path poly(List<double> pts, {bool close = true}) {
    final p = Path()..moveTo(pts[0], pts[1]);
    for (var i = 2; i < pts.length; i += 2) {
      p.lineTo(pts[i], pts[i + 1]);
    }
    if (close) p.close();
    return p;
  }

  /// A colourful invented stamp (70 x 84): a yellow tram climbing past tiles at sunset.
  static void drawStamp(Canvas canvas) {
    const w = 70.0, h = 84.0;
    canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), _p..color = rgb(0xFBF7EE));
    _p.color = rgb(0xF4ECDA);
    for (var x = 3.5; x < w; x += 7) {
      canvas
        ..drawCircle(Offset(x, 0), 2.5, _p)
        ..drawCircle(Offset(x, h), 2.5, _p);
    }
    for (var y = 3.5; y < h; y += 7) {
      canvas
        ..drawCircle(Offset(0, y), 2.5, _p)
        ..drawCircle(Offset(w, y), 2.5, _p);
    }
    const inner = Rect.fromLTWH(6, 6, w - 12, h - 12);
    canvas
      ..save()
      ..clipRect(inner)
      ..drawRect(
        inner,
        _linear(
          const Offset(0, 6),
          const Offset(0, h - 6),
          [rgb(0xF6CE7A), rgb(0xEE8B50), rgb(0xC4523F)],
          [0, .55, 1],
        ),
      )
      ..drawCircle(const Offset(47, 30), 9, _p..color = rgb(0xFFE3A0, .9))
      ..drawPath(
        poly([
          6,
          52,
          16,
          44,
          24,
          49,
          33,
          41,
          43,
          48,
          52,
          43,
          64,
          50,
          64,
          62,
          6,
          62,
        ]),
        _p..color = rgb(0xB4463A),
      )
      ..drawPath(
        poly([6, 56, 18, 50, 30, 55, 42, 49, 64, 56, 64, 64, 6, 64]),
        _p..color = rgb(0x8E3530),
      )
      ..drawLine(
        const Offset(40, 37),
        const Offset(33, 47),
        _stroke
          ..strokeWidth = .8
          ..color = rgb(0x3A2A2A),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(17, 47, 32, 15),
          const Radius.circular(3),
        ),
        _p..color = rgb(0xF2C230),
      )
      ..drawRect(
        const Rect.fromLTWH(17, 56, 32, 2.2),
        _p..color = rgb(0xE3A51E),
      );
    _p.color = rgb(0xFFF4D6);
    for (final wx in const <double>[20, 27, 34, 41]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(wx, 49.5, 5, 5),
          const Radius.circular(1),
        ),
        _p,
      );
    }
    canvas.drawRect(
      const Rect.fromLTWH(6, 64, w - 12, 14),
      _p..color = rgb(0x2C5AA6),
    );
    for (final tx in const <double>[9, 21, 33, 45, 57]) {
      canvas
        ..drawRect(Rect.fromLTWH(tx, 66, 9, 9), _p..color = rgb(0xF4F1E8))
        ..drawCircle(Offset(tx + 4.5, 70.5), 3, _p..color = rgb(0x2C5AA6))
        ..drawCircle(Offset(tx + 4.5, 70.5), 1.2, _p..color = rgb(0xF4F1E8));
    }
    final cream = rgb(0xFFF6E2);
    final name = textPainter(
      'POSTA LUSA',
      typeStyle(6.2, cream, weight: FontWeight.w700, kerning: .6),
    );
    name.paint(canvas, Offset(9, 15 + 6.2 * .22 - name.height));
    final price = textPainter(
      '0,85 €',
      typeStyle(8, cream, weight: FontWeight.w800),
    );
    price.paint(
      canvas,
      Offset(w - 9 - price.width, 42 + 8 * .22 - price.height),
    );
    canvas.restore();
  }

  /// The bottom-right corner, folded back: a triangle of the photo side with a crease shadow.
  static void drawDogEar(Canvas canvas, ui.Image? photo) {
    const s = 34.0;
    final tri = poly([s, 0, s, s, 0, s]);
    canvas.drawPath(tri, _p..color = rgb(0x1E3150));
    if (photo != null) {
      // The photo laid out as the SVG's 110 x 74 box at (-60, -30), cropped to fill (slice).
      const box = Rect.fromLTWH(-60, -30, 110, 74);
      final ratio = photo.width / photo.height;
      var r = box;
      if (ratio > box.width / box.height) {
        final w = box.height * ratio;
        r = Rect.fromLTWH(box.center.dx - w / 2, box.top, w, box.height);
      } else {
        final h = box.width / ratio;
        r = Rect.fromLTWH(box.left, box.center.dy - h / 2, box.width, h);
      }
      canvas
        ..save()
        ..clipPath(tri)
        ..drawImageRect(
          photo,
          Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
          r,
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
    }
    canvas
      ..drawPath(
        poly([s, 0, 0, s, 4, s, s, 4]),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, s),
            const Offset(s, 0),
            [
              const Color(0x00000000),
              const Color.fromRGBO(0, 0, 0, .35),
              const Color(0x00000000),
            ],
            [.42, .5, .56],
          ),
      )
      ..drawLine(
        const Offset(s, 0),
        const Offset(0, s),
        _stroke
          ..strokeWidth = .8
          ..color = const Color.fromRGBO(255, 255, 255, .7),
      );
  }

  static const _ink = Color(0xFF26305A);

  static TextStyle georgia(
    double size,
    Color color, {
    bool italic = true,
    bool bold = false,
    double? lineHeight,
  }) => TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: const ['Times New Roman', 'serif'],
    fontSize: size,
    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    color: color,
    height: lineHeight == null ? null : lineHeight / size,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// The writing side (345 x 230): note, address, stamp and a dog-eared corner showing the photo.
  static void drawWritingSide(Canvas canvas, ui.Image? photo) {
    const rect = Rect.fromLTWH(0, 0, 345, 230);
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(6),
    );
    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..drawRect(
        rect,
        _linear(
          Offset.zero,
          const Offset(345, 230),
          [rgb(0xF8F2E4), rgb(0xF4ECDA), rgb(0xEADFC6)],
          [0, .55, 1],
        ),
      );
    // Georgia Italic 13 has a 14.8 pt line; SwiftUI adds the rest of 20 between the lines.
    final note = textPainter(
      'Day four. Rode the yellow tram all the way up to the castle, then got lost in Alfama on purpose. '
      'Custard tarts still warm — I have had three.',
      georgia(13, _ink, lineHeight: 20),
      width: 160,
    );
    note.paint(canvas, const Offset(16, 16));
    textPainter(
      '— J.',
      georgia(15, _ink),
    ).paint(canvas, const Offset(112, 186));
    canvas.drawRect(
      const Rect.fromLTWH(188, 22, 1, 186),
      _p..color = const Color.fromRGBO(90, 70, 50, .28),
    );
    canvas
      ..save()
      ..translate(262, 14)
      ..saveLayer(
        const Rect.fromLTWH(-4, -4, 78, 94),
        Paint()
          ..imageFilter = ui.ImageFilter.compose(
            outer: const ColorFilter.mode(
              Color.fromRGBO(40, 25, 10, .35),
              BlendMode.srcIn,
            ),
            inner: ui.ImageFilter.blur(sigmaX: .75, sigmaY: .75),
          ),
      )
      ..translate(0, 1);
    drawStamp(canvas);
    canvas.restore();
    drawStamp(canvas);
    canvas.restore();
    const lines = [
      'Ines Marlowe',
      '14 Wren Lane',
      'Bristol BS8 4QT',
      'United Kingdom',
    ];
    for (var i = 0; i < lines.length; i++) {
      final top = 120 + i * 25.0;
      final p = textPainter(lines[i], georgia(14, _ink));
      p.paint(canvas, Offset(204, top + 1 + 10 - p.height / 2));
      canvas.drawRect(
        Rect.fromLTWH(200, top + 21, 131, 1),
        _p..color = const Color.fromRGBO(90, 70, 50, .25),
      );
    }
    final label = textPainter(
      'POST CARD · CARTE POSTALE',
      typeStyle(
        7,
        const Color.fromRGBO(90, 70, 50, .5),
        weight: FontWeight.w700,
        kerning: 1.4,
      ),
    );
    label.paint(canvas, Offset(200, 230 - 3 - 9 + 4.5 - label.height / 2));
    canvas
      ..save()
      ..translate(345 - 34, 230 - 34);
    drawDogEar(canvas, photo);
    canvas
      ..restore()
      ..restore();
  }

  /// The photo side: Alfama's rooftops in a white border, with a greeting.
  static void drawPhotoSide(Canvas canvas, ui.Image? photo) {
    const rect = Rect.fromLTWH(0, 0, 345, 230);
    canvas
      ..save()
      ..clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(rect, const Radius.circular(6)),
      )
      ..drawRect(rect, _p..color = rgb(0xFBF8F1));
    const frame = Rect.fromLTWH(8, 8, 329, 214);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(frame, const Radius.circular(2)));
    if (photo != null) {
      final pw = photo.width.toDouble(), ph = photo.height.toDouble();
      final s = math.max(frame.width / pw, frame.height / ph);
      canvas.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, pw, ph),
        Rect.fromCenter(center: frame.center, width: pw * s, height: ph * s),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      canvas.drawRect(frame, _p..color = rgb(0x6F7F96));
    }
    const shade = Rect.fromLTWH(8, 230 - 8 - 110, 329, 110);
    canvas
      ..drawRect(
        shade,
        _linear(
          Offset(0, shade.top + shade.height * .45),
          Offset(0, shade.bottom),
          [
            const Color.fromRGBO(20, 24, 40, 0),
            const Color.fromRGBO(20, 24, 40, .55),
          ],
        ),
      )
      ..restore();
    final title = textPainter('Lisboa', georgia(34, rgb(0xFFF7E8), bold: true));
    final shadow = textPainter(
      'Lisboa',
      georgia(34, const Color.fromRGBO(0, 0, 0, .45), bold: true),
    );
    canvas..saveLayer(
      const Rect.fromLTWH(0, 120, 345, 110),
      Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: .75, sigmaY: .75),
    );
    shadow.paint(canvas, Offset(22, 230 - 34 - title.height + 1));
    canvas.restore();
    title.paint(canvas, Offset(22, 230 - 34 - title.height));
    final caption = textPainter(
      'ALFAMA ROOFTOPS · TEJO',
      typeStyle(
        9,
        const Color.fromRGBO(255, 247, 232, .85),
        weight: FontWeight.w700,
        kerning: 1.6,
      ),
    );
    caption.paint(canvas, Offset(24, 230 - 20 - caption.height));
    canvas.restore();
  }
}

/// `Matrix4.identity().storage` without importing vector_math.
abstract final class Matrix4Identity {
  static final storage = Float64List.fromList([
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
}
