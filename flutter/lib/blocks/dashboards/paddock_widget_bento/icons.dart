import 'dart:math' as math;
import 'dart:ui';

/// The SF Symbols of the Swift build, drawn as paths (the app ships no icon font). Each is laid out
/// in a unit box centred on 0 and drawn at a symbol point size, like `.font(.system(size:))`.
enum PwbIcon {
  gameController,
  grid2x2,
  lines3,
  mic,
  arrowUpRight,
  headphonesCircle,
  playRectangle,
  antenna,
  docText,
  booksVertical,
  circleLeftHalf,
  xmark,
  house,
  calendar,
  trophy,
  globe,
  plusRectangles,
  walk,
  route,
  checkCircle,
}

final _fill = Paint()..isAntiAlias = true;
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Path _rr(double l, double t, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r)),
  );

final Map<PwbIcon, Path> _fills = {
  PwbIcon.gameController: () {
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.5, -.3, 1, .5),
          const Radius.circular(.2),
        ),
      )
      ..addOval(Rect.fromCircle(center: const Offset(-.3, .1), radius: .21))
      ..addOval(Rect.fromCircle(center: const Offset(.3, .1), radius: .21));
    final holes = Path()
      ..addRect(const Rect.fromLTWH(-.34, -.07, .2, .06))
      ..addRect(const Rect.fromLTWH(-.27, -.14, .06, .2))
      ..addOval(Rect.fromCircle(center: const Offset(.2, -.08), radius: .045))
      ..addOval(Rect.fromCircle(center: const Offset(.29, .01), radius: .045));
    return Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.union, body, Path()),
      holes,
    );
  }(),
  PwbIcon.grid2x2: Path()
    ..addPath(_rr(-.44, -.44, .38, .38, .1), Offset.zero)
    ..addPath(_rr(.06, -.44, .38, .38, .1), Offset.zero)
    ..addPath(_rr(-.44, .06, .38, .38, .1), Offset.zero)
    ..addPath(_rr(.06, .06, .38, .38, .1), Offset.zero),
  PwbIcon.headphonesCircle: Path()
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: .5)),
  PwbIcon.playRectangle: Path.combine(
    PathOperation.difference,
    _rr(-.52, -.38, 1.04, .76, .16),
    Path()
      ..moveTo(-.13, -.19)
      ..lineTo(.2, 0)
      ..lineTo(-.13, .19)
      ..close(),
  ),
  PwbIcon.docText: Path.combine(
    PathOperation.difference,
    Path()
      ..moveTo(-.36, -.42)
      ..quadraticBezierTo(-.36, -.5, -.28, -.5)
      ..lineTo(.06, -.5)
      ..lineTo(.4, -.16)
      ..lineTo(.4, .42)
      ..quadraticBezierTo(.4, .5, .32, .5)
      ..lineTo(-.28, .5)
      ..quadraticBezierTo(-.36, .5, -.36, .42)
      ..close(),
    Path()
      ..moveTo(.02, -.5)
      ..lineTo(.02, -.2)
      ..quadraticBezierTo(.02, -.12, .1, -.12)
      ..lineTo(.4, -.12)
      ..lineTo(.4, -.08)
      ..lineTo(.1, -.08)
      ..quadraticBezierTo(-.02, -.08, -.02, -.2)
      ..lineTo(-.02, -.5)
      ..close()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.2, .06, .4, .07),
          const Radius.circular(.035),
        ),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.2, .24, .4, .07),
          const Radius.circular(.035),
        ),
      ),
  ),
  PwbIcon.booksVertical: Path()
    ..addPath(_rr(-.5, -.34, .2, .78, .05), Offset.zero)
    ..addPath(_rr(-.25, -.42, .2, .86, .05), Offset.zero)
    ..moveTo(.02, -.33)
    ..lineTo(.2, -.39)
    ..lineTo(.48, .38)
    ..lineTo(.3, .44)
    ..close(),
  PwbIcon.house: Path.combine(
    PathOperation.difference,
    Path()
      ..moveTo(0, -.46)
      ..lineTo(.5, -.02)
      ..lineTo(.38, -.02)
      ..lineTo(.38, .42)
      ..lineTo(-.38, .42)
      ..lineTo(-.38, -.02)
      ..lineTo(-.5, -.02)
      ..close(),
    _rr(-.1, .12, .2, .3, .04),
  ),
};

