import 'dart:ui';

/// The chips' SF Symbols (fork.knife, cart.fill, car.fill, dumbbell.fill, doc.text.fill at 19 pt semibold), drawn
/// as paths in a 20 x 20 point box: a filled part and a part stroked 1.8 pt with round ends.
class BudgetScrubScaleIcon {
  BudgetScrubScaleIcon(this.fill, this.stroke);

  final Path fill, stroke;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Draws the icon centred on [center] in [color].
  void paint(Canvas canvas, Offset center, Color color) {
    _fill.color = color;
    _stroke.color = color;
    canvas
      ..save()
      ..translate(center.dx - 10, center.dy - 10)
      ..drawPath(fill, _fill)
      ..drawPath(stroke, _stroke)
      ..restore();
  }

  static final forkKnife = BudgetScrubScaleIcon(
    Path()
      ..moveTo(13.2, 1.8)
      ..cubicTo(15.9, 3.1, 17, 5.6, 17, 8.6)
      ..cubicTo(17, 9.7, 16.3, 10.4, 15.2, 10.4)
      ..lineTo(14, 10.4)
      ..lineTo(14, 2.6)
      ..cubicTo(14, 2, 13.6, 1.7, 13.2, 1.8)
      ..close(),
    Path()
      ..moveTo(4.2, 2)
      ..lineTo(4.2, 6.8)
      ..moveTo(6.6, 2)
      ..lineTo(6.6, 6.8)
      ..moveTo(9, 2)
      ..lineTo(9, 6.8)
      ..moveTo(4.2, 6.8)
      ..cubicTo(4.2, 8.4, 5.2, 9.4, 6.6, 9.4)
      ..cubicTo(8, 9.4, 9, 8.4, 9, 6.8)
      ..moveTo(6.6, 9.4)
      ..lineTo(6.6, 18)
      ..moveTo(14.9, 10.2)
      ..lineTo(14.9, 18),
  );

  static final cart = BudgetScrubScaleIcon(
    Path()
      ..moveTo(4.6, 5)
      ..lineTo(18, 5)
      ..cubicTo(18.6, 5, 19, 5.5, 18.8, 6.1)
      ..lineTo(17.3, 11.3)
      ..cubicTo(17.1, 11.8, 16.7, 12.1, 16.2, 12.1)
      ..lineTo(6.3, 12.1)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(7.3, 17.2), radius: 1.75))
      ..addOval(
        Rect.fromCircle(center: const Offset(15.3, 17.2), radius: 1.75),
      ),
    Path()
      ..moveTo(1.6, 2.8)
      ..lineTo(3.4, 2.8)
      ..lineTo(5.9, 12.6)
      ..cubicTo(6.1, 13.6, 5.5, 14.4, 6.6, 14.4)
      ..lineTo(16.6, 14.4),
  );

  static final car = BudgetScrubScaleIcon(
    Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromLTRBR(1.6, 8.6, 18.4, 15, const Radius.circular(2.2)),
      )
      ..moveTo(5.6, 3.6)
      ..lineTo(14.4, 3.6)
      ..cubicTo(15, 3.6, 15.4, 3.9, 15.6, 4.4)
      ..lineTo(17.2, 9.2)
      ..lineTo(2.8, 9.2)
      ..lineTo(4.4, 4.4)
      ..cubicTo(4.6, 3.9, 5, 3.6, 5.6, 3.6)
      ..close()
      ..moveTo(6.2, 5.2)
      ..lineTo(13.8, 5.2)
      ..lineTo(14.9, 8.4)
      ..lineTo(5.1, 8.4)
      ..close()
      ..addOval(Rect.fromCircle(center: const Offset(4.9, 11.7), radius: 1.1))
      ..addOval(Rect.fromCircle(center: const Offset(15.1, 11.7), radius: 1.1))
      ..addRRect(RRect.fromLTRBR(2.6, 14, 6, 17.4, const Radius.circular(1.1)))
      ..addRRect(
        RRect.fromLTRBR(14, 14, 17.4, 17.4, const Radius.circular(1.1)),
      ),
    Path(),
  );

  static final dumbbell = BudgetScrubScaleIcon(
    Path()
      ..addRect(const Rect.fromLTRB(6, 9, 14, 11))
      ..addRRect(
        RRect.fromLTRBR(3.6, 4.6, 6.6, 15.4, const Radius.circular(1.3)),
      )
      ..addRRect(
        RRect.fromLTRBR(13.4, 4.6, 16.4, 15.4, const Radius.circular(1.3)),
      )
      ..addRRect(RRect.fromLTRBR(1, 7, 3.2, 13, const Radius.circular(1)))
      ..addRRect(RRect.fromLTRBR(16.8, 7, 19, 13, const Radius.circular(1))),
    Path(),
  );

  static final doc = BudgetScrubScaleIcon(
    Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromLTRBR(3.8, 1.4, 16.2, 18.6, const Radius.circular(2.6)),
      )
      ..addRRect(
        RRect.fromLTRBR(6.6, 6.4, 13.4, 7.8, const Radius.circular(.7)),
      )
      ..addRRect(RRect.fromLTRBR(6.6, 9.6, 13.4, 11, const Radius.circular(.7)))
      ..addRRect(
        RRect.fromLTRBR(6.6, 12.8, 11.2, 14.2, const Radius.circular(.7)),
      ),
    Path(),
  );
}
