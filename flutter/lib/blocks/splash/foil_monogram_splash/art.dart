import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _S = FoilMonogramSplashScript;
typedef _K = FoilMonogramSplashKnot;

/// The bundled photos (Swift loads them from Unsplash; nothing loads from the network here).
abstract final class FoilMonogramSplashResources {
  static ui.Image? hero, rye, baguette;
  static Future<void>? _loading;
  static bool get ready => hero != null && rye != null && baguette != null;
  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/splash/foil_monogram_splash/assets/$name.jpg',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }

  static Future<void> _load() async {
    hero = await _image('hero');
    rye = await _image('rye');
    baguette = await _image('baguette');
  }
}

/// Where things sit on this screen.
class FoilMonogramSplashLayout {
  FoilMonogramSplashLayout(this.size, this.insets);

  final Size size;
  final EdgeInsets insets;

  double get cx => size.width / 2;
  double get cy => size.height * .43;
  double get headerScale => _S.headerMark / _K.height;
  double get hx => _S.headerLeft + _K.width * headerScale / 2;
  double get hy => insets.top + 10 + _S.headerMark / 2;
  double get baseline => cy + _K.height * _S.markScale / 2 + 74;
  double get archReach =>
      math.sqrt(math.pow(math.max(cx, size.width - cx), 2) + cy * cy) + 40;
  double get markWidth => _K.width * _S.headerMark / _K.height;

  /// The header mark's replay button.
  Rect get replay => Rect.fromLTWH(
    _S.headerLeft - 4,
    insets.top + 10,
    markWidth + 8,
    _S.headerMark,
  );

  /// The "Reserve for pickup" pill.
  Rect get reserve => Rect.fromLTWH(
    20,
    size.height - insets.bottom - 12 - 56,
    size.width - 40,
    56,
  );
}

// Colours.
final _splash = rgb(0x130d0a);
final _splashLight = rgb(0x2a1e16);
final _rim = rgb(0xd8b77e);
final _foilEdge = rgb(0x4e341b);
final _foilColors = [
  0x6f4b29,
  0xc9a167,
  0xf4e2b6,
  0xb8894e,
  0xe3c68e,
  0x8a6236,
  0x5e3f22,
].map(rgb).toList();
const _foilStops = [0.0, .22, .38, .55, .7, .86, 1.0];
final _shineColors = [
  const Color.fromRGBO(255, 248, 230, 0),
  const Color.fromRGBO(255, 248, 230, .78),
  const Color.fromRGBO(255, 248, 230, 0),
];
const _shineStops = [0.0, .5, 1.0];
final _cream = rgb(0xf4ede3);
final _ink = rgb(0x1f1812);
final _muted = rgb(0x8a7a68);
final _card = rgb(0xe7dccd);
final _paper = rgb(0xfbf6ee);

const _georgia = 'Georgia';
const _word = 'LOAVEN';
const _wordSize = 34.0;
const _wordTrack = 11.0;

TextStyle _serif(
  double size,
  Color color, {
  double kerning = 0,
  double? lineHeight,
}) => TextStyle(
  fontFamily: _georgia,
  fontFamilyFallback: const ['Georgia-Bold', 'Times New Roman'],
  fontWeight: FontWeight.bold,
  fontSize: size,
  color: color,
  letterSpacing: kerning,
  height: lineHeight == null ? null : lineHeight / size,
  leadingDistribution: TextLeadingDistribution.even,
);

/// The two loops and their measures, built once.
final _loops = [_K.loop(1), _K.loop(-1)];
final _metrics = [for (final p in _loops) p.computeMetrics().first];
final _arch = _K.arch(outline: false);
final _archRim = _K.arch(outline: true);

Path _trim(int i, double from, double to) {
  final m = _metrics[i];
  return m.extractPath(
    math.max(0, from) * m.length,
    math.min(1, to) * m.length,
  );
}

/// Paints the whole block: the app under the splash, the espresso ground with its doorway, the
/// wordmark, the knot and the tagline.
class FoilMonogramSplashPainter extends CustomPainter {
  FoilMonogramSplashPainter({
    required this.frame,
    required ValueNotifier<int> repaint,
  }) : super(repaint: repaint);

  /// (time, reduced, shineX, insets, press scale, semantics actions) of the frame to draw.
  final FoilMonogramSplashFrame Function() frame;

