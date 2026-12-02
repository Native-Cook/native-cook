import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';
import 'places.dart';

typedef _M = MoodCardShuffleMetrics;

const _stage = 0x2a2820;
const _ink = 0x11110d;

/// Avenir Next, as the RN version sets it: demi bold (600) and medium (500). Its line box is
/// UIFont's `lineHeight`, 41 pt at 30 pt.
TextStyle moodCardShuffleType(
  double size,
  Color color, {
  bool demi = false,
  double kerning = 0,
  bool kern = true,
  List<Shadow>? shadows,
}) => TextStyle(
  fontFamily: demi ? 'AvenirNext-DemiBold' : 'AvenirNext-Medium',
  fontFamilyFallback: const ['Avenir Next'],
  fontWeight: demi ? FontWeight.w600 : FontWeight.w500,
  fontSize: size,
  color: color,
  letterSpacing: kerning,
  height: 41 / 30,
  leadingDistribution: TextLeadingDistribution.even,
  shadows: shadows,
  fontFeatures: kern
      ? null
      : const [ui.FontFeature.disable('kern'), ui.FontFeature.disable('liga')],
);

/// Where everything of the screen sits (`controls` in Swift: a VStack over the canvas).
class MoodCardShuffleLayout {
  MoodCardShuffleLayout(this.size, this.top, this.bottom, this.labels) {
    final w = size.width, h = size.height;
    lineHeight21 = 21 * 41 / 30;
    lineHeight13 = 13 * 41 / 30;
    rowHeight = math.max(44, lineHeight21 + 2 + lineHeight13);
    sheetTop = h - (20 + 44 + 20 + rowHeight + math.max(bottom, 16) + 14);
    titleTop = top + 30;
    final deckTop = titleTop + 72;
    final searchTop = sheetTop - 24 - 44;
    deck = Rect.fromLTRB(0, deckTop, w, math.max(searchTop, deckTop + 280));
    final searchText = textPainter('Search places…', _searchStyle);
    final pillW = 20 + 15 + 8 + searchText.width + 20;
    search = Rect.fromLTWH((w - pillW) / 2, searchTop, pillW, 44);
    chipsTop = sheetTop + 20;
    var x = 20.0;
    for (final label in labels) {
      final cw = textPainter(label, chipStyle(false)).width + 42;
      chipX.add(x);
      chipW.add(cw);
      x += cw + 8;
    }
    chipContent = x - 8 + 20;
    rowTop = chipsTop + 44 + 20;
    row = Rect.fromLTWH(20, rowTop, w - 40, rowHeight);
  }

  final Size size;
  final double top, bottom;
  final List<String> labels;
  late final double lineHeight21, lineHeight13, rowHeight;
  late final double sheetTop, titleTop, chipsTop, rowTop;
  late final Rect deck, search, row;
  final chipX = <double>[], chipW = <double>[];
  late final double chipContent;

  Rect get chipsRow => Rect.fromLTWH(0, chipsTop, size.width, 44);
  Offset get shuffleCentre =>
      Offset(size.width - 20 - 22, rowTop + rowHeight / 2);

  static final _searchStyle = moodCardShuffleType(15, rgb(0xffffff, .92));
  static final _chipOff = moodCardShuffleType(15, rgb(_ink));
  static final _chipOn = moodCardShuffleType(15, rgb(0xffffff));
  static TextStyle chipStyle(bool on) => on ? _chipOn : _chipOff;
  static final titleStyle = moodCardShuffleType(
    30,
    rgb(0xffffff),
    kerning: -.4,
    shadows: [
      Shadow(color: rgb(0, .18), offset: const Offset(0, 1), blurRadius: 4.33),
    ],
  );
  static final goStyle = moodCardShuffleType(
    21,
    rgb(_ink),
    demi: true,
    kerning: -.3,
  );
  static final goSubStyle = moodCardShuffleType(13, rgb(_ink, .55));
  static TextStyle get searchStyle => _searchStyle;
}

/// SF Symbols drawn as paths in their point box (`magnifyingglass`, `shuffle`, the bookmark).
abstract final class MoodCardShuffleIcons {
  static final magnifier = Path()
    ..addOval(Rect.fromCircle(center: const Offset(6.4, 6.4), radius: 4.9))
    ..moveTo(10, 10)
    ..lineTo(13.4, 13.4);

