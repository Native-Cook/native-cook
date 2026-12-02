import 'package:flutter/painting.dart';

// The screen's SF Symbols (play.fill, pause.fill and the four tabs), drawn by hand around their
// centre at the source's font sizes: SF Symbols have no twin here.

final _play = Path()
  ..moveTo(-3.2, -4.6)
  ..quadraticBezierTo(-3.2, -5.6, -2.3, -5.1)
  ..lineTo(4.4, -.8)
  ..quadraticBezierTo(5.2, 0, 4.4, .8)
  ..lineTo(-2.3, 5.1)
  ..quadraticBezierTo(-3.2, 5.6, -3.2, 4.6)
  ..close();

final _pause = Path()
  ..addRRect(RRect.fromLTRBR(-6.2, -8.2, -1.6, 8.2, const Radius.circular(1.3)))
  ..addRRect(RRect.fromLTRBR(1.6, -8.2, 6.2, 8.2, const Radius.circular(1.3)));

final _house = Path()
  ..moveTo(0, -8.6)
  ..quadraticBezierTo(.6, -8.6, 1.1, -8.2)
  ..lineTo(10.4, -.6)
  ..quadraticBezierTo(11, 0, 10.3, .4)
  ..quadraticBezierTo(9.7, .7, 9.1, .2)
  ..lineTo(7.6, -1)
  ..lineTo(7.6, 7)
  ..quadraticBezierTo(7.6, 8.6, 6, 8.6)
  ..lineTo(2.3, 8.6)
  ..lineTo(2.3, 3.4)
  ..quadraticBezierTo(2.3, 2.6, 1.5, 2.6)
  ..lineTo(-1.5, 2.6)
  ..quadraticBezierTo(-2.3, 2.6, -2.3, 3.4)
  ..lineTo(-2.3, 8.6)
  ..lineTo(-6, 8.6)
  ..quadraticBezierTo(-7.6, 8.6, -7.6, 7)
  ..lineTo(-7.6, -1)
  ..lineTo(-9.1, .2)
  ..quadraticBezierTo(-9.7, .7, -10.3, .4)
  ..quadraticBezierTo(-11, 0, -10.4, -.6)
  ..lineTo(-1.1, -8.2)
  ..quadraticBezierTo(-.6, -8.6, 0, -8.6)
  ..close();

final _stackFront = RRect.fromLTRBR(
  -8.4,
  -3.4,
  8.4,
  9,
  const Radius.circular(2.6),
);
final _stackMid = RRect.fromLTRBR(
  -6.8,
  -6.6,
  6.8,
  -5,
  const Radius.circular(.8),
);
final _stackBack = RRect.fromLTRBR(
  -5,
  -9.4,
  5,
  -7.9,
  const Radius.circular(.75),
);

final _arrowDown = Path()
  ..moveTo(0, -4.6)
  ..lineTo(0, 4.4)
  ..moveTo(-3.8, .7)
  ..lineTo(0, 4.5)
  ..lineTo(3.8, .7);

final Paint _fill = Paint();
final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _at(Canvas canvas, Offset c, void Function() draw) {
  canvas
    ..save()
    ..translate(c.dx, c.dy);
  draw();
  canvas.restore();
}

void scrPlay(Canvas canvas, Offset c, Color color) =>
    _at(canvas, c, () => canvas.drawPath(_play, _fill..color = color));

void scrPause(Canvas canvas, Offset c, Color color) =>
    _at(canvas, c, () => canvas.drawPath(_pause, _fill..color = color));

/// Tab [index] (house.fill, magnifyingglass, square.stack.fill, arrow.down.circle) at 19 pt.
void scrTab(Canvas canvas, int index, Offset c, Color color) =>
    _at(canvas, c, () {
      _fill.color = color;
      _stroke.color = color;
      switch (index) {
        case 0:
          canvas.drawPath(_house, _fill);
        case 1:
          canvas
            ..drawCircle(
              const Offset(-1.6, -1.6),
              6.6,
              _stroke..strokeWidth = 2.1,
            )
            ..drawLine(
              const Offset(3.4, 3.4),
              const Offset(8.2, 8.2),
              _stroke..strokeWidth = 2.6,
            );
        case 2:
          canvas
            ..drawRRect(_stackFront, _fill)
            ..drawRRect(_stackMid, _fill)
            ..drawRRect(_stackBack, _fill);
        default:
          canvas
            ..drawCircle(Offset.zero, 9.2, _stroke..strokeWidth = 1.6)
            ..drawPath(_arrowDown, _stroke..strokeWidth = 1.8);
      }
    });
