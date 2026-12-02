import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

/// The noise tiles, made once (Swift bakes them with the scene).
abstract final class CrossStitchInputResources {
  static ui.Image? grain, tooth, ringGrain;
  static Future<void>? _loading;
  static bool get ready => ringGrain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    grain = await StitchNoise.image(128, 128, .9, .9, 3, 7);
    tooth = await StitchNoise.image(128, 128, .35, .35, 3, 3);
    // Swift sizes this one to the hoop (about 320 px on a phone); 400 px drawn at 1 pt a pixel keeps
    // its frequency and covers any hoop up to the 380 pt cap.
    ringGrain = await StitchNoise.image(400, 400, .02, .45, 3, 11);
  }
}

ui.Gradient _linear(Offset a, Offset b, List<int> hex, List<double> stops) =>
    ui.Gradient.linear(a, b, [for (final c in hex) rgb(c)], stops);

Paint _blur(Color c, double sigma) => Paint()
  ..color = c
  ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

Paint _tile(ui.Image image, double alpha) => Paint()
  ..blendMode = BlendMode.multiply
  ..color = Color.fromRGBO(255, 255, 255, alpha)
  ..shader = ImageShader(
    image,
    TileMode.repeated,
    TileMode.repeated,
    Float64List.fromList(_identity),
  );

const _identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];