  static final shuffle = Path()
    ..moveTo(1.5, 4.4)
    ..lineTo(4.2, 4.4)
    ..cubicTo(7.2, 4.4, 8.4, 11.6, 11.4, 11.6)
    ..lineTo(14, 11.6)
    ..moveTo(1.5, 11.6)
    ..lineTo(4.2, 11.6)
    ..cubicTo(7.2, 11.6, 8.4, 4.4, 11.4, 4.4)
    ..lineTo(14, 4.4)
    ..moveTo(12, 2.4)
    ..lineTo(14.2, 4.4)
    ..lineTo(12, 6.4)
    ..moveTo(12, 9.6)
    ..lineTo(14.2, 11.6)
    ..lineTo(12, 13.6);

  /// The bookmark glyph, 9 × 12, centred on (0, 0).
  static final bookmark = Path()
    ..moveTo(-4.5, -6)
    ..lineTo(4.5, -6)
    ..lineTo(4.5, 6)
    ..lineTo(0, 2.6)
    ..lineTo(-4.5, 6)
    ..close();
}

/// The two pictures of each place's card, recorded once per card size: the face (warm grey, the
/// photo cover-fit) and its words (shade, "Curated" chip, region, name, blurb).
class MoodCardShuffleFaces {
  MoodCardShuffleFaces(this.moods, this.w, this.h, this.withPhotos)
    : _base = List.generate(moods.length, (_) => List.filled(_M.count, null)),
      _words = List.generate(moods.length, (_) => List.filled(_M.count, null));

  final List<MoodCardShuffleMood> moods;
  final double w, h;
  final bool withPhotos;
  final List<List<ui.Picture?>> _base, _words;

  static final _blurb = moodCardShuffleType(12.5, rgb(0xffffff, .78));
  static final _name = moodCardShuffleType(21, rgb(0xffffff), demi: true);
  static final _region = moodCardShuffleType(
    9.5,
    rgb(0xffffff, .72),
    demi: true,
    kerning: _M.regionTracking,
    kern: false,
  );
  static final _chip = moodCardShuffleType(11, rgb(0x141410), demi: true);

  Rect get rect => Rect.fromLTWH(-w / 2, -h / 2, w, h);

  ui.Picture base(int mood, int place) =>
      _base[mood][place] ??= _recordBase(moods[mood].places[place]);
  ui.Picture words(int mood, int place) =>
      _words[mood][place] ??= _recordWords(moods[mood].places[place]);

  ui.Picture _recordBase(MoodCardShufflePlace place) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, -h / 2), Offset(0, h / 2), [
          rgb(0x5a5848),
          rgb(0x34332a),
        ]),
    );
    final photo = MoodCardShuffleResources.photos[place.photo];
    if (photo != null) {
      final iw = photo.image.width.toDouble(),
          ih = photo.image.height.toDouble();
      final k = math.max(w / iw, h / ih);
      canvas.drawImageRect(
        photo.image,
        Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromCenter(center: Offset.zero, width: iw * k, height: ih * k),
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    return recorder.endRecording();
  }

  /// A string's width as the RN version measures the blurb lines: the ink box rounded out and
  /// padded (about the advance plus 1.5 pt).
  static double _measure(String text) {
    if (text.isEmpty) return 0;
    final p = TextPainter(
      text: TextSpan(text: text, style: _blurb),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final width = p.width + 1.5;
    p.dispose();
    return width;
  }

  /// Breaks [text] into at most two lines of [width] pt, the second ending in "…" if it overflows.
  static List<String> wrapTwo(String text, double width) {
    final lines = <String>[];
    var line = '';
    for (final word in text.split(' ')) {
      final next = line.isEmpty ? word : '$line $word';
      if (_measure(next) <= width || line.isEmpty) {
        line = next;
        continue;
      }
      if (lines.length == 1) {
        var cut = '$line…';
        while (cut.length > 1 && _measure(cut) > width) {
          var trimmed = cut.substring(0, cut.length - 2);
          while (trimmed.endsWith(' ')) {
            trimmed = trimmed.substring(0, trimmed.length - 1);
          }
          cut = '$trimmed…';
        }
        lines.add(cut);
        return lines;
      }
      lines.add(line);
      line = word;
    }
    if (line.isNotEmpty) lines.add(line);
    return lines.length > 2 ? lines.sublist(0, 2) : lines;
  }

  static void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double baseline,
  ) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    paintBaseline(canvas, p, x, baseline);
    p.dispose();
  }

  ui.Picture _recordWords(MoodCardShufflePlace place) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const shade = 0x080805;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -h / 2),
          Offset(0, h / 2),
          [rgb(shade, 0), rgb(shade, 0), rgb(shade, .2), rgb(shade, .8)],
          const [0, .32, .55, 1],
        ),
    );
    final left = -w / 2 + 16, top = -h / 2 + 14;
    final chipText = TextPainter(
      text: TextSpan(text: 'Curated', style: _chip),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final chipWidth = chipText.width + 1.5 + 20;
    chipText.dispose();
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left - 2, top, chipWidth, 22),
        const Radius.circular(11),
      ),
      Paint()..color = rgb(0xffffff, .94),
    );
    _text(canvas, 'Curated', _chip, left + 8, top + 15);
    final lines = w > 0 ? wrapTwo(place.blurb, w - 32) : const <String>[];
    final bottom = h / 2 - 17;
    for (var i = 0; i < lines.length; i++) {
      _text(
        canvas,
        lines[i],
        _blurb,
        left,
        bottom - (lines.length - 1 - i) * 17,
      );
    }
    final nameY = bottom - math.max(0, lines.length - 1) * 17 - 22;
    _text(canvas, place.name, _name, left, nameY);
    _text(canvas, place.region.toUpperCase(), _region, left, nameY - 24);
    return recorder.endRecording();
  }

  void dispose() {
    for (final list in [..._base, ..._words]) {
      for (final p in list) {
        p?.dispose();
      }
    }
  }
}

