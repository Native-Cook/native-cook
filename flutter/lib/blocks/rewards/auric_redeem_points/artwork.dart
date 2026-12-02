import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = AuricRedeemPointsMotion;

/// The three renders (coin, headphones, sneakers) and the background's grain tile, decoded once.
abstract final class AuricRedeemPointsResources {
  static const _dir = 'lib/blocks/rewards/auric_redeem_points/assets';
  static ui.Image? coin, headphones, sneakers, grain;
  static Future<void>? _loading;

  static bool get ready => coin != null;

  static Future<void> load() => _loading ??= () async {
    coin = await _decode('$_dir/coin.webp');
    headphones = await _decode('$_dir/headphones.webp');
    sneakers = await _decode('$_dir/sneakers.webp');
    grain = await _grain();
  }();

  static Future<ui.Image> _decode(String asset) async {
    final buffer = await ui.ImmutableBuffer.fromAsset(asset);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  /// Swift's 96 px hash noise: grey bytes from an integer hash, opaque.
  static Future<ui.Image> _grain() {
    const side = 96;
    final bytes = Uint8List(side * side * 4);
    for (var i = 0; i < side * side; i++) {
      var h = (i * 0x45D9F3B) & 0xFFFFFFFF;
      h = ((h ^ (h >> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
      final value = (h ^ (h >> 16)) & 0xFF;
      bytes[i * 4] = value;
      bytes[i * 4 + 1] = value;
      bytes[i * 4 + 2] = value;
      bytes[i * 4 + 3] = 255;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      bytes,
      side,
      side,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }
}

const gold = 0xFFC43B, muted = 0xC28DBB;

/// Swift's fit of each render into its frame (scale, offset).
abstract final class AuricFit {
  static const coinScale = .8021340693;
  static const coin = Offset(-.192986, .831597);
  static const headphonesScale = .9448726501;
  static const headphones = Offset(.2, 1.8963235294);
  static const detailHeadphones = Offset(.2 * 1.4, 1.8963235294 * 1.4);
  static const sneakersScale = 1.0373679775;
  static const sneakers = Offset(-3.802741573, -4.887213483);
}

/// Where things are, in the 393 × 852 design frame.
abstract final class AuricLayout {
  static const mint = Offset(196, 151);
  static final coinFrame = Rect.fromCenter(
    center: mint,
    width: 180,
    height: 190,
  );
  static const leftCard = Rect.fromLTWH(17.5, 447.5, 177, 193);
  static const rightCard = Rect.fromLTWH(200.5, 447.5, 177, 193);
  static final redeem = Rect.fromCenter(
    center: const Offset(106, 611),
    width: 132,
    height: 44,
  );
  static final claim = Rect.fromCenter(
    center: const Offset(196.5, 719),
    width: 359,
    height: 50,
  );
  static final notNow = Rect.fromCenter(
    center: const Offset(196.5, 780),
    width: 359,
    height: 50,
  );
  static const close = Rect.fromLTWH(323, 446, 44, 44);
  static final alert = Rect.fromCenter(
    center: const Offset(196.5, 426),
    width: 270,
    height: 134,
  );
  static final alertOk = Rect.fromLTWH(
    alert.left,
    alert.bottom - 44,
    alert.width,
    44,
  );
}

final _paint = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

TextStyle _style(
  double size,
  Color color, [
  FontWeight? weight,
  double kerning = 0,
]) => typeStyle(size, color, weight: weight, kerning: kerning);

/// [text] centred on [center] (its line box), or with [top] instead of a vertical centre.
TextPainter _centered(
  Canvas canvas,
  String text,
  TextStyle style,
  Offset center, {
  bool top = false,
}) {
  final painter = textPainter(text, style);
  final w = painter.width - (style.letterSpacing ?? 0);
  painter.paint(
    canvas,
    Offset(center.dx - w / 2, top ? center.dy : center.dy - painter.height / 2),
  );
  return painter;
}

/// "600 pts": a number and a raised unit sharing a baseline, centred on [cx], top at [top].
void paintPrice(
  Canvas canvas,
  String value,
  double size,
  double unitSize,
  double raise,
  double spacing,
  Color color,
  double cx,
  double top, {
  double kerning = 0,
  FontWeight unitWeight = FontWeight.w600,
}) {
  final number = textPainter(
    value,
    _style(size, color, FontWeight.bold, kerning),
  );
  final unit = textPainter('pts', _style(unitSize, color, unitWeight));
  final width = number.width + spacing + unit.width;
  final baseline = top + size * .952;
  final x = cx - width / 2;
  paintBaseline(canvas, number, x, baseline);
  paintBaseline(canvas, unit, x + number.width + spacing, baseline - raise);
}

Shader? _goldShader(Rect r) => ui.Gradient.linear(
  r.topCenter,
  r.bottomCenter,
  [rgb(0xF3A82F), rgb(0xFAC672), rgb(0xFED99B)],
  [0, .6, 1],
);

/// The background, in screen coordinates over [size].
class AuricBackground {
  AuricBackground(this.size)
    : _base = Paint()..color = rgb(0x20032F),
      _glow = Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * .49, size.height * .51),
          410,
          [rgb(0xAA0C62), rgb(0x57054C), rgb(0x20032F)],
          [0, .46, 1],
        ),
      _blue = Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * 1.03, size.height * .59),
          360,
          [rgb(0x3D38B9, .35), rgb(0x3D38B9, 0)],
        ),
      _shade = Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [rgb(0, .18), rgb(0, 0), rgb(0, .26)],
          [0, .5, 1],
        ),
      _grain = Paint()
        ..color = rgb(0xFFFFFF, .035)
        ..blendMode = BlendMode.softLight;

