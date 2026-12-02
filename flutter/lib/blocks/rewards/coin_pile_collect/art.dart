import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CoinPileCollectMotion;

const _bold = 'CoinPileCollectOnestExtraBold',
    _semi = 'CoinPileCollectOnestSemiBold';

/// The three programs and the 576 × 192 alpha ridge atlas (the H mark, "$", "€"), made once
/// (CoinPileCollectResources).
abstract final class CoinPileCollectResources {
  static ui.FragmentProgram? pile, exchange, page;
  static ui.Image? atlas;
  static Future<void>? _loading;

  static bool get ready =>
      pile != null && exchange != null && page != null && atlas != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const dir = 'lib/blocks/rewards/coin_pile_collect';
    pile = await ui.FragmentProgram.fromAsset('$dir/pile.frag');
    exchange = await ui.FragmentProgram.fromAsset('$dir/exchange.frag');
    page = await ui.FragmentProgram.fromAsset('$dir/page.frag');
    atlas = await _atlas();
  }

  static Future<ui.Image> _atlas() async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 5.2;
    const pts = <double>[
      46.0,
      40,
      76,
      40,
      76,
      82,
      116,
      82,
      116,
      40,
      146,
      40,
      146,
      152,
      116,
      152,
      116,
      110,
      76,
      110,
      76,
      152,
      46,
      152,
    ];
    final h = Path()..moveTo(pts[0], pts[1]);
    for (var i = 2; i < pts.length; i += 2) {
      h.lineTo(pts[i], pts[i + 1]);
    }
    h.close();
    c.drawPath(h, stroke);
    for (final (index, text) in const [(0, r'$'), (1, '€')]) {
      final p = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: _bold,
            fontSize: 168,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = 4.6
              ..color = const Color(0xFFFFFFFF),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final ascent = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final metrics = p.computeLineMetrics();
      final cap = (metrics.isEmpty ? ascent : metrics.first.ascent) * .7;
      paintBaseline(
        c,
        p,
        (index + 1) * 192 + (192 - p.width) / 2,
        96 + cap / 2,
      );
      p.dispose();
    }
    final sharp = await rec.endRecording().toImage(576, 192);
    final rec2 = ui.PictureRecorder();
    Canvas(rec2).drawImage(
      sharp,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 1.25,
          sigmaY: 1.25,
          tileMode: TileMode.decal,
        ),
    );
    final out = await rec2.endRecording().toImage(576, 192);
    sharp.dispose();
    return out;
  }
}

/// Same 18 straight segments per superellipse corner (exponent 4.6) as squirclePath in RN.
Path coinPileCollectSquircle(double x, double y, double w, double h, double r) {
  final p = Path()
    ..moveTo(x + r, y)
    ..lineTo(x + w - r, y);
  void corner(
    double cx,
    double cy,
    double sx,
    double sy,
    double from,
    double to,
  ) {
    for (var i = 0; i <= 18; i++) {
      final t = from + (to - from) * i / 18;
      p.lineTo(
        cx + sx * r * math.pow(math.cos(t).abs(), 2 / 4.6),
        cy + sy * r * math.pow(math.sin(t).abs(), 2 / 4.6),
      );
    }
  }

  const q = math.pi / 2;
  corner(x + w - r, y + r, 1, -1, q, 0);
  p.lineTo(x + w, y + h - r);
  corner(x + w - r, y + h - r, 1, 1, 0, q);
  p.lineTo(x + r, y + h);
  corner(x + r, y + h - r, -1, 1, q, 0);
  p.lineTo(x, y + r);
  corner(x + r, y + r, -1, -1, 0, q);
  return p..close();
}

