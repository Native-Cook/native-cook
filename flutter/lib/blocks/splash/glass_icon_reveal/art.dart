import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _icon = 200.0;

/// Where the icon, the copy and the button sit.
class GlassIconRevealLayout {
  GlassIconRevealLayout(this.size, this.insets);

  final Size size;
  final EdgeInsets insets;

  double get cx => size.width / 2;
  double get cy => size.height * .47;
  Rect get icon =>
      Rect.fromCenter(center: Offset(cx, cy), width: _icon, height: _icon);

  double get noteTop => size.height - insets.bottom - 14 - _note().height;
  Rect get button => Rect.fromLTWH(24, noteTop - 12 - 58, size.width - 48, 58);
}

final _background = rgb(0x05070c);
final _flood = [
  const Color.fromRGBO(106, 92, 255, 1),
  const Color.fromRGBO(91, 140, 255, 1),
  const Color.fromRGBO(98, 198, 255, 1),
];
const _glass = [
  Color.fromRGBO(120, 140, 170, .32),
  Color.fromRGBO(60, 75, 110, .40),
];
const _rim = [
  Color.fromRGBO(255, 255, 255, .55),
  Color.fromRGBO(255, 255, 255, .08),
  Color.fromRGBO(160, 190, 255, .6),
];
const _glow = [
  Color.fromRGBO(80, 120, 255, .75),
  Color.fromRGBO(80, 120, 255, 0),
];

TextPainter _title() => textPainter(
  'Now available',
  typeStyle(34, const Color(0xFFFFFFFF), weight: FontWeight.w900, kerning: -1),
);
TextPainter _name() => textPainter(
  'Stride · Running coach',
  typeStyle(17, const Color(0xFFFFFFFF), weight: FontWeight.bold),
);
TextPainter _rating() => textPainter(
  '★★★★★  4.9 · 12k ratings',
  typeStyle(15, const Color(0xBFFFFFFF), weight: FontWeight.bold),
);
TextPainter _action() => textPainter(
  'Get it free',
  typeStyle(17, rgb(0x05070c), weight: FontWeight.bold),
);
TextPainter _note() => textPainter(
  'Couch to 5K in eight weeks, at your own pace.',
  typeStyle(14, const Color(0x8CFFFFFF)),
);

/// The runner mark: three cubics in one stroke and a fourth from the middle, trimmed across both
/// contours by length.
final _runner = Path()
  ..moveTo(-52, -30)
  ..cubicTo(-30, -40, 0, -42, 18, -30)
  ..cubicTo(34, -18, 14, 0, -4, 6)
  ..cubicTo(14, 14, 34, 26, 44, 46)
  ..moveTo(-4, 6)
  ..cubicTo(-18, 22, -36, 34, -54, 34);
final _runnerMetrics = _runner.computeMetrics().toList();
final _runnerLength = _runnerMetrics.fold(0.0, (sum, m) => sum + m.length);

Path _runnerTo(double trim) {
  final path = Path();
  var remaining = _runnerLength * trim;
  for (final m in _runnerMetrics) {
    if (remaining <= 0) break;
    path.addPath(m.extractPath(0, math.min(remaining, m.length)), Offset.zero);
    remaining -= m.length;
  }
  return path;
}

