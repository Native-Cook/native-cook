import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'elastic_food_cards.dart';
import 'motion.dart';

const efcNames = [
  'Harbor Ramen',
  'Sunrise Rolls',
  'Salmon Bites',
  'Garden Miso',
];
const efcPrices = [r'$ 15.00', r'$ 9.50', r'$ 7.00', r'$ 4.50'];
const efcRatings = ['4.5', '4.8', '5.0', '4.3'];

/// Category pills: (x, width).
const efcCategoryFrames = [
  (16.0, 117.0),
  (139.0, 108.0),
  (253.0, 104.0),
  (363.0, 104.0),
];
const _categories = [
  ('Ramen', 'miso'),
  ('Sushi', 'nigiri'),
  ('Rolls', 'rolls'),
  ('Soup', 'miso'),
];
const _products = ['ramen', 'rolls', 'nigiri', 'miso'];

/// Alpha margins differ between the generated product renders.
const _artRects = [
  Rect.fromLTWH(19, 52.35, 140, 74.3),
  Rect.fromLTWH(21.5, 54.75, 137, 68.5),
  Rect.fromLTWH(20, 45.25, 139, 92.5),
  Rect.fromLTWH(27.5, 45, 124, 93),
];

const _primary = 0x101110, _secondary = 0x8F9290;

/// The top of the card grid's viewport for frame [f].
double efcClipTop(EfcFrame f) {
  final double desiredTop = math.min(381.0, 389 + 148 * math.min(0.0, f.q[4]));
  return math.max(desiredTop, math.min(381.0, 379 + 148 * f.q[3]));
}

/// The top-left corner of card [index] on the stage.
Offset efcCardOrigin(int index, EfcFrame f) {
  final row = index ~/ 2;
  return Offset(
    index.isEven ? 16.0 : 203.0,
    389 + row * 238 + 148 * f.q[row + 4],
  );
}

TextStyle _type(
  double size,
  int hex, {
  FontWeight? weight,
  double kerning = 0,
}) => typeStyle(
  size,
  rgb(hex),
  weight: weight,
  lineHeight: size * 1.1934,
  kerning: kerning,
);

