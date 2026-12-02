import 'dart:math' as math;
import 'dart:ui';

/// The SF Symbols of the screen in their multicolour look (sun yellow, cloud white, rain blue),
/// drawn as paths in a unit box (centre 0,0, about 1 across) and scaled to [size]. Close to the
/// symbols, not copies of them.
abstract final class MgwIcons {
  static const _sun = Color(0xFFFFCC00);
  static const _white = Color(0xFFFFFFFF);
  static const _rain = Color(0xFF3FA2F7);

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  static final cloud = () {
    var p = Path()
      ..addOval(Rect.fromCircle(center: const Offset(-.2, .06), radius: .2));
    for (final (c, r) in const [
      (Offset(.06, -.1), .28),
      (Offset(.27, .07), .19),
    ]) {
      p = Path.combine(
        PathOperation.union,
        p,
        Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      );
    }
    return Path.combine(
      PathOperation.union,
      p,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-.4, .02, .46, .26),
          const Radius.circular(.12),
        ),
      ),
    );
  }();

  static final _rays = () {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      p
        ..moveTo(math.cos(a) * .3, math.sin(a) * .3)
        ..lineTo(math.cos(a) * .42, math.sin(a) * .42);
    }
    return p;
  }();

  static final _crescent = Path.combine(
    PathOperation.difference,
    Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: .34)),
    Path()
      ..addOval(Rect.fromCircle(center: const Offset(.2, -.14), radius: .3)),
  );

  static final _star = () {
    final p = Path();
    for (var i = 0; i < 8; i++) {
      final r = i.isEven ? 1.0 : .38;
      final a = i * math.pi / 4 - math.pi / 2;
      final o = Offset(math.cos(a) * r, math.sin(a) * r);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }();

  static final location = Path()
    ..moveTo(.44, -.44)
    ..lineTo(-.44, -.04)
    ..lineTo(-.04, .04)
    ..lineTo(.04, .44)
    ..close();

  static final umbrella = () {
    final canopy = Path()
      ..moveTo(-.46, .02)
      ..arcToPoint(const Offset(.46, .02), radius: const Radius.circular(.46))
      ..quadraticBezierTo(.31, -.06, .15, .02)
      ..quadraticBezierTo(0, -.06, -.15, .02)
      ..quadraticBezierTo(-.31, -.06, -.46, .02)
      ..close();
    return canopy;
  }();

  static final umbrellaHandle = Path()
    ..moveTo(0, -.42)
    ..lineTo(0, -.5)
    ..moveTo(0, .0)
    ..lineTo(0, .34)
    ..quadraticBezierTo(0, .46, -.1, .46)
    ..quadraticBezierTo(-.18, .46, -.18, .38);

  static final wind = Path()
    ..moveTo(-.44, -.12)
    ..lineTo(.18, -.12)
    ..cubicTo(.36, -.12, .36, -.38, .2, -.38)
    ..cubicTo(.12, -.38, .08, -.32, .08, -.27)
    ..moveTo(-.44, .04)
    ..lineTo(.32, .04)
    ..cubicTo(.5, .04, .5, .3, .32, .3)
    ..cubicTo(.22, .3, .18, .24, .18, .2)
    ..moveTo(-.3, .2)
    ..lineTo(.02, .2);

  static final calendarDots = () {
    final p = Path();
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 4; c++) {
        if (r == 2 && c == 3) continue;
        p.addRect(
          Rect.fromCenter(
            center: Offset(-.24 + c * .16, -.04 + r * .14),
            width: .08,
            height: .07,
          ),
        );
      }
    }
    return p;
  }();

  static void _cloud(Canvas c, Color color) =>
      c.drawPath(cloud, _fill..color = color);

  static void _sunDisc(Canvas c, double r) {
    c.drawCircle(Offset.zero, r, _fill..color = _sun);
  }

  static void _drops(Canvas c, int n, double length, Color color) {
    _stroke
      ..color = color
      ..strokeWidth = .075;
    for (var i = 0; i < n; i++) {
      final x = -.16 + i * .16;
      c.drawLine(
        Offset(x, .36),
        Offset(x - length * .35, .36 + length),
        _stroke,
      );
    }
  }

  /// Draws [name] centred on [at], [size] points across. [mono] draws every part in that colour.
  static void paint(
    Canvas canvas,
    String name,
    Offset at,
    double size, {
    Color? mono,
  }) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size);
    final white = mono ?? _white, sun = mono ?? _sun, rain = mono ?? _rain;
    switch (name) {
      case 'sun':
        _sunDisc(canvas, .2);
        canvas.drawPath(
          _rays,
          _stroke
            ..color = sun
            ..strokeWidth = .085,
        );
      case 'sunrise' || 'sunset':
        canvas
          ..save()
          ..clipRect(const Rect.fromLTRB(-1, -1, 1, .12));
        canvas.drawCircle(const Offset(0, .14), .2, _fill..color = sun);
        canvas.drawPath(
          _rays,
          _stroke
            ..color = sun
            ..strokeWidth = .075,
        );
        canvas.restore();
        _stroke
          ..color = white
          ..strokeWidth = .07;
        canvas.drawLine(
          const Offset(-.44, .24),
          const Offset(.44, .24),
          _stroke,
        );
        final up = name == 'sunrise';
        canvas.drawLine(const Offset(0, -.46), const Offset(0, -.2), _stroke);
        final tip = up ? -.46 : -.2, back = up ? -.36 : -.3;
        canvas
          ..drawLine(Offset(0, tip), Offset(-.08, back), _stroke)
          ..drawLine(Offset(0, tip), Offset(.08, back), _stroke);
      case 'cloud':
        canvas.translate(0, .02);
        _cloud(canvas, white);
      case 'cloud.sun':
        canvas
          ..save()
          ..translate(.18, -.16)
          ..scale(.72);
        _sunDisc(canvas, .2);
        canvas.drawPath(
          _rays,
          _stroke
            ..color = sun
            ..strokeWidth = .1,
        );
        canvas.restore();
        canvas
          ..save()
          ..translate(-.08, .12)
          ..scale(.82);
        _cloud(canvas, white);
        canvas.restore();
      case 'cloud.drizzle' || 'cloud.rain' || 'cloud.sun.rain':
        if (name == 'cloud.sun.rain') {
          canvas
            ..save()
            ..translate(.2, -.2)
            ..scale(.66);
          _sunDisc(canvas, .2);
          canvas.drawPath(
            _rays,
            _stroke
              ..color = sun
              ..strokeWidth = .1,
          );
          canvas.restore();
        }
        canvas
          ..save()
          ..translate(0, -.12)
          ..scale(.86);
        _cloud(canvas, white);
        canvas.restore();
        _drops(canvas, 3, name == 'cloud.drizzle' ? .12 : .2, rain);
      case 'moon':
        _fillCrescent(canvas, white);
      case 'moon.stars':
        canvas
          ..save()
          ..translate(-.08, .06);
        _fillCrescent(canvas, white);
        canvas.restore();
        for (final (o, r) in const [
          (Offset(.3, -.3), .1),
          (Offset(.38, .02), .06),
        ]) {
          canvas
            ..save()
            ..translate(o.dx, o.dy)
            ..scale(r)
            ..drawPath(_star, _fill..color = white)
            ..restore();
        }
      case 'cloud.moon':
        canvas
          ..save()
          ..translate(.16, -.16)
          ..scale(.7);
        _fillCrescent(canvas, white);
        canvas.restore();
        canvas
          ..save()
          ..translate(-.06, .12)
          ..scale(.82);
        _cloud(canvas, white);
        canvas.restore();
      case 'location':
        canvas.drawPath(location, _fill..color = white);
      case 'umbrella':
        canvas.drawPath(umbrella, _fill..color = white);
        canvas.drawPath(
          umbrellaHandle,
          _stroke
            ..color = white
            ..strokeWidth = .08,
        );
      case 'wind':
        canvas.drawPath(
          wind,
          _stroke
            ..color = white
            ..strokeWidth = .07,
        );
      case 'calendar':
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-.42, -.38, .42, .38),
            const Radius.circular(.1),
          ),
          _stroke
            ..color = white
            ..strokeWidth = .07,
        );
        canvas.drawRect(
          const Rect.fromLTRB(-.42, -.38, .42, -.2),
          _fill..color = white,
        );
        canvas.drawPath(calendarDots, _fill);
    }
    canvas.restore();
  }

  static void _fillCrescent(Canvas c, Color color) =>
      c.drawPath(_crescent, _fill..color = color);
}