  final Size size;
  final Paint _base, _glow, _blue, _shade, _grain;

  void paint(Canvas canvas) {
    final rect = Offset.zero & size;
    canvas
      ..drawRect(rect, _base)
      ..drawRect(rect, _glow)
      ..drawRect(rect, _blue)
      ..drawRect(rect, _shade);
    final grain = AuricRedeemPointsResources.grain;
    if (grain != null) {
      _grain.shader ??= ImageShader(
        grain,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.identity().storage,
      );
      canvas.drawRect(rect, _grain);
    }
  }
}

void _image(Canvas canvas, ui.Image? image, Rect dst, [double opacity = 1]) {
  if (image == null) return;
  _paint
    ..shader = null
    ..color = rgb(0xFFFFFF, opacity)
    ..filterQuality = FilterQuality.medium;
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
    dst,
    _paint,
  );
}

/// A square render "scaledToFit" in a w × h frame centred on [frameCenter], scaled by [fit]
/// about that centre, then moved by [offset].
Rect fitted(Offset frameCenter, double w, double h, double fit, Offset offset) {
  final side = math.min(w, h) * fit;
  return Rect.fromCenter(
    center: frameCenter + offset,
    width: side,
    height: side,
  );
}

/// What the pill buttons look like pressed: 0.88 opacity, 97.5 % size.
class AuricPress {
  const AuricPress(this.amount, this.reduced);
  final double amount;
  final bool reduced;
  double get opacity => 1 - .12 * amount;
  double get scale => reduced ? 1 : 1 - .025 * amount;
}

void _pill(Canvas canvas, Rect rect, AuricPress press, void Function() draw) {
  paintAbout(canvas, rect.center, () {
    paintGroup(canvas, rect.inflate(2), press.opacity, draw);
  }, scale: press.scale);
}