class GlassIconRevealPainter extends CustomPainter {
  GlassIconRevealPainter({
    required this.time,
    required this.insets,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ValueGetter<double> time;
  final ValueGetter<EdgeInsets> insets;

  final _blob = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30);
  final _ink = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 17
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color.fromRGBO(255, 255, 255, .95);

  @override
  void paint(Canvas canvas, Size size) {
    final f = GlassIconRevealFrame(time());
    final layout = GlassIconRevealLayout(size, insets());
    final cx = layout.cx, cy = layout.cy;
    final icon = layout.icon;
    final x = icon.left, y = icon.top;
    final shape = RRect.fromRectAndRadius(icon, const Radius.circular(50));
    canvas.drawRect(Offset.zero & size, Paint()..color = _background);
    _backdrop(canvas, layout, f);

    // The glass: the backdrop again, blurred, inside the icon, then the tint.
    canvas
      ..save()
      ..clipRRect(shape)
      ..saveLayer(
        icon.inflate(64),
        Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      );
    _backdrop(canvas, layout, f);
    canvas
      ..restore()
      ..drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(icon.topLeft, icon.bottomRight, _glass),
      );

    // The flood from the bottom-left corner and the sheen, drained together.
    if (f.drain > .001 && (f.flood > 0 || f.sheenOpacity > 0)) {
      canvas.saveLayer(
        icon,
        Paint()..color = Color.fromRGBO(255, 255, 255, clamp01(f.drain)),
      );
      if (f.flood > 0) {
        canvas.drawCircle(
          Offset(x, y + _icon),
          f.flood,
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
            ..shader = ui.Gradient.linear(
              Offset(x, y + _icon),
              Offset(x + _icon, y),
              _flood,
              const [0, .5, 1],
            ),
        );
      }
      if (f.sheenOpacity > 0) {
        paintAbout(canvas, Offset(cx, cy), rotation: .35, () {
          canvas.drawRect(
            Rect.fromLTWH(x - 120 + 440 * f.sheen, y - 40, 50, 280),
            Paint()
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
              ..color = Color.fromRGBO(255, 255, 255, .9 * f.sheenOpacity),
          );
        });
      }
      canvas.restore();
    }
    canvas.restore(); // the icon's clip

    // The runner, drawn on, with its head popping in.
    if (f.drain > .001 && (f.trim > 0 || f.head > 0)) {
      final layered = f.drain < .999;
      if (layered)
        canvas.saveLayer(
          icon.inflate(20),
          Paint()..color = Color.fromRGBO(255, 255, 255, f.drain),
        );
      if (f.trim > 0) {
        canvas
          ..save()
          ..translate(cx - 4, cy + 4)
          ..drawPath(_runnerTo(f.trim), _ink)
          ..restore();
      }
      if (f.head > 0)
        canvas.drawCircle(
          Offset(cx + 42, cy - 52),
          f.head,
          Paint()..color = const Color(0xFFFFFFFF),
        );
      if (layered) canvas.restore();
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + .75, y + .75, 198.5, 198.5),
        const Radius.circular(49),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = ui.Gradient.linear(
          icon.topLeft,
          icon.bottomRight,
          _rim,
          const [0, .5, 1],
        ),
    );
    _copy(canvas, layout, f.glow);
  }

  void _backdrop(
    Canvas canvas,
    GlassIconRevealLayout layout,
    GlassIconRevealFrame f,
  ) {
    final cx = layout.cx, cy = layout.cy;
    final x = cx - 100, y = cy - 100;
    if (f.glow > 0) {
      canvas.drawCircle(
        Offset(cx, cy),
        200 * (.6 + .35 * f.glow),
        Paint()
          ..shader = ui.Gradient.radial(Offset(cx, cy), 200, _glow)
          ..color = Color.fromRGBO(0, 0, 0, clamp01(f.glow)),
      );
    }
    canvas
      ..drawCircle(
        Offset(x + 30, y + 180),
        60,
        _blob..color = const Color.fromRGBO(90, 110, 200, .35),
      )
      ..drawCircle(
        Offset(x + 170, y + 30),
        50,
        _blob..color = const Color.fromRGBO(120, 140, 180, .25),
      );
  }

  void _copy(Canvas canvas, GlassIconRevealLayout layout, double glow) {
    final cx = layout.cx;
    final titleTop = layout.size.height * .17;
    final title = _title(), name = _name();
    title.paint(canvas, Offset(cx - title.width / 2, titleTop));
    final nameTop = titleTop + title.height + 6;
    paintGroup(
      canvas,
      Rect.fromLTWH(cx - name.width / 2, nameTop, name.width, name.height),
      .55 + .45 * glow,
      () => name.paint(canvas, Offset(cx - name.width / 2, nameTop)),
    );
    final button = layout.button;
    final rating = _rating();
    rating.paint(
      canvas,
      Offset(cx - rating.width / 2, button.top - 16 - rating.height),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(29)),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final action = _action();
    action.paint(
      canvas,
      Offset(cx - action.width / 2, button.top + (58 - action.height) / 2),
    );
    final note = _note();
    note.paint(canvas, Offset(cx - note.width / 2, layout.noteTop));
  }

  @override
  bool shouldRepaint(GlassIconRevealPainter oldDelegate) => false;
}
