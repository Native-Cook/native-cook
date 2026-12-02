import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../shared/paint_kit.dart';

/// The code-drawn billboards (Swift's `SendAmplifyPreviewArtwork`): the beveled numeral with its
/// cloth cap and the ink bubble, baked once at 3x. Quartz shadows (`setShadow(blur: b)`) are a
/// blurred copy with sigma b / 2.
abstract final class SendAmplifyPreviewArtwork {
  static ui.Image? _numeral, _ink;

  static ui.Image get numeral => _numeral ??= _bake(296, 300, _drawNumeral);
  static ui.Image get ink => _ink ??= _bake(52, 54, _drawInk);

  static ui.Image _bake(double w, double h, void Function(ui.Canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(3);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync((w * 3).round(), (h * 3).round());
    picture.dispose();
    return image;
  }

  static double _hash(int index) {
    final value = math.sin(index * 12.9898) * 43758.5453;
    return value - value.floorToDouble();
  }

  static ui.Paint _shadow(ui.Color color, double blur) => ui.Paint()
    ..color = color
    ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur / 2);

  static void _drawInk(ui.Canvas c) {
    final shape = ui.RRect.fromRectAndRadius(
      const ui.Rect.fromLTWH(3, 3, 44, 46),
      const ui.Radius.circular(11),
    );
    c.drawRRect(shape, _shadow(rgb(0x8F8792, .35), 1.2));
    final fill = ui.Paint()..color = rgb(0x938488);
    c.drawRRect(shape, fill);
    final tail = ui.Path()
      ..moveTo(41, 41)
      ..quadraticBezierTo(42, 47, 50, 50)
      ..quadraticBezierTo(41, 50, 36, 46)
      ..close();
    c.drawPath(tail, fill);
    final dot = ui.Paint();
    for (var i = 0; i < 320; i++) {
      final x = 6 + _hash(i + 39) * 37, y = 6 + _hash(i + 477) * 39;
      dot.color = rgb(i.isEven ? 0xE6DEE8 : 0x655B68, .10);
      c.drawOval(ui.Rect.fromLTWH(x, y, .65, .65), dot);
    }
  }

  static final _glyphMove = Float64List.fromList([
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    4,
    83,
    0,
    1,
  ]);

  static void _at(ui.Canvas c, ui.Path path, ui.Offset o, ui.Paint paint) {
    c
      ..save()
      ..translate(o.dx, o.dy)
      ..drawPath(path, paint)
      ..restore();
  }

  static ui.Path _glyph() {
    // The straight cut horn of the six; both counters are explicit (even-odd) paths.
    final body = ui.Path()
      ..fillType = ui.PathFillType.evenOdd
      ..moveTo(72, 0)
      ..lineTo(112, 0)
      ..lineTo(57, 77)
      ..cubicTo(65, 73, 74, 71, 83, 72)
      ..cubicTo(115, 75, 134, 99, 134, 132)
      ..cubicTo(135, 172, 108, 200, 67, 200)
      ..cubicTo(26, 200, 0, 176, 0, 141)
      ..cubicTo(0, 122, 7, 104, 17, 88)
      ..lineTo(72, 0)
      ..close()
      ..addOval(const ui.Rect.fromLTWH(36, 111, 61, 58))
      ..addOval(const ui.Rect.fromLTWH(142, 0, 128, 200))
      ..addOval(const ui.Rect.fromLTWH(179, 35, 54, 130));
    return body.transform(_glyphMove)..fillType = ui.PathFillType.evenOdd;
  }

  static void _gradient(
    ui.Canvas c,
    ui.Path path,
    List<ui.Color> colors,
    List<double> stops,
    ui.Offset start,
    ui.Offset end,
  ) {
    c
      ..save()
      ..clipPath(path)
      ..drawRect(
        path.getBounds().inflate(4),
        ui.Paint()..shader = ui.Gradient.linear(start, end, colors, stops),
      )
      ..restore();
  }

