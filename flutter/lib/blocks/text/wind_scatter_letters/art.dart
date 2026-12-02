import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _H = WindScatterLettersMotion;

/// Static artwork: an autumn dusk sky over two ridges, the leaf, the wind streaks and the wind symbol.
abstract final class WindScatterLettersArt {
  static Color rgba(int r, int g, int b, double a) =>
      Color.fromRGBO(r, g, b, a);

  static const sky = [0x16151B, 0x25202A, 0x4A2D2C, 0x9A5333];
  static final cream = rgb(0xF4E7D4);
  static final creamSoft = rgba(244, 231, 212, .72);
  static final ember = rgb(0xE8A86C);
  static final leaves = [rgb(0xC4572E), rgb(0xD99A3A), rgb(0x8F2F23)];

  /// y of the near ridge's crest at x, shared by the art and the resting leaves.
  static double ridgeY(double x, double w, double h) =>
      h * .8 -
      18 * math.sin((x / w) * math.pi * 1.3 + .4) -
      7 * math.sin((x / w) * math.pi * 4.1 + 1.2);

  /// The sky and ridges, recorded once per size.
  static ui.Picture background(double w, double h) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final full = Rect.fromLTWH(0, 0, w, h);
    c.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h * .84),
          [for (final v in sky) rgb(v)],
          [0, .38, .72, 1],
        ),
    );
    c.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w * .72, h * .79),
          w * .75,
          [
            rgba(255, 170, 96, .42),
            rgba(232, 120, 70, .14),
            const Color(0x00000000),
          ],
          [0, .4, 1],
        ),
    );
    // Cloud bands.
    for (var i = 0; i < 5; i++) {
      final d = i.toDouble();
      final y = h * (.5 + .05 * d) + (_H.hash(d) - .5) * 20;
      final rect = Rect.fromLTWH(
        -40 + _H.hash(d + 3) * w * .4,
        y,
        w * (.6 + .5 * _H.hash(d + 7)),
        8 + 10 * _H.hash(d + 9),
      );
      c.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(10)),
        Paint()
          ..color = i.isOdd ? rgba(255, 190, 140, .07) : rgba(30, 20, 30, .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }
    // Ridges.
    final far = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w; x += 8) {
      far.lineTo(
        x,
        h * .75 -
            26 * math.sin((x / w) * math.pi * 2.2 + 2.1) -
            10 * math.sin((x / w) * 9.1),
      );
    }
    far
      ..lineTo(w, h)
      ..close();
    c.drawPath(
      far,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, h * .7), Offset(0, h), [
          rgb(0x3A2526),
          rgb(0x2A1D20),
        ]),
    );
    final near = Path()..moveTo(0, h);
    final rim = Path()..moveTo(0, ridgeY(0, w, h));
    for (var x = 0.0; x <= w; x += 6) {
      near.lineTo(x, ridgeY(x, w, h));
      if (x > 0) rim.lineTo(x, ridgeY(x, w, h));
    }
    near
      ..lineTo(w, h)
      ..close();
    c.drawPath(
      near,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, h * .76),
          Offset(0, h),
          [rgb(0x241619), rgb(0x170F12), rgb(0x0E0A0C)],
          [0, .4, 1],
        ),
    );
    c.drawPath(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, 0),
          [
            rgba(255, 170, 100, .05),
            rgba(255, 170, 100, .45),
            rgba(255, 170, 100, .2),
          ],
          [0, .72, 1],
        ),
    );
    // Grain and vignette.
    final dots = Float32List(1400 * 2);
    for (var i = 0; i < 1400; i++) {
      dots[i * 2] = _H.hash(i * 1.37) * w;
      dots[i * 2 + 1] = _H.hash(i * 2.71 + 5) * h;
    }
    c.drawRawPoints(
      ui.PointMode.points,
      dots,
      Paint()
        ..color = rgba(255, 240, 220, .035)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
    );
    c.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(w / 2, h * .42),
          h * .78,
          [
            const Color(0x00000000),
            const Color(0x38000000),
            const Color(0x99000000),
          ],
          [.45, .78, 1],
        ),
    );
    return recorder.endRecording();
  }

  /// The leaf blade, centred on (0, 0), pointing along +x.
  static final blade = Path()
    ..moveTo(-12, 0)
    ..cubicTo(-7, -7.5, 4, -8, 12, 0)
    ..cubicTo(4, 7.2, -7, 6.6, -12, 0)
    ..close();

  /// The stem and veins.
  static final rib = () {
    final p = Path()
      ..moveTo(-16, .8)
      ..quadraticBezierTo(-12, .3, -10, 0)
      ..lineTo(10, 0);
    for (final x in const [-5.0, 0.0, 5.0]) {
      p
        ..moveTo(x, 0)
        ..lineTo(x + 4, -3.6)
        ..moveTo(x, 0)
        ..lineTo(x + 4, 3.4);
    }
    return p;
  }();

  /// Faint wind streaks: long, slightly curved strokes across the upper half.
  static List<ui.PathMetric> streaks(double w, double h) => [
    for (var i = 0; i < 6; i++)
      (() {
        final d = i.toDouble();
        final y = h * (.2 + .1 * d) + (_H.hash(d * 4.1) - .5) * 30;
        final p = Path()
          ..moveTo(-20, y)
          ..cubicTo(
            w * .3,
            y - 30 * _H.hash(d + 2),
            w * .6,
            y + 26 * _H.hash(d + 5),
            w + 20,
            y - 12,
          );
        return p.computeMetrics().first;
      })(),
  ];

  /// SF Symbols' "wind" at 17 pt: three gusting strokes.
  static void windIcon(Canvas canvas, Offset origin, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..drawPath(
        Path()
          ..moveTo(1.5, 6)
          ..lineTo(10.5, 6)
          ..cubicTo(14, 6, 14, 1.5, 10.8, 1.8),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(1.5, 9.5)
          ..lineTo(13, 9.5)
          ..cubicTo(16.5, 9.5, 16.5, 14.5, 13.2, 14.2),
        paint,
      )
      ..drawLine(const Offset(1.5, 13), const Offset(7.5, 13), paint)
      ..restore();
  }
}