/// The backdrop and the deck: every card through its own perspective matrix.
class MoodCardShuffleDeckPainter extends CustomPainter {
  MoodCardShuffleDeckPainter({
    required this.engine,
    required this.faces,
    required this.dpr,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final MoodCardShuffleEngine Function() engine;
  final MoodCardShuffleFaces? Function() faces;
  final double dpr;

  static ui.Image? _shadow;
  static (double, double, double)? _shadowKey;

  static final _paint = Paint();
  static final _layer = Paint();
  static final _veil = <double, Shader>{};

  /// The cards' shadow: a blurred rounded rect, `shadowBlur` × 3 pt of room around it.
  static ui.Image _shadowFor(double w, double h, double dpr) {
    final key = (w, h, dpr);
    final cached = _shadow;
    if (cached != null && _shadowKey == key) return cached;
    cached?.dispose();
    const pad = _M.shadowBlur * 3;
    final bw = w - 20, bh = h - 6;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(pad, pad, bw, bh),
        const Radius.circular(_M.cardRadius),
      ),
      Paint()
        ..color = rgb(0)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _M.shadowBlur),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      ((bw + pad * 2) * dpr).ceil(),
      ((bh + pad * 2) * dpr).ceil(),
    );
    picture.dispose();
    _shadowKey = key;
    return _shadow = image;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = engine();
    final full = Offset.zero & size;
    canvas.drawRect(full, _paint..color = rgb(_stage));
    final photos = MoodCardShuffleResources.photos;
    for (var i = 0; i < e.backdrops; i++) {
      final photo = photos[e.backdropPhoto[i]];
      final alpha = e.backdropAlpha[i];
      if (photo == null || alpha <= .002) continue;
      final image = photo.blur;
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final k = math.max(size.width / iw, size.height / ih);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromCenter(center: full.center, width: iw * k, height: ih * k),
        _paint
          ..color = rgb(0xffffff, MoodCardShuffleMath.clamp01(alpha))
          ..filterQuality = FilterQuality.high,
      );
    }
    _paint.filterQuality = FilterQuality.none;
    const veil = 0x12110c;
    canvas.drawRect(
      full,
      _paint
        ..color = rgb(0xffffff)
        ..shader = _veil[size.height] ??= ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [rgb(veil, .46), rgb(veil, .1), rgb(veil, .4)],
          const [0, .45, 1],
        ),
    );
    _paint.shader = null;

    final f = faces();
    if (f == null) return;
    final shadow = _shadowFor(f.w, f.h, dpr);
    for (final item in e.items) {
      if (!item.on) continue;
      canvas.save();
      canvas.transform(item.matrix);
      _card(canvas, item, f, shadow);
      canvas.restore();
    }
  }

  void _card(
    Canvas canvas,
    MoodCardShuffleItem item,
    MoodCardShuffleFaces f,
    ui.Image shadow,
  ) {
    final p = item.pose;
    final w = f.w, h = f.h;
    final rect = f.rect;
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_M.cardRadius),
    );
    final layered = item.alpha < .996;
    if (layered) {
      // The RN layer that fades the card ends 40 pt around it.
      final bounds = rect.inflate(40);
      canvas.clipRect(bounds);
      canvas.saveLayer(bounds, _layer..color = rgb(0xffffff, item.alpha));
    }
    if (item.shadow) {
      const pad = _M.shadowBlur * 3;
      canvas.drawImageRect(
        shadow,
        Rect.fromLTWH(0, 0, shadow.width.toDouble(), shadow.height.toDouble()),
        Rect.fromLTWH(
          -w / 2 + 10 - pad,
          -h / 2 + _M.shadowDrop - pad,
          w - 20 + pad * 2,
          h - 6 + pad * 2,
        ),
        _paint
          ..color = rgb(0, _M.shadowAlpha * (1 - p.dim * .6))
          ..filterQuality = FilterQuality.low,
      );
    }
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawPicture(f.base(item.mood, item.place));
    if (p.text > .01) {
      final t = p.text;
      final fading = t < .996;
      if (fading) canvas.saveLayer(rect, _layer..color = rgb(0xffffff, t));
      canvas.drawPicture(f.words(item.mood, item.place));
      _bookmark(canvas, w, h, item);
      if (fading) canvas.restore();
    }
    if (p.dim > .004) {
      canvas.drawRect(rect, _paint..color = rgb(0x0a0a08, math.min(1, p.dim)));
    }
    canvas.restore();
    // A hairline of light along the rim.
    canvas.drawRRect(
      shape,
      _paint
        ..color = rgb(0xffffff, .14 * math.max(0, 1 - p.dim))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    _paint.style = PaintingStyle.fill;
    if (layered) canvas.restore();
  }

  static void _bookmark(
    Canvas canvas,
    double w,
    double h,
    MoodCardShuffleItem item,
  ) {
    final top = -h / 2 + 14;
    canvas.save();
    canvas.translate(w / 2 - 14 - 15, top + 11 + 4);
    canvas.scale(item.pop);
    const ink = 0x141410;
    canvas.drawCircle(
      Offset.zero,
      15,
      _paint..color = item.saved ? rgb(0xffffff) : rgb(ink, .32),
    );
    if (item.saved) {
      canvas.drawPath(MoodCardShuffleIcons.bookmark, _paint..color = rgb(ink));
    } else {
      _paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xffffff, .4);
      canvas.drawCircle(Offset.zero, 14.5, _paint);
      _paint
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(0xffffff);
      canvas.drawPath(MoodCardShuffleIcons.bookmark, _paint);
      _paint
        ..style = PaintingStyle.fill
        ..strokeJoin = StrokeJoin.miter;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(MoodCardShuffleDeckPainter old) => true;
}