/// Everything on the stage but the relief: the hand with its shadows, and the five rigid bands.
class ElasticFoodCardsScreen {
  final _fill = Paint()..isAntiAlias = true;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _layer = Paint();
  final _plus = Paint()..blendMode = BlendMode.plus;
  final _cast = Paint()
    ..colorFilter = const ColorFilter.mode(Color(0xFF000000), BlendMode.srcIn);
  final _contact = Paint();
  final _ribbonPaint = Paint()..filterQuality = FilterQuality.low;
  final _shaders = <String, ImageShader>{};
  final _cardShadowWide = Paint()
    ..color = rgb(0, .025)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  final _cardShadowTight = Paint()
    ..color = rgb(0, .04)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _promoFade = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(363, 0),
      [rgb(0, 0), rgb(0, 0), rgb(0, .65), rgb(0, 1), rgb(0, 1)],
      [0, 145 / 363, 182 / 363, 210 / 363, 1],
    );

  // Ribbon mesh: 9 rows of (left, right) points.
  final _positions = Float32List(36);
  final _uvs = Float32List.fromList([
    for (var i = 0; i < 9; i++) ...[0, 200.5, 250, 200.5],
  ]);
  static final _indices = Uint16List.fromList([
    for (var i = 0; i < 8; i++) ...[
      i * 2,
      i * 2 + 1,
      i * 2 + 2,
      i * 2 + 1,
      i * 2 + 3,
      i * 2 + 2,
    ],
  ]);
  final _meshes = <ui.Vertices>[];

  void dispose() {
    for (final m in _meshes) {
      m.dispose();
    }
    _meshes.clear();
  }

  ui.Image _img(String name) => ElasticFoodCardsResources.images[name]!;

  bool _fade(Canvas canvas, Rect bounds, double alpha) {
    if (alpha >= 1) return false;
    _layer.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.saveLayer(bounds, _layer);
    return true;
  }

  // MARK: hand

  void paintHand(Canvas canvas, EfcFrame f, double clipTop) {
    dispose();
    final alpha = EfcMath.clamp(f.handAlpha);
    if (alpha <= 0) return;
    final closure = EfcMath.clamp(f.grip);
    final bx = f.handBX, by = f.handBY;
    final hover = EfcMath.softClamp((194 - by) / 10);
    final lift =
        EfcMath.smoother((180 - by) / 140) *
        EfcMath.smoother((closure - .65) / .35);
    final castX = EfcMath.mix(
      4 * (2 * EfcMath.softClamp((f.handAngle / 24 + 1) / 2) - 1),
      3,
      closure,
    );
    final castY = EfcMath.mix(12 + 32 * hover, 18, closure) + 9 * lift;
    final castBlur = EfcMath.mix(6 + 6 * hover, 7, closure) + 4 * lift;
    final castAlpha =
        EfcMath.mix(.20 + .02 * hover, .26, closure) * (1 - .28 * lift);
    final inlet = Offset(196.5, clipTop - 8);
    final stage = Rect.fromLTWH(0, clipTop, 393, 852 - clipTop);

    canvas.save();
    canvas.clipRect(stage);
    final faded = _fade(canvas, stage, alpha);
    // The cast: the same hand in black, clipped to the upper page, blurred and offset.
    canvas.save();
    canvas.translate(castX, castY);
    _cast
      ..color = Color.fromRGBO(0, 0, 0, castAlpha)
      ..imageFilter = ui.ImageFilter.blur(
        sigmaX: castBlur,
        sigmaY: castBlur,
        tileMode: TileMode.decal,
      );
    canvas.saveLayer(const Rect.fromLTWH(-40, -40, 473, 560), _cast);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 393, 480));
    _handPoses(canvas, f, inlet);
    canvas.restore();
    canvas.restore();
    // Contact shadow.
    final blur = 5 - 2 * closure + 1.5 * lift;
    _contact
      ..color = rgb(0, (.10 + .06 * closure) * (1 - lift))
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(bx, by + 5 - closure),
        width: (54 - 14 * closure) * (1 - .25 * lift),
        height: (18 - 6 * closure) * (1 - .35 * lift),
      ),
      _contact,
    );
    _handPoses(canvas, f, inlet);
    if (faded) canvas.restore();
    canvas.restore();
  }

  static const _poseNames = ['hand', 'hand-half', 'hand-fist'];
  static const _anchors = [
    Offset(137, 363),
    Offset(138, 344),
    Offset(132, 344),
  ];
  static const _shafts = [138.5, 140.0, 133.0];

  void _handPoses(Canvas canvas, EfcFrame f, Offset inlet) {
    final closure = EfcMath.clamp(f.grip);
    final first = EfcMath.smoother(2 * closure),
        second = EfcMath.smoother(2 * closure - 1);
    final bx = f.handBX, by = f.handBY;
    canvas.saveLayer(null, _layer..color = const Color(0xFFFFFFFF));
    for (var index = 0; index < 3; index++) {
      final weight = index == 0
          ? 1 - first
          : (index == 1 ? first - second : second);
      if (weight <= 0) continue;
      final p = _anchors[index];
      final center = EfcMath.rotated(
        .47 * (125 - p.dx),
        .47 * (200 - p.dy),
        f.handAngle,
      );
      final wrist = EfcMath.rotated(
        .47 * (125 - p.dx),
        .47 * (202 - p.dy),
        f.handAngle,
      );
      _plus.color = Color.fromRGBO(255, 255, 255, weight);
      canvas.saveLayer(null, _plus);
      final image = _img(_poseNames[index]);
      _ribbon(
        canvas,
        image,
        _poseNames[index],
        Offset(inlet.dx - .47 * (_shafts[index] - 125), inlet.dy),
        Offset(bx + wrist.$1, by + wrist.$2),
        f.handAngle,
      );
      canvas.save();
      canvas.translate(bx + center.$1, by + center.$2);
      canvas.rotate(f.handAngle * math.pi / 180);
      canvas.translate(-117.5 / 2, -94);
      canvas.clipRect(const Rect.fromLTWH(0, 199 * .47, 117.5, 166 * .47));
      canvas.drawImageRect(
        image,
        const Rect.fromLTWH(0, 0, 250, 400),
        const Rect.fromLTWH(0, 0, 117.5, 188),
        _image,
      );
      canvas.restore();
      canvas.restore();
    }
    canvas.restore();
  }

  /// The forearm: an eight-segment ribbon textured with the pose's row 200, from the cutout to the wrist.
  void _ribbon(
    Canvas canvas,
    ui.Image image,
    String name,
    Offset a,
    Offset w,
    double angle,
  ) {
    if (w.dy <= a.dy) return;
    final radians = angle * math.pi / 180;
    final tx = -math.sin(radians), ty = math.cos(radians);
    final reach = (w - a).distance * .34;
    final c1x = a.dx, c1y = a.dy + reach;
    final c2x = w.dx - tx * reach, c2y = w.dy - ty * reach;
    for (var i = 0; i <= 8; i++) {
      final t = i / 8, u = 1 - t;
      final x =
          u * u * u * a.dx +
          3 * u * u * t * c1x +
          3 * u * t * t * c2x +
          t * t * t * w.dx;
      final y =
          u * u * u * a.dy +
          3 * u * u * t * c1y +
          3 * u * t * t * c2y +
          t * t * t * w.dy;
      final dx =
          3 * u * u * (c1x - a.dx) +
          6 * u * t * (c2x - c1x) +
          3 * t * t * (w.dx - c2x);
      final dy =
          3 * u * u * (c1y - a.dy) +
          6 * u * t * (c2y - c1y) +
          3 * t * t * (w.dy - c2y);
      final length = math.max(.001, math.sqrt(dx * dx + dy * dy));
      final nx = 58.75 * dy / length, ny = -58.75 * dx / length;
      _positions
        ..[i * 4] = x - nx
        ..[i * 4 + 1] = y - ny
        ..[i * 4 + 2] = x + nx
        ..[i * 4 + 3] = y + ny;
    }
    final mesh = ui.Vertices.raw(
      VertexMode.triangles,
      _positions,
      textureCoordinates: _uvs,
      indices: _indices,
    );
    _meshes.add(mesh);
    _ribbonPaint
      ..shader = _shaders[name] ??= ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4Identity.storage,
      )
      ..color = Color.fromRGBO(0, 0, 0, EfcMath.smoother((w.dy - a.dy) / 16));
    canvas.drawVertices(mesh, BlendMode.modulate, _ribbonPaint);
  }

  // MARK: bands

  void paintBands(
    Canvas canvas,
    EfcFrame f, {
    required Set<int> saved,
    required int category,
  }) {
    _header(canvas, 148 * f.q[0]);
    _title(canvas, 148 * f.q[1]);
    _categoriesRow(canvas, 148 * f.q[2], category);
    _promo(canvas, 148 * f.q[3]);
    final clipTop = efcClipTop(f);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, clipTop, 393, 852 - clipTop));
    for (var index = 0; index < 4; index++) {
      final matches =
          category == 0 ||
          (category == 1 && index == 2) ||
          (category == 2 && index == 1) ||
          (category == 3 && index == 3);
      _card(
        canvas,
        index,
        efcCardOrigin(index, f),
        saved: saved.contains(index),
        alpha: matches ? 1 : .32,
      );
    }
    canvas.restore();
  }

  void _centredText(Canvas canvas, TextPainter t, double x, double cy) =>
      t.paint(canvas, Offset(x, cy - t.height / 2));

  void _header(Canvas canvas, double dy) {
    canvas.save();
    canvas.translate(0, dy);
    _stroke
      ..strokeWidth = 2
      ..color = rgb(0x7B817D);
    canvas.drawCircle(const Offset(42, 86), 11.5, _stroke);
    canvas.drawLine(const Offset(50, 95), const Offset(59, 104), _stroke);
    final location = textPainter('location:', _type(13, _secondary));
    _centredText(canvas, location, 196 - location.width / 2, 78);
    final place = textPainter(
      'Fable Bay',
      _type(17, _primary, weight: FontWeight.w500),
    );
    _centredText(canvas, place, 196 - place.width / 2, 99);
    canvas.save();
    canvas.clipPath(
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(349, 89), radius: 16)),
    );
    canvas.drawImageRect(
      _img('avatar'),
      const Rect.fromLTWH(0, 0, 200, 200),
      Rect.fromCircle(center: const Offset(349, 89), radius: 16),
      _image,
    );
    canvas.restore();
    canvas.drawCircle(const Offset(363, 74), 3.2, _fill..color = rgb(0xCA5E67));
    canvas.restore();
  }

  void _title(Canvas canvas, double dy) {
    canvas.save();
    canvas.translate(0, dy);
    _centredText(
      canvas,
      textPainter('Popular Food', _type(28, _primary, kerning: -.4)),
      16,
      153,
    );
    final all = textPainter('view all', _type(17, _secondary));
    _centredText(canvas, all, 377 - all.width, 154.5);
    canvas.restore();
  }

  void _categoriesRow(Canvas canvas, double dy, int selected) {
    canvas.save();
    canvas.translate(0, dy + 194);
    for (var i = 0; i < 4; i++) {
      final (x, w) = efcCategoryFrames[i];
      final shape = RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(x, 0, w, 45),
        const Radius.circular(24),
      );
      canvas.drawRSuperellipse(shape, _fill..color = rgb(0xE5E5E3));
      if (selected == i && i != 0) {
        _stroke
          ..strokeWidth = .8
          ..color = rgb(_primary, .12);
        canvas.drawRSuperellipse(shape, _stroke);
      }
      final (label, art) = _categories[i];
      final image = _img(art);
      _fit(
        canvas,
        image,
        Rect.fromCenter(
          center: Offset(x + 25, 22),
          width: i == 0 ? 22 : 24,
          height: 20,
        ),
      );
      final text = textPainter(label, _type(18, _primary));
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(x + 47, 0, w - 48, 45));
      _centredText(canvas, text, x + 47, 23.5);
      canvas.restore();
    }
    canvas.restore();
  }

  /// `scaledToFit` into [box].
  void _fit(Canvas canvas, ui.Image image, Rect box) {
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.min(box.width / iw, box.height / ih);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromCenter(center: box.center, width: iw * k, height: ih * k),
      _image,
    );
  }

  void _promo(Canvas canvas, double dy) {
    canvas.save();
    canvas.translate(16, 254 + dy);
    const rect = Rect.fromLTWH(0, 0, 363, 121);
    canvas.save();
    canvas.clipRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, const Radius.circular(34)),
    );
    canvas.drawRect(rect, _fill..color = rgb(0x060707));
    canvas.drawImageRect(
      _img('promo'),
      const Rect.fromLTWH(0, 0, 600, 200),
      rect,
      _image,
    );
    canvas.drawRect(rect, _promoFade);
    canvas.restore();
    _centredText(
      canvas,
      textPainter('Discount 50%', _type(23, 0xE0E0DE, kerning: -.3)),
      191,
      51.5,
    );
    _centredText(
      canvas,
      textPainter('learn more...', _type(13, _secondary)),
      191,
      74,
    );
    canvas.restore();
  }

  void _card(
    Canvas canvas,
    int index,
    Offset origin, {
    required bool saved,
    required double alpha,
  }) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    const rect = Rect.fromLTWH(0, 0, 177, 225);
    final faded = _fade(canvas, rect.inflate(30), alpha);
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(31),
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(31));
    canvas.drawRRect(rrect.shift(const Offset(0, 9)), _cardShadowWide);
    canvas.drawRRect(rrect.shift(const Offset(0, 1.5)), _cardShadowTight);
    canvas.drawRSuperellipse(shape, _fill..color = rgb(0xE8E8E6));
    _fit(canvas, _img(_products[index]), _artRects[index]);
    _centredText(
      canvas,
      textPainter(efcNames[index], _type(17, _primary)),
      14,
      159,
    );
    _centredText(
      canvas,
      textPainter(efcPrices[index], _type(16, _primary)),
      14,
      191.5,
    );
    canvas.drawPath(
      _star(const Offset(123, 191), 8.5),
      _fill..color = rgb(0xE8B14B),
    );
    _centredText(
      canvas,
      textPainter(efcRatings[index], _type(15, _secondary)),
      136,
      191.5,
    );
    _heart(canvas, const Offset(23.5, 29.5), saved);
    if (faded) canvas.restore();
    canvas.restore();
  }

  final _starPath = Path();
  Path _star(Offset c, double r) {
    _starPath.reset();
    for (var i = 0; i < 10; i++) {
      final angle = -math.pi / 2 + i * math.pi / 5;
      final radius = i.isEven ? r : r * 4 / 8.5;
      final x = c.dx + math.cos(angle) * radius,
          y = c.dy + math.sin(angle) * radius;
      i == 0 ? _starPath.moveTo(x, y) : _starPath.lineTo(x, y);
    }
    return _starPath..close();
  }

  /// SF Symbol `heart` / `heart.fill` at 19 pt, ultra light.
  void _heart(Canvas canvas, Offset c, bool filled) {
    const w = 10.0, h = 9.0;
    final path = Path()
      ..moveTo(c.dx, c.dy + h)
      ..cubicTo(c.dx - 3, c.dy + 6.5, c.dx - w, c.dy + 2, c.dx - w, c.dy - 3)
      ..cubicTo(c.dx - w, c.dy - 7, c.dx - 7, c.dy - h, c.dx - 4.8, c.dy - h)
      ..cubicTo(c.dx - 2.6, c.dy - h, c.dx - .9, c.dy - 7.8, c.dx, c.dy - 6)
      ..cubicTo(
        c.dx + .9,
        c.dy - 7.8,
        c.dx + 2.6,
        c.dy - h,
        c.dx + 4.8,
        c.dy - h,
      )
      ..cubicTo(c.dx + 7, c.dy - h, c.dx + w, c.dy - 7, c.dx + w, c.dy - 3)
      ..cubicTo(c.dx + w, c.dy + 2, c.dx + 3, c.dy + 6.5, c.dx, c.dy + h)
      ..close();
    if (filled) {
      canvas.drawPath(path, _fill..color = rgb(_primary));
    } else {
      _stroke
        ..strokeWidth = .9
        ..color = rgb(_primary);
      canvas.drawPath(path, _stroke);
    }
  }
}

/// The identity matrix for image shaders (texture coordinates are in image pixels).
abstract final class Matrix4Identity {
  static final storage = Float64List.fromList([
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
    0,
    0,
    0,
    1,
  ]);
}
