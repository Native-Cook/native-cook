import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';

/// Swift's colours.
abstract final class FarliColors {
  static final orange = rgb(0xF04A2D);
  static final paper = rgb(0xFFFDF7);
  static final ink = rgb(0x222B28);
  static final secondary = rgb(0x6E7770);
}

/// The three bundled photographs (Swift's `FarliDotSplash-*.jpg`).
abstract final class FarliDotSplashResources {
  static ui.Image? hero, canyon, coast;
  static Future<void>? _loading;
  static bool get ready => hero != null && canyon != null && coast != null;
  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/splash/farli_dot_splash/assets/$name.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }

  static Future<void> _load() async {
    hero = await _image('hero');
    canyon = await _image('canyon');
    coast = await _image('coast');
  }
}

/// SwiftUI's `context.draw(Text, at:, anchor:)`: the line box's [anchor] point at (x, y).
void farliText(
  Canvas canvas,
  String text,
  double x,
  double y,
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  double ax = 0,
}) {
  final painter = textPainter(text, typeStyle(size, color, weight: weight));
  painter.paint(canvas, Offset(x - ax * painter.width, y - painter.height / 2));
}

RSuperellipse _rounded(double x, double y, double w, double h, double r) =>
    RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      Radius.circular(r),
    );

/// The travel feed behind the aperture (Swift's `drawHome`), in design points.
void paintFarliHome(Canvas c) {
  final fill = Paint();
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  c.drawRect(
    const Rect.fromLTWH(0, 0, 393, 852),
    fill..color = FarliColors.paper,
  );
  farliText(c, 'farli', 24, 87, 26, FarliColors.ink, weight: FontWeight.w700);
  final sparkle = Path()
    ..moveTo(355, 74)
    ..quadraticBezierTo(355, 85, 366, 85)
    ..quadraticBezierTo(355, 85, 355, 96)
    ..quadraticBezierTo(355, 85, 344, 85)
    ..quadraticBezierTo(355, 85, 355, 74);
  c.drawPath(sparkle, fill..color = FarliColors.orange);
  c.drawRSuperellipse(
    _rounded(24, 112, 345, 46, 23),
    fill..color = rgb(0xF1F2EA),
  );
  stroke.color = FarliColors.secondary;
  c.drawOval(const Rect.fromLTWH(40, 128, 11, 11), stroke);
  c.drawLine(
    const Offset(50, 138),
    const Offset(54, 142),
    Paint()
      ..color = FarliColors.secondary
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round,
  );
  farliText(c, 'Where will you wander?', 65, 135, 13, FarliColors.secondary);
  farliText(
    c,
    'Find your',
    24,
    195,
    32,
    FarliColors.ink,
    weight: FontWeight.w700,
  );
  farliText(
    c,
    'somewhere.',
    24,
    232,
    32,
    FarliColors.ink,
    weight: FontWeight.w700,
  );
  farliText(
    c,
    'Small detours. Big memories.',
    24,
    264,
    13,
    FarliColors.secondary,
  );
  _landscape(c);
  farliText(
    c,
    'A little closer',
    24,
    584,
    21,
    FarliColors.ink,
    weight: FontWeight.w600,
  );
  farliText(
    c,
    'View all',
    369,
    584,
    11,
    FarliColors.orange,
    weight: FontWeight.w600,
    ax: 1,
  );
  _mini(c, 24, FarliDotSplashResources.canyon);
  _mini(c, 202, FarliDotSplashResources.coast);
  farliText(
    c,
    'Amber Canyon',
    24,
    756,
    14,
    FarliColors.ink,
    weight: FontWeight.w600,
  );
  farliText(
    c,
    'Moss Coast',
    202,
    756,
    14,
    FarliColors.ink,
    weight: FontWeight.w600,
  );
  farliText(c, '12 local adventures', 24, 777, 10, FarliColors.secondary);
  farliText(c, '8 slow escapes', 202, 777, 10, FarliColors.secondary);
  c.drawRect(
    const Rect.fromLTWH(0, 794, 393, 58),
    fill..color = FarliColors.paper,
  );
  c.drawRect(
    const Rect.fromLTWH(24, 794, 345, .75),
    fill..color = rgb(0xE6E8E0),
  );
  c.drawOval(
    const Rect.fromLTWH(58, 803, 14, 14),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = FarliColors.orange,
  );
  final needle = Path()
    ..moveTo(61, 813)
    ..lineTo(69, 807)
    ..lineTo(66, 815)
    ..close();
  c.drawPath(needle, fill..color = FarliColors.orange);
  final heart = Path()
    ..moveTo(196.5, 817)
    ..cubicTo(180, 807, 190, 798, 189, 807)
    ..cubicTo(197, 800, 205, 800, 204, 807)
    ..quadraticBezierTo(207, 811, 196.5, 817);
  c.drawPath(
    heart,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..color = FarliColors.secondary,
  );
  c.drawRSuperellipse(_rounded(321, 803, 14, 14, 3), stroke);
  c.drawRSuperellipse(_rounded(325, 800, 6, 5, 2), stroke);
}

void _photo(Canvas c, ui.Image? image, Rect rect) {
  if (image == null) return;
  c.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    rect,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

void _landscape(Canvas c) {
  c.save();
  c.clipRSuperellipse(_rounded(24, 286, 345, 262, 22));
  _photo(
    c,
    FarliDotSplashResources.hero,
    const Rect.fromLTWH(24, 286, 345, 262),
  );
  c.drawRect(
    const Rect.fromLTWH(24, 286, 345, 96),
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(24, 286),
        const Offset(24, 382),
        [rgb(0x000000, .22), rgb(0x000000, 0)],
      ),
  );
  c.drawRect(
    const Rect.fromLTWH(24, 386, 345, 162),
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(24, 386),
        const Offset(24, 548),
        [rgb(0x173E36, 0), rgb(0x173E36, .78)],
      ),
  );
  farliText(
    c,
    'THE LONG WAY HOME',
    43,
    310,
    9,
    FarliColors.paper,
    weight: FontWeight.w600,
  );
  farliText(
    c,
    'The quiet side',
    43,
    474,
    24,
    FarliColors.paper,
    weight: FontWeight.w700,
  );
  farliText(
    c,
    'of everywhere.',
    43,
    502,
    24,
    FarliColors.paper,
    weight: FontWeight.w700,
  );
  farliText(
    c,
    'Explore the valley  ↗',
    43,
    530,
    11,
    rgb(0xFFFDF7, .92),
    weight: FontWeight.w500,
  );
  c.restore();
}

void _mini(Canvas c, double x, ui.Image? image) {
  c.save();
  c.clipRSuperellipse(_rounded(x, 610, 167, 127, 16));
  _photo(c, image, Rect.fromLTWH(x, 610, 167, 127));
  c.drawOval(
    Rect.fromLTWH(x + 133, 620, 24, 24),
    Paint()..color = rgb(0xFFFDF7, .95),
  );
  farliText(
    c,
    '↗',
    x + 145,
    632,
    15,
    FarliColors.ink,
    weight: FontWeight.w500,
    ax: .5,
  );
  c.restore();
}
