import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CutoutWindowCardMotion;

enum CutoutWindowCardIcon { snow, peak, tree, house, sun, sail, glass, fork }

class CutoutWindowCardPage {
  const CutoutWindowCardPage(
    this.title,
    this.photo,
    this.tint,
    this.details,
    this.icons,
  );

  /// One or two lines, separated by a line break.
  final String title;

  /// Index of the bundled photo.
  final int photo;

  /// Flat colour shown until the photo arrives.
  final int tint;

  /// The four small lines at the bottom left, as (label, value).
  final List<(String, String)> details;
  final List<CutoutWindowCardIcon> icons;

  static const samples = [
    CutoutWindowCardPage(
      'Winter\nBreaks',
      0,
      0x6f7391,
      [
        ('DATE', '11 Apr 2024'),
        ('FROM', 'London Gatwick'),
        ('FOR', '14 Nights'),
        ('BOARD', 'Half Board'),
      ],
      [
        CutoutWindowCardIcon.snow,
        CutoutWindowCardIcon.peak,
        CutoutWindowCardIcon.tree,
        CutoutWindowCardIcon.house,
      ],
    ),
    CutoutWindowCardPage(
      'Villa\nEscapes',
      1,
      0xa98a78,
      [
        ('DATE', '03 May 2024'),
        ('FROM', 'London Gatwick'),
        ('FOR', '4 Nights'),
        ('BOARD', 'Self-Catering'),
      ],
      [
        CutoutWindowCardIcon.house,
        CutoutWindowCardIcon.sun,
        CutoutWindowCardIcon.sail,
        CutoutWindowCardIcon.glass,
      ],
    ),
    CutoutWindowCardPage(
      'Summer\nHot Spots',
      2,
      0x4a9d97,
      [
        ('DATE', '19 Jul 2024'),
        ('FROM', 'London Gatwick'),
        ('FOR', '7 Nights'),
        ('BOARD', 'Room Only'),
      ],
      [
        CutoutWindowCardIcon.sun,
        CutoutWindowCardIcon.sail,
        CutoutWindowCardIcon.tree,
        CutoutWindowCardIcon.fork,
      ],
    ),
  ];
}

/// The three Unsplash photos of the Swift version, bundled (680 x 1160, the size it asks for).
abstract final class CutoutWindowCardResources {
  static List<ui.Image?> photos = [null, null, null];
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < 3; i++) {
      final data = await rootBundle.load(
        'lib/blocks/cards/cutout_window_card/assets/photo$i.jpg',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      photos[i] = frame.image;
    }
  }
}

/// What one frame shows: the pages' position (fractions while sliding) and the card's turn.
class CutoutWindowCardFrame {
  double pos = 0, tilt = 0;
  bool reduced = false;
}

/// Paints the panel, the photos, the scrim and the turning card in panel points.
class CutoutWindowCardArt {
  CutoutWindowCardArt(this.pages);
  final List<CutoutWindowCardPage> pages;

  static const _ink = 0x0f3d2a;
  final _paint = Paint()..isAntiAlias = true;
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadow = Paint()
    ..color = rgb(0x000000, .34)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
  final _order = <int>[];
  final _places = <double>[];

  static final Map<CutoutWindowCardIcon, Path> _glyphs = {
    for (final icon in CutoutWindowCardIcon.values) icon: _glyph(icon),
  };

