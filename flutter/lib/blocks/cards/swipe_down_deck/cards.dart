import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

enum SwipeDownDeckArt { barrel, pills, capsules, tablet, plate, bowl, cup }

class SwipeDownDeckCard {
  const SwipeDownDeckCard({
    required this.title,
    required this.color,
    required this.art,
    required this.level,
    required this.badge,
    required this.tags,
    required this.filters,
    required this.description,
  });

  final String title;

  /// The card's flat colour, as 0xrrggbb.
  final int color;
  final SwipeDownDeckArt art;
  final int level;
  final String badge;
  final List<String> tags;

  /// The chips that show this card.
  final List<String> filters;
  final String description;

  static const samples = [
    SwipeDownDeckCard(
      title: 'Ice Bath',
      color: 0x2f5be6,
      art: SwipeDownDeckArt.barrel,
      level: 1,
      badge: 'Updated',
      tags: ['Protocols', 'Recovery'],
      filters: ['Protocols'],
      description:
          'Ice baths involve immersion in cold water to reduce inflammation, enhance recovery, and build mental resilience.',
    ),
    SwipeDownDeckCard(
      title: 'Magnesium',
      color: 0xf07a25,
      art: SwipeDownDeckArt.pills,
      level: 2,
      badge: 'Updated',
      tags: ['Supplements', 'Sleep'],
      filters: ['Supplements'],
      description:
          'Magnesium is a mineral used in over 300 processes in the body, important for sleep, muscles and calm nerves.',
    ),
    SwipeDownDeckCard(
      title: 'Zinc',
      color: 0x2f5be6,
      art: SwipeDownDeckArt.capsules,
      level: 1,
      badge: 'New',
      tags: ['Supplements', 'Immunity'],
      filters: ['New', 'Supplements'],
      description:
          'Zinc is an essential trace mineral that supports immune function, wound healing and protein production.',
    ),
    SwipeDownDeckCard(
      title: 'Vitamin D',
      color: 0xf0b21e,
      art: SwipeDownDeckArt.tablet,
      level: 3,
      badge: 'Updated',
      tags: ['Supplements', 'Immunity'],
      filters: ['Supplements'],
      description:
          'Vitamin D, often called the sunshine vitamin, is crucial for bone health, immune function and mood.',
    ),
    SwipeDownDeckCard(
      title: 'Carnivore Diet',
      color: 0xc4451c,
      art: SwipeDownDeckArt.plate,
      level: 2,
      badge: 'Updated',
      tags: ['Diets', 'Performance'],
      filters: ['Diets'],
      description:
          'The carnivore diet focuses on animal-based foods, said to reduce inflammation and improve digestion for some.',
    ),
    SwipeDownDeckCard(
      title: 'Vegan Diet',
      color: 0x7fd43a,
      art: SwipeDownDeckArt.bowl,
      level: 1,
      badge: 'Updated',
      tags: ['Diets', 'Longevity'],
      filters: ['Diets'],
      description:
          'A vegan diet excludes all animal products, relying on plant foods rich in fibre, vitamins and antioxidants.',
    ),
    SwipeDownDeckCard(
      title: 'Water Fast',
      color: 0x2ea8e8,
      art: SwipeDownDeckArt.cup,
      level: 3,
      badge: 'New',
      tags: ['Protocols', 'Longevity'],
      filters: ['New', 'Protocols'],
      description:
          'Water fasting means consuming only water for a set period, to promote autophagy and cellular repair.',
    ),
  ];
}

// An illustration's shapes in a 100 × 100 box: ellipse (true) or rounded rect, x, y, w, h, corner
// radius, rotation in degrees about its own centre, colour, alpha.
typedef _Shape = (
  bool,
  double,
  double,
  double,
  double,
  double,
  double,
  int,
  double,
);

const _Shape _shadow = (true, 18, 80, 64, 12, 0, 0, 0x000000, .22);

