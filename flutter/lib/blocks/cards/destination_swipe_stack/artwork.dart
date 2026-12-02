import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DestinationSwipeStackMotion;

enum DestinationSwipeStackIcon { snow, sun, hills, sail }

class DestinationSwipeStackItem {
  const DestinationSwipeStackItem({
    required this.title,
    required this.subtitle,
    required this.caption,
    required this.tag,
    required this.photo,
    required this.tint,
    required this.glow,
    required this.icon,
  });

  final String title;

  /// Second line of the title, in grey.
  final String subtitle;
  final String caption;

  /// The small pill on the photo.
  final String tag;

  /// Index of the bundled photo.
  final int photo;

  /// Flat colour shown until the photo arrives, and the glow behind the stack.
  final int tint, glow;
  final DestinationSwipeStackIcon icon;

  static const samples = [
    DestinationSwipeStackItem(
      title: 'Ama Dablam',
      subtitle: 'Himalaya',
      caption:
          'A sharp granite peak above the Khumbu valley, best seen at first light.',
      tag: '12 days · \$2,490',
      photo: 0,
      tint: 0x8a9bb4,
      glow: 0xa9a4f5,
      icon: DestinationSwipeStackIcon.snow,
    ),
    DestinationSwipeStackItem(
      title: 'Fire Valley',
      subtitle: 'Nevada',
      caption:
          'Red sandstone walls and an empty road running straight into the heat.',
      tag: '4 days · \$640',
      photo: 1,
      tint: 0x9a5a44,
      glow: 0xf5a95c,
      icon: DestinationSwipeStackIcon.sun,
    ),
    DestinationSwipeStackItem(
      title: 'Fairy Glen',
      subtitle: 'Isle of Skye',
      caption:
          'Grassy cones and a spiral of stones in the hills above the village.',
      tag: '3 days · \$380',
      photo: 2,
      tint: 0x5c8a3a,
      glow: 0x9fd67c,
      icon: DestinationSwipeStackIcon.hills,
    ),
    DestinationSwipeStackItem(
      title: 'Blue Lagoon',
      subtitle: 'Maldives',
      caption:
          'Water villas on a ring of coral, a short seaplane hop from the capital.',
      tag: '7 days · \$3,150',
      photo: 3,
      tint: 0x3fb6c4,
      glow: 0x62d3d6,
      icon: DestinationSwipeStackIcon.sail,
    ),
  ];
}

/// The four Unsplash photos of the Swift version, bundled (600 x 460, the size it asks for).
abstract final class DestinationSwipeStackResources {
  static final photos = List<ui.Image?>.filled(4, null);
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < photos.length; i++) {
      final data = await rootBundle.load(
        'lib/blocks/cards/destination_swipe_stack/assets/photo$i.jpg',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      photos[i] = (await codec.getNextFrame()).image;
    }
  }
}

/// Paints the glows, the cards and the fade at the bottom, in component points.
class DestinationSwipeStackArt {
  DestinationSwipeStackArt(this.items, this.canvasColor)
    : glows = [
        for (final item in items)
          ui.Gradient.radial(
            Offset.zero,
            _M.glowRadius,
            [rgb(item.glow, .62), rgb(item.glow, .4), rgb(item.glow, 0)],
            const [0, .55, 1],
          ),
      ],
      poses = List.generate(items.length, (_) => DestinationSwipeStackPose()),
      order = List.generate(items.length, (i) => i),
      fade = ui.Gradient.linear(
        const Offset(0, _M.height - _M.fade),
        const Offset(0, _M.height),
        [canvasColor.withValues(alpha: 0), canvasColor],
      );

  final List<DestinationSwipeStackItem> items;
  final Color canvasColor;
  final List<Shader> glows;
  final List<DestinationSwipeStackPose> poses;
  final List<int> order;
  final Shader fade;