  void draw(Canvas canvas, CutoutWindowCardFrame f) {
    final n = pages.length;
    _places.clear();
    for (var i = 0; i < n; i++) {
      _places.add(_M.relative(i, f.pos, n));
    }
    // Near pages first, the ones further away over them (the native zIndex).
    _order.clear();
    for (var i = 0; i < n; i++) {
      if (_places[i].abs() <= .5) _order.add(i);
    }
    for (var i = 0; i < n; i++) {
      if (_places[i].abs() > .5) _order.add(i);
    }

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _M.width, _M.height),
        const Radius.circular(_M.radius),
      ),
    );
    for (final i in _order) {
      final place = _places[i];
      final dx = f.reduced ? 0.0 : place * _M.width;
      final alpha = f.reduced ? _M.crossFade(place) : 1.0;
      if (alpha <= 0) continue;
      _photo(
        canvas,
        pages[i],
        Rect.fromLTWH(dx, 0, _M.width, _M.height),
        alpha,
      );
    }
    _paint.color = Color.fromRGBO(8, 14, 11, _M.scrim);
    canvas.drawRect(const Rect.fromLTWH(0, 0, _M.width, _M.height), _paint);

    final tilt = f.reduced ? 0.0 : f.tilt;
    const c = Offset(_M.width / 2, _M.height / 2);
    final m = Matrix4.translationValues(c.dx, c.dy, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / _M.perspective))
      ..multiply(Matrix4.rotationY(tilt * math.pi / 180))
      ..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
    canvas.save();
    canvas.transform(m.storage);
    canvas.translate(_M.cardX, _M.cardY);
    _card(canvas, f, tilt);
    canvas.restore();
    canvas.restore();
  }

  void _photo(
    Canvas canvas,
    CutoutWindowCardPage page,
    Rect rect,
    double alpha,
  ) {
    _paint.color = rgb(page.tint, alpha);
    canvas.drawRect(rect, _paint);
    final image = CutoutWindowCardResources.photos[page.photo];
    if (image == null) return;
    _paint
      ..color = Color.fromRGBO(0, 0, 0, alpha)
      ..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      _paint,
    );
  }

  void _card(Canvas canvas, CutoutWindowCardFrame f, double tilt) {
    final n = pages.length;
    const card = Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight);
    final shape = RRect.fromRectAndRadius(
      card,
      const Radius.circular(_M.cardRadius),
    );
    _paint.color = rgb(0xd3cbb7);
    canvas.drawRRect(shape.shift(Offset(-tilt * _M.edge, 0)), _paint);
    canvas.drawRRect(shape.shift(const Offset(0, 14)), _shadow);
    _paint.color = rgb(0xf7f3ea);
    canvas.drawRRect(shape, _paint);

    // The window: one slide per page, each holding the photo where the panel shows it.
    const window = Rect.fromLTWH(
      _M.windowInset,
      _M.windowInset,
      _M.windowWidth,
      _M.windowHeight,
    );
    final windowShape = RRect.fromRectAndRadius(
      window,
      const Radius.circular(_M.windowRadius),
    );
    canvas.save();
    canvas.clipRRect(windowShape);
    for (final i in _order) {
      final place = _places[i];
      final alpha = f.reduced ? _M.crossFade(place) : 1.0;
      if (alpha <= 0) continue;
      final slide = window.shift(
        Offset(f.reduced ? 0 : place * _M.windowWidth, 0),
      );
      canvas.save();
      canvas.clipRect(slide);
      final drift = f.reduced ? 0.0 : place * _M.windowDrift;
      _photo(
        canvas,
        pages[i],
        Rect.fromLTWH(
          slide.left - _M.windowX - drift,
          slide.top - _M.windowY,
          _M.width,
          _M.height,
        ),
        alpha,
      );
      canvas.restore();
    }
    canvas.restore();
    _stroke
      ..strokeWidth = 1
      ..color = rgb(_ink, .16);
    canvas.drawRRect(windowShape.deflate(.5), _stroke);

    // The title rolls up and out of its box as the next one rolls in from below.
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTWH(12, _M.titleY, _M.cardWidth - 24, _M.titleBox),
    );
    for (var i = 0; i < n; i++) {
      final place = _places[i];
      final alpha = _M.rollFade(place);
      if (alpha <= 0) continue;
      final style = _style(0, alpha);
      final y = _M.titleY + 2 + (f.reduced ? 0 : place * _M.titleBox);
      final lines = _lines[i];
      for (var l = 0; l < lines.length; l++) {
        textPainter(
          lines[l],
          style,
          maxLines: 1,
        ).paint(canvas, Offset(12, y + l * _M.titleLine));
      }
    }
    canvas.restore();

    const detailsTop = _M.cardHeight - 14 - _M.detailsBox;
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTWH(12, detailsTop, _M.detailsWidth, _M.detailsBox),
    );
    for (var i = 0; i < n; i++) {
      final place = _places[i];
      final alpha = _M.rollFade(place);
      if (alpha <= 0) continue;
      final label = _style(1, alpha), value = _style(2, alpha);
      final y = detailsTop + (f.reduced ? 0 : place * _M.detailsBox);
      final details = pages[i].details;
      for (var l = 0; l < details.length; l++) {
        final head = textPainter(details[l].$1, label);
        head.paint(canvas, Offset(12, y + l * _M.detailLine));
        textPainter(
          _values[i][l],
          value,
        ).paint(canvas, Offset(12 + head.width, y + l * _M.detailLine));
      }
    }
    canvas.restore();

    // The pictograms change one after another.
    const iconsX = _M.cardWidth - 12 - _M.iconsWidth,
        iconsY = _M.cardHeight - 14 - _M.icon;
    for (var i = 0; i < n; i++) {
      final place = _places[i];
      final icons = pages[i].icons;
      for (var o = 0; o < icons.length; o++) {
        final shown = _M.popFade(place, o);
        if (shown <= 0) continue;
        final x = iconsX + o * (_M.icon + _M.iconGap);
        final scale = f.reduced ? 1.0 : .6 + .4 * shown;
        _stroke
          ..strokeWidth = 1.5
          ..color = rgb(_ink, shown);
        canvas.save();
        canvas.translate(x + _M.icon / 2, iconsY + _M.icon / 2);
        canvas.scale(scale);
        canvas.translate(-_M.icon / 2, -_M.icon / 2);
        canvas.drawPath(_glyphs[icons[o]]!, _stroke);
        canvas.restore();
      }
    }

    // Turned away from the light, the face gets a little darker.
    final shade = tilt.abs() * .006;
    if (shade > 0) {
      _paint.color = rgb(0x000000, shade);
      canvas.drawRRect(shape, _paint);
    }
  }

  late final _values = [
    for (final page in pages) [for (final d in page.details) ' ${d.$2}'],
  ];
  late final _lines = [for (final page in pages) page.title.split('\n')];
  final _styles = <int, TextStyle>{};

  /// The title (0), detail label (1) and detail value (2) styles, alpha in fiftieths so the
  /// painter cache stays small.
  TextStyle _style(int kind, double alpha) {
    final q = (alpha * 50).round();
    return _styles[kind * 64 + q] ??= switch (kind) {
      0 => typeStyle(
        31,
        rgb(_ink, q / 50),
        weight: FontWeight.w800,
        lineHeight: _M.titleLine,
        kerning: -1.3,
      ),
      1 => typeStyle(
        7.5,
        rgb(_ink, q / 50),
        weight: FontWeight.w800,
        lineHeight: _M.detailLine,
      ),
      _ => typeStyle(
        7.5,
        rgb(_ink, q / 50),
        weight: FontWeight.w500,
        lineHeight: _M.detailLine,
      ),
    };
  }

  static Path _glyph(CutoutWindowCardIcon icon) {
    const unit = _M.icon / 16;
    final path = Path();
    for (final line in _strokes(icon)) {
      for (var i = 0; i < line.length; i += 2) {
        final x = line[i] * unit, y = line[i + 1] * unit;
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
    }
    if (icon == CutoutWindowCardIcon.sun) {
      path.addOval(
        const Rect.fromLTWH(5.3 * unit, 5.3 * unit, 5.4 * unit, 5.4 * unit),
      );
    }
    return path;
  }

  /// Polylines of a pictogram in a 16 x 16 box, as x, y pairs.
  static List<List<double>> _strokes(CutoutWindowCardIcon icon) =>
      switch (icon) {
        CutoutWindowCardIcon.snow => [
          [8, 1.8, 8, 14.2],
          [2.6, 4.9, 13.4, 11.1],
          [2.6, 11.1, 13.4, 4.9],
        ],
        CutoutWindowCardIcon.peak => [
          [1.2, 13.6, 6, 4, 8.6, 8.8, 10.6, 6.2, 14.8, 13.6, 1.2, 13.6],
        ],
        CutoutWindowCardIcon.tree => [
          [8, 1.8, 3.4, 10.6, 12.6, 10.6, 8, 1.8],
          [8, 10.6, 8, 14.2],
        ],
        CutoutWindowCardIcon.house => [
          [1.8, 8, 8, 2.4, 14.2, 8],
          [3.6, 6.8, 3.6, 13.8, 12.4, 13.8, 12.4, 6.8],
          [6.8, 13.8, 6.8, 10.2, 9.2, 10.2, 9.2, 13.8],
        ],
        CutoutWindowCardIcon.sun => [
          [8, 1.4, 8, 3],
          [8, 13, 8, 14.6],
          [1.4, 8, 3, 8],
          [13, 8, 14.6, 8],
          [3.3, 3.3, 4.5, 4.5],
          [12.7, 3.3, 11.5, 4.5],
          [3.3, 12.7, 4.5, 11.5],
          [12.7, 12.7, 11.5, 11.5],
        ],
        CutoutWindowCardIcon.sail => [
          [8, 1.8, 8, 10],
          [8, 2.6, 12.8, 10, 8, 10],
          [6.6, 4.8, 3.6, 10, 6.6, 10, 6.6, 4.8],
          [2, 12, 14, 12, 11.8, 14.4, 4.2, 14.4, 2, 12],
        ],
        CutoutWindowCardIcon.glass => [
          [3, 2.6, 13, 2.6, 8, 8.4, 3, 2.6],
          [8, 8.4, 8, 13.8],
          [5.2, 13.8, 10.8, 13.8],
        ],
        CutoutWindowCardIcon.fork => [
          [4.6, 1.8, 4.6, 14.2],
          [2.8, 1.8, 2.8, 5.6, 6.4, 5.6, 6.4, 1.8],
          [11.2, 14.2, 11.2, 1.8, 13.2, 5, 13.2, 8.2, 11.2, 8.2],
        ],
      };
}
