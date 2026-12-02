import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

/// The three SF Symbols of the fields (17 pt, medium) drawn as paths in their 20 pt box: there is
/// no symbol font in the Flutter app.
abstract final class ScrubNumberFieldIcons {
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.45
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _fill = Paint();
  static const _r = 8.3;
  static final _thermometer = Path.combine(
    PathOperation.union,
    Path()..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-2.4, -8.2, 2.4, 3.2),
        const Radius.circular(2.4),
      ),
    ),
    Path()..addOval(Rect.fromCircle(center: const Offset(0, 4.6), radius: 3.7)),
  );

  static void paint(
    Canvas canvas,
    ScrubNumberFieldSymbol symbol,
    Offset c,
    Color color,
  ) {
    _stroke.color = color;
    _fill.color = color;
    switch (symbol) {
      case ScrubNumberFieldSymbol.plusMinusCircle:
        canvas.drawCircle(c, _r, _stroke);
        const a = 2.6;
        final p = c + const Offset(0, -1.6);
        canvas
          ..drawLine(p.translate(-a, 0), p.translate(a, 0), _stroke)
          ..drawLine(p.translate(0, -a), p.translate(0, a), _stroke);
        final m = c + const Offset(0, 3.7);
        canvas.drawLine(m.translate(-a, 0), m.translate(a, 0), _stroke);
      case ScrubNumberFieldSymbol.thermometer:
        canvas
          ..save()
          ..translate(c.dx, c.dy)
          ..drawPath(_thermometer, _stroke)
          ..restore();
        canvas
          ..drawCircle(c + const Offset(0, 4.6), 1.9, _fill)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(c.dx - .8, c.dy - 1.6, c.dx + .8, c.dy + 4.6),
              const Radius.circular(.8),
            ),
            _fill,
          );
      case ScrubNumberFieldSymbol.dashedCircle:
        const n = 10;
        const sweep = 2 * math.pi / n;
        final box = Rect.fromCircle(center: c, radius: _r);
        for (var i = 0; i < n; i++) {
          canvas.drawArc(
            box,
            -math.pi / 2 + i * sweep + sweep * .2,
            sweep * .6,
            false,
            _stroke,
          );
        }
    }
  }
}
