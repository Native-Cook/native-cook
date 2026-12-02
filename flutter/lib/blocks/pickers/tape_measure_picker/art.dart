import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// The screen's geometry (TapeMeasurePickerGeo).
class TapeGeo {
  TapeGeo(this.w, this.h)
    : tapeY = h * .6,
      caseS = math.min(170, w * .43),
      caseY = h * .6 - 24 - math.min(170, w * .43) / 2,
      mouthX = 14 + math.min(170, w * .43) - 4,
      readX = 14 + math.min(170, w * .43) - 4 + 22;
  final double w, h, tapeY, caseS, caseY, mouthX, readX;
  static const tapeH = 72.0, caseX = 14.0;
}

/// The tape measure seen from above (TapeMeasurePickerArt.swift): the paper and the case (with the
/// red hairline) baked once, the tape drawn per frame from the value.
abstract final class TapeArt {
  static Color c(int hex, [double a = 1]) => rgb(hex, a);

  static Paint _linear(
    double x0,
    double y0,
    double x1,
    double y1,
    List<(int, double, double)> stops,
  ) => Paint()
    ..shader = ui.Gradient.linear(
      Offset(x0, y0),
      Offset(x1, y1),
      [for (final s in stops) c(s.$1, s.$2)],
      [for (final s in stops) s.$3],
    );

  static Paint _radial(
    double x,
    double y,
    double r,
    List<(int, double, double)> stops,
  ) => Paint()
    ..shader = ui.Gradient.radial(
      Offset(x, y),
      r,
      [for (final s in stops) c(s.$1, s.$2)],
      [for (final s in stops) s.$3],
    );

