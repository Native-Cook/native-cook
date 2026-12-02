import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = CylinderMonthCarouselMetrics;

/// The picture on a card. It never changes, so it is recorded once and only moved afterwards.
ui.Picture cylinderMonthCarouselArt(CylinderMonthCarouselScene scene) {
  const w = _K.cardW, h = _K.cardH;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final seed = scene.seed;
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h * .62), [
        rgb(scene.sky),
        rgb(scene.haze),
      ]),
  );
  final sun = Offset(w * scene.sunX, h * (.16 + .04 * math.sin(seed * 5)));
  canvas
    ..drawCircle(sun, 62, Paint()..color = rgb(scene.sun, .22))
    ..drawCircle(sun, 30, Paint()..color = rgb(scene.sun))
    ..drawPath(
      _ridge(w, h, .5, .05, 1.1, seed),
      Paint()..color = rgb(scene.far),
    )
    ..drawPath(
      _ridge(w, h, .62, .06, .8, seed * 2.3 + 1),
      Paint()..color = rgb(scene.mid),
    );
  final pine = Paint()..color = rgb(scene.pine);
  final tree = Paint()..color = rgb(scene.tree);
  for (var k = 0; k < 6; k++) {
    final u = (k + .5 + .35 * math.sin(seed * 7 + k * 2.4)) / 6;
    final x = u * w;
    final base =
        h * (.62 + .06 * math.sin(u * 2 * math.pi * .8 + seed * 2.3 + 1)) + 8;
    final tall = 44 + 26 * (.5 + .5 * math.sin(seed * 3 + k * 1.7));
    if (k.isEven) {
      canvas
        ..drawRect(Rect.fromLTWH(x - 1.5, base - tall * .5, 3, tall * .5), pine)
        ..drawOval(
          Rect.fromLTWH(x - tall * .3, base - tall, tall * .6, tall * .78),
          tree,
        );
    } else {
      canvas.drawPath(
        Path()
          ..moveTo(x - tall * .24, base)
          ..lineTo(x, base - tall * 1.15)
          ..lineTo(x + tall * .24, base)
          ..close(),
        pine,
      );
    }
  }
  canvas
    ..drawPath(
      _ridge(w, h, .8, .035, .6, seed * 3.7 + 2),
      Paint()..color = rgb(scene.near),
    )
    // The bottom darkens so the artist's pill reads on any picture.
    ..drawRect(
      const Rect.fromLTWH(0, h * .6, w, h * .4),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, h * .6),
          const Offset(0, h),
          [rgb(0, 0), rgb(0, .4)],
        ),
    );
  return recorder.endRecording();
}

/// A range of hills: a sine wave across the card at the height [level], filled down to the bottom.
Path _ridge(
  double w,
  double h,
  double level,
  double swell,
  double waves,
  double turn,
) {
  final path = Path()..moveTo(0, h);
  for (var step = 0; step <= 24; step++) {
    final u = step / 24;
    path.lineTo(
      u * w,
      h * (level + swell * math.sin(u * 2 * math.pi * waves + turn)),
    );
  }
  return path
    ..lineTo(w, h)
    ..close();
}

/// SF Symbol `lock.fill` at 14 pt semibold, centred on [c] (drawn as paths: no symbol font here).
void cylinderMonthCarouselLock(
  Canvas canvas,
  Offset c,
  Paint fill,
  Paint line,
) {
  canvas
    ..drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: c + const Offset(0, 2.6),
          width: 11.2,
          height: 8.6,
        ),
        const Radius.circular(2),
      ),
      fill,
    )
    ..drawPath(
      Path()
        ..moveTo(c.dx - 3.5, c.dy - 1.4)
        ..lineTo(c.dx - 3.5, c.dy - 3.2)
        ..arcToPoint(
          Offset(c.dx + 3.5, c.dy - 3.2),
          radius: const Radius.circular(3.5),
        )
        ..lineTo(c.dx + 3.5, c.dy - 1.4),
      line,
    );
}

/// SF Symbol `heart` (outline) at 14 pt semibold, centred on [c].
void cylinderMonthCarouselHeart(Canvas canvas, Offset c, Paint line) {
  final x = c.dx, y = c.dy + .4;
  canvas.drawPath(
    Path()
      ..moveTo(x, y + 5.4)
      ..cubicTo(x - 1.6, y + 4.2, x - 7, y + .6, x - 7, y - 2.4)
      ..cubicTo(x - 7, y - 4.8, x - 5.3, y - 6.2, x - 3.5, y - 6.2)
      ..cubicTo(x - 1.9, y - 6.2, x - .6, y - 5.2, x, y - 3.8)
      ..cubicTo(x + .6, y - 5.2, x + 1.9, y - 6.2, x + 3.5, y - 6.2)
      ..cubicTo(x + 5.3, y - 6.2, x + 7, y - 4.8, x + 7, y - 2.4)
      ..cubicTo(x + 7, y + .6, x + 1.6, y + 4.2, x, y + 5.4)
      ..close(),
    line,
  );
}