  static void _drawNumeral(ui.Canvas c) {
    final glyph = _glyph();
    _at(c, glyph, const ui.Offset(2, 3), _shadow(rgb(0x151319, .22), 3));
    c.drawPath(glyph, ui.Paint()..color = rgb(0x121116));
    final depth = ui.Paint()..color = rgb(0x17151A);
    for (var d = 7; d >= 1; d--) {
      _at(c, glyph, ui.Offset(d * .65, d * .5), depth);
    }
    _at(
      c,
      glyph,
      const ui.Offset(-1.5, -1.4),
      ui.Paint()..color = rgb(0x6D686C),
    );
    _gradient(
      c,
      glyph,
      [rgb(0x474347), rgb(0x19171B), rgb(0x0D0C10), rgb(0x211E23)],
      const [0, .25, .73, 1],
      const ui.Offset(0, 83),
      const ui.Offset(35, 283),
    );
    _cap(c);
  }

  static void _cap(ui.Canvas c) {
    final cloth = ui.Path()
      ..moveTo(164, 76)
      ..cubicTo(181, 43, 203, 1, 219, -3)
      ..cubicTo(231, -7, 242, 4, 249, 15)
      ..cubicTo(265, 38, 273, 65, 272, 91)
      ..cubicTo(272, 98, 269, 103, 264, 102)
      ..cubicTo(230, 88, 192, 73, 164, 76)
      ..close();
    _at(c, cloth, const ui.Offset(0, 2), _shadow(rgb(0x000000, .18), 2));
    _gradient(
      c,
      cloth,
      [rgb(0x7E0712), rgb(0xE42C32), rgb(0xBA111D), rgb(0x7F0711)],
      const [0, .36, .71, 1],
      const ui.Offset(163, 29),
      const ui.Offset(274, 89),
    );
    final fold = ui.Path()
      ..moveTo(219, -2)
      ..cubicTo(234, 29, 241, 57, 247, 84);
    c
      ..save()
      ..clipPath(cloth)
      ..drawPath(
        fold,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = rgb(0x57000B, .12),
      )
      ..restore();

    final cuff = ui.Path()
      ..moveTo(151, 66)
      ..cubicTo(186, 64, 245, 81, 274, 96)
      ..cubicTo(277, 108, 273, 129, 266, 139)
      ..cubicTo(227, 122, 173, 116, 138, 108)
      ..cubicTo(138, 94, 144, 76, 151, 66)
      ..close();
    _at(c, cuff, const ui.Offset(0, 5), _shadow(rgb(0x000000, .30), 4));
    _gradient(
      c,
      cuff,
      [rgb(0xFFFDF8), rgb(0xE8E7ED), rgb(0x9B9BA6)],
      const [0, .5, 1],
      const ui.Offset(188, 72),
      const ui.Offset(208, 129),
    );
    final dot = ui.Paint();
    c
      ..save()
      ..clipPath(cuff);
    for (var index = 0; index < 180; index++) {
      final x = 138 + _hash(index + 11) * 138;
      final y = 64 + _hash(index + 97) * 79;
      dot.color = index % 3 == 0 ? rgb(0x8F8C99, .05) : rgb(0xFFFFFC, .16);
      c.drawOval(
        ui.Rect.fromLTWH(
          x,
          y,
          .5 + _hash(index + 201),
          2 + _hash(index + 33) * 3,
        ),
        dot,
      );
    }
    c.restore();
    // Fine, unequal fibers break the lower contour; the cuff is cloth, not a plastic band.
    for (var index = 0; index < 96; index++) {
      final u = index / 95;
      final x = 138 + 128 * u;
      final y = 108 + 31 * u - 8 * math.sin(math.pi * u);
      final length = 2 + 8 * _hash(index + 317);
      dot.color = rgb(index % 4 == 0 ? 0xB9B6C2 : 0xEAE8EF, .68);
      c.drawOval(
        ui.Rect.fromLTWH(x, y - 2, .7 + _hash(index + 99), length),
        dot,
      );
    }
  }
}
