import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlassPayMorphMotion;

const _noKern = [
  FontFeature.disable('kern'),
  FontFeature.disable('liga'),
  FontFeature.disable('calt'),
];

/// A line of Outfit set like the Swift build's glyph outlines: no kerning, a tracking between glyphs.
class _Line {
  const _Line(this.text, this.weight, this.size, [this.tracking = 0]);
  final String text, weight;
  final double size, tracking;

  TextStyle style(double alpha) => TextStyle(
    fontFamily: 'GlassPayMorphOutfit$weight',
    fontSize: size,
    letterSpacing: tracking,
    fontFeatures: _noKern,
    color: rgb(0xFFFFFF, (alpha * 50).round() / 50),
  );

  TextPainter painter([double alpha = 1]) => textPainter(text, style(alpha));

  /// The run's width without the tracking after its last glyph.
  double get width => painter().width - tracking;

  void draw(Canvas c, double x, double base, double alpha) {
    if (alpha <= .003) return;
    paintBaseline(c, painter(alpha), x - tracking / 2, base);
  }
}

const _number = [
  _Line('8104', 'Light', 18.4),
  _Line('2267', 'Light', 18.4),
  _Line('5390', 'Light', 18.4),
  _Line('4417', 'Light', 18.4),
];
const _name = _Line('NOA LINDGREN', 'Regular', 12, .4);
const _brand = _Line('solune', 'SemiBold', 18, -.2);
const _last4 = _Line('•••• 4417', 'Regular', 14, .6);
const _captions = [
  _Line('Hold near reader', 'Medium', 17),
  _Line('or tap the card', 'Regular', 14),
  _Line('Paid \$24.80', 'Medium', 17),
  _Line('Juniper & Rye · 09:41', 'Regular', 14),
];

// dart format off
const _chipLines = <List<double>>[
  [0.05, 0.24, 0.4, 0.24, 0.4, 1.0], [0.05, 0.47, 0.22, 0.47], [0.05, 0.75, 0.4, 0.75],
  [0.61, 0.0, 0.61, 0.58, 0.63, 0.65, 0.68, 0.69, 0.75, 0.7, 1.0, 0.7],
  [0.61, 0.24, 1.0, 0.24], [0.61, 0.47, 1.0, 0.47],
];
// dart format on

/// The printed face of the card in its own 282 x 168 space under the card's homography, the pay
/// pulse and the screen's chrome (GlassPayMorphFace.swift, GlassPayMorphFrame.swift).
class GlassPayMorphFace {
  final _matrix = Float64List(9);
  final _storage = Float64List(16);
  final _inverse = Float64List(9);
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.3
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _fill = Paint();
  final _pulse = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  final _layer = Paint();
  final _path = Path();
  final _numberX = Float64List(4);
  double _numberKey = -1;

  static Rect _circle(double x, double y, double r) =>
      Rect.fromCircle(center: Offset(x, y), radius: r);

  void _arc(
    Canvas c,
    double x,
    double y,
    double r,
    double start,
    double sweep,
  ) {
    c.drawArc(
      _circle(x, y, r),
      start * math.pi / 180,
      sweep * math.pi / 180,
      false,
      _stroke,
    );
  }

  void _layoutNumber() {
    final w0 = _number[0].painter().width;
    if (w0 == _numberKey) return;
    var x = 37.5;
    for (var i = 0; i < 4; i++) {
      _numberX[i] = x;
      x += _number[i].width + 8.4;
    }
    _numberKey = w0;
  }