/// The static screen around the coin: points, tiers, the two rewards and the two actions.
void paintAuricContent(
  Canvas canvas, {
  required bool hideLeftCard,
  required int pressed,
  required AuricPress press,
}) {
  AuricPress pressOf(int id) =>
      id == pressed ? press : const AuricPress(0, false);
  paintPrice(
    canvas,
    '120',
    53,
    31,
    16,
    5,
    rgb(0xFFFFFF),
    196.5 + 1.5 / 2,
    267 - 63.2 / 2,
    kerning: -1.5,
  );
  _centered(
    canvas,
    'Available to Redeem',
    _style(16, rgb(muted)),
    const Offset(196.5, 314),
  );
  _tierRail(canvas);
  final title = textPainter(
    'Redeem Rewards',
    _style(18, rgb(0xFFFFFF), FontWeight.w600),
  );
  title.paint(canvas, Offset(17, 418 - title.height / 2));
  _chevron(canvas, const Offset(371, 418));

  if (!hideLeftCard) _card(canvas, AuricLayout.leftCard, false, pressOf(1));
  _card(canvas, AuricLayout.rightCard, true, const AuricPress(0, false));
  _centered(
    canvas,
    'Please note that offers are updated weekly',
    _style(11.5, rgb(muted, .8)),
    const Offset(196.5, 681),
  );
  final claim = AuricLayout.claim;
  _pill(canvas, claim, pressOf(2), () {
    final r = RRect.fromRectAndRadius(claim, const Radius.circular(25));
    _paint
      ..color = rgb(0)
      ..shader = _goldShader(claim);
    canvas.drawRRect(r, _paint);
    _paint.shader = null;
    _stroke
      ..color = rgb(0xFFFFFF, .14)
      ..strokeWidth = 1;
    canvas.drawRRect(r, _stroke);
    _centered(
      canvas,
      'Claim Offer',
      _style(17, rgb(0), FontWeight.w600),
      claim.center,
    );
  });
  final later = AuricLayout.notNow;
  _pill(canvas, later, pressOf(3), () {
    _paint.color = rgb(0xBAAFC2, .6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(later, const Radius.circular(25)),
      _paint,
    );
    _centered(
      canvas,
      'Not Now',
      _style(17, rgb(0), FontWeight.w600),
      later.center,
    );
  });
}

void _chevron(Canvas canvas, Offset c) {
  _stroke
    ..color = rgb(0xFFFFFF)
    ..strokeWidth = 2.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(
    Path()
      ..moveTo(c.dx - 3, c.dy - 7)
      ..lineTo(c.dx + 3.5, c.dy)
      ..lineTo(c.dx - 3, c.dy + 7),
    _stroke,
  );
  _stroke
    ..strokeCap = StrokeCap.butt
    ..strokeJoin = StrokeJoin.miter;
}

final _starPath = () {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final r = i.isEven ? .52 : .25;
    final a = -math.pi / 2 + i * math.pi / 5;
    final p = Offset(r * math.cos(a), r * math.sin(a) + .03);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}();

/// SF Symbol `trophy.fill` at 1 pt, centred.
final _trophyPath = Path()
  ..moveTo(-.3, -.42)
  ..lineTo(.3, -.42)
  ..lineTo(.28, -.05)
  ..quadraticBezierTo(.2, .14, .06, .17)
  ..lineTo(.06, .3)
  ..lineTo(.2, .3)
  ..lineTo(.2, .42)
  ..lineTo(-.2, .42)
  ..lineTo(-.2, .3)
  ..lineTo(-.06, .3)
  ..lineTo(-.06, .17)
  ..quadraticBezierTo(-.2, .14, -.28, -.05)
  ..close()
  ..addOval(Rect.fromCircle(center: const Offset(-.34, -.22), radius: .1))
  ..addOval(Rect.fromCircle(center: const Offset(.34, -.22), radius: .1));

final _tierShaders = <Shader>[
  for (final c in const [0xD7811E, 0xADB7D2, 0xFFCE09])
    ui.Gradient.linear(const Offset(-9, -9), const Offset(9, 9), [
      rgb(c),
      rgb(c, .65),
    ]),
];