/// cpc-art's vector layers (CoinPileCollectArt): the page's tiles and copy, the hopper's copy, pill and
/// rolling amount.
class CoinPileCollectArt {
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _blur = Paint();
  final _layer = Paint();
  ui.Picture? _static;
  double _staticBottom = -1;
  final _pile = coinPileCollectSquircle(0, 0, 174, 340, 40);
  static final _bloom = ui.Gradient.radial(Offset.zero, 35 * 2.3, const [
    Color.fromRGBO(63, 233, 255, .28),
    Color.fromRGBO(63, 233, 255, 0),
  ]);
  static final _pillShader = ui.Gradient.linear(
    const Offset(0, 268),
    const Offset(0, 328),
    const [Color(0xFFF7C943), Color(0xFFF1B92E)],
  );
  static final _rimShader = ui.Gradient.linear(
    const Offset(46, 0),
    const Offset(152, 0),
    const [
      Color.fromRGBO(63, 233, 255, 0),
      Color.fromRGBO(63, 233, 255, 1),
      Color.fromRGBO(63, 233, 255, 0),
    ],
    const [0, .5, 1],
  );

  void dispose() {
    _static?.dispose();
    _static = null;
  }

  TextPainter _text(
    String s,
    double size,
    double track,
    bool bold,
    Color color,
  ) => textPainter(
    s,
    TextStyle(
      fontFamily: bold ? _bold : _semi,
      fontSize: size,
      letterSpacing: track * size,
      color: color,
    ),
  );

  void line(
    Canvas c,
    String s,
    double size,
    double track,
    bool bold,
    double x,
    double y,
    Color color,
  ) => paintBaseline(c, _text(s, size, track, bold, color), x, y);

  void _blurFill(Canvas c, Path p, Color color, double sigma) {
    _blur
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    c.drawPath(p, _blur);
  }