  void paint(Canvas canvas, GlassPayMorphScene s) {
    _M.cardMatrix(s, _matrix);
    final sx = s.w / 282, sy = s.h / 168, m = _matrix, st = _storage;
    st.fillRange(0, 16, 0);
    st[0] = m[0] * sx;
    st[1] = m[3] * sx;
    st[3] = m[6] * sx;
    st[4] = m[1] * sy;
    st[5] = m[4] * sy;
    st[7] = m[7] * sy;
    st[10] = 1;
    st[12] = m[2];
    st[13] = m[5];
    st[15] = m[8];
    canvas.save();
    canvas.transform(st);
    if (s.contactless * s.face > .003) {
      _stroke.color = rgb(0xFFFFFF, .92 * s.contactless * s.face);
      const sweep = 2 * .86 * 180 / math.pi;
      for (final r in const [4.2, 7.7, 11.2]) {
        _arc(canvas, 29, 38, r, 180 - sweep / 2, sweep);
      }
    }
    if (s.textChip * s.face > .003) {
      _stroke.color = rgb(0xFFFFFF, .92 * s.textChip * s.face);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(43.5, 23.5, 29.5, 29.5),
          const Radius.circular(8.5),
        ),
        _stroke,
      );
      if (s.chipLines > .001) {
        for (final line in _chipLines) {
          _trimmed(line, s.chipLines);
          canvas.drawPath(_path, _stroke);
        }
      }
      if (s.rings > .001) {
        _arc(canvas, 229, 38.5, 15.5, -60, 359.9 * s.rings);
        _arc(canvas, 212, 32.9, 10.6, 120, 359.9 * s.rings);
      }
    }
    _drawNumber(canvas, s);
    _name.draw(canvas, 37.5, 135, .92 * s.textName * s.face);
    canvas.restore();
  }

  void _trimmed(List<double> pts, double trim) {
    _path.reset();
    double px(int i) => 43.5 + pts[i * 2] * 29.5;
    double py(int i) => 23.5 + pts[i * 2 + 1] * 29.5;
    final n = pts.length ~/ 2;
    _path.moveTo(px(0), py(0));
    var total = 0.0;
    for (var i = 1; i < n; i++) {
      total += math.sqrt(
        math.pow(px(i) - px(i - 1), 2) + math.pow(py(i) - py(i - 1), 2),
      );
    }
    var left = total * trim;
    for (var i = 1; i < n && left > 0; i++) {
      final ax = px(i - 1), ay = py(i - 1), bx = px(i), by = py(i);
      final length = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
      final k = math.min(1.0, left / length);
      _path.lineTo(ax + (bx - ax) * k, ay + (by - ay) * k);
      left -= length;
    }
  }

  void _drawNumber(Canvas canvas, GlassPayMorphScene s) {
    _layoutNumber();
    final t = s.t;
    final condensing = t >= 1.04 && t < _M.expand0;
    final rolling = t >= 3.31 && t < _M.expand1;
    var lensX = 0.0, lensY = 0.0;
    if (condensing) {
      final m = _inverse;
      _M.cardInverse(s, m);
      final z = m[6] * 184 + m[7] * 408 + m[8];
      lensX = ((m[0] * 184 + m[1] * 408 + m[2]) / z + s.w / 2) * 282 / s.w;
      lensY = ((m[3] * 184 + m[4] * 408 + m[5]) / z + s.h / 2) * 168 / s.h;
    }
    for (var i = 0; i < 4; i++) {
      final line = _number[i], gx = _numberX[i];
      final lw = line.width;
      final cx = gx + lw / 2, cy = 110 - 18.4 * .36;
      if (condensing) {
        final d0 = 1.04 + i * .025 + (i == 3 ? .05 : 0);
        final k = _M.easeInOutCubic(_M.seg(t, d0, d0 + .13));
        final run = _M.easeInOutCubic(
          _M.seg(t, d0 + .13 * .75, d0 + .13 * .75 + .12),
        );
        if (k < 1) {
          canvas.save();
          canvas.translate(cx, cy);
          canvas.scale(1 - .92 * k, 1 - .55 * k);
          canvas.translate(-cx, -cy);
          final alpha = .92 * s.face * (1 - .5 * k);
          if (k > .01) {
            canvas.saveLayer(
              Rect.fromLTWH(gx - 12, 110 - 30, lw + 24, 44),
              _layer
                ..imageFilter = ui.ImageFilter.blur(
                  sigmaX: 2 * k,
                  sigmaY: 2 * k,
                  tileMode: TileMode.decal,
                ),
            );
            line.draw(canvas, gx, 110, alpha);
            canvas.restore();
          } else {
            line.draw(canvas, gx, 110, alpha);
          }
          canvas.restore();
        }
        if (k > .45 && run < 1) {
          final f = _M.clamp01((k - .45) / .3);
          final a = f * f * (3 - 2 * f) * (1 - run * run * run);
          final x = cx + (lensX - cx) * run, y = cy + (lensY - cy) * run;
          final r = 1.8 * (1 - .4 * run);
          _fill.color = rgb(0xFFFFFF, .92 * s.face * a);
          canvas.drawCircle(Offset(x, y), r, _fill);
        }
      } else if (rolling) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTWH(gx - 2, 110 - 18.4 * .95, lw + 4, 18.4 * 1.2),
        );
        var x = gx;
        for (var j = 0; j < line.text.length; j++) {
          final d0 = 3.31 + (i * 4 + j) * .008;
          final e = _M.easeOutCubic(_M.seg(t, d0, d0 + .13));
          final glyph = textPainter(line.text[j], line.style(.92 * s.face));
          paintBaseline(canvas, glyph, x, 110 + (1 - e) * 18.4 * 1.05);
          x += glyph.width;
        }
        canvas.restore();
      } else {
        line.draw(canvas, gx, 110, .92 * s.textNumber * s.face);
      }
    }
  }

  void paintPulse(Canvas canvas, GlassPayMorphScene s) {
    if (s.pulse < 0 || s.pulse > .75) return;
    final pulse = _pulse;
    for (var i = 0; i < 3; i++) {
      final u = (s.pulse - i * .09) / .5;
      if (u <= 0 || u >= 1) continue;
      final e = _M.easeOutCubic(u), r = 100 + 52 * e;
      pulse.color = rgb(0xFFFFFF, .5 * (1 - e) * _M.clamp01(u * 8));
      final rect = _circle(s.cx, s.cy, r);
      canvas.drawArc(
        rect,
        -22 * math.pi / 180,
        44 * math.pi / 180,
        false,
        pulse,
      );
      canvas.drawArc(
        rect,
        158 * math.pi / 180,
        44 * math.pi / 180,
        false,
        pulse,
      );
    }
  }

  void paintChrome(Canvas canvas, GlassPayMorphScene s, double top) {
    final base = top + 22, mx = 30.0, my = base - 6;
    _fill.color = rgb(0xEEA635);
    canvas.drawCircle(Offset(mx + 1.4, my + .6), 6, _fill);
    _fill.color = rgb(0xE5284F, .92);
    canvas.drawCircle(Offset(mx - 2.6, my - 1.9), 4.08, _fill);
    _brand.draw(canvas, 44, base, .92);
    _last4.draw(canvas, 402 - 24 - _last4.width, base, .5);
    final k = s.caption, out = 6 * k, inn = 6 * (1 - k);
    for (var i = 0; i < 4; i++) {
      final incoming = i >= 2, first = i % 2 == 0;
      final alpha = incoming ? k : 1 - k;
      final line = _captions[i];
      final y = (first ? 642.0 : 666.0) + (incoming ? inn : -out);
      line.draw(canvas, 201 - line.width / 2, y, alpha * (first ? .92 : .5));
    }
  }
}