const _shapes = <SwipeDownDeckArt, List<_Shape>>{
  SwipeDownDeckArt.barrel: [
    _shadow,
    (false, 20, 34, 60, 52, 14, 0, 0xc98a4b, 1),
    (false, 18, 46, 64, 6, 3, 0, 0x9aa3ab, 1),
    (false, 18, 70, 64, 6, 3, 0, 0x9aa3ab, 1),
    (true, 17, 24, 66, 22, 0, 0, 0xb07235, 1),
    (true, 22, 27, 56, 16, 0, 0, 0xcfeaf8, 1),
    (false, 30, 28, 11, 9, 2.5, 18, 0xffffff, 1),
    (false, 45, 29, 11, 9, 2.5, -12, 0xf1faff, 1),
    (false, 58, 30, 10, 8, 2.5, 24, 0xffffff, 1),
  ],
  SwipeDownDeckArt.pills: [
    _shadow,
    (false, 12, 40, 58, 26, 13, -32, 0xf3ece2, 1),
    (false, 21, 50, 40, 6, 3, -32, 0xffffff, .8),
    (false, 32, 46, 58, 26, 13, 18, 0xe8decf, 1),
    (false, 41, 56, 40, 6, 3, 18, 0xffffff, .7),
  ],
  SwipeDownDeckArt.capsules: [
    _shadow,
    (false, 16, 34, 62, 26, 13, -40, 0x5cc2ff, 1),
    (false, 26, 44, 42, 6, 3, -40, 0xb8e6ff, 1),
    (false, 30, 50, 60, 24, 12, -40, 0x3aa0f0, 1),
    (false, 40, 59, 40, 6, 3, -40, 0x9ad8ff, 1),
  ],
  SwipeDownDeckArt.tablet: [
    _shadow,
    (true, 16, 36, 68, 44, 0, 0, 0xd9c9a6, 1),
    (true, 16, 28, 68, 44, 0, 0, 0xf4e9d0, 1),
    (false, 26, 48, 48, 4, 2, 0, 0xd9c9a6, 1),
  ],
  SwipeDownDeckArt.plate: [
    (true, 12, 76, 76, 14, 0, 0, 0x000000, .22),
    (true, 10, 28, 80, 54, 0, 0, 0xe9e2d6, 1),
    (true, 16, 32, 68, 44, 0, 0, 0xf6f1e8, 1),
    (true, 20, 38, 34, 26, 0, -18, 0x6e2f1f, 1),
    (true, 24, 42, 22, 14, 0, -18, 0x8a4130, 1),
    (true, 50, 36, 28, 22, 0, 0, 0xffffff, 1),
    (true, 58, 42, 12, 10, 0, 0, 0xf5a623, 1),
    (true, 52, 54, 24, 18, 0, 0, 0xffffff, 1),
    (true, 59, 58, 11, 9, 0, 0, 0xf5a623, 1),
  ],
  SwipeDownDeckArt.bowl: [
    _shadow,
    (true, 12, 34, 76, 50, 0, 0, 0xefe8dc, 1),
    (true, 18, 36, 64, 36, 0, 0, 0x3f7a2c, 1),
    (true, 22, 38, 22, 16, 0, -20, 0x7bc043, 1),
    (true, 40, 37, 20, 15, 0, 15, 0x5fa83a, 1),
    (true, 58, 40, 18, 14, 0, 0, 0xe2483a, 1),
    (true, 30, 52, 16, 12, 0, 0, 0x9c6b4a, 1),
    (true, 48, 52, 14, 11, 0, 0, 0xe2483a, 1),
    (true, 62, 52, 14, 10, 0, 0, 0xc9a27e, 1),
  ],
  SwipeDownDeckArt.cup: [
    (true, 26, 80, 48, 10, 0, 0, 0x000000, .22),
    (false, 28, 30, 44, 54, 12, 0, 0xf1e9dc, 1),
    (true, 28, 22, 44, 16, 0, 0, 0xe3d7c3, 1),
    (true, 31, 24, 38, 11, 0, 0, 0x7fc8ee, 1),
    (false, 33, 36, 6, 40, 3, 0, 0xffffff, .4),
  ],
};