  Path _round(double x, double y, double w, double h, double r) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
    );

  Path _ellipse(double x, double y, double w, double h) =>
      Path()..addOval(Rect.fromLTWH(x, y, w, h));

  /// Everything of the background but the magenta tile's shadow, recorded once per screen height.
  void background(Canvas c, double bottom, double theta) {
    if (_static == null || _staticBottom != bottom) {
      _static?.dispose();
      final rec = ui.PictureRecorder();
      final s = Canvas(rec);
      _avatars(s);
      _back(s);
      const baseline = 158 + 56 * .708;
      const ink = Color(0xFFF7F4EE);
      line(s, 'Today’s', 56, -.035, true, 24, baseline, ink);
      line(s, 'offers', 56, -.035, true, 24, baseline + 56, ink);
      _lime(s);
      _navy(s, bottom);
      const first = 664 + 6 + 34 * .708;
      for (final (i, t) in const [
        (0, 'Get your'),
        (1, 'Premium'),
        (2, 'card'),
      ]) {
        line(s, t, 34, -.03, true, 24, first + i * 36, ink);
      }
      _static = rec.endRecording();
      _staticBottom = bottom;
    }
    c.drawPicture(_static!);
    _magenta(c, theta);
  }

  void _avatars(Canvas c) {
    const colors = [0x7C6CF0, 0xF2B92E, 0xB7F04A];
    const monograms = ['A', 'M', 'K'];
    for (var k = 0; k < 3; k++) {
      final cx = 362 - k * 28.0, cy = 86.0;
      c.drawCircle(Offset(cx, cy), 22.5, _fill..color = rgb(0x07040C));
      c.drawCircle(Offset(cx, cy), 20, _fill..color = rgb(colors[k]));
      _fill.shader = ui.Gradient.linear(
        Offset(cx - 20, cy - 20),
        Offset(cx + 20, cy + 20),
        const [
          Color.fromRGBO(255, 255, 255, .28),
          Color.fromRGBO(255, 255, 255, 0),
          Color.fromRGBO(0, 0, 0, .18),
        ],
        const [0, .5, 1],
      );
      c.drawCircle(Offset(cx, cy), 20, _fill);
      _fill.shader = null;
      final p = _text(
        monograms[2 - k],
        16,
        0,
        true,
        rgb(k == 0 ? 0xF7F4EE : 0x14131C),
      );
      paintBaseline(c, p, cx - p.width / 2 + (k == 0 ? 0 : 6), cy + 5.6);
    }
  }

  void _back(Canvas c) {
    c.drawPath(
      Path()
        ..moveTo(44, 130)
        ..lineTo(27, 130)
        ..moveTo(34, 123)
        ..lineTo(27, 130)
        ..lineTo(34, 137),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(0xF7F4EE),
    );
  }

  void _lime(Canvas c) {
    final tile = coinPileCollectSquircle(24, 290, 172, 180, 36);
    c.drawPath(tile, _fill..color = rgb(0x6CA824));
    c.save();
    c.clipPath(tile);
    c.translate(24, 290);
    const first = 18 + 20 * .708;
    line(c, 'Protect your', 20, -.012, true, 18, first, rgb(0xF7FBEA));
    line(c, 'funds', 20, -.012, true, 18, first + 24, rgb(0xF7FBEA));
    const cx = 18.0, cy = 88.0, cw = 136.0, ch = 80.0;
    _blurFill(c, _round(cx, cy + 5, cw, ch, 11), rgb(0x03141B, .42), 5);
    final card = _round(cx, cy, cw, ch, 10);
    c.drawPath(
      card,
      _fill
        ..shader = ui.Gradient.linear(
          const Offset(cx, cy),
          const Offset(cx + cw, cy + ch),
          [rgb(0x0B1450), rgb(0x1D2D86)],
        ),
    );
    c.drawPath(
      card,
      _fill
        ..shader = ui.Gradient.linear(
          const Offset(cx, cy),
          const Offset(cx + cw * .9, cy + ch),
          [
            const Color.fromRGBO(255, 255, 255, .2),
            const Color.fromRGBO(255, 255, 255, 0),
            rgb(0x788CFF, .16),
          ],
          const [0, .45, 1],
        ),
    );
    _fill.shader = null;
    line(c, 'halden', 15, -.01, true, cx + 12, cy + 26, rgb(0xF7F4EE, .82));
    final url = _text('HALDEN.CARD', 7, .06, false, rgb(0xF7F4EE, .5));
    paintBaseline(c, url, cx + cw - 12 - url.width, cy + ch - 10);
    final film = _round(cx - 5, cy - 5, cw + 10, ch + 10, 15);
    c.drawPath(film, _fill..color = rgb(0xEBF5FF, .07));
    c.drawPath(
      film,
      _stroke
        ..color = rgb(0xF0F8FF, .55)
        ..strokeWidth = 1.1,
    );
    final crease = Path()
      ..moveTo(cx - 3, cy + 14)
      ..cubicTo(cx + 22, cy + 6, cx + 40, cy + 22, cx + 64, cy - 2)
      ..moveTo(cx + cw + 3, cy + ch - 18)
      ..cubicTo(
        cx + cw - 22,
        cy + ch - 8,
        cx + cw - 40,
        cy + ch - 24,
        cx + cw - 70,
        cy + ch + 3,
      )
      ..moveTo(cx + 6, cy + ch + 3)
      ..cubicTo(
        cx + 18,
        cy + ch - 10,
        cx + 30,
        cy + ch - 4,
        cx + 44,
        cy + ch + 3,
      );
    c.drawPath(
      crease,
      _stroke
        ..color = const Color.fromRGBO(255, 255, 255, .22)
        ..strokeWidth = .9
        ..strokeCap = StrokeCap.round,
    );
    _stroke.strokeCap = StrokeCap.butt;
    _blurFill(
      c,
      _ellipse(cx + 6, cy + 4, 34, 10),
      const Color.fromRGBO(255, 255, 255, .35),
      3,
    );
    c.restore();
  }

  void _navy(Canvas c, double bottom) {
    final tile = coinPileCollectSquircle(
      204,
      598,
      174,
      math.max(bottom + 48 - 598, 162),
      36,
    );
    c.drawPath(
      tile,
      _fill
        ..shader = ui.Gradient.linear(
          const Offset(204, 598),
          const Offset(204 + 174 * .3, 858),
          [rgb(0x2B3868), rgb(0x10173D)],
        ),
    );
    _fill.shader = null;
    c.save();
    c.clipPath(tile);
    c.translate(204, 598);
    final grid = Path();
    for (var i = -48; i < 22; i++) {
      final x = i * 12.0;
      grid
        ..moveTo(x, 0)
        ..lineTo(x + 576, 640)
        ..moveTo(x + 576, 0)
        ..lineTo(x, 640);
    }
    c.drawPath(
      grid,
      _stroke
        ..color = rgb(0x96AAFF, .1)
        ..strokeWidth = .8,
    );
    final p = textPainter(
      'halden',
      TextStyle(
        fontFamily: _bold,
        fontSize: 30,
        letterSpacing: -.02 * 30,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(0xF7F4EE, .5),
      ),
    );
    paintBaseline(c, p, 18, 140);
    c.restore();
  }

  final _magentaTile = coinPileCollectSquircle(24, 478, 172, 162, 36);
  static final _magentaShader = ui.Gradient.linear(
    const Offset(24, 478),
    const Offset(67, 640),
    const [Color(0xFFA94696), Color(0xFF8F3A84)],
  );
  final _shade = Paint()
    ..color = rgb(0x3A0C36, .45)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);

  void _magenta(Canvas c, double theta) {
    c.drawPath(_magentaTile, _fill..shader = _magentaShader);
    _fill.shader = null;
    c.save();
    c.clipPath(_magentaTile);
    final wide = math.cos(theta).abs() * 50 + 5;
    c.drawOval(
      Rect.fromLTWH(24 + 100 - wide, 478 + 70 - 50, wide * 2, 100),
      _shade,
    );
    c.restore();
  }

  void exchangeCopy(Canvas c) {
    const ink = Color(0xFFF7F4EE);
    line(c, 'Exchange', 17, -.008, false, 16, 150 - 20, ink);
    line(c, 'currency', 17, -.008, false, 16, 150, ink);
  }

  void hopper(Canvas c, Float64List a) {
    c.save();
    c.clipPath(_pile);
    for (var i = 0; i < 26; i++) {
      final o = i * 32, g = a[o + 8];
      if (g < .06 || a[o + 9] < .5) continue;
      c.save();
      c.translate(a[o], a[o + 1]);
      c.drawCircle(
        Offset.zero,
        35 * 2.3,
        _fill
          ..shader = _bloom
          ..blendMode = BlendMode.plus
          ..color = Color.fromRGBO(0, 0, 0, math.min(g, 1)),
      );
      c.restore();
    }
    _fill
      ..shader = null
      ..blendMode = BlendMode.srcOver
      ..color = const Color(0xFF000000);
    const ctl = 1024;
    final press = a[ctl + 7],
        bulge = a[ctl + 8],
        pillA = a[ctl + 11],
        lit = a[ctl + 10],
        flow = a[ctl + 22];
    const ink = Color(0xFFF7F4EE);
    line(c, 'You earned', 15, -.004, false, 18, 34, ink);
    line(c, 'in September', 15, -.004, false, 18, 88, ink);
    final k = _M.clamp01(lit);
    final color = Color.fromRGBO(
      (_M.mix(244, 248, k)).round(),
      (_M.mix(193, 216, k)).round(),
      (_M.mix(58, 120, k)).round(),
      1,
    );
    _amount(c, a[ctl + 12], 18, 68, color);
    final sx = 1 - .03 * press, sy = sx * (1 + bulge);
    c.translate(99, 298);
    c.scale(sx, sy);
    c.translate(-99, -298);
    _blurFill(
      c,
      _round(26, 274, 146, 58, 30),
      rgb(0x03141B, .5 * pillA * (1 - .6 * press)),
      7,
    );
    final pill = RRect.fromRectAndRadius(
      const Rect.fromLTWH(24, 268, 150, 60),
      const Radius.circular(30),
    );
    c.drawRRect(
      pill,
      _fill
        ..shader = _pillShader
        ..color = Color.fromRGBO(0, 0, 0, _M.clamp01(pillA)),
    );
    _fill
      ..shader = null
      ..color = const Color(0xFF000000);
    if (flow > .01 && lit > .01) {
      c.drawLine(
        const Offset(46, 268.5),
        const Offset(152, 268.5),
        _stroke
          ..shader = _rimShader
          ..strokeWidth = 1
          ..strokeCap = StrokeCap.round
          ..color = Color.fromRGBO(0, 0, 0, _M.clamp01(.6 * flow * lit)),
      );
      _stroke
        ..shader = null
        ..strokeCap = StrokeCap.butt;
    }
    final collect = _text(
      'Collect',
      17,
      -.006,
      false,
      rgb(0x3A2600, _M.clamp01(pillA)),
    );
    paintBaseline(c, collect, 99 - collect.width / 2, 298 + 17 * .708 / 2);
    c.restore();
  }

  TextStyle _digitStyle(Color color) => TextStyle(
    fontFamily: _bold,
    fontSize: 30,
    color: color,
    fontFeatures: const [ui.FontFeature.tabularFigures()],
  );

  void _digit(
    Canvas c,
    double q,
    double from,
    double x,
    double base,
    double alpha,
    Color color,
  ) {
    if (alpha < .01) return;
    final fl = q.floorToDouble(), fraction = q - fl;
    final roll = from >= 1 ? 0.0 : _M.smooth(from, 1, fraction);
    final d0 = (fl.toInt() % 10 + 10) % 10, d1 = (d0 + 1) % 10;
    const size = 30.0;
    final a0 = alpha * (1 - _M.smooth(0, .6, roll)),
        a1 = alpha * _M.smooth(.4, 1, roll);
    void draw(int d, double y, double a, double blur) {
      if (a <= .003) return;
      final p = textPainter('$d', _digitStyle(color));
      final layered = a < 1 || blur > 0;
      if (layered) {
        _layer
          ..color = Color.fromRGBO(255, 255, 255, math.min(a, 1))
          ..imageFilter = blur > 0
              ? ui.ImageFilter.blur(
                  sigmaX: blur,
                  sigmaY: blur,
                  tileMode: TileMode.decal,
                )
              : null;
        c.saveLayer(Rect.fromLTWH(x - 10, y - 40, 40, 56), _layer);
      }
      paintBaseline(c, p, x, y);
      if (layered) c.restore();
    }

    draw(d0, base - roll * size * .3, a0, roll > .02 ? roll * size * .05 : 0);
    draw(
      d1,
      base + (1 - roll) * size * .3,
      a1,
      roll < .98 ? (1 - roll) * size * .05 : 0,
    );
  }

  void _amount(Canvas c, double cents, double x0, double base, Color color) {
    final v = math.max(cents, 0.0), dollars = v / 100;
    const size = 30.0;
    const adv = (.674 - .01) * size,
        dollarAdv = (.666 - .01) * size,
        dotAdv = (.338 - .01) * size;
    final nd =
        1 +
        _M.smooth(9.5, 10, dollars) +
        _M.smooth(99.5, 100, dollars) +
        _M.smooth(999.5, 1000, dollars);
    final xDot = x0 + dollarAdv + nd * adv;
    paintBaseline(c, textPainter(r'$', _digitStyle(color)), x0, base);
    paintBaseline(c, textPainter('.', _digitStyle(color)), xDot, base);
    for (var k = 0; k < 6; k++) {
      final x = k < 2 ? xDot + dotAdv + (1 - k) * adv : xDot - (k - 1) * adv;
      final alpha = switch (k) {
        3 => _M.smooth(9.5, 10, dollars),
        4 => _M.smooth(99.5, 100, dollars),
        5 => _M.smooth(999.5, 1000, dollars),
        _ => 1.0,
      };
      _digit(
        c,
        v / math.pow(10, k),
        k == 0 ? 1 : (k == 1 ? .7 : .97),
        x,
        base,
        alpha,
        color,
      );
    }
  }
}
