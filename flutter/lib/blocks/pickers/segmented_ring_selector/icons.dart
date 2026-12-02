import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

/// The menu ring's glyphs, drawn about their centre. Swift shows SF Symbols at 21 pt semibold
/// (`paintpalette.fill`, `lock.fill`, `battery.100.bolt`, `speedometer`, `car.side.fill`, `music.note`,
/// `arrow.counterclockwise`); there is no symbol font here, so each is a path drawn by look from the
/// recording. The spoked wheel and the steering wheel are Swift's own drawings, ported as written.
class SegmentedRingIcons {
  SegmentedRingIcons(Color ink)
    : _fill = Paint()..color = ink,
      _stroke = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round {
    _build();
  }

  final Paint _fill, _stroke;
  late final Path _palette, _lockBody, _shackle, _battery, _bolt, _car;
  late final Path _gaugeDots, _note, _arrowArc, _arrowHead;

  void _build() {
    // paintpalette.fill: a rounded blob with four paint wells and a thumb hole.
    final blob = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(0, 0), width: 25, height: 21),
      );
    final holes = Path()
      ..addOval(Rect.fromCircle(center: const Offset(-6.2, -1.6), radius: 2.1))
      ..addOval(Rect.fromCircle(center: const Offset(-2.6, -5.8), radius: 2.1))
      ..addOval(Rect.fromCircle(center: const Offset(2.8, -5.9), radius: 2.1))
      ..addOval(Rect.fromCircle(center: const Offset(6.6, -2.2), radius: 2.1))
      ..addOval(Rect.fromCircle(center: const Offset(3.6, 5.4), radius: 3.2))
      ..addOval(Rect.fromCircle(center: const Offset(10.5, 9.5), radius: 5.2));
    _palette = Path.combine(PathOperation.difference, blob, holes);

    // lock.fill: a shackle over a rounded body.
    _lockBody = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-8, -2, 16, 12.5),
          const Radius.circular(2.6),
        ),
      );
    _shackle = Path()
      ..moveTo(-5, -1.5)
      ..lineTo(-5, -5)
      ..arcToPoint(const Offset(5, -5), radius: const Radius.circular(5))
      ..lineTo(5, -1.5);

    // battery.100.bolt: an outlined cell with its cap, a bolt through the middle.
    _battery = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-13, -6.5, 23.5, 13),
          const Radius.circular(3.6),
        ),
      );
    _bolt = Path()
      ..moveTo(0.6, -6.6)
      ..lineTo(-4.6, 1.0)
      ..lineTo(-1.0, 1.0)
      ..lineTo(-2.4, 6.6)
      ..lineTo(3.0, -1.0)
      ..lineTo(-0.6, -1.0)
      ..close();

    // speedometer: a dial of dots with a needle.
    _gaugeDots = Path();
    for (var n = 0; n < 7; n++) {
      final a = (-135 + n * 45) * math.pi / 180;
      _gaugeDots.addOval(
        Rect.fromCircle(
          center: Offset(6.4 * math.sin(a), -6.4 * math.cos(a)),
          radius: 1.05,
        ),
      );
    }

    // car.side.fill: a coupe in profile, wheels cut out with tyres inside.
    final body = Path()
      ..moveTo(-13.5, 3.5)
      ..lineTo(-13.5, 0.5)
      ..quadraticBezierTo(-13.5, -2.2, -10.5, -2.6)
      ..lineTo(-6.5, -3.1)
      ..quadraticBezierTo(-3.2, -7.0, 1.0, -7.0)
      ..quadraticBezierTo(5.2, -7.0, 8.4, -3.2)
      ..quadraticBezierTo(13.5, -2.6, 13.8, 1.0)
      ..lineTo(13.8, 3.5)
      ..quadraticBezierTo(13.8, 5.2, 12.0, 5.2)
      ..lineTo(-11.8, 5.2)
      ..quadraticBezierTo(-13.5, 5.2, -13.5, 3.5)
      ..close();
    final wells = Path()
      ..addOval(Rect.fromCircle(center: const Offset(-7.2, 5.0), radius: 4.3))
      ..addOval(Rect.fromCircle(center: const Offset(7.6, 5.0), radius: 4.3));
    final tyres = Path()
      ..addOval(Rect.fromCircle(center: const Offset(-7.2, 5.0), radius: 3.0))
      ..addOval(Rect.fromCircle(center: const Offset(7.6, 5.0), radius: 3.0));
    final hubs = Path()
      ..addOval(Rect.fromCircle(center: const Offset(-7.2, 5.0), radius: 1.1))
      ..addOval(Rect.fromCircle(center: const Offset(7.6, 5.0), radius: 1.1));
    _car = Path.combine(
      PathOperation.union,
      Path.combine(PathOperation.difference, body, wells),
      Path.combine(PathOperation.difference, tyres, hubs),
    );

    // music.note: a head, a stem and a flag.
    _note = Path()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(-2.6, 6.2),
          width: 7.6,
          height: 5.8,
        ),
      )
      ..addRect(const Rect.fromLTWH(-0.1, -9.5, 2.1, 16))
      ..moveTo(-0.1, -9.5)
      ..lineTo(6.6, -11.0)
      ..lineTo(6.6, -6.6)
      ..lineTo(-0.1, -5.1)
      ..close();

    // arrow.counterclockwise: an open circle with its head at the top left.
    _arrowArc = Path()
      ..addArc(
        Rect.fromCircle(center: const Offset(0, 1.5), radius: 8.6),
        -math.pi / 2 - 0.05,
        -(2 * math.pi - 1.25),
      );
    _arrowHead = Path()
      ..moveTo(-4.0, -11.4)
      ..lineTo(1.6, -7.1)
      ..lineTo(-4.0, -2.8)
      ..close();
  }

  /// Draws [glyph] centred at [c] with [alpha] (0...1).
  void draw(
    Canvas canvas,
    SegmentedRingSelectorGlyph glyph,
    Offset c,
    double alpha,
  ) {
    if (alpha <= .001) return;
    final ink = _fill.color.withValues(alpha: alpha);
    _fill.color = ink;
    _stroke.color = ink;
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    switch (glyph) {
      case SegmentedRingSelectorGlyph.wheel:
        _stroke.strokeWidth = 2.6;
        canvas.drawCircle(Offset.zero, 11, _stroke);
        _stroke.strokeWidth = 1.3;
        for (var n = 0; n < 8; n++) {
          final turn = n / 8 * 2 * math.pi;
          canvas.drawLine(
            Offset.zero,
            Offset(11 * math.sin(turn), -11 * math.cos(turn)),
            _stroke,
          );
        }
        canvas.drawCircle(Offset.zero, 2.8, _fill);
      case SegmentedRingSelectorGlyph.steering:
        _stroke.strokeWidth = 2.8;
        canvas.drawCircle(Offset.zero, 11, _stroke);
        _stroke.strokeWidth = 2.6;
        canvas
          ..drawLine(const Offset(-11, -1), const Offset(11, -1), _stroke)
          ..drawLine(Offset.zero, const Offset(0, 11), _stroke)
          ..drawCircle(const Offset(0, -1), 4, _fill);
      case SegmentedRingSelectorGlyph.paint:
        canvas.drawPath(_palette, _fill);
      case SegmentedRingSelectorGlyph.lock:
        _stroke.strokeWidth = 2.4;
        canvas
          ..drawPath(_shackle, _stroke)
          ..drawPath(_lockBody, _fill);
      case SegmentedRingSelectorGlyph.battery:
        _stroke.strokeWidth = 1.9;
        canvas
          ..drawPath(_battery, _stroke)
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(11.6, -2.6, 2.2, 5.2),
              const Radius.circular(1),
            ),
            _fill,
          )
          ..drawPath(_bolt, _fill);
      case SegmentedRingSelectorGlyph.gauge:
        _stroke.strokeWidth = 2.0;
        canvas
          ..drawCircle(Offset.zero, 10.2, _stroke)
          ..drawPath(_gaugeDots, _fill);
        _stroke.strokeWidth = 1.9;
        canvas
          ..drawLine(Offset.zero, const Offset(3.6, -4.4), _stroke)
          ..drawCircle(Offset.zero, 1.9, _fill);
      case SegmentedRingSelectorGlyph.car:
        canvas.drawPath(_car, _fill);
      case SegmentedRingSelectorGlyph.music:
        canvas.drawPath(_note, _fill);
      case SegmentedRingSelectorGlyph.reset:
        // Drawn clockwise and mirrored: the head ends up at the top, pointing left.
        _stroke.strokeWidth = 2.2;
        canvas
          ..scale(-1, 1)
          ..drawPath(_arrowArc, _stroke)
          ..drawPath(_arrowHead, _fill);
    }
    canvas.restore();
    final opaque = ink.withValues(alpha: 1);
    _fill.color = opaque;
    _stroke.color = opaque;
  }
}
