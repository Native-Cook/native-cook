import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Archivo Expanded Black, bundled (OFL, `assets/Archivo-OFL.txt`).
const posterMorphCarouselFamily = 'PosterMorphCarouselArchivoExpandedBlack';

/// The five posters, drawn once per size as pictures with their own rounded corners.
/// Ported from Swift's `PosterMorphCarouselArtwork`.
abstract final class PosterMorphCarouselArtwork {
  // Each word the posters set, as Swift's unshaped run measures it at 100 pt with CoreText: the
  // glyphs' pen positions (advances rounded) and the ink width (glyph boxes rounded out, plus one
  // on every side). Flutter cannot report ink, so these are read from the font once.
  static const _runs = <String, (List<double>, double)>{
    '2026': ([0, 81, 162, 243], 319),
    'NOW': ([0, 101, 202], 320),
    'KILN 26': ([0, 99, 139, 218, 319, 348, 429], 502),
    'Kiln': ([0, 99, 133, 167], 235),
    'Next': ([0, 101, 182, 265], 311),
    'The new': ([0, 88, 167, 248, 277, 356, 437], 554),
    'way to': ([0, 117, 198, 273, 302, 357], 437),
    'build': ([0, 80, 159, 193, 227], 297),
    'is': ([0, 34], 102),
    'now': ([0, 79, 160], 273),
    'Make it': ([0, 118, 199, 276, 357, 386, 420], 466),
  };

  static double width(String s, [double size = 100]) =>
      _runs[s]!.$2 * size / 100;
  static double fit(String s, double target) => target / width(s) * 100;

  /// The five posters at w × h.
  static List<ui.Picture> posters(double w, double h) => [
    for (var i = 0; i < 5; i++) _poster(i, w, h),
  ];