void _tierRail(Canvas canvas) {
  canvas
    ..save()
    ..translate(17, 352);
  _paint.color = rgb(0xFFFFFF, .14);
  canvas.drawRRect(
    RRect.fromLTRBR(0, 3, 359, 9, const Radius.circular(3)),
    _paint,
  );
  _paint.color = rgb(0xF29724);
  canvas
    ..drawRRect(RRect.fromLTRBR(0, 3, 127, 9, const Radius.circular(3)), _paint)
    ..drawCircle(const Offset(127, 6), 7, _paint);
  _stroke
    ..color = rgb(0xFFFFFF)
    ..strokeWidth = 1.5;
  canvas.drawCircle(const Offset(127, 6), 7, _stroke);
  textPainter(
    '675pts',
    _style(8, rgb(0xFFFFFF)),
  ).paint(canvas, const Offset(0, 19));
  const names = ['Bronze', 'Silver', 'Gold'];
  const xs = [187.0, 260.0, 330.0];
  for (var i = 0; i < 3; i++) {
    final c = Offset(xs[i] + 18, -3 + 9);
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    _paint
      ..color = rgb(0)
      ..shader = _tierShaders[i];
    canvas.drawCircle(Offset.zero, 9, _paint);
    _paint
      ..shader = null
      ..color = rgb(0xFFFFFF, .65);
    _stroke
      ..color = rgb(0xFFFFFF, .45)
      ..strokeWidth = 1;
    canvas
      ..drawCircle(Offset.zero, 8.5, _stroke)
      ..scale(i == 2 ? 9 : 8.5)
      ..drawPath(i == 2 ? _trophyPath : _starPath, _paint)
      ..restore();
    _centered(
      canvas,
      names[i],
      _style(8, rgb(muted)),
      Offset(xs[i] + 18, -3 + 23),
      top: true,
    );
  }
  canvas.restore();
}

final _cardGlow = ui.Gradient.radial(
  Offset.zero,
  125,
  [rgb(0xC88629, .7), rgb(0xC88629, 0)],
  [3 / 125, 1],
);

void _card(Canvas canvas, Rect card, bool expired, AuricPress press) {
  final shape = RRect.fromRectAndRadius(card, const Radius.circular(26));
  _paint.color = expired ? rgb(0x3B2B73, .45) : rgb(0x893C58, .4);
  canvas.drawRRect(shape, _paint);
  if (!expired) {
    canvas
      ..save()
      ..clipRRect(shape)
      ..translate(card.left + card.width * .49, card.top + card.height * .28);
    _paint
      ..color = rgb(0)
      ..shader = _cardGlow;
    canvas
      ..drawRect(const Rect.fromLTRB(-200, -200, 200, 250), _paint)
      ..restore();
    _paint.shader = null;
  }
  _stroke
    ..color = expired ? rgb(0xFFFFFF, .07) : rgb(gold, .65)
    ..strokeWidth = .75;
  canvas.drawRRect(shape, _stroke);
  final cx = card.center.dx;
  if (expired) {
    _image(
      canvas,
      AuricRedeemPointsResources.sneakers,
      fitted(
        Offset(cx, card.top + 52),
        124,
        104,
        AuricFit.sneakersScale,
        AuricFit.sneakers,
      ),
      .85,
    );
  } else {
    _image(
      canvas,
      AuricRedeemPointsResources.headphones,
      fitted(
        Offset(cx, card.top + 60),
        97,
        120,
        AuricFit.headphonesScale,
        AuricFit.headphones + const Offset(0, -10),
      ),
    );
  }
  _centered(
    canvas,
    expired ? 'Aster Sneakers' : 'Aural Headphones',
    _style(12.5, expired ? rgb(muted, .35) : rgb(0xFFFFFF, .85)),
    Offset(cx, card.top + 95),
    top: true,
  );
  paintPrice(
    canvas,
    expired ? '450' : '600',
    23,
    11,
    4,
    3,
    expired ? rgb(muted, .35) : rgb(0xFFFFFF),
    cx,
    card.top + 115,
  );
  final button = Rect.fromCenter(
    center: Offset(cx, card.top + 163.5),
    width: 132,
    height: 29,
  );
  _pill(canvas, button, press, () {
    final r = RRect.fromRectAndRadius(button, const Radius.circular(14.5));
    if (expired) {
      _paint.color = rgb(0xBD884B, .25);
    } else {
      _paint
        ..color = rgb(0)
        ..shader = _goldShader(button);
    }
    canvas.drawRRect(r, _paint);
    _paint.shader = null;
    _centered(
      canvas,
      expired ? 'Expired' : 'Redeem',
      _style(12, expired ? rgb(0, .4) : rgb(0), FontWeight.w600),
      button.center,
    );
  });
}

