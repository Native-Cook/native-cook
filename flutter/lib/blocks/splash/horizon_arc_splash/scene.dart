import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = HorizonArcSplashMotion;

/// The fixed copy of the screen (Swift `HorizonArcSplashCopy`): only sizes and positions are kept;
/// painters are fetched from the shared cache where they are painted.
class HorizonArcSplashCopy {
  HorizonArcSplashCopy(this.size, this.safe, this.dpr) {
    final width = math.max(1.0, size.width - 48);
    _wrap = width;
    final heights = <double>[];
    final widths = <double>[];
    for (final word in words) {
      widths.add(advance(word, wordStyle));
      heights.add(textPainter(word, wordStyle).height);
    }
    final rows = <List<int>>[[]];
    var rowWidth = 0.0;
    for (var i = 0; i < words.length; i++) {
      if (rowWidth + widths[i] > width && rows.last.isNotEmpty) {
        rows.add([]);
        rowWidth = 0;
      }
      rows.last.add(i);
      rowWidth += widths[i];
    }
    var y = (size.height * .42 * dpr).roundToDouble() / dpr;
    for (final row in rows) {
      final total = row.fold(0.0, (s, i) => s + widths[i]);
      var x = (size.width - total) / 2;
      var tallest = 0.0;
      for (final i in row) {
        wordPoints[i] = Offset((x * dpr).floorToDouble() / dpr, y);
        x += widths[i];
        tallest = math.max(tallest, heights[i]);
      }
      y += tallest;
    }
  }

  final Size size;
  final EdgeInsets safe;
  final double dpr;
  late final double _wrap;

  static const words = [
    'Every ',
    'trip ',
    'starts ',
    'with ',
    'a ',
    'horizon ',
  ];
  final wordPoints = List.filled(words.length, Offset.zero);

  static final wordStyle = typeStyle(
    24,
    rgb(0xFFFFFF),
    weight: FontWeight.w500,
    kerning: -.2,
  );
  static final brandStyle = typeStyle(
    15,
    rgb(_M.ice),
    weight: FontWeight.w800,
    kerning: 2,
  );
  static final headingStyle = typeStyle(
    38,
    rgb(0xFFFFFF),
    weight: FontWeight.w900,
    kerning: -1.2,
    lineHeight: 42,
  );
  static final subStyle = typeStyle(16, rgb(0xFFFFFF, .7), lineHeight: 22);
  static final actionStyle = typeStyle(
    17,
    rgb(_M.background),
    weight: FontWeight.w700,
  );
  static final accountStyle = typeStyle(
    15,
    rgb(0xFFFFFF, .75),
    weight: FontWeight.w600,
  );

  /// A run's advance including trailing spaces (TextKit's used rect keeps them).
  static double advance(String text, TextStyle style) =>
      textPainter('$text|', style).width - textPainter('|', style).width;

  static final _fill = Paint();
  static const _white = Color(0xFFFFFFFF);

  void draw(Canvas c, double t) {
    for (var i = 0; i < words.length; i++) {
      final u =
          _M.seg(t, .9 + i * .12, 1.4 + i * .12) * (1 - _M.seg(t, 3.9, 4.3));
      if (u <= .001) continue;
      final painter = textPainter(words[i], wordStyle);
      final at = wordPoints[i].translate(0, 8 * (1 - u));
      paintGroup(c, at & painter.size, u, () => painter.paint(c, at));
    }
    final u = _M.seg(t, 4.6, 5.2) * (1 - _M.seg(t, 7.2, 7.7));
    if (u <= 0) return;
    paintGroup(c, Offset.zero & size, u, () {
      c
        ..save()
        ..translate(0, 14 * (1 - u));
      final pageTop = safe.top + 60;
      final brand = textPainter('FARSIDE', brandStyle);
      brand.paint(c, Offset(24, pageTop));
      final headingTop = pageTop + brand.height + 12;
      final heading = textPainter(
        'Plan the trips\nbeyond the map',
        headingStyle,
        width: _wrap,
      );
      heading.paint(c, Offset(24, headingTop));
      textPainter(
        'Routes, stays and the long way round, in one quiet place.',
        subStyle,
        width: math.min(280.0, _wrap),
      ).paint(c, Offset(24, headingTop + heading.height + 10));
      final account = textPainter('I already have an account', accountStyle);
      final buttonTop =
          size.height - safe.bottom - 14 - account.height - 14 - 58;
      final button = Rect.fromLTWH(24, buttonTop, size.width - 48, 58);
      c.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(button, const Radius.circular(29)),
        _fill..color = _white,
      );
      // Yoga floors text origins to the pixel grid.
      final action = textPainter('Start exploring', actionStyle);
      action.paint(
        c,
        Offset(
          ((size.width - action.width) * .5 * dpr).floorToDouble() / dpr,
          ((button.center.dy - action.height * .5) * dpr).floorToDouble() / dpr,
        ),
      );
      account.paint(
        c,
        Offset(
          ((size.width - account.width) * .5 * dpr).floorToDouble() / dpr,
          button.bottom + 14,
        ),
      );
      c.restore();
    });
  }
}