/// The stroked icons, in a 16 × 16 box.
abstract final class SwipeDownDeckIcons {
  static final add = Path()
    ..moveTo(8, 2.5)
    ..lineTo(8, 11.5)
    ..moveTo(4.5, 8)
    ..lineTo(8, 11.5)
    ..lineTo(11.5, 8)
    ..moveTo(3, 14)
    ..lineTo(13, 14);
  static final search = Path()
    ..addOval(const Rect.fromLTWH(2, 2, 10.2, 10.2))
    ..moveTo(11.6, 11.6)
    ..lineTo(14.5, 14.5);
  static final menu = Path()
    ..moveTo(4, 3.5)
    ..lineTo(4, 12.5)
    ..moveTo(8, 3.5)
    ..lineTo(8, 12.5)
    ..moveTo(12, 3.5)
    ..lineTo(12, 12.5);
  static final tray = Path()
    ..moveTo(5, 1.5)
    ..lineTo(10, 1.5)
    ..arcToPoint(const Offset(12, 3.5), radius: const Radius.circular(2))
    ..lineTo(12, 7)
    ..moveTo(8.5, 14)
    ..lineTo(5, 14)
    ..arcToPoint(const Offset(3, 12), radius: const Radius.circular(2))
    ..lineTo(3, 3.5)
    ..arcToPoint(const Offset(5, 1.5), radius: const Radius.circular(2))
    ..moveTo(12, 9.5)
    ..lineTo(12, 15)
    ..moveTo(9.8, 12.8)
    ..lineTo(12, 15)
    ..lineTo(14.2, 12.8);
  static final up = Path()
    ..moveTo(8, 13)
    ..lineTo(8, 3.5)
    ..moveTo(4.5, 7)
    ..lineTo(8, 3.5)
    ..lineTo(11.5, 7);
}

/// Draws the faces of the cards.
class SwipeDownDeckFacePainter {
  static const pad = 16.0,
      pillHeight = 26.0,
      round = 32.0,
      plate = 184.0,
      artSize = 150.0,
      radius = 28.0;
  static const _wash = 0x000000;

  final _fill = Paint()..isAntiAlias = true;
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadowPaint = Paint()
    ..color = rgb(0, .45)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  final _plates = <double, Shader>{};
  final _sheens = <(double, double), Shader>{};

  /// Where the add button sits on a card of [width].
  static Rect addRect(double width) =>
      Rect.fromLTWH(width - pad - round, pad, round, round);