/// The coin, its reflected light, the source stars and the glints, for one [AuricMintPose].
class AuricMintPainter {
  static final _lens = Matrix4.identity(), _yaw = Matrix4.identity();
  static final _pitch = Matrix4.identity(), _rotation = Matrix4.identity();
  static final _shift = Matrix4.identity();
  static final _glintPath = Path();
  static final _starPaths = [for (var i = 0; i < 5; i++) Path()];
  static final _layer = Paint()..blendMode = BlendMode.screen;
  static final _band = Paint()
    ..blendMode = BlendMode.srcIn
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(180, 190),
      [rgb(0xFFF0B8, 0), rgb(0xFFF0B8), rgb(0xFFF0B8, 0)],
      [.455, .5, .545],
    );
  static final _reflection = ui.Gradient.radial(
    Offset.zero,
    86,
    [
      rgb(0xFFD35A, 0),
      rgb(0xFFD35A, .24),
      rgb(0xF29724, .12),
      rgb(0xF29724, 0),
    ],
    [0, .55, .8, 1],
  );
  static final _glintShadow = Paint()
    ..color = const Color(0xB3FFCC00)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
  static const _stars = [
    (26.0, -78.0, -27.0, .15, -1.0),
    (30.0, 79.0, 4.0, .19, 1.0),
    (7.0, -78.0, 26.0, -1.0, 0.0),
    (7.0, -37.0, 79.0, -1.0, 0.0),
    (7.0, 57.0, 66.0, -1.0, 0.0),
  ];
  static final _starShaders = [
    for (final (size, _, _, _, _) in _stars)
      ui.Gradient.linear(
        Offset(-size / 2, -size * .7),
        Offset(size / 2, size * .7),
        [rgb(0xFBE078), rgb(0xFBA534)],
      ),
  ];

  /// Swift's optical morph: four quadratic arcs from a concave star (0) to a lens (1).
  static void morphPath(Path path, Rect r, double amount) {
    final m = _M.clamp(amount);
    final dx = r.width * .5 * m, dy = r.height * .5 * m;
    final c = r.center;
    path
      ..reset()
      ..moveTo(c.dx, r.top)
      ..quadraticBezierTo(c.dx + dx, c.dy - dy, r.right, c.dy)
      ..quadraticBezierTo(c.dx + dx, c.dy + dy, c.dx, r.bottom)
      ..quadraticBezierTo(c.dx - dx, c.dy + dy, r.left, c.dy)
      ..quadraticBezierTo(c.dx - dx, c.dy - dy, c.dx, r.top)
      ..close();
  }

  static void _projection(Matrix4 m, Offset c, double perspective) {
    _lens
      ..setIdentity()
      ..setEntry(3, 2, -perspective / 190);
    _shift
      ..setIdentity()
      ..setTranslationRaw(-c.dx, -c.dy, 0);
    m
      ..setIdentity()
      ..setTranslationRaw(c.dx, c.dy, 0)
      ..multiply(_lens)
      ..multiply(_rotation)
      ..multiply(_shift);
    for (var i = 0; i < 4; i++) {
      m
        ..setEntry(2, i, 0)
        ..setEntry(i, 2, 0);
    }
    m.setEntry(2, 2, 1);
  }

  static void paint(Canvas canvas, AuricMintPose p, {double coinOpacity = 1}) {
    const m = AuricLayout.mint;
    final c = m + const Offset(0, -4);

    // Reflected light.
    final charge = _M.smooth(p.light / .45);
    if (charge > .001) {
      final center = c + Offset(p.offsetX * .15, 7 + p.lift * .2);
      canvas
        ..save()
        ..translate(center.dx, center.dy)
        ..scale(1 + .04 * charge)
        ..translate(.08 * p.yaw / 24 * 210, 0);
      _paint
        ..color = rgb(0xFFFFFF, charge)
        ..shader = _reflection;
      canvas
        ..drawRect(const Rect.fromLTRB(-130, -110, 130, 110), _paint)
        ..restore();
      _paint
        ..shader = null
        ..color = rgb(0xFFFFFF);
    }

    // The coin under its pose.
    _rotation.setRotationY(p.yaw * math.pi / 180);
    _projection(_yaw, c, .25);
    _rotation.setRotationX(p.pitch * math.pi / 180);
    _projection(_pitch, c, .25);
    _pitch.multiply(_yaw);
    canvas
      ..save()
      ..translate(p.offsetX, p.lift)
      ..transform(_pitch.storage)
      ..translate(c.dx, c.dy)
      ..rotate(p.roll * math.pi / 180)
      ..scale(p.scaleX, p.scaleY);
    final coin = AuricRedeemPointsResources.coin;
    final coinRect = fitted(
      Offset.zero,
      180,
      190,
      AuricFit.coinScale,
      AuricFit.coin,
    );
    _image(canvas, coin, coinRect, coinOpacity);
    if (p.light > .001 && coin != null) {
      _layer.color = rgb(0xFFFFFF, p.light);
      canvas.saveLayer(coinRect, _layer);
      _image(canvas, coin, coinRect);
      canvas
        ..save()
        ..translate(-90 + p.sweep * 105, -95)
        ..drawRect(const Rect.fromLTWH(-200, -40, 580, 270), _band)
        ..restore()
        ..restore();
    }
    final s = p.streak;
    final w = 9 + 3 * s, h = 16 + 12 * s;
    morphPath(
      _glintPath,
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      p.morph,
    );
    canvas
      ..save()
      ..translate(39 + 4 * s, -51 + 6 * s)
      ..rotate((22 + 10 * s) * math.pi / 180)
      ..drawPath(_glintPath, _glintShadow);
    _paint
      ..shader = null
      ..color = rgb(0xFFFFFF);
    canvas
      ..drawPath(_glintPath, _paint)
      ..restore();
    canvas.restore();

    // The source stars around the coin.
    for (var i = 0; i < 5; i++) {
      final (size, x, y, start, angle) = _stars[i];
      final pulse = start < 0 ? 0.0 : _M.pulse(p.eventAge, start, .3);
      morphPath(
        _starPaths[i],
        Rect.fromCenter(center: Offset.zero, width: size, height: size * 1.4),
        .08 + pulse * .14,
      );
      _paint
        ..color = rgb(0)
        ..shader = _starShaders[i];
      canvas
        ..save()
        ..translate(m.dx + x, m.dy + y)
        ..rotate(angle * pulse * 10 * math.pi / 180)
        ..scale(1 + pulse * .22)
        ..drawPath(_starPaths[i], _paint)
        ..restore();
    }
    _paint.shader = null;

    // Glints thrown by a celebrated release.
    if (p.eventAge >= 0) {
      for (var i = 0; i < 6; i++) {
        final delay = .17 + i * .018;
        final life = (p.eventAge - delay) / .28;
        if (life <= 0 || life >= 1) continue;
        final angle = (-140 + i * 29) * math.pi / 180;
        final distance = 54 + 17 * _M.smooth(life);
        final fade = math.sin(math.pi * life);
        final radius = (.7 + (i % 3) * .3) * fade;
        _paint.color = rgb(0xFFE6A0, .55 * fade);
        canvas.drawCircle(
          c +
              Offset(
                math.cos(angle) * distance,
                -10 + math.sin(angle) * distance,
              ),
          radius,
          _paint,
        );
      }
    }
  }
}

