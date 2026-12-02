import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ChalkboardSearchMotion;

/// The chalk and slate shaders, loaded once.
abstract final class ChalkboardSearchResources {
  static ui.FragmentProgram? chalk, slate;
  static Future<void>? _loading;
  static bool get ready => chalk != null && slate != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    chalk = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/chalkboard_search/chalk.frag',
    );
    slate = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/chalkboard_search/slate.frag',
    );
  }
}

/// Swift's `ChalkboardSearchGeo`: the board, the slate and the lines on it.
class ChalkGeo {
  ChalkGeo(this.w, this.h, this.insetTop, this.insetBottom)
    : boardY = insetTop + 4,
      boardW = w - 24,
      boardH = math.max(400.0, math.min(520.0, (h * .58).roundToDouble())) {
    slateX = boardX + frame;
    slateY = boardY + frame;
    slateW = boardW - frame * 2;
    slateH = boardH - frame * 2 - 10;
    qx = slateX + 52;
    qy = slateY + 146;
    sx = slateX + 36;
    sy = [slateY + 212, slateY + 256, slateY + 300];
  }

  static const frame = 14.0;
  final double w, h, insetTop, insetBottom;
  final double boardX = 12, boardY, boardW, boardH;
  late final double slateX, slateY, slateW, slateH, qx, qy, sx;
  late final List<double> sy;
  bool get doodle => boardH >= 470;
  double get canvasH => boardY + boardH + 24;

  bool same(ChalkGeo? o) =>
      o != null &&
      o.w == w &&
      o.h == h &&
      o.insetTop == insetTop &&
      o.insetBottom == insetBottom;
}

/// The Chalkboard SE face at one size, set glyph by glyph like Core Text's outlines (no kerning).
class ChalkFont {
  const ChalkFont(this.size, {this.bold = false});
  final double size;
  final bool bold;

  static const cafe = ChalkFont(16);
  static const title = ChalkFont(32, bold: true);
  static const small = ChalkFont(14);
  static const query = ChalkFont(30);
  static const sug = ChalkFont(21);
  static const ph = ChalkFont(22);

  TextStyle style({Paint? foreground, Color? color}) => TextStyle(
    fontFamily: 'Chalkboard SE',
    fontFamilyFallback: const [
      'Chalkboard',
      'Noteworthy',
      'Comic Sans MS',
      'casual',
    ],
    fontSize: size,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
    foreground: foreground,
    color: foreground == null ? color : null,
    fontFeatures: const [
      ui.FontFeature.disable('kern'),
      ui.FontFeature.disable('liga'),
    ],
  );
}

/// A line of chalk: each glyph's edges (for the pen and the dust), nudge and tilt.
class ChalkLine {
  ChalkLine(
    this.text,
    this.font,
    this.x,
    this.baseline,
    double seed,
    ChalkType type,
  ) {
    var pen = x;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final w = type.advance(ch, font);
      lefts.add(pen);
      rights.add(pen + w);
      spaces.add(ch == ' ');
      dy.add((_M.hash(seed * 13 + i * 7.1) - .5) * 2.4);
      rot.add((_M.hash(seed * 7 + i * 3.3) - .5) * 6 * math.pi / 180);
      pen += w * 1.02;
    }
    end = pen;
  }

  final String text;
  final ChalkFont font;
  final double x, baseline;
  final lefts = <double>[],
      rights = <double>[],
      dy = <double>[],
      rot = <double>[];
  final spaces = <bool>[];
  late final double end;

  /// A menu line's bullet, filled with the line's chalk.
  Offset? bullet;
}

/// The chalk inks (one `FragmentShader` per seed, fill and rough edge) and every glyph painter,
/// owned here and rebuilt when fonts change.
class ChalkType {
  ChalkType();

  final _inks = <(double, double, bool), Paint>{};
  final _shaders = <ui.FragmentShader>[];
  final _glyphs = <(String, ChalkFont, Object), TextPainter>{};
  final _styles = <(ChalkFont, Object), TextStyle>{};
  static final _haze = rgb(0xEEF0E8, .07);
  final _dot = Paint();

  /// The chalk paint for [seed] at [alpha] (a fill, or the 0.9 pt rough stroke).
  Paint ink(double seed, double alpha, {bool stroke = false}) =>
      _inks.putIfAbsent((seed, alpha, stroke), () {
        final shader = ChalkboardSearchResources.chalk!.fragmentShader()
          ..setFloat(0, seed);
        _shaders.add(shader);
        final p = Paint()
          ..shader = shader
          ..color = Color.fromRGBO(255, 255, 255, alpha);
        if (stroke) {
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = .9;
        }
        return p;
      });

