import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = IronFilingsMagnetMotion;

/// The two grain images (paper and desk), made once from the Swift xorshift sequence.
abstract final class IronFilingsMagnetResources {
  static ui.Image? paperGrain, woodGrain;
  static Future<void>? _loading;

  static bool get ready => paperGrain != null && woodGrain != null;

  static Future<void> load() => _loading ??= () async {
    paperGrain = await _noise(128, 128, 0x68E31DA4);
    woodGrain = await _noise(8, 256, 0x1B873593);
  }();

  static Future<ui.Image> _noise(int width, int height, int seed) async {
    var state = seed;
    final bytes = Uint8List(width * height * 4);
    for (var p = 0; p < width * height; p++) {
      state ^= (state << 13) & 0xFFFFFFFF;
      state ^= state >> 17;
      state ^= (state << 5) & 0xFFFFFFFF;
      final v = state & 0xFF;
      bytes
        ..[p * 4] = v
        ..[p * 4 + 1] = v
        ..[p * 4 + 2] = v
        ..[p * 4 + 3] = 255;
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    return frame.image;
  }
}

/// Drawing for Iron Filings Magnet (the Swift `IronFilingsMagnetArt`): the desk and the sheet of
/// graph paper with its printed labels (a picture recorded once), the two bar magnets seen
/// faintly through the paper (one image), the live readings, and the filing sprites (one atlas).
class IronFilingsMagnetArt {
  IronFilingsMagnetArt(this.g, this.dpr) {
    _atlas = _makeAtlas();
    _makeMagnet();
  }

  final IronFilingsMagnetGeo g;
  final double dpr;

  static const ink = 0x2A2622;
  static const inkSoft = 0x6F665B;
  static const background = 0x2A1F18;

  /// The filing sprite: 12 × 3 pt drawn at 4 units per pt, at 2 px per unit in the atlas.
  static const spriteW = 48.0, spriteH = 12.0, atlasScale = 2.0;

  /// Metal sprites for this many steps of "standing" (a tuft filing is drawn darker).
  static const standSteps = 6;

  late final ui.Image _atlas;
  late final ui.Image magnet;
  late final Rect magnetRect;
  ui.Picture? _paper;

  static TextStyle kicker() =>
      typeStyle(11, rgb(inkSoft), weight: FontWeight.w700);
  static TextStyle title() => const TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: ['Georgia-Bold', 'CupertinoSystemDisplay'],
    fontWeight: FontWeight.w700,
    fontSize: 34,
    color: Color(0xFF2A2622),
  );
  static TextStyle sub([int color = inkSoft]) => TextStyle(
    fontFamily: 'Georgia',
    fontFamilyFallback: const ['CupertinoSystemText'],
    fontSize: 14,
    color: rgb(color),
  );
  static TextStyle label() =>
      typeStyle(10, rgb(inkSoft), weight: FontWeight.w700);
  static TextStyle value() => typeStyle(22, rgb(ink), weight: FontWeight.w600);
  static TextStyle pole() =>
      typeStyle(12, const Color(0xFFFFFFFF), weight: FontWeight.w800);

  static double _text(
    Canvas c,
    String s,
    TextStyle style,
    double x,
    double baseline, {
    double anchor = 0,
  }) {
    final p = textPainter(s, style);
    paintBaseline(c, p, x, baseline, anchor: anchor);
    return p.width;
  }

  void dispose() {
    _atlas.dispose();
    magnet.dispose();
    _paper?.dispose();
  }

  /// Text was baked with the fonts of the moment: record the paper again.
  void fontsChanged() {
    _paper?.dispose();
    _paper = null;
  }

  // MARK: - Sprites, made once

  static Path _filingPath() => Path()
    ..moveTo(1.5, 6)
    ..cubicTo(9, 1.2, 36, .8, 46.5, 4.6)
    ..lineTo(46.5, 7.2)
    ..cubicTo(36, 11.2, 9, 10.8, 1.5, 6)
    ..close();

  /// Sprite rects in the atlas: index 0 the shadow, 1 + k the metal at stand step k.
  static Rect spriteRect(int index) => Rect.fromLTWH(
    0,
    index * spriteH * atlasScale,
    spriteW * atlasScale,
    spriteH * atlasScale,
  );