/// The headphones card grown into its details sheet, for one open [progress].
class AuricDetailPainter {
  static final _surfaceGlow = Paint();
  static final _action = Paint();
  static final _xPath = Path()
    ..moveTo(-4.5, -4.5)
    ..lineTo(4.5, 4.5)
    ..moveTo(4.5, -4.5)
    ..lineTo(-4.5, 4.5);

  static double _mix(double a, double b, double g) => a + (b - a) * g;

  static Rect surface(double g) => Rect.fromLTWH(
    _mix(17.5, 17, g),
    _mix(447.5, 442, g),
    _mix(177, 359, g),
    _mix(193, 348, g),
  );

  static double buttonWidth(double g) => _mix(132, 315, g);
  static double centerX(double g) => _mix(106, 196.5, g);
  static Offset buttonCenter(double g) => Offset(centerX(g), _mix(611, 738, g));
  static double targetAlpha(double g) => _M.smooth((g - .55) / .35);

  /// Paints the scrim, the surface (with the background showing through it, as Swift masks its
  /// backdrop) and the sheet's content. [backdrop] paints the screen's background in screen
  /// coordinates, [toDesign] maps those into the design canvas this is painted on.
  static void paint(
    Canvas canvas, {
    required double progress,
    required bool reduced,
    required Matrix4 toDesign,
    required void Function(Canvas) backdrop,
    required AuricPress actionPress,
    required AuricPress closePress,
  }) {
    final p = _M.clamp(progress);
    final g = reduced ? 1.0 : p;
    final layered = reduced && p < .999;
    if (layered) {
      canvas.saveLayer(
        const Rect.fromLTWH(-400, -400, 1200, 1700),
        Paint()..color = rgb(0xFFFFFF, p),
      );
    }
    _paint.color = rgb(0, reduced ? .36 : .36 * p);
    canvas.drawRect(const Rect.fromLTWH(-400, -400, 1200, 1700), _paint);

    final rect = surface(g);
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(_mix(26, 32, g)),
    );
    canvas
      ..save()
      ..clipRRect(shape)
      ..transform(toDesign.storage);
    backdrop(canvas);
    canvas.restore();
    _paint.color = Color.fromRGBO(
      _mix(137, 55, g).round(),
      _mix(60, 16, g).round(),
      _mix(88, 68, g).round(),
      _mix(.4, 1, g),
    );
    canvas.drawRRect(shape, _paint);
    _surfaceGlow.shader = ui.Gradient.radial(
      Offset(rect.left + rect.width * .49, rect.top + rect.height * .28),
      _mix(125, 220, g),
      [rgb(0xC88629, _mix(.7, .45, g)), rgb(0xC88629, 0)],
      [3 / _mix(125, 220, g), 1],
    );
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(rect, _surfaceGlow)
      ..restore();
    _stroke
      ..color = rgb(gold, .65)
      ..strokeWidth = .75;
    canvas.drawRRect(shape, _stroke);