/// The title, the search pill and the white sheet with the mood chips and "Go Unexpected".
class MoodCardShuffleControlsPainter extends CustomPainter {
  MoodCardShuffleControlsPainter({
    required this.engine,
    required this.layout,
    required this.title,
    required this.labels,
    required this.pressedChip,
    required this.pressedGo,
    required this.dpr,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final MoodCardShuffleEngine Function() engine;
  final MoodCardShuffleLayout Function() layout;
  final List<String> title;
  final List<String> labels;
  final int Function() pressedChip;
  final bool Function() pressedGo;
  final double dpr;

  static final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final e = engine();
    final l = layout();
    final w = size.width;

    // The title: lines 36 pt apart, each 41 pt line box raised 5 pt (RN caps it at 36 pt).
    for (var i = 0; i < title.length; i++) {
      final p = textPainter(title[i], MoodCardShuffleLayout.titleStyle);
      final dy = (36 - p.height) / 2;
      p.paint(
        canvas,
        Offset((w - p.width) / 2, l.titleTop + i * 36 + dy + math.min(0, dy)),
      );
    }

    // The frosted search pill.
    final pill = RRect.fromRectAndRadius(l.search, const Radius.circular(22));
    canvas.drawRRect(pill, _paint..color = rgb(0xffffff, .14));
    final hair = 1 / math.max(1, dpr);
    canvas.drawRRect(
      pill.deflate(hair / 2),
      _paint
        ..color = rgb(0xffffff, .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = hair,
    );
    _symbol(
      canvas,
      MoodCardShuffleIcons.magnifier,
      // SymbolView's padding: the glyph fills about 80 % of its 15 pt square.
      Offset(l.search.left + 20 + 1.5, l.search.top + 14.5 + 1.5),
      .8,
      rgb(0xffffff, .92),
      2,
    );
    final searchText = textPainter(
      'Search places…',
      MoodCardShuffleLayout.searchStyle,
    );
    searchText.paint(
      canvas,
      Offset(l.search.left + 43, l.search.top + (44 - searchText.height) / 2),
    );

    // The sheet, its shadow cast upwards.
    final sheet = RSuperellipse.fromLTRBAndCorners(
      0,
      l.sheetTop,
      w,
      size.height + 40,
      topLeft: const Radius.circular(30),
      topRight: const Radius.circular(30),
    );
    canvas.drawRSuperellipse(
      sheet.shift(const Offset(0, -8)),
      _paint
        ..color = rgb(0, .12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5),
    );
    _paint.maskFilter = null;
    canvas.drawRSuperellipse(sheet, _paint..color = rgb(0xffffff));

    // The chips row, scrolled.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, l.chipsTop - 4, w, 52));
    canvas.translate(-e.chipScroll, l.chipsTop);
    final (px, pw) = e.pill;
    if (pw > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(px, 0, pw, 44),
          const Radius.circular(22),
        ),
        _paint..color = rgb(_ink),
      );
    }
    for (var i = 0; i < labels.length && i < l.chipX.length; i++) {
      final on = i == e.chosen;
      final r = Rect.fromLTWH(l.chipX[i], 0, l.chipW[i], 44);
      canvas.save();
      if (pressedChip() == i) {
        canvas.translate(r.center.dx, r.center.dy);
        canvas.scale(.97);
        canvas.translate(-r.center.dx, -r.center.dy);
      }
      if (!on) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r.deflate(.5), const Radius.circular(21.5)),
          _paint
            ..color = rgb(_ink, .12)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        _paint.style = PaintingStyle.fill;
      }
      final t = textPainter(labels[i], MoodCardShuffleLayout.chipStyle(on));
      t.paint(canvas, Offset(r.center.dx - t.width / 2, (44 - t.height) / 2));
      canvas.restore();
    }
    canvas.restore();

    // "Go Unexpected" and the round shuffle button.
    canvas.save();
    if (pressedGo()) {
      final c = l.row.center;
      canvas.translate(c.dx, c.dy);
      canvas.scale(.97);
      canvas.translate(-c.dx, -c.dy);
    }
    textPainter('Go Unexpected', MoodCardShuffleLayout.goStyle).paint(
      canvas,
      Offset(
        20,
        l.rowTop + (l.rowHeight - l.lineHeight21 - 2 - l.lineHeight13) / 2,
      ),
    );
    textPainter(
      'Let the deck pick a mood for you',
      MoodCardShuffleLayout.goSubStyle,
    ).paint(
      canvas,
      Offset(
        20,
        l.rowTop +
            (l.rowHeight - l.lineHeight21 - 2 - l.lineHeight13) / 2 +
            l.lineHeight21 +
            2,
      ),
    );
    final c = l.shuffleCentre;
    canvas.drawCircle(c, 22, _paint..color = rgb(_ink));
    _symbol(
      canvas,
      MoodCardShuffleIcons.shuffle,
      c - const Offset(8 - 1.6, 8 - 1.6),
      .8,
      rgb(0xffffff),
      2,
    );
    canvas.restore();
  }

  static void _symbol(
    Canvas canvas,
    Path path,
    Offset at,
    double scale,
    Color color,
    double width,
  ) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(scale);
    canvas.drawPath(
      path,
      _paint
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    _paint
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    canvas.restore();
  }

  @override
  bool shouldRepaint(MoodCardShuffleControlsPainter old) => true;
}