  ui.Image _makeAtlas() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(atlasScale);
    final body = _filingPath();
    // The soft shadow.
    c
      ..save()
      ..clipRect(const Rect.fromLTWH(0, 0, spriteW, spriteH))
      ..drawPath(
        body,
        Paint()
          ..color = rgb(0x281E12, .55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6),
      )
      ..restore();
    // A sliver of iron: tapered, gunmetal with a bright ridge, darker step by step.
    for (var step = 0; step < standSteps; step++) {
      final k = 1 - .38 * step / (standSteps - 1);
      Color dim(int hex, [double a = 1]) => Color.fromRGBO(
        (((hex >> 16) & 0xFF) * k).round(),
        (((hex >> 8) & 0xFF) * k).round(),
        ((hex & 0xFF) * k).round(),
        a,
      );
      c
        ..save()
        ..translate(0, (step + 1) * spriteH)
        ..clipRect(const Rect.fromLTWH(0, 0, spriteW, spriteH))
        ..drawPath(
          body,
          Paint()
            ..shader = ui.Gradient.linear(
              const Offset(0, 2),
              const Offset(0, 10),
              [dim(0x8E939C), dim(0x3A3C42), dim(0x17181C)],
              const [0, .45, 1],
            ),
        )
        ..drawLine(
          const Offset(8, 4.2),
          const Offset(38, 3.8),
          Paint()
            ..color = dim(0xE1E6EE, .75)
            ..strokeWidth = .9
            ..strokeCap = StrokeCap.round,
        )
        ..restore();
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (spriteW * atlasScale).round(),
      (spriteH * atlasScale * (standSteps + 1)).round(),
    );
    picture.dispose();
    return image;
  }

  /// A bar magnet seen through the paper: faint, soft-edged, red north and blue south.
  void _makeMagnet() {
    final l = g.half + 8 * g.u, t = g.thick;
    const pad = 4.0;
    magnetRect = Rect.fromLTWH(
      -l - pad,
      -t - pad,
      2 * (l + pad),
      2 * (t + pad),
    );
    final scale = math.min(3.0, math.max(1.0, dpr));
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)
      ..scale(scale)
      ..translate(l + pad, t + pad);
    for (final (stops, side) in const [
      ([0x7EA2D6, 0x3E6AAE, 0x2A4C86], -1),
      ([0xE58A80, 0xC8443B, 0x9A2F29], 1),
    ]) {
      final shading = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -t),
          Offset(0, t),
          [rgb(stops[0]), rgb(stops[1]), rgb(stops[2])],
          const [0, .45, 1],
        );
      c.saveLayer(
        Rect.fromLTRB(-l - 4, -t - 4, l + 4, t + 4),
        Paint()
          ..color = const Color.fromRGBO(255, 255, 255, .66)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: .9,
            sigmaY: .9,
            tileMode: TileMode.decal,
          ),
      );
      final r = side < 0
          ? Rect.fromLTWH(-l, -t, l, 2 * t)
          : Rect.fromLTWH(0, -t, l, 2 * t);
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(r, Radius.circular(side < 0 ? 4 : .5)),
        shading,
      );
      if (side > 0) {
        c.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            Rect.fromLTWH(l - 8, -t, 8, 2 * t),
            const Radius.circular(4),
          ),
          shading,
        );
      }
      c.restore();
    }
    _text(c, 'N', pole(), l - 16 * g.u, 4 * g.u, anchor: .5);
    _text(c, 'S', pole(), -l + 16 * g.u, 4 * g.u, anchor: .5);
    final picture = recorder.endRecording();
    magnet = picture.toImageSync(
      (magnetRect.width * scale).ceil(),
      (magnetRect.height * scale).ceil(),
    );
    picture.dispose();
  }

  // MARK: - The paper, recorded once

  void drawPaper(Canvas canvas) {
    var p = _paper;
    if (p == null) {
      final recorder = ui.PictureRecorder();
      _recordPaper(Canvas(recorder));
      p = _paper = recorder.endRecording();
    }
    canvas.drawPicture(p);
  }

  void _recordPaper(Canvas c) {
    final all = Rect.fromLTWH(0, 0, g.w, g.h);
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(g.w, g.h),
          [rgb(0x3B2C22), rgb(0x2A1F18), rgb(0x1E1612)],
          const [0, .5, 1],
        ),
    );
    final wood = IronFilingsMagnetResources.woodGrain;
    if (wood != null) {
      c.drawImageRect(
        wood,
        Rect.fromLTWH(0, 0, wood.width.toDouble(), wood.height.toDouble()),
        all,
        Paint()
          ..color = const Color.fromRGBO(255, 255, 255, .1)
          ..filterQuality = FilterQuality.low,
      );
    }

    final rect = Rect.fromLTWH(g.paperX, g.paperY, g.paperW, g.paperH);
    final sheet = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(6),
    );
    c.drawRSuperellipse(
      sheet.shift(const Offset(0, 10)),
      Paint()
        ..color = rgb(0, .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    c.drawRSuperellipse(
      sheet.shift(const Offset(0, 1.5)),
      Paint()
        ..color = rgb(0, .5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    c.drawRSuperellipse(
      sheet,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(g.w * .45, g.paperY + g.paperH * .4),
          g.paperH * .75,
          [rgb(0xF4ECDA), rgb(0xEDE3CE), rgb(0xE2D5BB)],
          const [0, .6, 1],
        ),
    );
    c
      ..save()
      ..clipRSuperellipse(sheet);
    final grain = IronFilingsMagnetResources.paperGrain;
    if (grain != null) {
      c.drawRect(
        all,
        Paint()
          ..color = const Color.fromRGBO(255, 255, 255, .06)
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
          ),
      );
    }
    // Graph ruling, every fifth line a little darker, and the red margin.
    final step = 9 * g.u;
    final light = Path(), dark = Path();
    var k = 0;
    for (var x = g.paperX + 6; x < g.paperX + g.paperW; x += step, k++) {
      (k % 5 == 0 ? dark : light).addRect(
        Rect.fromLTWH(x, g.paperY, .6, g.paperH),
      );
    }
    k = 0;
    for (var y = g.paperY + 6; y < g.paperY + g.paperH; y += step, k++) {
      (k % 5 == 0 ? dark : light).addRect(
        Rect.fromLTWH(g.paperX, y, g.paperW, .6),
      );
    }
    c
      ..drawPath(light, Paint()..color = rgb(0x466EA0, .06))
      ..drawPath(dark, Paint()..color = rgb(0x466EA0, .13))
      ..drawRect(
        Rect.fromLTWH(g.paperX + 22, g.paperY, .9, g.paperH),
        Paint()..color = rgb(0xC44A46, .35),
      )
      ..restore();

    // Printed header.
    final hx = g.paperX + 34;
    _text(c, 'FIELD NOTES  ·  NO. 7', kicker(), hx, g.paperY + 34 * g.u);
    _text(c, 'Magnetism', title(), hx, g.paperY + 72 * g.u);
    _text(
      c,
      'Exp. 04 — A bar magnet under the page',
      sub(),
      hx,
      g.paperY + 94 * g.u,
    );
    _text(
      c,
      'Oct 25',
      sub(),
      g.paperX + g.paperW - 18,
      g.paperY + 34 * g.u,
      anchor: 1,
    );
    // Footer labels (values are drawn live).
    final fy = g.footerY;
    c.drawRect(
      Rect.fromLTWH(hx, fy - 14 * g.u, g.paperX + g.paperW - 18 - hx, .8),
      Paint()..color = rgb(0x2A2622, .25),
    );
    final cols = columns(g);
    const labels = ['FIELD AT CENTRE', 'POLES', 'FILINGS'];
    for (var i = 0; i < 3; i++) {
      _text(c, labels[i], label(), cols[i], fy + 6 * g.u);
    }
    _text(c, '${_M.filings}', value(), cols[2], fy + 30 * g.u);
  }

  static List<double> columns(IronFilingsMagnetGeo g) {
    final hx = g.paperX + 34;
    return [hx, hx + (g.paperW - 52) * .42, hx + (g.paperW - 52) * .72];
  }

  // MARK: - Per frame

  static final _fill = Paint();
  static final _chevron = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  static final _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  Float32List _transforms = Float32List(0);
  Float32List _rects = Float32List(0);
  Int32List _colors = Int32List(0);

  /// Magnets (under the filings) and B's pull tab while it is parked.
  void drawUnder(Canvas c, Float64List m) {
    final scale = math.min(3.0, math.max(1.0, dpr));
    final src = Rect.fromLTWH(
      0,
      0,
      magnet.width.toDouble(),
      magnet.height.toDouble(),
    );
    final dst = Rect.fromLTWH(
      magnetRect.left,
      magnetRect.top,
      magnet.width / scale,
      magnet.height / scale,
    );
    for (var k = 0; k < 2; k++) {
      c
        ..save()
        ..translate(m[k * 3], m[k * 3 + 1])
        ..rotate(m[k * 3 + 2])
        ..drawImageRect(magnet, src, dst, _atlasPaint)
        ..restore();
    }
    final parked = ((m[3] - (g.w - 40 * g.u)) / (40 * g.u)).clamp(0.0, 1.0);
    if (parked > .01) {
      final tx = g.paperX + g.paperW - 30;
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          Rect.fromLTWH(tx, m[4] - 22, 26, 44),
          const Radius.circular(13),
        ),
        _fill..color = rgb(0x2A2622, .85 * parked),
      );
      c.drawPath(
        Path()
          ..moveTo(tx + 15, m[4] - 7)
          ..lineTo(tx + 9, m[4])
          ..lineTo(tx + 15, m[4] + 7),
        _chevron..color = rgb(0xEFE6D2, parked),
      );
    }
  }

  /// 900 shadows, then 900 filings, in one atlas draw.
  void drawFilings(
    Canvas c,
    IronFilingsMagnetFilings fl,
    Float64List ang,
    Float64List ox,
    Float64List oy,
    Float64List stand,
    Float64List pow,
  ) {
    final n = fl.length;
    if (_colors.length != n * 2) {
      _transforms = Float32List(n * 8);
      _rects = Float32List(n * 8);
      _colors = Int32List(n * 2);
    }
    final t = _transforms, r = _rects, col = _colors;
    const steps = standSteps - 1;
    for (var pass = 0; pass < 2; pass++) {
      final metal = pass == 1;
      for (var i = 0; i < n; i++) {
        final st = stand[i], pw = pow[i];
        final sc =
            (fl.len[i] / spriteW) * (.8 + .2 * pw + (metal ? .5 : .8) * st);
        final cs = math.cos(ang[i]) * sc, sn = math.sin(ang[i]) * sc;
        var x = fl.x[i] + ox[i], y = fl.y[i] + oy[i];
        if (!metal) {
          x += .7 + 2.4 * st;
          y += 1.2 + 3.2 * st;
        }
        final j = pass * n + i;
        t[j * 4] = cs / atlasScale;
        t[j * 4 + 1] = sn / atlasScale;
        t[j * 4 + 2] = x - (cs * 24 - sn * 6);
        t[j * 4 + 3] = y - (sn * 24 + cs * 6);
        final strength = math.max(pw, st);
        final alpha = metal
            ? .5 + .5 * strength
            : (.55 + .45 * st) * (.5 + .5 * strength);
        final index = metal ? 1 + (st.clamp(0.0, 1.0) * steps).round() : 0;
        final top = index * spriteH * atlasScale;
        r[j * 4] = 0;
        r[j * 4 + 1] = top;
        r[j * 4 + 2] = spriteW * atlasScale;
        r[j * 4 + 3] = top + spriteH * atlasScale;
        col[j] = ((alpha.clamp(0.0, 1.0) * 255).round() << 24) | 0xFFFFFF;
      }
    }
    c.drawRawAtlas(_atlas, t, r, col, BlendMode.modulate, null, _atlasPaint);
  }

  void drawReadings(Canvas c, double millitesla, int poles) {
    final cols = columns(g);
    final y = g.footerY + 30 * g.u;
    final w = _text(c, '${millitesla.round()}', value(), cols[0], y);
    _text(c, ' mT', sub(), cols[0] + w, y);
    _text(c, '$poles', value(), cols[1], y);
  }
}
