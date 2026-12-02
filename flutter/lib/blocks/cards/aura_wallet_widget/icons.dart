import 'dart:ui';

// The block's own line marks on a 24-unit grid (Swift `AuraIcons`), stroked with round caps.

abstract final class AuraIcons {
  static final settings = Path()
    ..moveTo(10, 3.2)
    ..quadraticBezierTo(12, 2.1, 14, 3.2)
    ..lineTo(19, 6.1)
    ..quadraticBezierTo(21, 7.2, 21, 9.5)
    ..lineTo(21, 14.5)
    ..quadraticBezierTo(21, 16.8, 19, 17.9)
    ..lineTo(14, 20.8)
    ..quadraticBezierTo(12, 21.9, 10, 20.8)
    ..lineTo(5, 17.9)
    ..quadraticBezierTo(3, 16.8, 3, 14.5)
    ..lineTo(3, 9.5)
    ..quadraticBezierTo(3, 7.2, 5, 6.1)
    ..close()
    ..addOval(const Rect.fromLTWH(8.6, 8.6, 6.8, 6.8));

  static final swap = Path()
    ..moveTo(8, 17)
    ..lineTo(8, 3)
    ..moveTo(3, 8)
    ..lineTo(8, 3)
    ..lineTo(13, 8)
    ..moveTo(16, 7)
    ..lineTo(16, 21)
    ..moveTo(11, 16)
    ..lineTo(16, 21)
    ..lineTo(21, 16);

  static final receive = Path()
    ..moveTo(12, 4)
    ..lineTo(12, 20)
    ..moveTo(6, 14)
    ..lineTo(12, 20)
    ..lineTo(18, 14);

  static final send = Path()
    ..moveTo(12, 20)
    ..lineTo(12, 4)
    ..moveTo(6, 10)
    ..lineTo(12, 4)
    ..lineTo(18, 10);

  static final info = Path()
    ..moveTo(12, 11)
    ..lineTo(12, 17)
    ..moveTo(12, 7)
    ..lineTo(12, 7.1);

  static final orbit = Path()
    ..addOval(const Rect.fromLTWH(7, 7, 10, 10))
    ..moveTo(8, 9.1)
    ..cubicTo(3.5, 10.8, 1.9, 13.4, 3.2, 14.8)
    ..cubicTo(4.9, 16.8, 11, 16, 16.2, 13.3)
    ..cubicTo(20.6, 11, 22, 8.8, 20.6, 7.6)
    ..cubicTo(19.8, 6.9, 17.7, 7, 15.6, 7.6);

  static final actions = [settings, swap, receive, send];

  static final _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// [path] in a [side]-point square at ([x], [y]), with a [stroke]-point line.
  static void draw(
    Canvas canvas,
    Path path,
    double x,
    double y,
    double side,
    double stroke,
    Color color,
  ) {
    final k = side / 24;
    _paint
      ..color = color
      ..strokeWidth = stroke / k;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(k)
      ..drawPath(path, _paint)
      ..restore();
  }
}