  TextPainter glyph(String ch, ChalkFont font, Object ink) =>
      _glyphs.putIfAbsent((ch, font, ink), () {
        final style = _styles.putIfAbsent(
          (font, ink),
          () => ink is Paint
              ? font.style(foreground: ink)
              : font.style(color: ink as Color),
        );
        return TextPainter(
          text: TextSpan(text: ch, style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
      });

  double advance(String ch, ChalkFont font) {
    final w = glyph(ch, font, _haze).width;
    return w > 0 ? w : font.size * .5;
  }

  /// Every glyph of [line] painted with [ink] (a chalk `Paint` or a plain colour), nudged and tilted.
  void paintLine(
    Canvas canvas,
    ChalkLine line,
    Object ink, {
    Offset shift = Offset.zero,
  }) {
    for (var i = 0; i < line.text.length; i++) {
      if (line.spaces[i]) continue;
      final p = glyph(line.text[i], line.font, ink);
      final ascent = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final cx = (line.lefts[i] + line.rights[i]) / 2 + shift.dx,
          by = line.baseline + line.dy[i] + shift.dy;
      canvas
        ..save()
        ..translate(cx, by)
        ..rotate(line.rot[i])
        ..translate(-cx, -by);
      p.paint(canvas, Offset(line.lefts[i] + shift.dx, by - ascent));
      canvas.restore();
    }
    final b = line.bullet;
    if (b != null)
      canvas.drawCircle(
        b + shift,
        2.6,
        ink is Paint ? ink : (_dot..color = ink as Color),
      );
  }

  /// Swift's `drawChalk` without the haze: the chalk and a rough second pass along the edge.
  void drawChalk(
    Canvas canvas,
    ChalkLine line,
    double seed, {
    double alpha = 1,
  }) {
    paintLine(canvas, line, ink(seed, alpha));
    paintLine(
      canvas,
      line,
      ink(seed + 5, .45 * alpha, stroke: true),
      shift: const Offset(.6, .5),
    );
  }

  /// The soft haze under chalk, for several lines in one blurred layer.
  void drawHaze(Canvas canvas, ChalkLine line, {double alpha = 1}) =>
      paintLine(canvas, line, alpha == 1 ? _haze : rgb(0xEEF0E8, .07 * alpha));

  void dispose() {
    for (final p in _glyphs.values) {
      p.dispose();
    }
    for (final s in _shaders) {
      s.dispose();
    }
    _glyphs.clear();
    _inks.clear();
    _shaders.clear();
    _styles.clear();
  }
}

final _blur3 = ui.ImageFilter.blur(
  sigmaX: 3,
  sigmaY: 3,
  tileMode: TileMode.decal,
);
final _hazeLayer = Paint()..imageFilter = _blur3;

/// One blurred layer for the haze of [lines] (Swift: `drawHaze`, blur radius 3).
void drawHazes(
  Canvas canvas,
  ChalkType type,
  Rect bounds,
  Iterable<ChalkLine> lines, {
  double alpha = 1,
}) {
  canvas.saveLayer(bounds, _hazeLayer);
  for (final l in lines) {
    type.drawHaze(canvas, l, alpha: alpha);
  }
  canvas.restore();
}

/// A hand-drawn chalk stroke (underline, icons, the doodle): two passes.
void chalkStroke(
  Canvas canvas,
  ChalkType type,
  Path path,
  double width,
  double seed,
) {
  for (var k = 0; k < 2; k++) {
    final ink = type.ink(seed + k * 9, k == 0 ? .85 : .5);
    final p = Paint()
      ..shader = ink.shader
      ..color = ink.color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width * (k == 0 ? 1 : .6);
    canvas
      ..save()
      ..translate(k * .7, k * -.5)
      ..drawPath(path, p)
      ..restore();
  }
}

ui.Gradient _linear(
  Offset a,
  Offset b,
  List<int> colors, [
  List<double>? stops,
]) => ui.Gradient.linear(
  a,
  b,
  [for (final c in colors) rgb(c)],
  stops ??
      [
        for (var i = 0; i < colors.length; i++)
          i / math.max(1, colors.length - 1),
      ],
);

/// The board, the ledge, the chalk that never changes and the café details under it: recorded once
/// per size and font set.
ui.Picture recordBoard(ChalkGeo g, ChalkType type) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final outer = RRect.fromRectAndRadius(
    Rect.fromLTWH(g.boardX, g.boardY, g.boardW, g.boardH),
    const Radius.circular(10),
  );
  c.drawRRect(
    outer.shift(const Offset(0, 14)),
    Paint()
      ..color = rgb(0x000000, .45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
  );
  c.drawRRect(
    outer,
    Paint()
      ..shader = _linear(
        Offset(g.boardX, 0),
        Offset(g.boardX + g.boardW, g.boardH),
        [0x7A4C2A, 0xA8723F, 0x8A5A33, 0x5E3A1F],
        [0, .3, .7, 1],
      ),
  );
  final grain = Path();
  for (var i = 0; i < 40; i++) {
    final d = i.toDouble();
    final y = g.boardY + _M.hash(d * 2.7) * g.boardH;
    grain
      ..moveTo(g.boardX, y)
      ..cubicTo(
        g.boardX + g.boardW * .3,
        y + (_M.hash(d + 3) - .5) * 8,
        g.boardX + g.boardW * .7,
        y + (_M.hash(d + 5) - .5) * 8,
        g.boardX + g.boardW,
        y,
      );
  }
  c
    ..save()
    ..clipRRect(outer)
    ..drawPath(
      grain,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = rgb(0x2F1B0C, .18),
    )
    ..restore();
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(g.boardX + 1, g.boardY + 1, g.boardW - 2, 1.2),
      const Radius.circular(1),
    ),
    Paint()..color = rgb(0xFFE2B8, .35),
  );

