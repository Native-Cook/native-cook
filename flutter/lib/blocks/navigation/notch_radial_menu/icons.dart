import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

// The SF Symbols of the Swift build, drawn as paths in points about their centre (the app ships no
// symbol font): `phone.connection.fill`, `envelope.badge.fill`, `mic.fill` at 19 pt semibold on the
// chips, `house`/`house.fill` and `person`/`person.fill` at 19 pt medium on the tabs. Measured on the
// recording. Built once; [cut] paints the gaps (the chip's own gradient, or the bar's black).

final Path _handset = () {
  // The receiver: a thick arc round the lower left with a pad at each end.
  final p = Path();
  const c = Offset(1.6, -2.4), r = 9.6;
  p.addArc(
    Rect.fromCircle(center: c, radius: r),
    72 * math.pi / 180,
    130 * math.pi / 180,
  );
  return p;
}();

/// The ear and mouth pieces: rounded pads across the receiver arc's ends.
final Path _handsetPads = () {
  final p = Path();
  for (final deg in const [72.0, 202.0]) {
    final a = deg * math.pi / 180, c = math.cos(a), s = math.sin(a);
    final m = Float64List(16)
      ..[0] = c
      ..[1] = s
      ..[4] = -s
      ..[5] = c
      ..[10] = 1
      ..[12] = 1.6 + 9.6 * c
      ..[13] = -2.4 + 9.6 * s
      ..[15] = 1;
    p.addPath(
      Path()..addRRect(
        RRect.fromLTRBR(-3.2, -3.3, 3.2, 3.3, const Radius.circular(1.6)),
      ),
      Offset.zero,
      matrix4: m,
    );
  }
  return p;
}();
final RRect _micBody = RRect.fromLTRBR(
  -3.7,
  -10.4,
  3.7,
  2.6,
  const Radius.circular(3.7),
);
final Rect _micHolder = Rect.fromCircle(
  center: const Offset(0, -1.6),
  radius: 6.6,
);

final Path _envelopeBody = Path()
  ..addRRect(RRect.fromLTRBR(-11, -7.2, 9.5, 8, const Radius.circular(2.2)));
final Path _envelopeFold = Path()
  ..moveTo(-10.6, -6.4)
  ..lineTo(-.75, 1.4)
  ..lineTo(9.1, -6.4)
  ..moveTo(-10.6, 7.4)
  ..lineTo(-3.6, -.9)
  ..moveTo(9.1, 7.4)
  ..lineTo(2.1, -.9);

final Path _houseRoof = Path()
  ..moveTo(-10.4, .2)
  ..lineTo(0, -8.8)
  ..lineTo(10.4, .2);
final Path _houseBody = Path()
  ..moveTo(-7.2, 1.4)
  ..lineTo(0, -4.9)
  ..lineTo(7.2, 1.4)
  ..lineTo(7.2, 8.2)
  ..arcToPoint(const Offset(5.9, 9.5), radius: const Radius.circular(1.3))
  ..lineTo(-5.9, 9.5)
  ..arcToPoint(const Offset(-7.2, 8.2), radius: const Radius.circular(1.3))
  ..close();
final Path _houseOutline = Path()
  ..moveTo(-7.2, -.6)
  ..lineTo(-7.2, 8.2)
  ..arcToPoint(
    const Offset(-5.9, 9.5),
    radius: const Radius.circular(1.3),
    clockwise: false,
  )
  ..lineTo(5.9, 9.5)
  ..arcToPoint(
    const Offset(7.2, 8.2),
    radius: const Radius.circular(1.3),
    clockwise: false,
  )
  ..lineTo(7.2, -.6)
  ..moveTo(-2.2, 9.5)
  ..lineTo(-2.2, 4.2)
  ..lineTo(2.2, 4.2)
  ..lineTo(2.2, 9.5);
final Rect _chimney = Rect.fromLTRB(5.4, -8.6, 7.8, -3.6);
final RRect _door = RRect.fromLTRBAndCorners(
  -2.1,
  3.6,
  2.1,
  9.6,
  topLeft: const Radius.circular(.6),
  topRight: const Radius.circular(.6),
);

final Path _personBody = Path()
  ..moveTo(-7.6, 8.4)
  ..cubicTo(-7.6, 3.6, -4.2, 1.6, 0, 1.6)
  ..cubicTo(4.2, 1.6, 7.6, 3.6, 7.6, 8.4)
  ..arcToPoint(const Offset(6.8, 9.2), radius: const Radius.circular(.8))
  ..lineTo(-6.8, 9.2)
  ..arcToPoint(const Offset(-7.6, 8.4), radius: const Radius.circular(.8))
  ..close();

final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _fill = Paint();

/// `phone.connection.fill`, white on a chip.
void drawPhoneConnection(Canvas canvas, Color ink) {
  _stroke
    ..color = ink
    ..strokeWidth = 4.4;
  canvas.drawPath(_handset, _stroke);
  _fill.color = ink;
  canvas.drawPath(_handsetPads, _fill);
  // The connection: a dot, a dot and a dash going up to the right.
  canvas
    ..drawCircle(const Offset(-.4, 1.2), 1.25, _fill)
    ..drawCircle(const Offset(2.2, -1.4), 1.25, _fill);
  _stroke.strokeWidth = 2.3;
  canvas.drawLine(const Offset(4.6, -3.8), const Offset(7.6, -6.8), _stroke);
}

/// `envelope.badge.fill`.
void drawEnvelopeBadge(Canvas canvas, Color ink, Paint cut) {
  _fill.color = ink;
  canvas.drawPath(_envelopeBody, _fill);
  cut
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(_envelopeFold, cut);
  cut.style = PaintingStyle.fill;
  canvas
    ..drawCircle(const Offset(10.2, -7.6), 4.8, cut)
    ..drawCircle(const Offset(10.2, -7.6), 3.5, _fill)
    ..drawCircle(const Offset(10.2, -7.6), 1.6, cut);
}

/// `mic.fill`.
void drawMic(Canvas canvas, Color ink) {
  _fill.color = ink;
  canvas.drawRRect(_micBody, _fill);
  _stroke
    ..color = ink
    ..strokeWidth = 1.9;
  canvas
    ..drawArc(_micHolder, 0, math.pi, false, _stroke)
    ..drawLine(const Offset(0, 5), const Offset(0, 8.8), _stroke)
    ..drawLine(const Offset(-4.2, 8.8), const Offset(4.2, 8.8), _stroke);
}

/// `house` / `house.fill`; [cut] is the bar's colour for the filled door.
void drawHouse(Canvas canvas, Color ink, Paint cut, {required bool filled}) {
  _fill.color = ink;
  _stroke
    ..color = ink
    ..strokeWidth = 2.1;
  canvas
    ..drawRect(_chimney, _fill)
    ..drawPath(_houseRoof, _stroke);
  if (filled) {
    canvas.drawPath(_houseBody, _fill);
    cut.style = PaintingStyle.fill;
    canvas.drawRRect(_door, cut);
  } else {
    _stroke.strokeWidth = 1.7;
    canvas.drawPath(_houseOutline, _stroke);
  }
}

/// `person` / `person.fill`.
void drawPerson(Canvas canvas, Color ink, {required bool filled}) {
  if (filled) {
    _fill.color = ink;
    canvas
      ..drawCircle(const Offset(0, -4.6), 4.4, _fill)
      ..drawPath(_personBody, _fill);
  } else {
    _stroke
      ..color = ink
      ..strokeWidth = 1.6;
    canvas
      ..drawCircle(const Offset(0, -4.6), 3.8, _stroke)
      ..drawPath(_personBody, _stroke);
  }
}
