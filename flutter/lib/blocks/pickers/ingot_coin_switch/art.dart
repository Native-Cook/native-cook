import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = IngotCoinSwitchMotion;

/// The embossed marks, drawn once into images at 3x: an ingot's top face carries "FINE", the
/// metal, "999.9", "NET WT" and "1000 g"; a coin's faces a groove ring, a big letter and the
/// invented ticker. Every line is stamped three times (a light edge up-left, a dark edge
/// down-right, the letters in a deeper shade of the metal) so it reads as raised. The images are
/// in the face's own units, centred on 0. Baked again when the system fonts change.
abstract final class IngotCoinSwitchArt {
  static const ingotSize = Size(70, 190);
  static const coinSize = Size(136, 136);
  static const _scale = 3.0;

  static List<ui.Image>? _ingots, _coins;
  static bool _watching = false;

  static List<ui.Image> get ingots => (_ingots ??= _bake(true));
  static List<ui.Image> get coins => (_coins ??= _bake(false));

  static void _drop() {
    for (final i in [...?_ingots, ...?_coins]) {
      i.dispose();
    }
    _ingots = _coins = null;
  }

  static List<ui.Image> _bake(bool ingot) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(_drop);
    }
    return [for (var s = 0; s < _M.styles; s++) ingot ? _ingot(s) : _coin(s)];
  }

  static Color _ink(int hex, double k) => Color.fromARGB(
    255,
    (((hex >> 16) & 255) * k).round(),
    (((hex >> 8) & 255) * k).round(),
    ((hex & 255) * k).round(),
  );

  static TextPainter _painter(
    String s,
    double size,
    FontWeight weight,
    double kern,
    Color color,
  ) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(
        fontFamily: systemFamily(size),
        fontSize: size,
        fontWeight: weight,
        letterSpacing: kern,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  /// One line of embossed text centred on ([x], [y]), shrunk to fit [maxWidth].
  static void _stamp(
    Canvas canvas,
    String s, {
    required double size,
    required FontWeight weight,
    required double kern,
    required double x,
    required double y,
    required double maxWidth,
    required Color ink,
  }) {
    var fit = size;
    var probe = _painter(s, fit, weight, kern, ink);
    var w = probe.width - kern;
    if (w > maxWidth) {
      fit = size * maxWidth / w;
      probe.dispose();
      probe = _painter(s, fit, weight, kern, ink);
      w = probe.width - kern;
    }
    final origin = Offset(x - w / 2, y - probe.height / 2);
    final e = size / 28 < .5 ? .5 : size / 28;
    final light = _painter(s, fit, weight, kern, const Color(0x99FFFFFF));
    final dark = _painter(s, fit, weight, kern, const Color(0x47000000));
    light.paint(canvas, origin.translate(-e, -e));
    dark.paint(canvas, origin.translate(e, e * 1.2));
    probe.paint(canvas, origin);
    light.dispose();
    dark.dispose();
    probe.dispose();
  }

  static ui.Image _render(Size size, void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_scale);
    draw(canvas);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * _scale).ceil(),
      (size.height * _scale).ceil(),
    );
    picture.dispose();
    return image;
  }

  static ui.Image _ingot(int style) {
    final ink = _ink(_M.ingotHex[style], .72);
    const cx = 35.0;
    return _render(ingotSize, (c) {
      // Image y is down; the face's centre is at 95.
      _stamp(
        c,
        'FINE',
        size: 7,
        weight: FontWeight.w700,
        kern: 1.2,
        x: cx,
        y: 95 - 58,
        maxWidth: 50,
        ink: ink,
      );
      _stamp(
        c,
        _M.metals[style].toUpperCase(),
        size: 15,
        weight: FontWeight.w800,
        kern: .2,
        x: cx,
        y: 95 - 42,
        maxWidth: 52,
        ink: ink,
      );
      _stamp(
        c,
        '999.9',
        size: 7.5,
        weight: FontWeight.w600,
        kern: .6,
        x: cx,
        y: 95 - 27,
        maxWidth: 50,
        ink: ink,
      );
      _stamp(
        c,
        'NET WT',
        size: 6.5,
        weight: FontWeight.w700,
        kern: .8,
        x: cx,
        y: 95 + 48,
        maxWidth: 50,
        ink: ink,
      );
      _stamp(
        c,
        '1000 g',
        size: 7.5,
        weight: FontWeight.w600,
        kern: .4,
        x: cx,
        y: 95 + 59,
        maxWidth: 50,
        ink: ink,
      );
    });
  }

  static ui.Image _coin(int style) {
    final ink = _ink(_M.coinHex[style], .7);
    const c = 68.0, r = 58.0;
    return _render(coinSize, (canvas) {
      // The groove: a dark ring with a light ring just inside it.
      canvas
        ..drawCircle(
          const Offset(c, c),
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = const Color(0x2E000000),
        )
        ..drawCircle(
          const Offset(c, c),
          r - 1.3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0x8CFFFFFF),
        );
      _stamp(
        canvas,
        _M.marks[style],
        size: 62,
        weight: FontWeight.w800,
        kern: 0,
        x: c,
        y: c - 4,
        maxWidth: 90,
        ink: ink,
      );
      _stamp(
        canvas,
        _M.tickers[style],
        size: 9,
        weight: FontWeight.w700,
        kern: 1.6,
        x: c,
        y: c + 38,
        maxWidth: 70,
        ink: ink,
      );
    });
  }
}
