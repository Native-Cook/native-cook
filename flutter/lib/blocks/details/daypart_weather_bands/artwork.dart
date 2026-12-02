import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DaypartWeatherBandsMotion;

/// The four weather icons and the header marks, in the source's 160 x 160 space. Rays, drops and
/// flakes are single strokes drawn with `drawLine`, so a frame builds no paths.
class DaypartWeatherBandsArtwork {
  static final Path cloud = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-48, 2, 96, 26),
        const Radius.circular(13),
      ),
    )
    ..addOval(const Rect.fromLTWH(-44, -14, 40, 40))
    ..addOval(const Rect.fromLTWH(-22, -32, 52, 52))
    ..addOval(const Rect.fromLTWH(13, -9, 34, 34));

  static final Path moon = Path.combine(
    PathOperation.difference,
    Path()..addOval(const Rect.fromLTWH(36, 32, 52, 52)),
    Path()..addOval(const Rect.fromLTWH(53, 25, 44, 44)),
  );

  static final Path pin = Path()
    ..fillType = PathFillType.evenOdd
    ..moveTo(7, 18)
    ..cubicTo(7, 18, 0, 10.5, 0, 7)
    ..cubicTo(0, 3.1, 3.1, 0, 7, 0)
    ..cubicTo(10.9, 0, 14, 3.1, 14, 7)
    ..cubicTo(14, 10.5, 7, 18, 7, 18)
    ..close()
    ..addOval(const Rect.fromLTWH(4.4, 4.4, 5.2, 5.2));

  static const _rain = <double>[58.0, 73, 88, 103, 118, 133];
  static const _snow = <double>[54.0, 68, 82, 96, 110, 124, 140];

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  void icon(Canvas canvas, int index, double c) {
    const tau = _M.tau;
    switch (index) {
      case 0:
        _circle(
          canvas,
          80,
          80,
          52 + 3 * math.sin(tau * 2 * c / 8),
          rgb(0xFFF3DE, .45),
        );
        _stroke
          ..strokeWidth = 4.5
          ..color = rgb(0xE57A3A);
        canvas.drawCircle(const Offset(80, 80), 29, _stroke);
        _circle(canvas, 80, 80, 21, rgb(0xE57A3A));
        _rays(
          canvas,
          80,
          80,
          10,
          38,
          8,
          3,
          c / 8 * (2 * tau / 10),
          c,
          0xE57A3A,
          6,
        );
      case 1:
        final glow = .55 + .45 * (.5 + .5 * math.sin(tau * c / 8));
        _circle(canvas, 60, 56, 38, rgb(0xFFECC8, .32 * glow));
        _rays(canvas, 60, 56, 8, 26, 6, 2, c / 8 * (tau / 8), c, 0xFFE3B3, 4.5);
        _circle(canvas, 60, 56, 18, rgb(0xFFE3B3));
        _cloud(
          canvas,
          90 + 12 * math.sin(tau * c / 8),
          98 + 2 * math.sin(tau * 2 * c / 8),
          1,
          0x5C3534,
          0x704543,
        );
      case 2:
        _rays(canvas, 50, 50, 7, 22, 5, 1.5, c / 8 * (tau / 7), c, 0x7A3A30, 4);
        _circle(canvas, 50, 50, 15, rgb(0x7A3A30));
        for (var i = 0; i < _rain.length; i++) {
          _particle(
            canvas,
            i,
            c,
            _rain[i] - 4,
            112,
            38,
            1,
            -6,
            0,
            0,
            false,
            0xF6D5AE,
            4,
          );
        }
        _cloud(
          canvas,
          88,
          80 + 2 * math.sin(tau * 2 * c / 8),
          1,
          0xF6D5AE,
          0xFFE8CB,
        );
      default:
        _circle(canvas, 62, 58, 40, rgb(0xF2A86C, .18));
        canvas.save();
        canvas.translate(62, 58);
        canvas.rotate(8 * math.pi / 180 * math.sin(tau * c / 8));
        canvas.translate(-62, -58);
        _fill.color = rgb(0xF2A86C);
        canvas.drawPath(moon, _fill);
        canvas.restore();
        for (var i = 0; i < _snow.length; i++) {
          _particle(
            canvas,
            i + 11,
            c,
            _snow[i],
            106,
            46,
            2,
            0,
            4,
            math.pi / 3,
            true,
            0xF6DEC4,
            1.8,
          );
        }
        _cloud(
          canvas,
          102 + 6 * math.sin(tau * c / 8 + math.pi / 2),
          88,
          .78,
          0xEBD0B0,
          0xF7E3CB,
        );
    }
  }

  void _rays(
    Canvas canvas,
    double x,
    double y,
    int count,
    double radius,
    double length,
    double wobble,
    double turn,
    double clock,
    int color,
    double width,
  ) {
    _stroke
      ..strokeWidth = width
      ..color = rgb(color);
    for (var i = 0; i < count; i++) {
      final angle = turn + i * _M.tau / count - math.pi / 2;
      final ray =
          length +
          wobble * math.sin(_M.tau * 2 * clock / 8 + i * _M.tau * 2 / count);
      final cx = math.cos(angle), sy = math.sin(angle);
      canvas.drawLine(
        Offset(x + cx * radius, y + sy * radius),
        Offset(x + cx * (radius + ray), y + sy * (radius + ray)),
        _stroke,
      );
    }
  }

  void _cloud(
    Canvas canvas,
    double x,
    double y,
    double scale,
    int body,
    int rim,
  ) {
    canvas.save();
    canvas.translate(x, y);
    if (scale != 1) canvas.scale(scale);
    _fill.color = rgb(rim);
    canvas.drawPath(cloud, _fill);
    canvas.translate(0, 3);
    _fill.color = rgb(body);
    canvas.drawPath(cloud, _fill);
    canvas.restore();
  }

  void _particle(
    Canvas canvas,
    int index,
    double clock,
    double x,
    double y,
    double fall,
    double period,
    double drift,
    double sway,
    double spin,
    bool flake,
    int color,
    double width,
  ) {
    final h = _M.hash(index);
    final q = _M.fract(clock / period + h);
    final alpha = _M.seg(q, 0, .15) * (1 - _M.seg(q, .6, 1));
    if (alpha <= 0) return;
    _stroke
      ..strokeWidth = width
      ..color = rgb(color, alpha);
    final px = x + drift * q + sway * math.sin(_M.tau * (q + h)),
        py = y + fall * q;
    if (!flake) {
      // A drop: a short slanted stroke.
      canvas.drawLine(Offset(px, py), Offset(px - 2, py + 8), _stroke);
      return;
    }
    final turn = spin * q;
    for (var i = 0; i < 3; i++) {
      final angle = i * math.pi / 3 + math.pi / 2 + turn;
      final dx = math.cos(angle) * 4.5, dy = math.sin(angle) * 4.5;
      canvas.drawLine(
        Offset(px + dx, py + dy),
        Offset(px - dx, py - dy),
        _stroke,
      );
    }
  }

  void _circle(Canvas canvas, double x, double y, double r, Color color) {
    _fill.color = color;
    canvas.drawCircle(Offset(x, y), r, _fill);
  }

  /// The grid and list marks at the header's right (51 x 18).
  void headerMarks(Canvas canvas, Color ink) {
    _fill.color = ink.withValues(alpha: .92);
    for (var i = 0; i < 4; i++) {
      final rect = Rect.fromLTWH((i % 2) * 10.0, .5 + (i ~/ 2) * 10.0, 7, 7);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        _fill,
      );
    }
    for (var i = 0; i < 3; i++) {
      final y = 1.5 + i * 6.0;
      _fill.color = ink;
      canvas.drawOval(Rect.fromLTWH(33, y, 3, 3), _fill);
      _fill.color = ink.withValues(alpha: .92);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(39, y + .25, 12, 2.5),
          const Radius.circular(1.25),
        ),
        _fill,
      );
    }
  }
}