    final cx = centerX(g);
    final grow = _mix(1 / 1.4, 1, g);
    final frameCenter = Offset(cx, _mix(497.5, 538, g));
    final side = 135.8 * AuricFit.headphonesScale * grow;
    _image(
      canvas,
      AuricRedeemPointsResources.headphones,
      Rect.fromCenter(
        center: frameCenter + AuricFit.detailHeadphones * grow,
        width: side,
        height: side,
      ),
    );
    final name = textPainter(
      'Aural Headphones',
      _style(12.5, rgb(0xFFFFFF, .85)),
    );
    canvas
      ..save()
      ..translate(cx, _mix(542.5, 596, g))
      ..scale(1 + .6 * g);
    name.paint(canvas, Offset(-name.width / 2, 0));
    canvas.restore();
    paintPrice(
      canvas,
      '600',
      23,
      11,
      4,
      3,
      rgb(0xFFFFFF),
      cx,
      _mix(562.5, 632, g),
    );
    final target = targetAlpha(g);
    if (target > .001) {
      _centered(
        canvas,
        'You need 480 more points.',
        _style(13, rgb(0xFFFFFF, .8 * target)),
        const Offset(196.5, 682),
      );
    }

    // The action pill: Redeem becomes Keep earning.
    final action = _M.smooth((g - .15) / .3);
    final pill = Rect.fromCenter(
      center: buttonCenter(g),
      width: buttonWidth(g),
      height: _mix(29, 44, g),
    );
    _pill(canvas, pill, actionPress, () {
      _action.shader = _goldShader(pill);
      canvas.drawRRect(
        RRect.fromRectAndRadius(pill, Radius.circular(pill.height / 2)),
        _action,
      );
      if (action < .999) {
        _centered(
          canvas,
          'Redeem',
          _style(12, rgb(0, 1 - action), FontWeight.w600),
          pill.center,
        );
      }
      if (action > .001) {
        _centered(
          canvas,
          'Keep earning',
          _style(14, rgb(0, action), FontWeight.w600),
          pill.center,
        );
      }
    });