  static final _face = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _M.cardHeight),
    [rgb(0x2c2c34), rgb(0x17171b)],
  );
  static final _card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight),
    const Radius.circular(_M.cardRadius),
  );
  static final _photo = RRect.fromRectAndRadius(
    const Rect.fromLTWH(6, 112, _M.cardWidth - 12, 172),
    const Radius.circular(14),
  );
  static final _arrow = Path()
    ..moveTo(8.8, 15.2)
    ..lineTo(15.2, 8.8)
    ..moveTo(10.2, 8.8)
    ..lineTo(15.2, 8.8)
    ..lineTo(15.2, 13.8);
  static final Map<DestinationSwipeStackIcon, Path> _glyphs = {
    for (final icon in DestinationSwipeStackIcon.values) icon: _glyph(icon),
  };

  /// Centre of the front card's arrow button in card points, and how far a touch may miss it.
  static const button = Offset(212, 24);
  static const buttonReach = 20.0;

  final _paint = Paint();
  final _layer = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadow = Paint()
    ..color = const Color.fromRGBO(24, 24, 40, .3)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);

  static final _title = typeStyle(
    25,
    rgb(0xFFFFFF),
    weight: FontWeight.w300,
    lineHeight: 26,
    kerning: .3,
  );
  static final _subtitle = typeStyle(
    25,
    rgb(0xb4b4c0),
    weight: FontWeight.w300,
    lineHeight: 26,
    kerning: .3,
  );
  static final _tag = typeStyle(
    10,
    rgb(0xFFFFFF, .92),
    weight: FontWeight.w500,
  );
  static final _caption = typeStyle(10, rgb(0x8c8c98), lineHeight: 13.43);
  late final _titles = [for (final item in items) item.title.toUpperCase()];
  late final _subtitles = [
    for (final item in items) item.subtitle.toUpperCase(),
  ];

  /// Works out every card's pose for the deck at [pos] and sorts them by depth.
  void place(double pos, double dragX, double dragY, bool reduced) {
    final n = items.length;
    for (var i = 0; i < n; i++) {
      _M.pose(poses[i], _M.relative(i, pos, n), n, dragX, dragY, reduced);
      order[i] = i;
    }
    // Insertion sort by z, stable: the card later in the list draws on top on ties.
    for (var i = 1; i < n; i++) {
      final v = order[i];
      var j = i - 1;
      while (j >= 0 && poses[order[j]].z > poses[v].z) {
        order[j + 1] = order[j];
        j--;
      }
      order[j + 1] = v;
    }
  }

  void draw(Canvas canvas, double pos) {
    final n = items.length;
    final travel = pos - pos.floorToDouble();
    final swell = 1 + .07 * math.sin(math.pi * travel);
    for (var i = 0; i < n; i++) {
      final near = _M.glowWeight(_M.relative(i, pos, n));
      if (near <= 0) continue;
      canvas.save();
      canvas.translate(_M.width / 2, _M.centerY);
      canvas.scale(swell, _M.glowStretch * swell);
      _paint
        ..color = Color.fromRGBO(0, 0, 0, near)
        ..shader = glows[i];
      canvas.drawCircle(Offset.zero, _M.glowRadius, _paint);
      _paint.shader = null;
      canvas.restore();
    }

    // Cut at the bottom edge only: the ghosts and a dragged card may reach past the sides.
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTRB(-_M.bleed, -_M.bleed, _M.width + _M.bleed, _M.height),
    );
    for (final i in order) {
      final p = poses[i];
      if (p.alpha <= .001) continue;
      canvas.save();
      canvas.translate(_M.width / 2 + p.x, _M.centerY + p.y);
      canvas.rotate(p.rotation * math.pi / 180);
      canvas.scale(p.scale);
      canvas.translate(-_M.cardWidth / 2, -_M.cardHeight / 2);
      final layered = p.alpha < .999 || p.blur > .01;
      if (layered) {
        _layer
          ..color = Color.fromRGBO(0, 0, 0, p.alpha)
          ..imageFilter = p.blur > .01
              ? ui.ImageFilter.blur(
                  sigmaX: p.blur / p.scale,
                  sigmaY: p.blur / p.scale,
                )
              : null;
        canvas.saveLayer(
          const Rect.fromLTWH(
            -60,
            -40,
            _M.cardWidth + 120,
            _M.cardHeight + 120,
          ),
          _layer,
        );
      }
      _cardArt(canvas, i, p);
      if (layered) canvas.restore();
      canvas.restore();
    }
    canvas.restore();

    _paint
      ..color = const Color(0xFF000000)
      ..shader = fade;
    canvas.drawRect(
      const Rect.fromLTWH(0, _M.height - _M.fade, _M.width, _M.fade),
      _paint,
    );
    _paint.shader = null;
  }

  void _cardArt(Canvas canvas, int i, DestinationSwipeStackPose p) {
    final item = items[i];
    if (p.face < .999 && p.ghost > .001) {
      _layer
        ..color = Color.fromRGBO(0, 0, 0, p.ghost)
        ..imageFilter = null;
      canvas.saveLayer(_card.outerRect, _layer);
      _paint.color = rgb(0x3a3a46);
      canvas.drawRRect(_card, _paint);
      _icon(canvas, item.icon, rgb(0xFFFFFF, .9));
      canvas.restore();
    }
    if (p.face <= .001) return;
    final faded = p.face < .999;
    if (faded) {
      _layer
        ..color = Color.fromRGBO(0, 0, 0, p.face)
        ..imageFilter = null;
      canvas.saveLayer(
        const Rect.fromLTWH(-40, -30, _M.cardWidth + 80, _M.cardHeight + 90),
        _layer,
      );
    }
    canvas.drawRRect(_card.shift(const Offset(0, 16)), _shadow);
    _paint
      ..color = const Color(0xFF000000)
      ..shader = _face;
    canvas.drawRRect(_card, _paint);
    _paint.shader = null;
    _stroke
      ..strokeWidth = 1
      ..color = rgb(0xFFFFFF, .07);
    canvas.drawRRect(_card.deflate(.5), _stroke);
    _icon(canvas, item.icon, rgb(0x8d8d99));

    // The arrow button.
    _paint.color = rgb(0xFFFFFF, .16);
    canvas.drawCircle(button, 12, _paint);
    _stroke
      ..strokeWidth = 1.3
      ..color = rgb(0xFFFFFF, .88);
    canvas.save();
    canvas.translate(button.dx - 12, button.dy - 12);
    canvas.drawPath(_arrow, _stroke);
    canvas.restore();

    _fitted(canvas, _titles[i], _title, 47);
    _fitted(canvas, _subtitles[i], _subtitle, 73);

    canvas.save();
    canvas.clipRRect(_photo);
    _paint.color = rgb(item.tint);
    canvas.drawRect(_photo.outerRect, _paint);
    final image = DestinationSwipeStackResources.photos[item.photo];
    if (image != null) {
      _paint
        ..color = const Color(0xFF000000)
        ..filterQuality = FilterQuality.medium;
      canvas.drawImageRect(
        image,
        _cover(image, _photo.outerRect),
        _photo.outerRect,
        _paint,
      );
    }
    canvas.restore();

    // The tag pill at the bottom of the photo.
    final tag = textPainter(item.tag, _tag, maxLines: 1);
    final pillWidth = 9 + 5 + 5 + tag.width + 9;
    final pill = Rect.fromLTWH(
      (_M.cardWidth - pillWidth) / 2,
      112 + 172 - 7 - 20,
      pillWidth,
      20,
    );
    _paint.color = const Color.fromRGBO(22, 22, 26, .82);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(10)),
      _paint,
    );
    _paint.color = rgb(item.glow);
    canvas.drawCircle(Offset(pill.left + 9 + 2.5, pill.center.dy), 2.5, _paint);
    tag.paint(
      canvas,
      Offset(pill.left + 9 + 5 + 5, pill.center.dy - tag.height / 2),
    );

    textPainter(
      item.caption,
      _caption,
      width: 196,
      align: TextAlign.center,
      maxLines: 2,
    ).paint(canvas, const Offset((_M.cardWidth - 196) / 2, 296));
    if (faded) canvas.restore();
  }

  /// A line of the title, centred in 212 points and shrunk to fit as SwiftUI's
  /// `minimumScaleFactor(0.7)` does.
  void _fitted(Canvas canvas, String text, TextStyle style, double top) {
    final painter = textPainter(text, style, maxLines: 1);
    const room = _M.cardWidth - 24;
    final scale = painter.width > room
        ? math.max(.7, room / painter.width)
        : 1.0;
    canvas.save();
    canvas.translate(_M.cardWidth / 2, top + 13);
    if (scale != 1) canvas.scale(scale);
    painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
    canvas.restore();
  }

  static Rect _cover(ui.Image image, Rect box) {
    final w = image.width.toDouble(), h = image.height.toDouble();
    final s = math.max(box.width / w, box.height / h);
    final cw = box.width / s, ch = box.height / s;
    return Rect.fromLTWH((w - cw) / 2, (h - ch) / 2, cw, ch);
  }

  void _icon(Canvas canvas, DestinationSwipeStackIcon icon, Color color) {
    _stroke
      ..strokeWidth = 1.25
      ..color = color;
    canvas.save();
    canvas.translate(14, 14);
    canvas.drawPath(_glyphs[icon]!, _stroke);
    canvas.restore();
  }

  static Path _glyph(DestinationSwipeStackIcon icon) {
    const unit = _M.iconSize / 20;
    final path = Path();
    for (final line in _strokes(icon)) {
      for (var i = 0; i < line.length; i += 2) {
        i == 0
            ? path.moveTo(line[i] * unit, line[i + 1] * unit)
            : path.lineTo(line[i] * unit, line[i + 1] * unit);
      }
    }
    final circle = switch (icon) {
      DestinationSwipeStackIcon.sun => (10.0, 10.0, 3.3),
      DestinationSwipeStackIcon.hills => (14.9, 4.6, 1.5),
      _ => null,
    };
    if (circle != null) {
      path.addOval(
        Rect.fromCircle(
          center: Offset(circle.$1 * unit, circle.$2 * unit),
          radius: circle.$3 * unit,
        ),
      );
    }
    return path;
  }

  static List<List<double>> _strokes(DestinationSwipeStackIcon icon) =>
      switch (icon) {
        DestinationSwipeStackIcon.snow => [
          [10, 2.5, 10, 17.5],
          [3.5, 6.25, 16.5, 13.75],
          [3.5, 13.75, 16.5, 6.25],
          [7.8, 4.2, 10, 6.2, 12.2, 4.2],
          [13.92, 5.19, 13.29, 8.1, 16.12, 9],
          [16.12, 11, 13.29, 11.9, 13.92, 14.81],
          [12.2, 15.8, 10, 13.8, 7.8, 15.8],
          [6.08, 14.81, 6.71, 11.9, 3.88, 11],
          [3.88, 9, 6.71, 8.1, 6.08, 5.19],
        ],
        DestinationSwipeStackIcon.sun => [
          [10, 1.8, 10, 3.8],
          [10, 16.2, 10, 18.2],
          [1.8, 10, 3.8, 10],
          [16.2, 10, 18.2, 10],
          [4.2, 4.2, 5.6, 5.6],
          [15.8, 4.2, 14.4, 5.6],
          [4.2, 15.8, 5.6, 14.4],
          [15.8, 15.8, 14.4, 14.4],
        ],
        DestinationSwipeStackIcon.hills => [
          [1.8, 16.2, 7.4, 6.2, 10.6, 11.4, 12.9, 8.2, 18.2, 16.2, 1.8, 16.2],
        ],
        DestinationSwipeStackIcon.sail => [
          [10, 2.6, 10, 12],
          [10, 3.4, 15.6, 12, 10, 12],
          [8.4, 6, 4.6, 12, 8.4, 12, 8.4, 6],
          [2.8, 14.6, 17.2, 14.6, 14.6, 17.6, 5.4, 17.6, 2.8, 14.6],
        ],
      };
}