  static Paint _blur(Color color, double sigma) => Paint()
    ..color = color
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);

  static Paint _stroke(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..color = color;

  static RRect _rr(double x, double y, double w, double h, double r) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));

  static double _hash(double i) {
    final s = math.sin(i * 12.9898) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// The paper with grain and a soft window light, and the case with the hairline, as two images at
  /// [scale] pixels per point.
  static (ui.Image, ui.Image) render(TapeGeo g, double scale) {
    ui.Image bake(void Function(Canvas) draw) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(scale);
      draw(canvas);
      return recorder.endRecording().toImageSync(
        (g.w * scale).ceil(),
        (g.h * scale).ceil(),
      );
    }

    return (
      bake((canvas) => _background(canvas, g)),
      bake((canvas) {
        _case(canvas, g);
        _hairline(canvas, g);
      }),
    );
  }

  static void _background(Canvas canvas, TapeGeo g) {
    final all = Rect.fromLTWH(0, 0, g.w, g.h);
    canvas.drawRect(
      all,
      _linear(0, 0, 0, g.h, const [
        (0xF4F1EB, 1, 0),
        (0xECE7DE, 1, .55),
        (0xE3DDD1, 1, 1),
      ]),
    );
    canvas.drawRect(
      all,
      _radial(g.w * .15, g.h * .05, g.w * 1.1, const [
        (0xFFFDF8, .7, 0),
        (0xFFFDF8, 0, 1),
      ]),
    );
    final edge = g.tapeY - g.caseS * .95;
    canvas.drawRect(
      Rect.fromLTWH(0, edge, g.w, g.h - edge),
      _linear(0, edge, 0, g.h, const [
        (0xD9D2C4, 0, 0),
        (0xD9D2C4, .35, .3),
        (0xD2CABB, .5, 1),
      ]),
    );
    // Paper grain as one batch of faint specks.
    final n = (g.w * g.h / 16).floor();
    final points = <Offset>[];
    for (var i = 0; i < n; i++) {
      points.add(
        Offset(
          _hash(i * 1.37 + .5) * g.w + .5,
          _hash(i * 2.11 + 7.3) * g.h + .5,
        ),
      );
    }
    canvas.drawPoints(
      ui.PointMode.points,
      points,
      Paint()
        ..color = c(0x5A4A30, .06)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.butt,
    );
  }

  static void _screw(Canvas canvas, double x, double y, double r, double turn) {
    canvas.drawCircle(Offset(x, y + .8), r + .6, _blur(c(0x5A3A00, .45), .8));
    canvas.drawCircle(
      Offset(x, y),
      r,
      _radial(x - r * .4, y - r * .5, r * 1.7, const [
        (0xFFFFFF, 1, 0),
        (0xB9BEC5, 1, .45),
        (0x5D636B, 1, 1),
      ]),
    );
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(turn * math.pi / 180);
    final p = _stroke(c(0x2B2E33, .85), 1);
    canvas.drawLine(Offset(-r * .6, 0), Offset(r * .6, 0), p);
    canvas.drawLine(Offset(0, -r * .6), Offset(0, r * .6), p);
    canvas.restore();
  }

  static void _case(Canvas canvas, TapeGeo g) {
    final x = TapeGeo.caseX, y = g.caseY, s = g.caseS;
    final cx = x + s / 2, cy = y + s / 2;
    canvas.drawRRect(
      _rr(x + 4, y + 14, s - 4, s - 6, 36),
      _blur(c(0x3B2C14, .24), 14),
    );
    canvas.drawRRect(
      _rr(x + 1, y + 3, s - 2, s - 2, 36),
      _blur(c(0x2A1E0C, .32), 3),
    );
    canvas.drawRRect(
      _rr(x - 7, cy - 46, 30, 92, 7),
      _linear(x - 7, 0, x + 23, 0, const [
        (0x6C727A, 1, 0),
        (0xD9DDE2, 1, .3),
        (0x8A9098, 1, .6),
        (0x4A4F56, 1, 1),
      ]),
    );
    canvas.drawRRect(
      _rr(cx + 6, y - 7, 38, 16, 7),
      _linear(0, y - 7, 0, y + 9, const [
        (0x4A4C51, 1, 0),
        (0x2A2B2F, 1, .5),
        (0x1B1C1F, 1, 1),
      ]),
    );
    canvas.drawLine(
      Offset(cx + 12, y - 4.5),
      Offset(cx + 38, y - 4.5),
      _stroke(c(0xFFFFFF, .18), 1),
    );
    canvas.drawRRect(
      _rr(x, y, s, s, 36),
      _linear(0, y, 0, y + s, const [
        (0x3C3D42, 1, 0),
        (0x2A2B2F, 1, .3),
        (0x1F2023, 1, .7),
        (0x161719, 1, 1),
      ]),
    );
    canvas.drawRRect(
      _rr(x + .5, y + .5, s - 1, s - 1, 35.5),
      _stroke(c(0xFFFFFF, .12), 1),
    );
    final ridge = _stroke(c(0x0E0F10, .6), 1.6),
        ridgeLight = _stroke(c(0xFFFFFF, .08), .8);
    for (var k = 0; k < 7; k++) {
      final yy = cy - 33 + k * 11;
      canvas.drawLine(Offset(x + 3, yy), Offset(x + 9, yy), ridge);
      canvas.drawLine(
        Offset(x + 3, yy + 1.4),
        Offset(x + 9, yy + 1.4),
        ridgeLight,
      );
    }
    const inset = 11.0;
    final fx = x + inset, fy = y + inset, fs = s - inset * 2;
    canvas.drawRRect(_rr(fx, fy + 1.5, fs, fs, 26), _blur(c(0x000000, .45), 2));
    final face = _rr(fx, fy, fs, fs, 26);
    canvas.drawRRect(
      face,
      _linear(fx, fy, fx + fs, fy + fs, const [
        (0xFFE36D, 1, 0),
        (0xFAC929, 1, .35),
        (0xEEAE17, 1, .7),
        (0xCF8D0C, 1, 1),
      ]),
    );
    canvas.drawRRect(
      face,
      _radial(fx + fs * .28, fy + fs * .22, fs * .75, const [
        (0xFFFBE6, .55, 0),
        (0xFFF4C0, 0, 1),
      ]),
    );
    canvas.drawRRect(
      _rr(fx + .7, fy + .7, fs - 1.4, fs - 1.4, 25.3),
      _stroke(c(0xFFFBE8, .6), 1.2),
    );
    canvas.drawRRect(
      _rr(fx + 1, fy + 2, fs - 2, fs - 3, 25),
      _stroke(c(0x8A5A00, .18), 1),
    );
    canvas.drawCircle(
      Offset(cx, cy + 1),
      fs * .33,
      _stroke(c(0xFFF6CC, .55), 1.4),
    );
    canvas.drawCircle(Offset(cx, cy), fs * .33, _stroke(c(0x8A5800, .35), 1.4));
    // The brand (invented): letter-spaced, an embossed light copy 0.8 pt below the ink.
    TextPainter brand(Color color) => textPainter(
      'FITLINE',
      typeStyle(15, color, weight: FontWeight.w800, kerning: 2.2),
    );
    void centred(TextPainter t, double px, double py) =>
        t.paint(canvas, Offset(px - t.width / 2, py - t.height / 2));
    centred(brand(c(0xFFF8D8, .55)), cx + 1.1, cy + 4.8 - 15 * .355);
    centred(brand(c(0x5C3C02, .82)), cx + 1.1, cy + 4 - 15 * .355);
    centred(
      textPainter(
        '3 m · 10 ft',
        typeStyle(10, c(0x6B4705, .7), weight: FontWeight.w600),
      ),
      cx,
      cy + 19 - 10 * .355,
    );
    const sIn = 15.0;
    _screw(canvas, fx + sIn, fy + sIn, 4.6, 20);
    _screw(canvas, fx + fs - sIn, fy + sIn, 4.6, 65);
    _screw(canvas, fx + sIn, fy + fs - sIn, 4.6, 40);
    _screw(canvas, fx + fs - sIn, fy + fs - sIn, 4.6, 5);
    // The mouth: a chrome guide where the tape comes out.
    final my = g.tapeY - TapeGeo.tapeH / 2 - 7, mh = TapeGeo.tapeH + 14;
    canvas.drawRRect(
      _rr(x + s - 10, my + 2, 20, mh, 5),
      _blur(c(0x000000, .35), 2.5),
    );
    canvas.drawRRect(
      _rr(x + s - 10, my, 20, mh, 5),
      _linear(0, my, 0, my + mh, const [
        (0xF1F3F5, 1, 0),
        (0xA2A8B0, 1, .3),
        (0xE0E3E7, 1, .55),
        (0x6D737B, 1, .85),
        (0x3D4248, 1, 1),
      ]),
    );
    canvas.drawLine(
      Offset(x + s + 8.5, my + 6),
      Offset(x + s + 8.5, my + mh - 6),
      _stroke(c(0x1D1F22, .8), 1.6),
    );
  }

  /// The red hairline that reads the value, with its little pointer tab.
  static void _hairline(Canvas canvas, TapeGeo g) {
    final top = g.tapeY - TapeGeo.tapeH / 2 - 18,
        bottom = g.tapeY + TapeGeo.tapeH / 2 + 14;
    final a = Offset(g.readX, top + 6), b = Offset(g.readX, bottom);
    canvas.drawLine(
      a,
      b,
      _stroke(c(0xE2342A, .28), 1.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    canvas.drawLine(a, b, _stroke(c(0xD92B20), 1.4));
    final tab = Path()
      ..moveTo(g.readX - 6, top - 3)
      ..lineTo(g.readX + 6, top - 3)
      ..lineTo(g.readX + 6, top + 2)
      ..lineTo(g.readX, top + 8)
      ..lineTo(g.readX - 6, top + 2)
      ..close();
    canvas.drawPath(tab, _blur(c(0x5A0C06, .3), 1.5));
    canvas.drawPath(
      tab,
      _linear(0, top - 3, 0, top + 8, const [
        (0xF05247, 1, 0),
        (0xD42A1F, 1, .5),
        (0xA81C13, 1, 1),
      ]),
    );
  }

  static const tapeColors = [
    Color(0xFFC28F05),
    Color(0xFFEEBD18),
    Color(0xFFFFDC45),
    Color(0xFFFFF1A0),
    Color(0xFFF7C923),
    Color(0xFFE3AD10),
    Color(0xFFB07F04),
  ];
  static const tapeStops = [0.0, .1, .3, .38, .5, .82, 1.0];
}

/// The tape for value v, per frame: shadow, cupped body, ticks, numbers and lips, displaced by a wave
/// of height [amp] travelling at [phase]. Paths and paints are reused between frames.
class TapePainterKit {
  final body = Path(),
      lipTop = Path(),
      lipBottom = Path(),
      thin = Path(),
      thick = Path();
  final _ys = <double>[];
  static final _shadow = TapeArt._blur(TapeArt.c(0x4A3410, .24), 5);
  static final _contact = TapeArt._blur(TapeArt.c(0x3A2808, .3), 1.5);
  static final _thin = TapeArt._stroke(TapeArt.c(0x1D1A14, .82), .8);
  static final _thick = TapeArt._stroke(TapeArt.c(0x1D1A14, .95), 1.5);
  static final _lipTop = TapeArt._stroke(TapeArt.c(0xFFF6C8, .75), .9);
  static final _lipBottom = TapeArt._stroke(TapeArt.c(0x6E4C00, .55), .9);
  final _fill = Paint();
  double _gradientTop = double.nan;

  void draw(Canvas canvas, TapeGeo g, double v, double amp, double phase) {
    final x0 = g.mouthX - 26, x1 = g.w + 12;
    final top = g.tapeY - TapeGeo.tapeH / 2;
    final span = math.max(1.0, x1 - g.mouthX);
    double wave(double x) {
      if (amp < .01 || x <= g.mouthX) return 0;
      final e = math.pow(math.min((x - g.mouthX) / span, 1.0), 1.3);
      return amp *
          e *
          math.sin(
            (x - g.mouthX) / TapeMotion.waveLength * math.pi * 2 - phase,
          );
    }

    body.reset();
    lipTop.reset();
    lipBottom.reset();
    _ys.clear();
    var i = 0;
    for (var x = x0; x <= x1; x += 6, i++) {
      final d = wave(x);
      _ys.add(d);
      if (i == 0) {
        body.moveTo(x, top + d);
        lipTop.moveTo(x, top + .6 + d);
        lipBottom.moveTo(x, top + TapeGeo.tapeH - .6 + d);
      } else {
        body.lineTo(x, top + d);
        lipTop.lineTo(x, top + .6 + d);
        lipBottom.lineTo(x, top + TapeGeo.tapeH - .6 + d);
      }
    }
    for (var k = _ys.length - 1; k >= 0; k--) {
      body.lineTo(x0 + k * 6, top + TapeGeo.tapeH + _ys[k]);
    }
    body.close();

    canvas.save();
    canvas.translate(0, 6);
    canvas.drawPath(body, _shadow);
    canvas.translate(0, -4.5);
    canvas.drawPath(body, _contact);
    canvas.restore();
    if (_gradientTop != top) {
      _gradientTop = top;
      _fill.shader = ui.Gradient.linear(
        Offset(0, top),
        Offset(0, top + TapeGeo.tapeH),
        TapeArt.tapeColors,
        TapeArt.tapeStops,
      );
    }
    canvas.drawPath(body, _fill);

    const ppcm = TapeMotion.ppcm;
    final cHi = v + (g.readX - x0) / ppcm, cLo = v - (x1 - g.readX) / ppcm;
    thin.reset();
    thick.reset();
    final mStart = (math.max(0.0, cLo) * 10).ceil(), mEnd = (cHi * 10).floor();
    for (var m = mStart; m <= mEnd; m++) {
      final x = g.readX + (v - m / 10) * ppcm;
      final dy = wave(x);
      final cm = m % 10 == 0;
      final len = cm ? 22.0 : (m % 5 == 0 ? 15.0 : 9.0);
      final lenB = cm ? 12.0 : (m % 5 == 0 ? 9.0 : 5.5);
      final path = cm ? thick : thin;
      path
        ..moveTo(x, top + 1 + dy)
        ..lineTo(x, top + 1 + len + dy)
        ..moveTo(x, top + TapeGeo.tapeH - 1 + dy)
        ..lineTo(x, top + TapeGeo.tapeH - 1 - lenB + dy);
    }
    canvas.drawPath(thin, _thin);
    canvas.drawPath(thick, _thick);

    // A large number under every fifth centimetre line, every tenth in red.
    for (var n = (cLo / 5).ceil() * 5; n <= cHi + 2; n += 5) {
      if (n <= 0 || n > 245) continue;
      final x = g.readX + (v - n) * ppcm;
      final red = n % 10 == 0;
      final size = red ? 19.0 : 17.0;
      final t = textPainter(
        '$n',
        typeStyle(
          size,
          red ? const Color(0xFFC8261C) : const Color(0xFF1D1A14),
          weight: red ? FontWeight.w800 : FontWeight.w700,
        ),
      );
      t.paint(
        canvas,
        Offset(
          x - t.width / 2,
          top + 50 - size * .355 + wave(x) - t.height / 2,
        ),
      );
    }
    canvas.drawPath(lipTop, _lipTop);
    canvas.drawPath(lipBottom, _lipBottom);
  }
}