/// Draws [icon] centred at [center] for a symbol point [size] in [ink]; [hole] is the colour behind
/// it (symbols with an inner drawing, such as a filled circle with headphones in it).
void drawPwbIcon(
  Canvas canvas,
  PwbIcon icon,
  Offset center,
  double size,
  Color ink, {
  Color? hole,
  double weight = 1,
}) {
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..scale(size);
  _fill.color = ink;
  _stroke
    ..color = ink
    ..strokeWidth = .085 * weight;
  final fill = _fills[icon];
  if (fill != null) canvas.drawPath(fill, _fill);
  switch (icon) {
    case PwbIcon.lines3:
      _stroke.strokeWidth = .1 * weight;
      for (final y in const [-.28, 0.0, .28]) {
        canvas.drawLine(Offset(-.4, y), Offset(.4, y), _stroke);
      }
    case PwbIcon.mic:
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.16, -.48, .32, .58),
          const Radius.circular(.16),
        ),
        _fill,
      );
      _stroke.strokeWidth = .075;
      canvas
        ..drawArc(
          const Rect.fromLTWH(-.3, -.32, .6, .6),
          0,
          math.pi,
          false,
          _stroke,
        )
        ..drawLine(const Offset(-.3, -.02), const Offset(-.3, -.08), _stroke)
        ..drawLine(const Offset(.3, -.02), const Offset(.3, -.08), _stroke)
        ..drawLine(const Offset(0, .28), const Offset(0, .44), _stroke);
    case PwbIcon.arrowUpRight:
      _stroke.strokeWidth = .16 * weight;
      canvas
        ..drawLine(const Offset(-.3, .3), const Offset(.3, -.3), _stroke)
        ..drawPath(
          Path()
            ..moveTo(-.18, -.3)
            ..lineTo(.3, -.3)
            ..lineTo(.3, .18),
          _stroke,
        );
    case PwbIcon.headphonesCircle:
      _stroke
        ..color = hole ?? const Color(0xFFFFFFFF)
        ..strokeWidth = .07;
      _fill.color = hole ?? const Color(0xFFFFFFFF);
      canvas
        ..drawArc(
          const Rect.fromLTWH(-.27, -.29, .54, .54),
          math.pi,
          math.pi,
          false,
          _stroke,
        )
        ..drawLine(const Offset(-.27, -.02), const Offset(-.27, .1), _stroke)
        ..drawLine(const Offset(.27, -.02), const Offset(.27, .1), _stroke)
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-.31, .02, .12, .22),
            const Radius.circular(.05),
          ),
          _fill,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(.19, .02, .12, .22),
            const Radius.circular(.05),
          ),
          _fill,
        );
    case PwbIcon.antenna:
      _stroke.strokeWidth = .075;
      canvas
        ..drawCircle(const Offset(0, -.1), .085, _fill)
        ..drawLine(const Offset(0, -.02), const Offset(0, .44), _stroke);
      for (final r in const [.22, .38]) {
        canvas
          ..drawArc(
            Rect.fromCircle(center: const Offset(0, -.1), radius: r),
            math.pi * .72,
            math.pi * .56,
            false,
            _stroke,
          )
          ..drawArc(
            Rect.fromCircle(center: const Offset(0, -.1), radius: r),
            -math.pi * .28,
            math.pi * .56,
            false,
            _stroke,
          );
      }
    case PwbIcon.circleLeftHalf:
      _stroke.strokeWidth = .08;
      canvas
        ..drawCircle(Offset.zero, .44, _stroke)
        ..drawArc(
          const Rect.fromLTWH(-.44, -.44, .88, .88),
          math.pi / 2,
          math.pi,
          true,
          _fill,
        );
    case PwbIcon.xmark:
      _stroke.strokeWidth = .2 * weight;
      canvas
        ..drawLine(const Offset(-.3, -.3), const Offset(.3, .3), _stroke)
        ..drawLine(const Offset(.3, -.3), const Offset(-.3, .3), _stroke);
    case PwbIcon.calendar:
      _stroke.strokeWidth = .075 * weight;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-.44, -.4, .88, .8),
            const Radius.circular(.14),
          ),
          _stroke,
        )
        ..drawRect(const Rect.fromLTWH(-.42, -.38, .84, .16), _fill);
      for (var r = 0; r < 2; r++) {
        for (var c = 0; c < 4; c++) {
          canvas.drawCircle(
            Offset(-.24 + c * .16, -.02 + r * .17),
            .045,
            _fill,
          );
        }
      }
    case PwbIcon.trophy:
      _stroke.strokeWidth = .075 * weight;
      canvas
        ..drawPath(
          Path()
            ..moveTo(-.26, -.42)
            ..lineTo(.26, -.42)
            ..lineTo(.26, -.12)
            ..quadraticBezierTo(.26, .14, 0, .14)
            ..quadraticBezierTo(-.26, .14, -.26, -.12)
            ..close(),
          _stroke,
        )
        ..drawArc(
          const Rect.fromLTWH(-.46, -.36, .22, .26),
          math.pi / 2,
          math.pi,
          false,
          _stroke,
        )
        ..drawArc(
          const Rect.fromLTWH(.24, -.36, .22, .26),
          -math.pi / 2,
          math.pi,
          false,
          _stroke,
        )
        ..drawLine(const Offset(0, .14), const Offset(0, .3), _stroke)
        ..drawLine(const Offset(-.18, .32), const Offset(.18, .32), _stroke)
        ..drawLine(const Offset(-.2, .42), const Offset(.2, .42), _stroke);
    case PwbIcon.globe:
      _stroke.strokeWidth = .07 * weight;
      canvas
        ..drawCircle(Offset.zero, .44, _stroke)
        ..drawOval(const Rect.fromLTWH(-.2, -.44, .4, .88), _stroke)
        ..drawLine(const Offset(0, -.44), const Offset(0, .44), _stroke)
        ..drawLine(const Offset(-.44, 0), const Offset(.44, 0), _stroke)
        ..drawLine(const Offset(-.38, -.22), const Offset(.38, -.22), _stroke)
        ..drawLine(const Offset(-.38, .22), const Offset(.38, .22), _stroke);
    case PwbIcon.plusRectangles:
      _stroke.strokeWidth = .075 * weight;
      canvas
        ..drawPath(
          Path()
            ..moveTo(-.46, .16)
            ..lineTo(-.46, -.32)
            ..quadraticBezierTo(-.46, -.42, -.36, -.42)
            ..lineTo(.18, -.42),
          _stroke,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-.28, -.24, .76, .66),
            const Radius.circular(.1),
          ),
          _stroke,
        )
        ..drawLine(const Offset(.1, -.04), const Offset(.1, .22), _stroke)
        ..drawLine(const Offset(-.03, .09), const Offset(.23, .09), _stroke);
    case PwbIcon.walk:
      _stroke.strokeWidth = .1;
      canvas
        ..drawCircle(const Offset(.04, -.38), .1, _fill)
        ..drawPath(
          Path()
            ..moveTo(-.18, .44)
            ..lineTo(-.02, .08)
            ..lineTo(.06, -.2)
            ..lineTo(.2, .44)
            ..moveTo(-.22, -.02)
            ..lineTo(-.06, -.18)
            ..lineTo(.06, -.2)
            ..lineTo(.24, -.04),
          _stroke,
        );
    case PwbIcon.route:
      _stroke.strokeWidth = .08;
      canvas
        ..drawCircle(const Offset(-.34, -.34), .1, _fill)
        ..drawCircle(const Offset(.34, .34), .1, _fill)
        ..drawPath(
          Path()
            ..moveTo(-.34, -.34)
            ..cubicTo(.4, -.34, -.4, .34, .34, .34),
          _stroke,
        );
    case PwbIcon.checkCircle:
      canvas.drawCircle(Offset.zero, .46, _fill);
      _stroke
        ..color = hole ?? const Color(0xFF000000)
        ..strokeWidth = .1;
      canvas.drawPath(
        Path()
          ..moveTo(-.2, 0)
          ..lineTo(-.05, .15)
          ..lineTo(.22, -.14),
        _stroke,
      );
    default:
  }
  canvas.restore();
}