  // Slate, inset into the frame, with a dark inner edge.
  final slate = Rect.fromLTWH(g.slateX, g.slateY, g.slateW, g.slateH);
  final slateShader = ChalkboardSearchResources.slate!.fragmentShader()
    ..setFloat(0, g.slateX)
    ..setFloat(1, g.slateY)
    ..setFloat(2, g.slateW)
    ..setFloat(3, g.slateH);
  c
    ..save()
    ..clipRRect(RRect.fromRectAndRadius(slate, const Radius.circular(4)))
    ..drawRect(slate, Paint()..shader = slateShader)
    ..restore();
  c
    ..save()
    ..clipRect(slate)
    ..saveLayer(slate.inflate(10), _hazeLayer)
    ..drawRect(
      slate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = rgb(0x000000, .55),
    )
    ..restore()
    ..restore();

  // Ledge with a stick of chalk.
  final ly = g.slateY + g.slateH;
  c.drawRect(
    Rect.fromLTWH(g.slateX - 4, ly, g.slateW + 8, 12),
    Paint()
      ..shader = _linear(Offset(0, ly), Offset(0, ly + 12), [
        0x5A3519,
        0xB37B45,
        0x6B4325,
      ]),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(g.slateX + g.slateW * .66, ly - 3, 34, 6),
      const Radius.circular(3),
    ),
    Paint()
      ..shader = _linear(Offset(0, ly - 3), Offset(0, ly + 3), [
        0xFBFAF4,
        0xE2E0D6,
        0xBDBAB0,
      ]),
  );

  // Chalk copy.
  final cafe = ChalkLine(
    'Corner Café',
    ChalkFont.cafe,
    g.slateX + 24,
    g.slateY + 38,
    2,
    type,
  );
  final title = ChalkLine(
    "What's cooking?",
    ChalkFont.title,
    g.slateX + 24,
    g.slateY + 84,
    4,
    type,
  );
  final today = ChalkLine(
    'Today: rhubarb crumble · \$6',
    ChalkFont.small,
    g.slateX + 24,
    g.slateY + g.slateH - 22,
    6,
    type,
  );
  drawHazes(c, type, slate, [cafe], alpha: .85);
  type.drawChalk(c, cafe, 3, alpha: .85);
  drawHazes(c, type, slate, [title]);
  type.drawChalk(c, title, 5);

  final mx = g.slateX + 34, my = g.qy - 10;
  final glass = Path()
    ..addOval(Rect.fromCircle(center: Offset(mx, my), radius: 8.5))
    ..moveTo(mx + 6.2, my + 6.2)
    ..lineTo(mx + 13, my + 13);
  chalkStroke(c, type, glass, 2.4, 11);
  final under = Path()
    ..moveTo(g.slateX + 22, g.qy + 14)
    ..cubicTo(
      g.slateX + g.slateW * .35,
      g.qy + 12,
      g.slateX + g.slateW * .65,
      g.qy + 17,
      g.slateX + g.slateW - 22,
      g.qy + 13,
    );
  chalkStroke(c, type, under, 1.6, 13);

  drawHazes(c, type, slate, [today], alpha: .7);
  type.drawChalk(c, today, 7, alpha: .7);

  if (g.doodle) {
    // A cup of coffee with steam, bottom right.
    final dx = g.slateX + g.slateW - 76, dy = g.slateY + g.slateH - 82;
    final cup = Path()
      ..moveTo(dx, dy)
      ..lineTo(dx + 4, dy + 30)
      ..cubicTo(dx + 6, dy + 36, dx + 30, dy + 36, dx + 32, dy + 30)
      ..lineTo(dx + 36, dy)
      ..close()
      ..moveTo(dx + 35, dy + 7)
      ..cubicTo(dx + 48, dy + 6, dx + 48, dy + 22, dx + 33, dy + 22)
      ..moveTo(dx - 8, dy + 40)
      ..cubicTo(dx + 8, dy + 44, dx + 30, dy + 44, dx + 46, dy + 40);
    for (var k = 0; k < 3; k++) {
      final x = dx + 9 + k * 9;
      cup
        ..moveTo(x, dy - 6)
        ..cubicTo(x - 5, dy - 12, x + 5, dy - 18, x, dy - 26);
    }
    chalkStroke(c, type, cup, 2, 17);
  }
  _cafeInfo(c, g);
  return recorder.endRecording();
}