    // Close.
    if (target > .001) {
      const close = AuricLayout.close;
      _pill(canvas, close, closePress, () {
        paintGroup(canvas, close, target, () {
          _paint.color = rgb(0xFFFFFF, .1);
          canvas.drawCircle(close.center, 14, _paint);
          _stroke
            ..color = rgb(0xFFFFFF, .9)
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round;
          canvas
            ..save()
            ..translate(close.center.dx, close.center.dy)
            ..drawPath(_xPath, _stroke)
            ..restore();
          _stroke.strokeCap = StrokeCap.butt;
        });
      });
    }
    if (layered) canvas.restore();
  }
}

/// The system alert the two bottom actions raise ("Rewards" + a message + OK), drawn by look.
void paintAuricAlert(
  Canvas canvas,
  String message,
  double shown,
  AuricPress okPress,
) {
  if (shown <= .001) return;
  paintGroup(canvas, const Rect.fromLTWH(-400, -400, 1200, 1700), shown, () {
    _paint.color = rgb(0, .2);
    canvas.drawRect(const Rect.fromLTWH(-400, -400, 1200, 1700), _paint);
    final box = AuricLayout.alert;
    paintAbout(canvas, box.center, () {
      final shape = RRect.fromRectAndRadius(box, const Radius.circular(14));
      _paint.color = rgb(0x2C2C2E, .96);
      canvas.drawRRect(shape, _paint);
      _centered(
        canvas,
        'Rewards',
        _style(17, rgb(0xFFFFFF), FontWeight.w600, -.43),
        Offset(box.center.dx, box.top + 19),
        top: true,
      );
      final body = textPainter(
        message,
        _style(13, rgb(0xFFFFFF), null, -.08),
        width: box.width - 32,
        align: TextAlign.center,
      );
      body.paint(canvas, Offset(box.left + 16, box.top + 44));
      _paint.color = rgb(0x545458, .65);
      canvas.drawRect(
        Rect.fromLTWH(box.left, AuricLayout.alertOk.top, box.width, .5),
        _paint,
      );
      if (okPress.amount > 0) {
        _paint.color = rgb(0xFFFFFF, .08 * okPress.amount);
        canvas.save();
        canvas.clipRRect(shape);
        canvas.drawRect(AuricLayout.alertOk, _paint);
        canvas.restore();
      }
      _centered(
        canvas,
        'OK',
        _style(17, rgb(0x0A84FF), FontWeight.w600, -.43),
        AuricLayout.alertOk.center,
      );
    }, scale: 1 + .1 * (1 - shown));
  });
}