  final _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = _K.stroke;
  final _core = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = _K.stroke - 1.6;
  final _cut = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _K.stroke + _K.gap * 2
    ..blendMode = BlendMode.dstOut;
  final _knotFoil = ui.Gradient.linear(
    Offset(-_K.width / 2, -_K.height / 2),
    Offset(_K.width / 2, _K.height / 2),
    _foilColors,
    _foilStops,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final f = frame();
    final layout = FoilMonogramSplashLayout(size, f.insets);
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = _splash);
    if (_S.opened(f.t) > 0 || f.reduced) _paintApp(canvas, layout, f);
    _paintGround(canvas, layout, f);
    _paintWordmark(canvas, layout, f);
    _paintKnot(canvas, layout, f);
    _paintTagline(canvas, layout, f);
  }

  // MARK: the splash

  void _paintGround(
    Canvas canvas,
    FoilMonogramSplashLayout layout,
    FoilMonogramSplashFrame f,
  ) {
    final t = f.t;
    final o = _S.opened(t);
    final double opacity;
    if (!f.reduced) {
      opacity = o >= .999 ? 0 : 1;
    } else if (t >= _S.closeAt) {
      opacity = _S.step(t, _S.closeAt, .45);
    } else {
      opacity = 1 - _S.step(t, _S.archAt, .45);
    }
    final scale = f.reduced ? .001 : math.max(.001, o * layout.archReach);
    final matrix = Float64List.fromList([
      scale,
      0,
      0,
      0,
      0,
      scale,
      0,
      0,
      0,
      0,
      1,
      0,
      layout.cx,
      layout.cy,
      0,
      1,
    ]);
    final rect = Offset.zero & layout.size;
    if (opacity > 0) {
      canvas.saveLayer(
        rect,
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(layout.cx, layout.cy),
            layout.size.height * .75,
            [_splashLight, _splash],
          ),
      );
      if (scale > .002)
        canvas.drawPath(
          _arch.transform(matrix),
          Paint()..blendMode = BlendMode.dstOut,
        );
      canvas.restore();
    }
    if (!f.reduced && o > 0 && o < 1) {
      final alpha =
          .85 *
          math.sin(math.pi * o) *
          math.min(1, o * layout.archReach / _S.rimFade);
      canvas.drawPath(
        _archRim.transform(matrix),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = _rim.withValues(alpha: clamp01(alpha)),
      );
    }
  }

  void _paintWordmark(
    Canvas canvas,
    FoilMonogramSplashLayout layout,
    FoilMonogramSplashFrame f,
  ) {
    final t = f.t;
    final style = _serif(_wordSize, const Color(0xFFFFFFFF));
    final letters = [
      for (var i = 0; i < _word.length; i++) textPainter(_word[i], style),
    ];
    var total = _wordTrack * (_word.length - 1);
    for (final l in letters) {
      total += math.max(1, l.width);
    }
    final baseline = layout.baseline;
    const reveal = _wordSize * .95;
    final band = Rect.fromLTWH(
      0,
      baseline - _wordSize * 1.2,
      layout.size.width,
      _wordSize * 1.6,
    );
    var any = false;
    for (var i = 0; i < letters.length && !any; i++) {
      final shift = f.reduced ? 0.0 : _S.letterShift(t, i);
      final opacity = f.reduced
          ? _S.step(t, _S.lettersAt, .5) * (1 - _S.step(t, _S.handoffAt, .3))
          : (shift >= .999 || shift <= -.999 ? 0.0 : 1.0);
      any = opacity > 0;
    }
    if (!any) return;
    canvas.saveLayer(band, Paint());
    var x = layout.cx - total / 2;
    for (var i = 0; i < letters.length; i++) {
      final letter = letters[i];
      final w = math.max(1.0, letter.width);
      final shift = f.reduced ? 0.0 : _S.letterShift(t, i);
      final opacity = f.reduced
          ? _S.step(t, _S.lettersAt, .5) * (1 - _S.step(t, _S.handoffAt, .3))
          : (shift >= .999 || shift <= -.999 ? 0.0 : 1.0);
      if (opacity > 0) {
        final slot = Rect.fromLTWH(
          x - 6,
          baseline - _wordSize * .86,
          w + 12,
          _wordSize * 1.02,
        );
        final lift = shift * reveal;
        canvas
          ..save()
          ..clipRect(slot)
          ..saveLayer(
            slot,
            Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
          );
        paintBaseline(canvas, letter, x, baseline + lift);
        canvas.drawRect(
          Rect.fromLTWH(
            x - 2,
            baseline - _wordSize + lift,
            w + 4,
            _wordSize * 1.4,
          ),
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader = ui.Gradient.linear(
              Offset(x, baseline - _wordSize * .75 + lift),
              Offset(x + w, baseline + lift),
              _foilColors,
              _foilStops,
            ),
        );
        canvas
          ..restore()
          ..restore();
      }
      x += w + _wordTrack;
    }
    canvas.drawRect(
      band,
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = ui.Gradient.linear(
          Offset(f.shineX - 46, baseline - 34),
          Offset(f.shineX + 46, baseline + 34),
          _shineColors,
          _shineStops,
        ),
    );
    canvas.restore();
  }

  void _paintKnot(
    Canvas canvas,
    FoilMonogramSplashLayout layout,
    FoilMonogramSplashFrame f,
  ) {
    final t = f.t;
    final opacity = _S.knotOpacity(t, f.reduced);
    if (opacity <= 0) return;
    final m = _S.moved(t, f.reduced);
    final s = _S.markScale + (layout.headerScale - _S.markScale) * m;
    final x = layout.cx + (layout.hx - layout.cx) * m;
    final y = layout.cy + (layout.hy - layout.cy) * m;
    final bounds = Rect.fromCenter(
      center: Offset(x, y),
      width: _K.width * s + 20,
      height: _K.height * s + 20,
    );
    canvas.saveLayer(
      bounds,
      Paint()..color = Color.fromRGBO(255, 255, 255, clamp01(opacity)),
    );
    canvas
      ..translate(x, y)
      ..scale(s);
    _edge
      ..color = _foilEdge
      ..strokeCap = StrokeCap.round;
    _core
      ..shader = _knotFoil
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      final end = _S.drawn(t, i, f.reduced);
      // A round cap would show as a dot before the stroke starts.
      if (end <= .001) continue;
      final path = _trim(i, 0, end);
      canvas
        ..drawPath(path, _edge)
        ..drawPath(path, _core);
    }
    // Where a strand passes over the other, it clears a gap through the one below and is drawn
    // again; its gold core runs a little further each way so no seam shows.
    _edge.strokeCap = StrokeCap.butt;
    _core.strokeCap = StrokeCap.butt;
    for (final (over, at) in _K.crossings) {
      final drawn = _S.drawn(t, over, f.reduced);
      final from = at - _K.overSpan;
      if (drawn <= from + .001) continue;
      final end = math.min(at + _K.overSpan, drawn);
      final endCore = math.min(at + _K.overSpan + _K.coreOverlap, drawn);
      final patch = _trim(over, from, end);
      canvas
        ..drawPath(patch, _cut)
        ..drawPath(patch, _edge)
        ..drawPath(_trim(over, from - _K.coreOverlap, endCore), _core);
    }
    // The light, in the knot's own units.
    final lx = (f.shineX - x) / s;
    canvas.drawRect(
      Rect.fromLTWH(-_K.width, -_K.height, _K.width * 2, _K.height * 2),
      Paint()
        ..blendMode = BlendMode.srcATop
        ..shader = ui.Gradient.linear(
          Offset(lx - 46, -34),
          Offset(lx + 46, 34),
          _shineColors,
          _shineStops,
        ),
    );
    canvas.restore();
  }

  void _paintTagline(
    Canvas canvas,
    FoilMonogramSplashLayout layout,
    FoilMonogramSplashFrame f,
  ) {
    final t = f.t;
    final enter = ease(_S.easeOut, _S.step(t, _S.tagAt, _S.tagIn));
    final leave = _S.step(t, _S.handoffAt, .25);
    final opacity = enter * (1 - leave);
    if (opacity <= .001) return;
    final painter = textPainter(
      'HOLLIS STREET BAKEHOUSE',
      typeStyle(
        11,
        _rim.withValues(alpha: .72),
        weight: FontWeight.w600,
        kerning: 3.2,
      ),
    );
    final top = layout.baseline + 22 + (f.reduced ? 0 : (1 - enter) * 6);
    final rect = Rect.fromLTWH(0, top, layout.size.width, painter.height);
    paintGroup(
      canvas,
      rect,
      opacity,
      () => painter.paint(canvas, Offset(layout.cx - painter.width / 2, top)),
    );
  }

  // MARK: the app

  void _rise(
    Canvas canvas,
    double t,
    int k,
    bool reduced,
    Rect bounds,
    void Function() draw,
  ) {
    final p = _S.appIn(t, k);
    if (p <= .001) return;
    final dy = reduced ? 0.0 : (1 - p) * _S.appRise;
    canvas
      ..save()
      ..translate(0, dy);
    paintGroup(canvas, bounds.inflate(4), p, draw);
    canvas.restore();
  }

  void _photo(Canvas canvas, ui.Image? image, Rect rect, double radius) {
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipRSuperellipse(shape)
      ..drawRect(rect, Paint()..color = _card);
    if (image != null) {
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final scale = math.max(rect.width / iw, rect.height / ih);
      final sw = rect.width / scale, sh = rect.height / scale;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }

  void _paintApp(
    Canvas canvas,
    FoilMonogramSplashLayout layout,
    FoilMonogramSplashFrame f,
  ) {
    final t = f.t, reduced = f.reduced;
    final w = layout.size.width,
        h = layout.size.height,
        top = layout.insets.top;
    canvas.drawRect(Offset.zero & layout.size, Paint()..color = _cream);

    // The header: the knot lands at its left; the name and the bag rise in beside it.
    final name = textPainter('LOAVEN', _serif(17, _ink, kerning: 4.5));
    final nx = _S.headerLeft + layout.markWidth + 10,
        ny = top + 10 + (_S.headerMark - name.height) / 2;
    _rise(
      canvas,
      t,
      1,
      reduced,
      Rect.fromLTWH(nx, ny, name.width, name.height),
      () {
        name.paint(canvas, Offset(nx, ny));
      },
    );
    final bag = Rect.fromLTWH(w - 20 - 40, top + 8, 40, 40);
    _rise(canvas, t, 1, reduced, bag.inflate(4), () => _paintBag(canvas, bag));

    // The heading.
    const left = 20.0;
    final cw = w - 40;
    var y = top + 70;
    final day = textPainter(
      'TUESDAY MORNING',
      typeStyle(12, _muted, weight: FontWeight.w600, kerning: 1.6),
    );
    final title = textPainter(
      'The first loaves\nare out.',
      _serif(32, _ink, kerning: -.4, lineHeight: 37),
    );
    final headY = y;
    _rise(
      canvas,
      t,
      2,
      reduced,
      Rect.fromLTWH(left, y, cw, day.height + 6 + title.height),
      () {
        day.paint(canvas, Offset(left, headY));
        title.paint(canvas, Offset(left, headY + day.height + 6));
      },
    );
    y += day.height + 6 + title.height + 18;

    // The hero card.
    final heroHeight = math.min(310.0, math.max(210.0, h * .34));
    final hero = Rect.fromLTWH(left, y, cw, heroHeight);
    _rise(canvas, t, 3, reduced, hero, () => _paintHero(canvas, hero));
    y += heroHeight + 18 + 2;

    // "From the shelf" / "See all", on one baseline.
    final shelf = textPainter('From the shelf', _serif(20, _ink));
    final all = textPainter(
      'See all',
      typeStyle(14, _muted, weight: FontWeight.w600),
    );
    final shelfBase =
        y + shelf.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final rowY = y;
    _rise(
      canvas,
      t,
      4,
      reduced,
      Rect.fromLTWH(left, rowY, cw, shelf.height),
      () {
        paintBaseline(canvas, shelf, left, shelfBase);
        paintBaseline(canvas, all, left + cw, shelfBase, anchor: 1);
      },
    );
    y += shelf.height + 18 - 6;

    // Two tiles.
    final tileW = (cw - 12) / 2;
    const items = [('Seeded rye', r'$8'), ('Twin baguettes', r'$6')];
    final images = [
      FoilMonogramSplashResources.rye,
      FoilMonogramSplashResources.baguette,
    ];
    for (var i = 0; i < 2; i++) {
      final tx = left + i * (tileW + 12);
      final photo = Rect.fromLTWH(tx, y, tileW, 112);
      final label = textPainter(
        items[i].$1,
        typeStyle(15, _ink, weight: FontWeight.w600),
        maxLines: 1,
      );
      final price = textPainter(
        items[i].$2,
        typeStyle(15, _muted, weight: FontWeight.w600, tabular: true),
      );
      final ly = y + 112 + 8;
      _rise(
        canvas,
        t,
        5 + i,
        reduced,
        Rect.fromLTWH(tx, y, tileW, 112 + 8 + label.height),
        () {
          _photo(canvas, images[i], photo, 18);
          canvas.restore();
          label.paint(canvas, Offset(tx + 2, ly));
          price.paint(canvas, Offset(tx + tileW - 2 - price.width, ly));
        },
      );
    }

    // The reserve pill, dipping to 0.97 under the finger.
    final pill = layout.reserve;
    _rise(canvas, t, 7, reduced, pill, () {
      paintAbout(canvas, pill.center, scale: f.press, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(pill, const Radius.circular(28)),
          Paint()..color = _ink,
        );
        final text = textPainter(
          'Reserve for pickup',
          typeStyle(16, _cream, weight: FontWeight.w600, kerning: -.1),
        );
        text.paint(
          canvas,
          pill.center - Offset(text.width / 2, text.height / 2),
        );
      });
    });
  }

  void _paintHero(Canvas canvas, Rect hero) {
    _photo(canvas, FoilMonogramSplashResources.hero, hero, 26);
    canvas.drawRect(
      hero,
      Paint()
        ..shader = ui.Gradient.linear(
          hero.topCenter,
          hero.bottomCenter,
          [
            const Color.fromRGBO(14, 9, 6, 0),
            const Color.fromRGBO(14, 9, 6, 0),
            const Color.fromRGBO(14, 9, 6, .78),
          ],
          [0, .45, 1],
        ),
    );
    final bottom = hero.bottom - 16;
    final price = textPainter(
      r'$9',
      typeStyle(15, _ink, weight: FontWeight.bold, tabular: true),
    );
    final pill = Rect.fromLTWH(
      hero.right - 18 - price.width - 26,
      bottom - 32,
      price.width + 26,
      32,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(16)),
      Paint()..color = _paper,
    );
    price.paint(
      canvas,
      pill.center - Offset(price.width / 2, price.height / 2),
    );
    final sub = textPainter(
      'Out of the oven at 6:40 · 14 left',
      typeStyle(13, _paper.withValues(alpha: .75), weight: FontWeight.w500),
    );
    final head = textPainter(
      'Country sourdough',
      typeStyle(20, _paper, weight: FontWeight.bold, kerning: -.3),
    );
    sub.paint(canvas, Offset(hero.left + 18, bottom - sub.height));
    head.paint(
      canvas,
      Offset(hero.left + 18, bottom - sub.height - 3 - head.height),
    );
    canvas.restore(); // the photo's clip
  }

  /// SF Symbol `bag` (17 pt, medium) as a path, in a hairline circle, with its count badge.
  void _paintBag(Canvas canvas, Rect bag) {
    final c = bag.center;
    canvas.drawCircle(
      c,
      19.75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .5
        ..color = _ink.withValues(alpha: .22),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _ink;
    canvas.drawRRect(
      RRect.fromLTRBR(
        c.dx - 7.2,
        c.dy - 3.4,
        c.dx + 7.2,
        c.dy + 7.8,
        const Radius.circular(2.4),
      ),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(c.dx - 3.6, c.dy - 3.4)
        ..lineTo(c.dx - 3.6, c.dy - 4.6)
        ..arcToPoint(
          Offset(c.dx + 3.6, c.dy - 4.6),
          radius: const Radius.circular(3.6),
        )
        ..lineTo(c.dx + 3.6, c.dy - 3.4),
      stroke,
    );
    final badge = Rect.fromLTWH(bag.right - 3 - 16, bag.top + 4, 16, 16);
    canvas.drawCircle(badge.center, 8, Paint()..color = _ink);
    final two = textPainter(
      '2',
      typeStyle(10, _cream, weight: FontWeight.bold, tabular: true),
    );
    two.paint(canvas, badge.center - Offset(two.width / 2, two.height / 2));
  }

  @override
  bool shouldRepaint(FoilMonogramSplashPainter oldDelegate) => false;
}

/// One frame's inputs.
class FoilMonogramSplashFrame {
  const FoilMonogramSplashFrame({
    required this.t,
    required this.reduced,
    required this.shineX,
    required this.insets,
    this.press = 1,
  });

  final double t;
  final bool reduced;
  final double shineX;
  final EdgeInsets insets;
  final double press;
}