/// The café details below the board; the specials row shows when the screen is tall enough.
void _cafeInfo(Canvas c, ChalkGeo g) {
  final top = g.boardY + g.boardH + 28;
  final showSpecials = top + 98 + 116 <= g.h - g.insetBottom - 8;
  const x = 24.0;
  final right = g.w - 24;
  final open = textPainter(
    'Open today · 7:00 – 18:00',
    typeStyle(
      17,
      rgb(0x33261B),
      weight: FontWeight.w600,
      lineHeight: 20.3,
      kerning: -.43,
    ),
  );
  open.paint(c, Offset(x, top));
  final base =
      top + open.computeDistanceToActualBaseline(TextBaseline.alphabetic);
  final km = textPainter(
    '0.4 km',
    typeStyle(
      13,
      rgb(0x7A6A58),
      weight: FontWeight.w500,
      lineHeight: 15.5,
      kerning: -.08,
      tabular: true,
    ),
  );
  paintBaseline(c, km, right, base, anchor: 1);
  final address = textPainter(
    '14 Alder Lane, by the canal',
    typeStyle(14, rgb(0x7A6A58), lineHeight: 16.7, kerning: -.15),
  );
  address.paint(c, Offset(x, top + 28.3));

  var cx = x;
  final chipsY = top + 28.3 + 16.7 + 16;
  const names = ['Pastry', 'Coffee', 'Brunch', 'Tea'];
  for (var i = 0; i < 4; i++) {
    final label = textPainter(
      names[i],
      typeStyle(
        13,
        rgb(i == 0 ? 0xEEF0E8 : 0x4A3A2A),
        weight: FontWeight.w600,
        lineHeight: 15.5,
        kerning: -.08,
      ),
    );
    final r = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx, chipsY, label.width + 32, 32),
      const Radius.circular(16),
    );
    c.drawRRect(r, Paint()..color = rgb(i == 0 ? 0x2C3A32 : 0xE2D6C2));
    c.drawRRect(
      r.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset(0, chipsY),
          Offset(0, chipsY + 32 * .15),
          [rgb(0xFFFFFF, .6), rgb(0xFFFFFF, 0)],
        ),
    );
    label.paint(c, Offset(cx + 16, chipsY + 16 - label.height / 2));
    cx += label.width + 32 + 8;
  }

  if (showSpecials) {
    final headY = chipsY + 32 + 8 + 16;
    textPainter(
      'AT THE COUNTER NOW',
      typeStyle(
        11,
        rgb(0x7A6A58),
        weight: FontWeight.w700,
        lineHeight: 13.1,
        kerning: 1.6,
      ),
    ).paint(c, Offset(x, headY));
    final cardY = headY + 13.1 + 10;
    final cw = (g.w - 48 - 16) / 3;
    const specials = [
      ('Cardamom bun', '\$5 · 6 left'),
      ('Flat white', '\$4 · oat +\$0.5'),
      ('Fresh mint tea', '\$3 · pot for two'),
    ];
    for (var n = 0; n < 3; n++) {
      final left = x + n * (cw + 8);
      final name = textPainter(
        specials[n].$1,
        typeStyle(
          14,
          rgb(0x33261B),
          weight: FontWeight.w600,
          lineHeight: 16.7,
          kerning: -.15,
        ),
        width: cw - 20,
        maxLines: 1,
      );
      final priceStyle = typeStyle(
        12,
        rgb(0x7A6A58),
        weight: FontWeight.w500,
        lineHeight: 14.3,
        tabular: true,
      );
      var price = textPainter(specials[n].$2, priceStyle);
      final fit = price.width > cw - 20
          ? math.max(.8, (cw - 20) / price.width)
          : 1.0;
      final ch = 10 + 28 + 4 + 2 + 16.7 + 2 + 14.3 + 10;
      final card = RSuperellipse.fromRectAndRadius(
        Rect.fromLTWH(left, cardY, cw, ch),
        const Radius.circular(16),
      );
      final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, cardY, cw, ch),
        const Radius.circular(16),
      );
      c.drawRRect(
        rr.shift(const Offset(0, 8)),
        Paint()
          ..color = Color.fromRGBO(60, 40, 20, .1)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
      );
      c.drawRRect(
        rr.shift(const Offset(0, 1)),
        Paint()
          ..color = Color.fromRGBO(60, 40, 20, .12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      );
      c.drawRSuperellipse(card, Paint()..color = rgb(0xF6EFE3));
      c.drawRRect(
        rr.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = ui.Gradient.linear(
            Offset(0, cardY),
            Offset(0, cardY + ch * .12),
            [rgb(0xFFFFFF, .8), rgb(0xFFFFFF, 0)],
          ),
      );
      final icon = Offset(left + 10 + 14, cardY + 10 + 14);
      c.drawCircle(icon, 14, Paint()..color = rgb(0xE2D6C2));
      _symbol(c, n, icon);
      name.paint(c, Offset(left + 10, cardY + 10 + 28 + 4 + 2));
      if (fit < 1) {
        price = textPainter(
          specials[n].$2,
          priceStyle.copyWith(fontSize: 12 * fit),
        );
      }
      price.paint(c, Offset(left + 10, cardY + 10 + 28 + 4 + 2 + 16.7 + 2));
    }
  } else {
    final hint = textPainter(
      'Tap the board to search · swipe across it to wipe',
      typeStyle(
        12,
        Color.fromRGBO(74, 58, 42, .6),
        weight: FontWeight.w500,
        lineHeight: 14.3,
      ),
      width: g.w - 48,
      align: TextAlign.center,
    );
    hint.paint(c, Offset(24, g.h - g.insetBottom - 16 - hint.height));
  }
}