/// The table, the hoop, the cloth and the printed border, recorded once per geometry.
ui.Picture recordScene(StitchGeo g, StitchPainter stitches) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final w = g.w,
      h = g.h,
      cx = g.cx,
      cy = g.cy,
      cell = g.cell,
      fabricR = g.fabricR,
      hoopR = g.hoopR;
  final screen = Rect.fromLTWH(0, 0, w, h);
  final center = Offset(cx, cy);

  // Warm paper backdrop with a three-stop wash and grain.
  c.drawRect(
    screen,
    Paint()
      ..shader = _linear(
        Offset.zero,
        Offset(w * .3, h),
        [0xF3EBDD, 0xEADFCB, 0xE2D3BC],
        [0, .55, 1],
      ),
  );
  final grain = CrossStitchInputResources.grain,
      tooth = CrossStitchInputResources.tooth;
  if (grain != null) c.drawRect(screen, _tile(grain, .05));

  // The hoop's two shadows on the table.
  c.drawCircle(Offset(cx, cy + 16), hoopR + 2, _blur(rgb(0x5A4128, .2), 18));
  c.drawCircle(Offset(cx, cy + 2), hoopR, _blur(rgb(0x4A3220, .32), 2.5));

  // Cloth: aida's square blocks with holes at the corners, a sheen, grain and dimming at the hoop.
  final fr = fabricR + 3;
  c
    ..save()
    ..clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: fr)));
  final sc = Offset(cx - fr * .35, cy - fr * .45);
  c.drawRect(
    Rect.fromCircle(center: center, radius: fr),
    Paint()
      ..shader = ui.Gradient.radial(
        sc,
        fr * 1.6,
        [rgb(0xFBF7EE), rgb(0xF2EBDD), rgb(0xE6DCC8)],
        [0, .5, 1],
      ),
  );
  final half = StitchGeo.cells ~/ 2 + 1;
  final lines = Path();
  for (var k = -half; k <= half; k++) {
    for (final off in const [-.25, .25]) {
      final v = (k + .5 + off) * cell;
      lines
        ..moveTo(cx - fr, cy + v)
        ..lineTo(cx + fr, cy + v)
        ..moveTo(cx + v, cy - fr)
        ..lineTo(cx + v, cy + fr);
    }
  }
  c.drawPath(
    lines,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell * .18
      ..color = rgb(0xFFFFFF, .32),
  );
  final holes = <Offset>[
    for (var i = -half; i <= half; i++)
      for (var j = -half; j <= half; j++) Offset(cx + i * cell, cy + j * cell),
  ];
  c.drawPoints(
    ui.PointMode.points,
    holes,
    Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cell * .22
      ..color = rgb(0x8C7A62, .38),
  );
  if (tooth != null)
    c.drawRect(Rect.fromCircle(center: center, radius: fr), _tile(tooth, .08));
  c.drawRect(
    Rect.fromCircle(center: center, radius: fr),
    Paint()
      ..shader = ui.Gradient.radial(
        center,
        fr,
        [rgb(0x5B4630, 0), rgb(0x5B4630, 0), rgb(0x5B4630, .24)],
        [0, .82, 1],
      ),
  );
  c.restore();

  // Hoop: the inner ring just shows, the outer ring is a lathe-turned beech band with a bevel.
  void ring(double r0, double r1, List<int> stops) {
    final band = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: center, radius: r1))
      ..addOval(Rect.fromCircle(center: center, radius: r0));
    c.drawPath(
      band,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          r1,
          [for (final s in stops) rgb(s)],
          [r0 / r1, (r0 + (r1 - r0) * .3) / r1, (r0 + (r1 - r0) * .7) / r1, 1],
        ),
    );
  }

  ring(fabricR - 1, fabricR + 4, [0x9A6B3A, 0xC9995F, 0xD8AE76, 0xB07C45]);
  ring(fabricR + 3, hoopR, [0x8E5F31, 0xD9AD73, 0xE8C38E, 0xA8733E]);
  final ringGrain = CrossStitchInputResources.ringGrain;
  if (ringGrain != null) {
    final band = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: center, radius: hoopR))
      ..addOval(Rect.fromCircle(center: center, radius: fabricR + 3));
    c
      ..save()
      ..clipPath(band)
      ..drawImageRect(
        ringGrain,
        const Rect.fromLTWH(0, 0, 400, 400),
        Rect.fromCenter(center: center, width: 400, height: 400),
        Paint()
          ..blendMode = BlendMode.multiply
          ..color = const Color.fromRGBO(255, 255, 255, .18)
          ..filterQuality = FilterQuality.low,
      )
      ..restore();
  }
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  c.drawCircle(
    Offset(cx, cy - .5),
    hoopR - 1.2,
    edge..color = rgb(0xFFF4E0, .45),
  );
  c.drawCircle(
    Offset(cx, cy + .5),
    fabricR + 3.2,
    edge..color = rgb(0x5E3D1E, .45),
  );

  // The brass screw clamp at the top: two wooden lugs and a turned screw through them.
  final top = cy - hoopR;
  for (final dx in const [-11.0, 3.0]) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx + dx, top - 13, 8, 22),
      const Radius.circular(2.5),
    );
    c.drawRRect(r.shift(const Offset(.5, 2.5)), _blur(rgb(0x4A3220, .3), 3));
    c.drawRRect(
      r,
      Paint()
        ..shader = _linear(
          Offset(0, top - 12),
          Offset(0, top + 12),
          [0xE7C18B, 0xC4915A, 0x9C6B39],
          [0, .55, 1],
        ),
    );
  }
  final brass = _linear(
    Offset(0, top - 9),
    Offset(0, top - 1),
    [0xFFF0B8, 0xD9A93E, 0x8D6418, 0xC99733],
    [0, .35, .75, 1],
  );
  for (final r in [
    Rect.fromLTWH(cx - 22, top - 9, 44, 8),
    Rect.fromLTWH(cx + 20, top - 12, 9, 14),
  ]) {
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      Paint()..shader = brass,
    );
  }
  final thread = Path();
  for (var k = 0; k < 9; k++) {
    final x = cx - 20 + k * 4.6;
    thread
      ..moveTo(x, top - 8.5)
      ..lineTo(x + 1.6, top - 1.5);
  }
  c.drawPath(
    thread,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..color = rgb(0x6E4E14, .6),
  );

  // The printed border, already worked.
  final b = CrossStitchFont.border();
  stitches.stitches(
    c,
    g,
    b.$1,
    b.$2,
    present: b.$1.length.toDouble(),
    rgb: StitchArt.borderRGB,
    alpha: 1,
  );
  return recorder.endRecording();
}

/// SF Symbols' `chevron.left` at 17 pt semibold, as a stroke.
Path chevronLeft(Offset c) => Path()
  ..moveTo(c.dx + 3.4, c.dy - 7.6)
  ..lineTo(c.dx - 4.2, c.dy)
  ..lineTo(c.dx + 3.4, c.dy + 7.6);