  void icon(
    Canvas c,
    Path path,
    Offset at,
    double size,
    Color color,
    double width,
  ) {
    _stroke.color = color;
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size / 16);
    // Stroke in screen points: scale the width back.
    _stroke.strokeWidth = width * 16 / size;
    c
      ..drawPath(path, _stroke)
      ..restore();
  }

  /// The card's shadow, under a face at the origin.
  void shadow(Canvas c, double w, double h) {
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(0, 18, w, h),
        const Radius.circular(radius),
      ),
      _shadowPaint,
    );
  }

  void face(
    Canvas c,
    SwipeDownDeckCard card,
    double w,
    double h, {
    bool pressed = false,
  }) {
    final shape = RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      const Radius.circular(radius),
    );
    _fill
      ..shader = null
      ..color = rgb(card.color);
    c.drawRSuperellipse(shape, _fill);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _sheens[(w, h)] ??= ui.Gradient.linear(
        Offset.zero,
        Offset(0, h),
        [rgb(0xffffff, .16), rgb(0xffffff, 0), rgb(0, .18)],
        [0, .45, 1],
      );
    c.drawRSuperellipse(shape, _fill);
    _fill.shader = null;
    _stroke
      ..color = rgb(0xffffff, .16)
      ..strokeWidth = 1;
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(.5, .5, w - 1, h - 1),
        const Radius.circular(radius - .5),
      ),
      _stroke,
    );

    // The top row: level, badge, add.
    var x = pad;
    final pillTop = pad + (round - pillHeight) / 2;
    final white = rgb(0xffffff);
    for (var k = 0; k < 2; k++) {
      final label = textPainter(
        k == 0 ? '${card.level}' : card.badge,
        typeStyle(12, white, weight: FontWeight.w600),
      );
      final pw = 10 + 12 + 5 + label.width + 10;
      _fill.color = rgb(_wash, .18);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, pillTop, pw, pillHeight),
          const Radius.circular(pillHeight / 2),
        ),
        _fill,
      );
      final iy = pillTop + (pillHeight - 12) / 2;
      if (k == 0) {
        _fill.color = white;
        c
          ..drawCircle(Offset(x + 10 + 6, iy + 3.2), 2.3, _fill)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 10 + 3, iy + 6.4, 6, 5.2),
              const Radius.circular(2.4),
            ),
            _fill,
          );
      } else {
        _fill.color = white;
        c.drawCircle(Offset(x + 10 + 6, iy + 6), 6, _fill);
        _fill.color = rgb(card.color);
        c
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + 10 + 5.2, iy + 2.6, 1.6, 4.6),
              const Radius.circular(.8),
            ),
            _fill,
          )
          ..drawCircle(Offset(x + 10 + 6, iy + 9), .95, _fill);
      }
      label.paint(
        c,
        Offset(x + 10 + 12 + 5, pillTop + (pillHeight - label.height) / 2),
      );
      x += pw + 6;
    }
    final add = addRect(w);
    _fill.color = rgb(_wash, pressed ? .32 : .18);
    c.drawCircle(add.center, round / 2, _fill);
    icon(
      c,
      SwipeDownDeckIcons.add,
      add.center - const Offset(8, 8),
      16,
      white,
      1.8,
    );

    // The middle: plate, name, tags and text, centred between the top row and the bottom padding.
    final desc = textPainter(
      card.description,
      typeStyle(13, rgb(0xffffff, .82), lineHeight: 18),
      width: w - pad * 2,
      align: TextAlign.center,
      maxLines: 3,
    );
    final descH = desc.height - 2.5;
    const before = plate + 18 + 36 + 10 + 24 + 14;
    final top = pad + round;
    final room = h - 24 - top;
    var y = top + math.max(0.0, (room - before - descH) / 2);
    art(c, card.art, Offset((w - plate) / 2, y));
    y += plate + 18;
    final title = textPainter(
      card.title,
      typeStyle(30, white, kerning: -.4),
      maxLines: 1,
    );
    title.paint(c, Offset((w - title.width) / 2, y + (36 - title.height) / 2));
    y += 36 + 10;
    var tagsW = -6.0;
    for (final tag in card.tags) {
      tagsW +=
          textPainter(
            tag,
            typeStyle(11, white, weight: FontWeight.w600),
          ).width +
          20 +
          6;
    }
    var tx = (w - tagsW) / 2;
    for (final tag in card.tags) {
      final p = textPainter(tag, typeStyle(11, white, weight: FontWeight.w600));
      _fill.color = rgb(_wash, .18);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(tx, y, p.width + 20, 24),
          const Radius.circular(12),
        ),
        _fill,
      );
      p.paint(c, Offset(tx + 10, y + (24 - p.height) / 2));
      tx += p.width + 26;
    }
    y += 24 + 14;
    desc.paint(c, Offset(pad, y - 1.25));
  }

  /// An illustration on its round, lit plate, with its top left at [at].
  void art(Canvas c, SwipeDownDeckArt art, Offset at) {
    c
      ..save()
      ..translate(at.dx, at.dy);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _plates[plate] ??= ui.Gradient.radial(
        const Offset(plate * .5, plate * .38),
        plate * .6,
        [rgb(0xffffff, .26), rgb(0xffffff, .04)],
      );
    c.drawOval(const Rect.fromLTWH(0, 0, plate, plate), _fill);
    _fill.shader = null;
    _stroke
      ..color = rgb(0xffffff, .14)
      ..strokeWidth = 1;
    c.drawOval(const Rect.fromLTWH(.5, .5, plate - 1, plate - 1), _stroke);
    const scale = artSize / 100;
    const inset = (plate - artSize) / 2;
    for (final (ellipse, x, y, w, h, r, deg, color, alpha) in _shapes[art]!) {
      final rect = Rect.fromLTWH(
        -w * scale / 2,
        -h * scale / 2,
        w * scale,
        h * scale,
      );
      c
        ..save()
        ..translate(inset + (x + w / 2) * scale, inset + (y + h / 2) * scale)
        ..rotate(deg * math.pi / 180);
      _fill.color = rgb(color, alpha);
      if (ellipse) {
        c.drawOval(rect, _fill);
      } else {
        c.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(r * scale)),
          _fill,
        );
      }
      c.restore();
    }
    c.restore();
  }
}