/// The rims, planet, beam and meteors (Swift `HorizonArcSplashArt.draw`).
abstract final class HorizonArcSplashArt {
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _fill = Paint();
  static final _meteor = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  static final _beam = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20);

  // (width, SwiftUI blur radius, colour, alpha); the glow layer's alpha is scaled by the breath.
  static const _layers = [
    (26.0, 22.0, _M.blue, .55),
    (9.0, 6.0, _M.blue, .9),
    (2.5, .8, _M.ice, 1.0),
  ];
  static final _blurs = [
    for (final l in _layers) MaskFilter.blur(BlurStyle.normal, l.$2 / 2),
  ];

  static void rim(Canvas c, double x, double y, double alpha, double glow) {
    if (alpha <= .001) return;
    for (var i = 0; i < _layers.length; i++) {
      final l = _layers[i];
      final a = _M.clamp(alpha * l.$4 * (i == 0 ? glow : 1));
      if (a <= 0) continue;
      c.drawCircle(
        Offset(x, y),
        _M.rimRadius,
        _stroke
          ..strokeWidth = l.$1
          ..maskFilter = _blurs[i]
          ..color = rgb(l.$3, a),
      );
    }
  }

  static void draw(Canvas c, double t, double shower, Size size) {
    final width = size.width, height = size.height;
    final cx = width / 2;
    final dim = 1 - _M.seg(t, 7.2, 7.9);
    final fadeIn = _M.seg(t, 7.9, 8.5);
    if (t < 1.4) {
      final y = 40 + (height + 120) * _M.easeIn(_M.seg(t, 0, 1.4));
      rim(c, cx, y - _M.rimRadius, 1, 1);
    } else if (fadeIn > 0) {
      rim(c, cx, 40 - _M.rimRadius, fadeIn, 1);
    }

    final rise = _M.easeOut(_M.seg(t, 1.5, 2.5));
    final swell = _M.easeInOut(_M.seg(t, 3.9, 4.7));
    if (rise > 0 && dim > 0) {
      final top =
          height +
          30 -
          (height + 30 - height * .62) * rise +
          height * .08 * swell;
      final breathe =
          1 +
          .2 * math.sin(math.max(0.0, t - 2.5) * math.pi * 1.4) * (1 - swell);
      final radius = _M.rimRadius * (1 + 1.2 * swell);
      final cy = top + radius;
      if (swell > 0) {
        final a = swell * dim;
        c.drawCircle(
          Offset(cx, cy),
          radius,
          _fill
            ..color = rgb(0xFFFFFF, a)
            ..shader = ui.Gradient.radial(
              Offset(cx, top),
              radius * .55,
              const [Color(0xFF3D8BFF), Color(0xFF1A3FD6), Color(0xFF08155C)],
              const [0, .45, 1],
            ),
        );
        _fill.shader = null;
        final b = swell * dim * .85;
        c
          ..save()
          ..translate(width, 0)
          ..rotate(-32 * math.pi / 180)
          ..translate(-width, 0);
        c.drawRect(
          Rect.fromLTWH(width * .35, -100, width * .5, height * 1.4),
          _beam
            ..color = rgb(0xFFFFFF, b)
            ..shader = ui.Gradient.linear(Offset.zero, Offset(0, height), [
              rgb(_M.blue, 0),
              rgb(_M.blue, .55),
            ]),
        );
        c.restore();
      }
      // The reference keeps the stroke radius at 250 even as the filled planet grows.
      rim(c, cx, cy, dim, breathe);
    }

    final on = _M.seg(t, 4.4, 4.8) * (1 - _M.seg(t, 7, 7.4));
    final a = math.max(on, shower);
    if (a <= .01) return;
    for (var i = 0; i < 12; i++) {
      final index = i.toDouble();
      final phase = ((t + index * .9 / 12 * 3.1) % .9) / .9;
      final sx = width * (.55 + .45 * ((index * .37) % 1)) + 60;
      final sy = height * (.02 + .3 * ((index * .61) % 1)) - 40;
      final distance = 260 * phase;
      final x = sx - distance * .5;
      final y = sy + distance * .87;
      final tail = 46 + 30 * ((index * .23) % 1);
      final start = Offset(x + tail * .5, y - tail * .87);
      final end = Offset(x, y);
      final alpha = _M.clamp(a * math.sin(math.pi * phase) * dim);
      if (alpha <= 0) continue;
      c.drawLine(
        start,
        end,
        _meteor
          ..shader = ui.Gradient.linear(start, end, [
            rgb(0xFFFFFF, 0),
            rgb(0xFFFFFF, alpha),
          ]),
      );
      c.drawCircle(end, 3.2, _fill..color = rgb(0xFFFFFF, alpha));
    }
  }
}