/// SF Symbols `birthday.cake`, `cup.and.saucer` and `leaf` at 15 pt, drawn as paths.
void _symbol(Canvas c, int n, Offset o) {
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = rgb(0x2C3A32);
  final p = Path();
  switch (n) {
    case 0:
      p
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(o.dx - 6.5, o.dy - 1, 13, 7.5),
            const Radius.circular(1.6),
          ),
        )
        ..moveTo(o.dx - 6.5, o.dy + 2)
        ..quadraticBezierTo(o.dx - 3.3, o.dy + 4, o.dx, o.dy + 2)
        ..quadraticBezierTo(o.dx + 3.3, o.dy + 4, o.dx + 6.5, o.dy + 2);
      for (final dx in [-3.5, 0.0, 3.5]) {
        p
          ..moveTo(o.dx + dx, o.dy - 1)
          ..lineTo(o.dx + dx, o.dy - 4);
      }
      c.drawPath(p, stroke);
      for (final dx in [-3.5, 0.0, 3.5]) {
        c.drawOval(
          Rect.fromCenter(
            center: Offset(o.dx + dx, o.dy - 5.8),
            width: 1.8,
            height: 2.6,
          ),
          Paint()..color = rgb(0x2C3A32),
        );
      }
    case 1:
      p
        ..moveTo(o.dx - 5.5, o.dy - 4.5)
        ..lineTo(o.dx + 3.5, o.dy - 4.5)
        ..lineTo(o.dx + 3.5, o.dy)
        ..arcToPoint(
          Offset(o.dx - 5.5, o.dy),
          radius: const Radius.circular(4.5),
        )
        ..close()
        ..moveTo(o.dx + 3.5, o.dy - 3)
        ..arcToPoint(
          Offset(o.dx + 3.3, o.dy + .5),
          radius: const Radius.circular(2),
        )
        ..moveTo(o.dx - 7, o.dy + 6)
        ..lineTo(o.dx + 6, o.dy + 6);
      c.drawPath(p, stroke);
    default:
      p
        ..moveTo(o.dx - 5.5, o.dy + 5.5)
        ..cubicTo(
          o.dx - 6.5,
          o.dy - 3,
          o.dx + 1,
          o.dy - 6.5,
          o.dx + 6,
          o.dy - 6,
        )
        ..cubicTo(
          o.dx + 6.5,
          o.dy + 1,
          o.dx + 2,
          o.dy + 6.5,
          o.dx - 5.5,
          o.dy + 5.5,
        )
        ..moveTo(o.dx - 6.5, o.dy + 6.5)
        ..lineTo(o.dx + 2, o.dy - 2);
      c.drawPath(p, stroke);
  }
}

