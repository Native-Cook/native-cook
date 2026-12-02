import 'dart:math' as math;

import 'package:flutter/painting.dart';

// The SF Symbols of the screen (magnifyingglass, bag, xmark.circle.fill, clock.arrow.circlepath,
// arrow.up.left), drawn by hand in the square they are fitted into: SF Symbols have no twin here.

enum LsmSymbol { magnifier, bag, clear, recent, arrowUpLeft }

final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _fill = Paint();
final _path = Path();

/// Draws [symbol] fitted into the square of [size] pt centred on [center]; [weight] is the
/// stroke as a share of the size (regular ~.075, medium ~.085, semibold ~.1).
void paintSymbol(
  Canvas canvas,
  LsmSymbol symbol,
  Offset center,
  double size,
  Color color, {
  double weight = .075,
}) {
  final s = size;
  final o = center - Offset(s / 2, s / 2);
  Offset at(double x, double y) => o + Offset(x * s, y * s);
  _stroke
    ..color = color
    ..strokeWidth = weight * s;
  switch (symbol) {
    case LsmSymbol.magnifier:
      final c = at(.415, .415);
      canvas.drawCircle(c, .335 * s, _stroke);
      final edge =
          c + Offset(math.cos(math.pi / 4), math.sin(math.pi / 4)) * (.335 * s);
      _stroke.strokeWidth = weight * 1.35 * s;
      canvas.drawLine(edge, at(.93, .93), _stroke);
    case LsmSymbol.bag:
      _path
        ..reset()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromPoints(at(.1, .3), at(.9, .94)),
            Radius.circular(.13 * s),
          ),
        );
      canvas.drawPath(_path, _stroke);
      _path
        ..reset()
        ..moveTo(o.dx + .32 * s, o.dy + .42 * s)
        ..lineTo(o.dx + .32 * s, o.dy + .24 * s)
        ..arcToPoint(at(.68, .24), radius: Radius.circular(.18 * s))
        ..lineTo(o.dx + .68 * s, o.dy + .42 * s);
      canvas.drawPath(_path, _stroke);
    case LsmSymbol.clear:
      _fill.color = color;
      canvas.drawCircle(center, s / 2, _fill);
      // The cross is cut out of the disc: the ink bar shows through it.
      _stroke
        ..color = const Color(0xFF17150F)
        ..strokeWidth = .1 * s;
      canvas
        ..drawLine(at(.34, .34), at(.66, .66), _stroke)
        ..drawLine(at(.66, .34), at(.34, .66), _stroke);
    case LsmSymbol.recent:
      final c = at(.54, .5);
      final r = .4 * s;
      _path
        ..reset()
        ..addArc(
          Rect.fromCircle(center: c, radius: r),
          math.pi * .98,
          math.pi * 1.72,
        );
      canvas.drawPath(_path, _stroke);
      // The arrowhead at the arc's open end, pointing down along the circle.
      final tip =
          c + Offset(math.cos(math.pi * .98), math.sin(math.pi * .98)) * r;
      _path
        ..reset()
        ..moveTo(tip.dx - .17 * s, tip.dy - .1 * s)
        ..lineTo(tip.dx, tip.dy + .06 * s)
        ..lineTo(tip.dx + .15 * s, tip.dy - .1 * s);
      canvas.drawPath(_path, _stroke);
      _path
        ..reset()
        ..moveTo(c.dx, c.dy - .22 * s)
        ..lineTo(c.dx, c.dy)
        ..lineTo(c.dx + .15 * s, c.dy + .1 * s);
      canvas.drawPath(_path, _stroke);
    case LsmSymbol.arrowUpLeft:
      canvas.drawLine(at(.86, .86), at(.16, .16), _stroke);
      _path
        ..reset()
        ..moveTo(o.dx + .16 * s, o.dy + .66 * s)
        ..lineTo(o.dx + .16 * s, o.dy + .16 * s)
        ..lineTo(o.dx + .66 * s, o.dy + .16 * s);
      canvas.drawPath(_path, _stroke);
  }
}
