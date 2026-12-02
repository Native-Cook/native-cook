import 'dart:math' as math;
import 'dart:ui';

/// The SF Symbols the screen uses, drawn as paths in a unit box (centre 0,0, height about 1) and
/// scaled to the symbol's point size. Shapes are close to the symbols, not copies of them.
abstract final class LwpIcons {
  static Path _star() {
    // A four-point sparkle bent through the centre (LunarWalkingPointsStar), in a 1 x 1 box.
    return Path()
      ..moveTo(.5, 0)
      ..quadraticBezierTo(.5, .5, 1, .5)
      ..quadraticBezierTo(.5, .5, .5, 1)
      ..quadraticBezierTo(.5, .5, 0, .5)
      ..quadraticBezierTo(.5, .5, .5, 0)
      ..close();
  }

  static final sparkle = _star();

  static final bell = Path()
    ..moveTo(0, -.46)
    ..cubicTo(.2, -.46, .32, -.3, .32, -.1)
    ..lineTo(.32, .12)
    ..lineTo(.44, .28)
    ..lineTo(.44, .34)
    ..lineTo(-.44, .34)
    ..lineTo(-.44, .28)
    ..lineTo(-.32, .12)
    ..lineTo(-.32, -.1)
    ..cubicTo(-.32, -.3, -.2, -.46, 0, -.46)
    ..close()
    ..addOval(
      Rect.fromCenter(center: const Offset(0, .42), width: .26, height: .18),
    );

  static final bolt = Path()
    ..moveTo(.1, -.5)
    ..lineTo(-.32, .08)
    ..lineTo(-.02, .08)
    ..lineTo(-.12, .5)
    ..lineTo(.32, -.1)
    ..lineTo(.02, -.1)
    ..close();

  static final shoeprints = Path()
    ..addOval(
      Rect.fromCenter(center: const Offset(-.2, -.02), width: .34, height: .56),
    )
    ..addOval(
      Rect.fromCenter(center: const Offset(-.2, .38), width: .26, height: .18),
    )
    ..addOval(
      Rect.fromCenter(center: const Offset(.22, -.22), width: .34, height: .52),
    )
    ..addOval(
      Rect.fromCenter(center: const Offset(.22, .16), width: .26, height: .18),
    );

  static final newspaper = () {
    final p = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.42, -.42, .7, .84),
          const Radius.circular(.08),
        ),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(.32, -.22, .14, .64),
          const Radius.circular(.06),
        ),
      );
    final cut = Path()
      ..addRect(const Rect.fromLTWH(-.32, -.3, .2, .2))
      ..addRect(const Rect.fromLTWH(-.06, -.3, .24, .06))
      ..addRect(const Rect.fromLTWH(-.06, -.16, .24, .06))
      ..addRect(const Rect.fromLTWH(-.32, 0, .5, .06))
      ..addRect(const Rect.fromLTWH(-.32, .13, .5, .06))
      ..addRect(const Rect.fromLTWH(-.32, .26, .5, .06));
    return Path.combine(PathOperation.difference, p, cut);
  }();

  static final bag = () {
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-.44, -.2, .88, .66),
          const Radius.circular(.12),
        ),
      );
    final handle = Path()
      ..addArc(
        Rect.fromCenter(center: const Offset(0, -.2), width: .44, height: .5),
        math.pi,
        math.pi,
      );
    return (body, handle);
  }();

  static final figureWalk = () {
    final body = Path()
      ..moveTo(.02, -.22)
      ..lineTo(-.08, .12)
      ..moveTo(-.08, .12)
      ..lineTo(-.22, .46)
      ..moveTo(-.08, .12)
      ..lineTo(.1, .26)
      ..lineTo(.12, .46)
      ..moveTo(.0, -.18)
      ..lineTo(-.2, -.02)
      ..moveTo(.02, -.16)
      ..lineTo(.14, .0)
      ..lineTo(.26, .04);
    return body;
  }();

  static final plus = Path()
    ..moveTo(-.24, 0)
    ..lineTo(.24, 0)
    ..moveTo(0, -.24)
    ..lineTo(0, .24);

  static final xmark = Path()
    ..moveTo(-.17, -.17)
    ..lineTo(.17, .17)
    ..moveTo(.17, -.17)
    ..lineTo(-.17, .17);
}
