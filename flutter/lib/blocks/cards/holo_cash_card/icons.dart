import 'dart:ui';

/// The Swift build's stroked icons on a 24 pt box (SVG paths kept as they were, endpoint arcs
/// included, so the almost-closed circles look the same).
abstract final class HoloCashCardIcons {
  static final _paths = <String, Path>{};

  static Path of(String name) => _paths[name] ??= _build(name);

  static Path _build(String name) {
    final p = Path();
    void m(double x, double y) => p.moveTo(x, y);
    void l(double x, double y) => p.lineTo(x, y);
    void c(double x1, double y1, double x2, double y2, double x, double y) =>
        p.cubicTo(x1, y1, x2, y2, x, y);
    void arc(double r, bool large, bool sweep, double x, double y) =>
        p.arcToPoint(
          Offset(x, y),
          radius: Radius.circular(r),
          largeArc: large,
          clockwise: sweep,
        );
    switch (name) {
      case 'eye':
        m(2, 12);
        c(4.6, 7.6, 8, 5.4, 12, 5.4);
        c(16, 5.4, 19.4, 7.6, 22, 12);
        c(19.4, 16.4, 16, 18.6, 12, 18.6);
        c(8, 18.6, 4.6, 16.4, 2, 12);
        p.close();
        m(12, 9);
        arc(3, true, false, 12.01, 9);
      case 'chat':
        m(4, 12);
        arc(8, true, true, 7.4, 18.5);
        l(4, 20);
        l(5.2, 16.6);
        arc(7.9, false, true, 4, 12);
        p.close();
      case 'down':
        m(12, 4);
        l(12, 16);
        m(6.5, 11);
        l(12, 16.5);
        l(17.5, 11);
        m(5, 20);
        l(19, 20);
      case 'up':
        m(12, 20);
        l(12, 8);
        m(6.5, 13);
        l(12, 7.5);
        l(17.5, 13);
        m(5, 4);
        l(19, 4);
      case 'info':
        m(12, 3);
        arc(9, true, false, 12.01, 3);
        m(12, 11);
        l(12, 17);
        m(12, 7.5);
        l(12, 8);
      case 'wallet':
        m(3, 7);
        l(19, 7);
        arc(2, false, true, 21, 9);
        l(21, 18);
        arc(2, false, true, 19, 20);
        l(5, 20);
        arc(2, false, true, 3, 18);
        p.close();
        m(3, 7);
        l(15, 4);
        l(15, 7);
        m(16, 13.5);
        l(18, 13.5);
      case 'grid':
        for (final (x, y) in const [
          (12.0, 3.0),
          (6.0, 9.0),
          (18.0, 9.0),
          (12.0, 15.0),
        ]) {
          m(x, y);
          l(x + 3, y + 3);
          l(x, y + 6);
          l(x - 3, y + 3);
          p.close();
        }
      case 'ring':
        m(12, 4);
        arc(8, true, false, 12.01, 4);
        m(12, 8);
        arc(4, true, false, 12.01, 8);
      default:
        m(12, 3);
        arc(9, true, false, 12.01, 3);
        m(8, 12.5);
        l(10.8, 15.3);
        l(16.5, 9.5);
    }
    return p;
  }

  /// Strokes icon [name] in a [size] pt box at ([x], [y]); [stroke] is reused.
  static void draw(
    Canvas canvas,
    Paint stroke,
    String name,
    double x,
    double y, {
    double size = 22,
    Color color = const Color(0xFF111111),
    double width = 1.9,
  }) {
    stroke
      ..color = color
      ..strokeWidth = width;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(size / 24)
      ..drawPath(of(name), stroke)
      ..restore();
  }
}
