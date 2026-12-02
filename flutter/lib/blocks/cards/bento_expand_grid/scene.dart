import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';
import 'notes.dart';

typedef _M = BentoMetrics;

/// Colours of the block.
abstract final class BentoStyle {
  static const background = 0xF1EBE0, ink = 0x1F1C18, accent = 0xC4582F;
  static const muted = 0x8B8173, statPaper = 0x1F1C18, quotePaper = 0xE5DBC9;
  static const mapPaper = 0xE9E1D1, photoPaper = 0xDDD3C2, cream = 0xF1EBE0;

  static int paper(BentoFace face) => switch (face.kind) {
    BentoFaceKind.photo => photoPaper,
    BentoFaceKind.stat => statPaper,
    BentoFaceKind.quote => quotePaper,
    BentoFaceKind.map => mapPaper,
  };
}

typedef _S = BentoStyle;

TextStyle _sys(
  double size,
  int color, {
  double alpha = 1,
  FontWeight? weight,
  double kerning = 0,
  double? lineHeight,
}) => typeStyle(
  size,
  rgb(color, alpha),
  weight: weight,
  kerning: kerning,
  lineHeight: lineHeight,
);

TextStyle _serif(
  double size,
  int color, {
  bool italic = false,
  double kerning = 0,
  double? lineHeight,
  bool tabular = false,
}) => TextStyle(
  fontFamily: 'Georgia',
  fontFamilyFallback: const ['Times New Roman', 'serif'],
  fontSize: size,
  fontStyle: italic ? FontStyle.italic : FontStyle.normal,
  color: rgb(color),
  letterSpacing: kerning,
  height: lineHeight == null ? null : lineHeight / size,
  leadingDistribution: TextLeadingDistribution.even,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

final _paint = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

/// [image] drawn to cover [box] (scaledToFill + clipped).
void _cover(Canvas canvas, ui.Image? image, Rect box, [double opacity = 1]) {
  if (image == null) return;
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final k = math.max(box.width / iw, box.height / ih);
  final sw = box.width / k, sh = box.height / k;
  _paint
    ..color = rgb(0xFFFFFF, opacity)
    ..filterQuality = FilterQuality.medium;
  canvas.drawImageRect(
    image,
    Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
    box,
    _paint,
  );
}

// MARK: faces

final _labelShade = <double, Shader>{};

/// A photo tile's caption on a soft shade at the foot of a [w] × [h] box.
void paintPhotoLabel(
  Canvas canvas,
  BentoNote note,
  bool narrow,
  double w,
  double h, [
  double opacity = 1,
]) {
  if (opacity <= .001) return;
  final pad = narrow ? 11.0 : 14.0, bottom = narrow ? 10.0 : 12.0;
  final kicker = textPainter(
    note.kicker.toUpperCase(),
    _sys(9, 0xFFFFFF, alpha: .75, weight: FontWeight.bold, kerning: 1.4),
  );
  final title = textPainter(
    note.title,
    _sys(
      narrow ? 13 : 15,
      0xFFFFFF,
      weight: FontWeight.w600,
      lineHeight: narrow ? 17 : 15 * 1.193,
    ),
    width: math.max(1, w - pad * 2),
    maxLines: 2,
  );
  final labelH = 26 + kicker.height + 5 + title.height + bottom;
  final top = h - labelH;
  paintGroup(canvas, Rect.fromLTWH(0, top, w, labelH), opacity, () {
    final shader = _labelShade[labelH] ??= ui.Gradient.linear(
      Offset.zero,
      Offset(0, labelH),
      [
        const Color.fromRGBO(20, 17, 13, 0),
        const Color.fromRGBO(20, 17, 13, .55),
      ],
    );
    if (_labelShade.length > 40) _labelShade.clear();
    _paint
      ..color = rgb(0)
      ..shader = shader;
    canvas
      ..save()
      ..translate(0, top)
      ..drawRect(Rect.fromLTWH(0, 0, w, labelH), _paint)
      ..restore();
    _paint.shader = null;
    kicker.paint(canvas, Offset(pad, top + 26));
    title.paint(canvas, Offset(pad, top + 26 + kicker.height + 5));
  });
}

void paintMapCaption(
  Canvas canvas,
  BentoFace face,
  double h, [
  double opacity = 1,
]) {
  if (opacity <= .001) return;
  final place = textPainter(
    face.place,
    _sys(13, _S.ink, weight: FontWeight.bold),
  );
  final stops = textPainter(
    '${face.stops} stops',
    _sys(10, _S.muted, weight: FontWeight.w500),
  );
  final top = h - 9 - stops.height - place.height;
  paintGroup(canvas, Rect.fromLTWH(0, top, 200, h - top), opacity, () {
    place.paint(canvas, Offset(10, top));
    stops.paint(canvas, Offset(10, top + place.height));
  });
}

final _mapStreets = () {
  final path = Path();
  for (var x = -40.0; x <= 440; x += 34) {
    path
      ..moveTo(x, -20)
      ..lineTo(x + 46, 320);
  }
  for (var y = -20.0; y <= 320; y += 30) {
    path
      ..moveTo(-20, y)
      ..lineTo(420, y - 18);
  }
  return path;
}();
final _mapRoads = Path()
  ..moveTo(-20, 96)
  ..lineTo(420, 70)
  ..moveTo(250, -20)
  ..lineTo(290, 320);
final _mapRiver = Path()
  ..moveTo(-20, 250)
  ..cubicTo(90, 210, 120, 120, 210, 150)
  ..cubicTo(300, 180, 330, 40, 420, 20);
const _mapStops = [
  Offset(70, 70),
  Offset(150, 120),
  Offset(235, 205),
  Offset(330, 130),
];
final _mapWalk = () {
  // Dashed 4 / 4 along the three legs (the dash pattern runs on across corners).
  final path = Path();
  var phase = 0.0;
  for (var i = 0; i < 3; i++) {
    final a = _mapStops[i], b = _mapStops[i + 1];
    final d = (b - a).distance;
    final u = (b - a) / d;
    var s = -phase;
    while (s < d) {
      final from = math.max(0.0, s), to = math.min(d, s + 4);
      if (to > from) {
        path
          ..moveTo(a.dx + u.dx * from, a.dy + u.dy * from)
          ..lineTo(a.dx + u.dx * to, a.dy + u.dy * to);
      }
      s += 8;
    }
    phase = (d + phase) % 8;
  }
  return path;
}();

/// The little map on a 400 × 300 board, scaled to cover [w] × [h]; lines keep their width.
void paintMap(Canvas canvas, double w, double h) {
  final k = math.max(w / 400, h / 300);
  final ox = (w - 400 * k) / 2, oy = (h - 300 * k) / 2;
  void board(Path path, Paint paint) {
    canvas
      ..save()
      ..translate(ox, oy)
      ..scale(k);
    paint.strokeWidth /= k;
    canvas.drawPath(path, paint);
    paint.strokeWidth *= k;
    canvas.restore();
  }

  _stroke
    ..color = rgb(_S.ink, .12)
    ..strokeWidth = 1
    ..strokeCap = StrokeCap.butt;
  board(_mapStreets, _stroke);
  _stroke
    ..color = rgb(_S.ink, .28)
    ..strokeWidth = 2.2;
  board(_mapRoads, _stroke);
  _stroke
    ..color = rgb(0x8FB2BF, .7)
    ..strokeWidth = 9
    ..strokeCap = StrokeCap.round;
  board(_mapRiver, _stroke);
  _stroke
    ..color = rgb(_S.ink, .8)
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.butt;
  board(_mapWalk, _stroke);
  Offset p(Offset o) => Offset(ox + o.dx * k, oy + o.dy * k);
  for (var i = 0; i < 3; i++) {
    _paint.color = rgb(_S.mapPaper);
    canvas.drawCircle(p(_mapStops[i]), 5, _paint);
    _paint.color = rgb(_S.ink);
    canvas.drawCircle(p(_mapStops[i]), 3, _paint);
  }
  final pin = p(_mapStops[3]);
  _paint.color = rgb(_S.accent, .18);
  canvas.drawCircle(pin, 14, _paint);
  _paint.color = rgb(_S.accent);
  canvas.drawCircle(pin, 6, _paint);
  _paint.color = rgb(0xFFFFFF);
  canvas.drawCircle(pin, 2.2, _paint);
}

/// The stat or the quote set at [g] times its tile's size, in a [w] × [h] box (already grown).
void paintTypeFace(
  Canvas canvas,
  BentoFace face,
  double g,
  double w,
  double h,
) {
  final pad = 14 * g;
  if (face.kind == BentoFaceKind.stat) {
    final label = textPainter(
      face.label.toUpperCase(),
      _sys(
        10 * g,
        _S.cream,
        alpha: .6,
        weight: FontWeight.w600,
        kerning: 1.4 * g,
      ),
    );
    final rowH = math.max(label.height, 7 * g);
    label.paint(canvas, Offset(pad, pad + (rowH - label.height) / 2));
    _paint.color = rgb(_S.accent);
    canvas.drawCircle(
      Offset(w - pad - 3.5 * g, pad + rowH / 2),
      3.5 * g,
      _paint,
    );
    final value = textPainter(
      face.value,
      _serif(40 * g, _S.cream, kerning: -g, tabular: true),
    );
    final unit = textPainter(
      face.unit,
      _sys(13 * g, _S.cream, alpha: .7, weight: FontWeight.w500),
    );
    final valueBase = value.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final top = h - pad - value.height;
    value.paint(canvas, Offset(pad, top));
    paintBaseline(canvas, unit, pad + value.width + 6 * g, top + valueBase);
  } else {
    final quote = TextPainter(
      text: TextSpan(
        style: _serif(18 * g, _S.ink, italic: true, lineHeight: 23 * g),
        children: [
          TextSpan(
            text: '“',
            style: TextStyle(color: rgb(_S.accent)),
          ),
          TextSpan(text: face.text),
        ],
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(maxWidth: math.max(1, w - pad * 2));
    quote.paint(canvas, Offset(pad, pad));
    quote.dispose();
    final by = textPainter(
      face.by.toUpperCase(),
      _sys(10 * g, _S.muted, weight: FontWeight.w600, kerning: 1.2 * g),
    );
    by.paint(canvas, Offset(pad, h - pad - by.height));
  }
}

/// A tile's face in its own [w] × [h] box.
void paintFace(
  Canvas canvas,
  BentoEngine engine,
  BentoNote note,
  int index,
  double w,
  double h,
) {
  switch (note.face.kind) {
    case BentoFaceKind.photo:
      _cover(
        canvas,
        BentoPhotos.images[note.face.photo],
        Rect.fromLTWH(0, 0, w, h),
      );
      paintPhotoLabel(canvas, note, w < _M.narrow, w, h);
    case BentoFaceKind.map:
      paintMap(canvas, w, h);
      paintMapCaption(canvas, note.face, h);
    case BentoFaceKind.stat || BentoFaceKind.quote:
      final g = engine.grow(index);
      canvas
        ..save()
        ..scale(1 / g);
      paintTypeFace(canvas, note.face, g, w * g, h * g);
      canvas.restore();
  }
}

// MARK: the sheet

enum _Kind { capsule, text, rule, photo }

class _Item {
  _Item(
    this.kind,
    this.section,
    this.rect, {
    this.text = '',
    this.style,
    this.width,
  });
  final _Kind kind;
  final int section;
  final Rect rect;
  final String text;
  final TextStyle? style;
  final double? width;
}

/// The page's sheet laid out once per note and screen: what goes where, with each block's
/// reveal order. Painters are fetched again from the shared cache when drawn.
class BentoSheet {
  BentoSheet(
    BentoNote note,
    int index,
    int count,
    double width,
    double bottom,
  ) {
    final inner = width - 48;
    var y = 12.0;
    items.add(
      _Item(_Kind.capsule, -1, Rect.fromLTWH(width / 2 - 18, y, 36, 5)),
    );
    y += 5 - 6 + 22;

    double text(
      String s,
      TextStyle style,
      double top,
      int section, {
      double x = 24,
      double? w,
    }) {
      final box = w ?? inner;
      final painter = textPainter(s, style, width: box);
      items.add(
        _Item(
          _Kind.text,
          section,
          Rect.fromLTWH(x, top, box, painter.height),
          text: s,
          style: style,
          width: box,
        ),
      );
      return painter.height;
    }

    final number =
        '${(index + 1).toString().padLeft(2, '0')} / ${count.toString().padLeft(2, '0')}';
    y += text(
      '${note.kicker.toUpperCase()} · $number',
      _sys(10, _S.accent, weight: FontWeight.bold, kerning: 1.6),
      y,
      0,
    );
    y += 10;
    y += text(
      note.title,
      _serif(32, _S.ink, kerning: -.6, lineHeight: 37),
      y,
      0,
    );
    y += 8;
    y += text(note.byline, _sys(13, _S.muted, weight: FontWeight.w500), y, 0);
    y += 22;
    y += text(note.lead, _serif(19, _S.ink, lineHeight: 28), y, 1);
    y += 22;
    final paragraph = _sys(16, _S.ink, lineHeight: 25);
    for (final p in note.body) {
      y += text(p, paragraph, y, 2) + 12;
    }
    y += 22;
    final pullTop = y;
    final pullH = text(
      note.pull,
      _serif(22, _S.ink, italic: true, lineHeight: 29),
      y + 4,
      3,
      x: 40,
      w: inner - 16,
    );
    items.add(_Item(_Kind.rule, 3, Rect.fromLTWH(24, pullTop, 3, pullH + 8)));
    y += pullH + 8 + 22;
    final photoW = (inner - 10) / 2;
    for (var i = 0; i < note.pair.length; i++) {
      items.add(
        _Item(
          _Kind.photo,
          4,
          Rect.fromLTWH(24 + i * (photoW + 10), y, photoW, 180),
          text: note.pair[i],
        ),
      );
    }
    y += 180 + 18;
    y += text(note.outro, paragraph, y, 4) + 12;
    y += 6;
    final end = textPainter(
      'END OF NOTE',
      _sys(11, _S.muted, weight: FontWeight.w600, kerning: 1.4),
    );
    final endW = end.width - 1.4;
    items.add(
      _Item(
        _Kind.text,
        4,
        Rect.fromLTWH(24 + (inner - endW) / 2, y, end.width, end.height),
        text: 'END OF NOTE',
        style: _sys(11, _S.muted, weight: FontWeight.w600, kerning: 1.4),
      ),
    );
    y += end.height;
    height = y + bottom + 40;
  }

  final items = <_Item>[];
  late final double height;

  static final _radius = Radius.circular(_M.overlap);

  void paint(Canvas canvas, double width, double open, bool reduced) {
    _paint.color = rgb(_S.background);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(0, 0, width, height),
        topLeft: _radius,
        topRight: _radius,
      ),
      _paint,
    );
    for (final item in items) {
      var shown = 1.0, rise = 0.0;
      if (item.section >= 0) {
        final from = _M.revealFrom + item.section * _M.revealStep;
        shown = bentoSmooth(from, from + _M.revealSpan, open);
        rise = reduced ? 0 : (1 - shown) * _M.revealRise;
      }
      if (shown <= .001) continue;
      final r = item.rect.shift(Offset(0, rise));
      paintGroup(canvas, r.inflate(4), shown, () {
        switch (item.kind) {
          case _Kind.capsule:
            _paint.color = const Color.fromRGBO(31, 28, 24, .14);
            canvas.drawRRect(
              RRect.fromRectAndRadius(r, const Radius.circular(2.5)),
              _paint,
            );
          case _Kind.rule:
            _paint.color = rgb(_S.accent);
            canvas.drawRect(r, _paint);
          case _Kind.photo:
            final shape = RRect.fromRectAndRadius(r, const Radius.circular(16));
            _paint.color = rgb(_S.photoPaper);
            canvas
              ..save()
              ..clipRRect(shape)
              ..drawRect(r, _paint);
            _cover(canvas, BentoPhotos.images[item.text], r);
            canvas.restore();
          case _Kind.text:
            textPainter(
              item.text,
              item.style!,
              width: item.width,
            ).paint(canvas, r.topLeft);
        }
      });
    }
  }
}

// MARK: the scene

/// Paints one frame: the title block, the tiles and the open page.
class BentoScene {
  BentoScene(this.engine);
  final BentoEngine engine;
  final _sheets = <int, BentoSheet>{};
  double _sheetsFor = -1;

  BentoSheet sheet(int index) {
    final key = engine.width * 1000 + engine.bottom;
    if (key != _sheetsFor) {
      _sheets.clear();
      _sheetsFor = key;
    }
    return _sheets[index] ??= BentoSheet(
      engine.notes[index],
      index,
      engine.notes.length,
      engine.width,
      engine.bottom,
    );
  }

  /// Drops measured sheets (fonts arrived).
  void reset() {
    _sheets.clear();
    _sheetsFor = -1;
  }

  static final _closeX = Path()
    ..moveTo(5, 5)
    ..lineTo(19, 19)
    ..moveTo(19, 5)
    ..lineTo(5, 19);
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);

  void paint(Canvas canvas, {double closePress = 0}) {
    final e = engine;
    _paint.color = rgb(_S.background);
    canvas.drawRect(Rect.fromLTWH(0, 0, e.width, e.height), _paint);
    _title(canvas);
    for (var i = 0; i < e.notes.length && i < e.rects.length; i++) {
      _tile(canvas, i);
    }
    final active = e.active;
    if (active != null) _page(canvas, active, closePress);
  }

  void _title(Canvas canvas) {
    final e = engine;
    final alpha = e.titleAlpha;
    if (alpha <= .001) return;
    paintGroup(canvas, Rect.fromLTWH(0, e.top, e.width, 100), alpha, () {
      final kicker = textPainter(
        'FIELD NOTES · NO. 07',
        _sys(10, _S.accent, weight: FontWeight.bold, kerning: 1.6),
      );
      final title = textPainter(
        'Slow crafts',
        _serif(36, _S.ink, kerning: -.8),
      );
      final season = textPainter(
        'Autumn\n2026',
        _sys(11, _S.muted, weight: FontWeight.w600, lineHeight: 14),
        width: 60,
        align: TextAlign.right,
      );
      final left = kicker.height + 6 + title.height;
      final rowH = math.max(left, season.height + 6);
      final top = e.top + 14;
      final x = _M.margin + 4;
      kicker.paint(canvas, Offset(x, top + rowH - left));
      title.paint(canvas, Offset(x, top + rowH - title.height));
      season.paint(
        canvas,
        Offset(e.width - x - 60, top + rowH - 6 - season.height),
      );
    });
  }

  void _tile(Canvas canvas, int i) {
    final e = engine;
    final (alpha, px, py, scale) = e.tileState(i);
    if (alpha <= .001) return;
    final rect = e.rects[i];
    final note = e.notes[i];
    final press = e.pressScale(i);
    final c = rect.center;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(scale)
      ..translate(px, py)
      ..scale(press)
      ..translate(-rect.width / 2, -rect.height / 2);
    final local = Rect.fromLTWH(0, 0, rect.width, rect.height);
    paintGroup(canvas, local, alpha, () {
      final shape = RRect.fromRectAndRadius(
        local,
        const Radius.circular(_M.tileRadius),
      );
      canvas
        ..save()
        ..clipRRect(shape);
      _paint.color = rgb(_S.paper(note.face));
      canvas.drawRect(local, _paint);
      paintFace(canvas, e, note, i, rect.width, rect.height);
      canvas.restore();
    });
    canvas.restore();
  }

  /// The close button's circle in page coordinates, for hit tests.
  Offset closeCenter(BentoFrame f) => Offset(
    f.rect.left + f.rect.width - 16 - 19,
    f.rect.top + engine.top + 8 + 19,
  );

  void _page(Canvas canvas, int index, double closePress) {
    final e = engine;
    final note = e.notes[index];
    final tile = e.rects[index];
    final width = e.width, height = e.height, headerH = e.headerHeight;
    final o = e.open.value;
    final f = e.frame(index);
    final reduced = e.reduced;
    final give = bentoSmooth(_M.headerGiveFrom, _M.headerGiveTo, o);
    final header = bentoMix(f.rect.height, headerH * f.scale, give);
    final parallax = reduced
        ? 0.0
        : -math.max(0, e.scrollY) * _M.parallax * bentoClamp(o);
    final sheetScale = f.rect.width / width;
    final sheetAlpha = reduced ? 1.0 : bentoSmooth(_M.sheetFrom, _M.sheetTo, o);
    final lifted = reduced
        ? 0.0
        : bentoClamp(math.sin(math.pi * bentoClamp(o)) * .8 + e.pull() * 4);
    final chrome = bentoSmooth(.6, 1, o) * (1 - bentoClamp(e.pull() * 3));
    final shape = RRect.fromRectAndRadius(f.rect, Radius.circular(f.radius));

    if (lifted > .001) {
      _shadow.color = Color.fromRGBO(31, 28, 24, .22 * lifted);
      canvas.drawRRect(shape.shift(const Offset(0, 18)), _shadow);
    }

    paintGroup(canvas, f.rect, reduced ? bentoClamp(o) : 1, () {
      canvas
        ..save()
        ..clipRRect(shape)
        ..translate(f.rect.left, f.rect.top);
      final local = Rect.fromLTWH(0, 0, f.rect.width, f.rect.height);
      _paint.color = rgb(_S.paper(note.face));
      canvas.drawRect(local, _paint);

      // Header.
      final headerBox = Rect.fromLTWH(0, 0, f.rect.width, math.max(0, header));
      canvas
        ..save()
        ..translate(0, parallax)
        ..clipRect(headerBox);
      final fade = 1 - bentoSmooth(0, .3, o);
      switch (note.face.kind) {
        case BentoFaceKind.photo:
          _cover(canvas, BentoPhotos.images[note.face.photo], headerBox);
          paintPhotoLabel(
            canvas,
            note,
            tile.width < _M.narrow,
            headerBox.width,
            headerBox.height,
            fade,
          );
        case BentoFaceKind.map:
          paintMap(canvas, headerBox.width, headerBox.height);
          paintMapCaption(canvas, note.face, headerBox.height, fade);
        case BentoFaceKind.stat || BentoFaceKind.quote:
          final g = e.grow(index);
          final p = math.min(1.0, o);
          final scale = bentoMix(1 / g, f.scale, p);
          final lift = _M.overlap * .8 * give;
          canvas
            ..save()
            ..translate(0, header - tile.height * g * scale - lift)
            ..scale(scale);
          paintTypeFace(canvas, note.face, g, tile.width * g, tile.height * g);
          canvas.restore();
      }
      canvas.restore();

      // Sheet.
      if (sheetAlpha > .001) {
        final sheet = this.sheet(index);
        paintGroup(canvas, local, sheetAlpha, () {
          canvas
            ..save()
            ..translate(0, header - headerH * sheetScale)
            ..scale(sheetScale)
            ..clipRect(Rect.fromLTWH(0, 0, width, height))
            ..translate(0, headerH - _M.overlap - e.scrollY);
          sheet.paint(canvas, width, o, reduced);
          canvas.restore();
        });
      }

      // Close.
      if (chrome > .001) {
        final c = Offset(f.rect.width - 16 - 19, e.top + 8 + 19);
        paintGroup(
          canvas,
          Rect.fromCircle(center: c, radius: 20),
          chrome * (1 - .3 * closePress),
          () {
            paintAbout(canvas, c, () {
              _paint.color = const Color.fromRGBO(250, 247, 241, .88);
              canvas.drawCircle(c, 19, _paint);
              _stroke
                ..color = rgb(_S.ink)
                ..strokeWidth = 2.6
                ..strokeCap = StrokeCap.round;
              canvas
                ..save()
                ..translate(c.dx - 7, c.dy - 7)
                ..scale(14 / 24)
                ..drawPath(_closeX, _stroke)
                ..restore();
              _stroke.strokeCap = StrokeCap.butt;
            }, scale: 1 - .05 * closePress);
          },
        );
      }
      canvas.restore();
    });
  }
}