/// The headline laid out once: each glyph (origin on its baseline at its left edge), its pivot,
/// and every body's home. Owns its painters; rebuild it when fonts change.
class WindScatterLettersLayout {
  WindScatterLettersLayout(this.w, this.h, this.insetTop) {
    var widest = 0.0;
    for (final line in lines) {
      var sum = 0.0;
      for (final ch in line.split('')) {
        final p = _glyph(ch, maxSize, const Color(0xFFFFFFFF));
        sum += p.width;
        p.dispose();
      }
      widest = math.max(widest, sum);
    }
    size = widest > w - 48
        ? ((maxSize * (w - 48)) / widest).floorToDouble()
        : maxSize;
    b1 = insetTop + 92 + size * .95;
    b2 = b1 + size * .98;
    final cream = WindScatterLettersArt.cream;
    final farInk = Color.fromRGBO(236, 214, 190, 1);
    for (var li = 0; li < lines.length; li++) {
      var x = 24.0;
      for (final ch in lines[li].split('')) {
        final p = _glyph(ch, size, cream);
        final advance = p.width;
        if (ch != ' ') {
          near.add(p);
          far.add(_glyph(ch, size, farInk));
          ascents.add(
            p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
          );
          px.add(advance / 2);
          homes.add(
            WindScatterLettersHome(
              x + advance / 2,
              (li == 0 ? b1 : b2) - size * .34,
              1,
            ),
          );
        } else {
          p.dispose();
        }
        x += advance;
      }
    }
    glyphs = near.length;
    py = -size * .34;
    const at = [.07, .2, .35, .6, .79, .93];
    for (var j = 0; j < WindScatterLettersMotion.groundLeaves; j++) {
      final x = w * at[j];
      homes.add(
        WindScatterLettersHome(
          x,
          WindScatterLettersArt.ridgeY(x, w, h) - 3,
          .5,
        ),
      );
    }
    streaks = WindScatterLettersArt.streaks(w, h);
  }

  static const lines = ['Let it', 'drift'];
  static const maxSize = 96.0;

  final double w, h, insetTop;
  late final double size, b1, b2, py;
  late final int glyphs;
  final near = <TextPainter>[], far = <TextPainter>[];
  final ascents = <double>[], px = <double>[];
  final homes = <WindScatterLettersHome>[];
  late final List<ui.PathMetric> streaks;

  static TextPainter _glyph(String ch, double size, Color color) => TextPainter(
    text: TextSpan(
      text: ch,
      style: TextStyle(
        fontFamily: 'Georgia',
        fontFamilyFallback: const ['Times New Roman', 'serif'],
        fontSize: size,
        fontWeight: FontWeight.bold,
        fontStyle: FontStyle.italic,
        color: color,
        fontFeatures: const [
          ui.FontFeature.disable('kern'),
          ui.FontFeature.disable('liga'),
        ],
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  void dispose() {
    for (final p in [...near, ...far]) {
      p.dispose();
    }
  }
}