/// The felt eraser, centred on (0, 0), its long side across the wipe; recorded once.
ui.Picture recordEraser() {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  RRect r(double x, double y, double w, double h, double k) =>
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(k));
  c.drawRRect(
    r(-12 + 6, -30 + 8, 34, 70, 7),
    Paint()
      ..color = rgb(0x000000, .35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
  );
  c.drawRRect(r(-15, -32, 30, 64, 6), Paint()..color = rgb(0xD9D3C5));
  c.drawRRect(r(-11, -32, 22, 64, 5), Paint()..color = rgb(0x8E5C33));
  c.drawRRect(
    r(-9, -30, 4, 60, 2),
    Paint()..color = Color.fromRGBO(255, 226, 184, .45),
  );
  c.drawRRect(
    r(5, -30, 3, 60, 1.5),
    Paint()..color = Color.fromRGBO(40, 20, 8, .35),
  );
  return recorder.endRecording();
}

/// The eraser's path in the loop: four passes over the query and the menu lines, and 121 samples
/// along it by length (x, y, heading).
Float64List trailSamples(ChalkGeo g) {
  final b = Path();
  final l = g.slateX + 22, r = g.slateX + g.slateW - 22;
  final ys = [g.qy - 12, g.sy[0] - 8, g.sy[1] - 8, g.sy[2] - 8];
  b.moveTo(l, ys[0]);
  for (var k = 0; k < ys.length; k++) {
    final from = k.isEven ? l : r, to = k.isEven ? r : l;
    if (k > 0) {
      final off = k.isEven ? -30.0 : 30.0;
      b.cubicTo(from + off, ys[k - 1] + 6, from + off, ys[k] - 6, from, ys[k]);
    }
    b.lineTo(to, ys[k] + (_M.hash(k.toDouble()) - .5) * 6);
  }
  final metric = b.computeMetrics().first;
  final pts = <Offset>[
    for (var i = 0; i <= 120; i++)
      metric
          .getTangentForOffset(metric.length * math.max(i / 120, .0001))!
          .position,
  ];
  final out = Float64List(121 * 3);
  for (var i = 0; i <= 120; i++) {
    final a = pts[math.max(0, i - 1)], c = pts[math.min(120, i + 1)];
    out[i * 3] = pts[i].dx;
    out[i * 3 + 1] = pts[i].dy;
    out[i * 3 + 2] = math.atan2(c.dy - a.dy, c.dx - a.dx);
  }
  return out;
}

/// The trail drawn up to [f] (0…1) as a polyline through the samples, into [path].
void trailPath(Float64List s, double f, Path path) {
  path
    ..reset()
    ..moveTo(s[0], s[1]);
  final end = f * 120;
  final whole = end.floor();
  for (var i = 1; i <= whole && i <= 120; i++) {
    path.lineTo(s[i * 3], s[i * 3 + 1]);
  }
  if (whole < 120) {
    final u = end - whole;
    final i = whole;
    path.lineTo(
      s[i * 3] + (s[i * 3 + 3] - s[i * 3]) * u,
      s[i * 3 + 1] + (s[i * 3 + 4] - s[i * 3 + 1]) * u,
    );
  }
}
