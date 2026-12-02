import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Canvas and typography primitives used by the SwiftUI and Compose ports.
class ShowcasePainter {
  const ShowcasePainter(this.canvas);

  final Canvas canvas;

  static Color color(int rgb, [double opacity = 1]) =>
      Color(0xFF000000 | rgb).withValues(alpha: opacity.clamp(0, 1).toDouble());

  void rect(
    double x,
    double y,
    double width,
    double height,
    int rgb, {
    double radius = 0,
    double opacity = 1,
  }) => canvas.drawRRect(
    _rounded(x, y, width, height, radius),
    Paint()..color = color(rgb, opacity),
  );

  void ellipse(
    double x,
    double y,
    double rx,
    double ry,
    int rgb, {
    double opacity = 1,
    double blur = 0,
  }) => canvas.drawOval(
    Rect.fromCenter(center: Offset(x, y), width: 2 * rx, height: 2 * ry),
    Paint()
      ..color = color(rgb, opacity)
      ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null,
  );

  void line(
    double x1,
    double y1,
    double x2,
    double y2,
    int rgb, {
    double width = 1,
    double opacity = 1,
  }) => canvas.drawLine(
    Offset(x1, y1),
    Offset(x2, y2),
    Paint()
      ..color = color(rgb, opacity)
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round,
  );

  void gradient(
    double x,
    double y,
    double width,
    double height,
    int start,
    int middle,
    int end, {
    double radius = 0,
    bool horizontal = false,
    double opacity = 1,
  }) => canvas.drawRRect(
    _rounded(x, y, width, height, radius),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(x, y),
        Offset(x + (horizontal ? width : 0), y + (horizontal ? 0 : height)),
        [color(start, opacity), color(middle, opacity), color(end, opacity)],
        [0, .5, 1],
      ),
  );

  void glow(
    double x,
    double y,
    double radius,
    int center,
    int edge,
    double opacity,
  ) => canvas.drawCircle(
    Offset(x, y),
    radius,
    Paint()
      ..shader = ui.Gradient.radial(Offset(x, y), radius, [
        color(center, opacity),
        color(edge, 0),
      ]),
  );

  void clip(
    double x,
    double y,
    double width,
    double height, [
    double radius = 0,
  ]) => canvas.clipRRect(_rounded(x, y, width, height, radius));

  void text(
    String content,
    double x,
    double y,
    double size,
    int rgb, {
    String? fontFamily,
    FontWeight weight = FontWeight.normal,
    FontStyle fontStyle = FontStyle.normal,
    bool centered = false,
    double opacity = 1,
    double? fitWidth,
  }) {
    if (opacity <= 0) return;
    final text = TextPainter(
      text: TextSpan(
        text: content,
        style: TextStyle(
          color: color(rgb, opacity),
          fontSize: size,
          fontFamily: fontFamily,
          fontWeight: weight,
          fontStyle: fontStyle,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    if (fitWidth == null) {
      text.paint(canvas, Offset(x - (centered ? text.width / 2 : 0), y));
    } else {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(fitWidth / math.max(1, text.width), 1);
      text.paint(canvas, Offset(centered ? -text.width / 2 : 0, 0));
      canvas.restore();
    }
    text.dispose();
  }

  void path(Path path, int rgb, {double opacity = 1, double width = 0}) {
    final paint = Paint()..color = color(rgb, opacity);
    if (width > 0) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width;
    }
    canvas.drawPath(path, paint);
  }

  static RRect _rounded(
    double x,
    double y,
    double width,
    double height,
    double radius,
  ) => RRect.fromRectAndRadius(
    Rect.fromLTWH(x, y, math.max(0, width), math.max(0, height)),
    Radius.circular(radius),
  );
}