  static ui.Picture _poster(int i, double w, double h) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(18),
      ),
    );
    switch (i) {
      case 0:
        _now(c, w, h);
      case 1:
        _next(c, w, h);
      case 2:
        _way(c, w, h);
      case 3:
        _isNow(c, w, h);
      default:
        _make(c, w, h);
    }
    return recorder.endRecording();
  }

  static void _background(Canvas c, double w, double h, int a, int b) {
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(w * .4, h), [
          rgb(a),
          rgb(b),
        ]),
    );
  }

  static void _blob(
    Canvas c,
    double x,
    double y,
    double r,
    int light,
    int deep,
  ) {
    final centre = Offset(x - r * .35, y - r * .4);
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..shader = ui.Gradient.radial(centre, r * 1.5, [rgb(light), rgb(deep)]),
    );
  }

  /// A soft orange glow: a 75 % disc under Core Image's Gaussian blur (radius 36 px at 2x).
  static void _soft(Canvas c, double x, double y, double r) {
    c.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..color = rgb(0xFFAA28, .75)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
  }

  static final _painters = <(String, double, int), TextPainter>{};

  /// One glyph set on its own, as Skia's unshaped `drawText` does.
  static TextPainter _glyph(String ch, double size, int argb) =>
      _painters[(ch, size, argb)] ??= TextPainter(
        text: TextSpan(
          text: ch,
          style: TextStyle(
            fontFamily: posterMorphCarouselFamily,
            fontSize: size,
            color: Color(argb),
            fontFeatures: const [
              ui.FontFeature.disable('kern'),
              ui.FontFeature.disable('liga'),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();

  /// Fonts arrived or the posters were redrawn: drop the measured glyphs.
  static void clear() {
    for (final p in _painters.values) {
      p.dispose();
    }
    _painters.clear();
  }

  /// [text] with its baseline at [y], its pen starting at [x].
  static void _word(
    Canvas c,
    String text,
    double x,
    double y,
    double size, {
    int ink = 0xFFFFFF,
    double alpha = 1,
    bool gradientInk = false,
    double width = 0,
  }) {
    final positions = _runs[text]!.$1;
    final chars = text.split('');
    if (gradientInk) {
      // Skia applies this shader in the size-100 text space: 0 ... width there.
      final shader = ui.Gradient.linear(
        Offset(x, 0),
        Offset(x + width * size / 100, 0),
        [rgb(0x5BE7FF), rgb(0xB48CFF), rgb(0xFFFFFF)],
        const [0, .5, 1],
      );
      c.saveLayer(null, Paint());
      for (var i = 0; i < chars.length; i++) {
        paintBaseline(
          c,
          _glyph(chars[i], size, 0xFFFFFFFF),
          x + positions[i] * size / 100,
          y,
        );
      }
      c.drawPaint(
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.srcIn,
      );
      c.restore();
      return;
    }
    final argb = rgb(ink, alpha).toARGB32();
    for (var i = 0; i < chars.length; i++) {
      paintBaseline(
        c,
        _glyph(chars[i], size, argb),
        x + positions[i] * size / 100,
        y,
      );
    }
  }

  static void _now(Canvas c, double w, double h) {
    _background(c, w, h, 0x2F5BFF, 0x62B6FF);
    _blob(c, w * .3, h * .22, w * .32, 0xFFE07A, 0xFF7A00);
    _blob(c, w * .72, h * .12, w * .2, 0xFFD36B, 0xF29100);
    _soft(c, w * .85, h * .45, w * .16);
    _word(c, '2026', 20, h * .64, 34);
    _word(c, 'NOW', 18, h * .88, fit('NOW', w - 36));
    _word(c, 'KILN 26', 20, h - 18, 11, alpha: .85);
  }

  static void _next(Canvas c, double w, double h) {
    _background(c, w, h, 0xFFFFFF, 0xF4F1EC);
    _blob(c, w * .25, h * .15, w * .2, 0xFFB15C, 0xFF6A2B);
    _blob(c, w * .5, h * .2, w * .24, 0xB48CFF, 0x5B2BE8);
    _blob(c, w * .78, h * .12, w * .18, 0xFF8AC4, 0xE8207A);
    _blob(c, w * .35, h * .33, w * .12, 0xFF9A9A, 0xD8264A);
    c.drawRect(
      Rect.fromLTWH(w * .16, h * .62, w * .1, h * .38),
      Paint()..color = rgb(0x3D7BFF),
    );
    _blob(c, w * .7, h * .95, w * .28, 0xFFE36B, 0xFF9E1A);
    _blob(c, w * .42, h * .98, w * .16, 0xFF6B8B, 0xD11A4A);
    _word(c, 'Kiln', 24, h * .43, 18, ink: 0x5F6368);
    _word(c, 'Next', 22, h * .56, fit('Next', w * .6), ink: 0x111111);
  }

  static void _way(Canvas c, double w, double h) {
    _background(c, w, h, 0xFF5FA2, 0xFF9E2B);
    _blob(c, w * .42, h * .42, w * .3, 0x7CFFB8, 0x00A86B);
    _blob(c, w * .7, h * .6, w * .26, 0x64E1FF, 0x0072FF);
    _blob(c, w * .3, h * .7, w * .24, 0x9BFF6B, 0x1DB954);
    _blob(c, w * .65, h * .3, w * .18, 0x5BE7C4, 0x008F7A);
    final size = fit('The new', w - 40);
    _word(c, 'The new', 20, h * .16, size);
    _word(c, 'way to', w - 20 - width('way to', size), h * .56, size);
    _word(c, 'build', 20, h - 24, size);
  }

  static void _isNow(Canvas c, double w, double h) {
    _background(c, w, h, 0x1C1C1F, 0x121214);
    final plus = Paint()
      ..color = rgb(0x7CFF4D)
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(w * .8, h * .08), Offset(w * .8, h * .22), plus);
    c.drawLine(Offset(w * .73, h * .15), Offset(w * .87, h * .15), plus);
    // The ring: a sweep from pink through yellow and blue back to pink, starting at three o'clock.
    final centre = Offset(w * .52, h * .16);
    c.drawCircle(
      centre,
      w * .09,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..shader = ui.Gradient.sweep(
          centre,
          [rgb(0xFF5FA2), rgb(0xFFD54D), rgb(0x6BB8FF), rgb(0xFF5FA2)],
          const [0, 1 / 3, 2 / 3, 1],
        ),
    );
    for (var i = 0; i < 4; i++) {
      final angle = i * math.pi / 2 + math.pi / 4;
      _blob(
        c,
        w * .66 + math.cos(angle) * 16,
        h * .27 + math.sin(angle) * 16,
        15,
        0xFFB84D,
        0xFF7A00,
      );
    }
    final dots = Paint()..color = rgb(0x3D6BFF);
    for (var i = 0; i < 5; i++) {
      for (var j = 0; j < 5; j++) {
        if ((i + j * 2) % 3 == 0) continue;
        c.drawRect(
          Rect.fromLTWH(w * .1 + i * 12, h * .1 + j * 12, 10, 10),
          dots,
        );
      }
    }
    final size = fit('now', w - 40);
    _word(c, 'is', (w - width('is', size)) / 2, h * .68, size);
    _word(c, 'now', 20, h - 24, size, gradientInk: true, width: w);
  }

  static void _band(Canvas c, List<double> p, int ink) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    c.drawPath(path..close(), Paint()..color = rgb(ink));
  }

  static void _tube(
    Canvas c,
    List<double> p,
    double width,
    int light,
    int deep,
  ) {
    final path = Path()
      ..moveTo(p[0], p[1])
      ..cubicTo(p[2], p[3], p[4], p[5], p[6], p[7]);
    // A vertical gradient over [y0 − width, y0 + width], mirrored beyond each end.
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..shader = ui.Gradient.linear(
          Offset(0, p[1] - width),
          Offset(0, p[1] + width),
          [rgb(light), rgb(deep)],
          null,
          TileMode.mirror,
        ),
    );
  }

  static void _make(Canvas c, double w, double h) {
    _background(c, w, h, 0x3B2BFF, 0x5E8BFF);
    _band(c, [0, h * .15, w * .45, 0, w, h * .55, w, h * .85], 0xFFC21A);
    _band(c, [0, h * .6, w * .5, h * .45, w * .4, h, 0, h], 0xFF8AC4);
    _tube(
      c,
      [w * .15, h * .38, w * .4, h * .1, w * .75, h * .2, w * .7, h * .45],
      54,
      0xFF8A94,
      0xE81A3A,
    );
    _tube(
      c,
      [w * .7, h * .45, w * .66, h * .65, w * .4, h * .6, w * .35, h * .72],
      44,
      0xFFC8E2,
      0xF06AA8,
    );
    _blob(c, w * .2, h * .4, 40, 0x8FB8FF, 0x2F5BFF);
    _word(c, 'Make it', 20, h - 28, fit('Make it', w - 40));
  }
}
