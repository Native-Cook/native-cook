import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'sim.dart';

typedef _S = SpringLettersStyle;
typedef _P = SpringLettersPhysics;

TextStyle _letterStyle(double size, Paint foreground) => TextStyle(
  fontFamily: _S.fontName,
  fontFamilyFallback: const ['Avenir Next Condensed', 'sans-serif-condensed'],
  fontWeight: FontWeight.w900,
  fontSize: size,
  foreground: foreground,
  fontFeatures: const [
    ui.FontFeature.disable('kern'),
    ui.FontFeature.disable('liga'),
  ],
);

/// One letter baked once: the white silhouette the extruded side is stamped with, and the lit face
/// (gradient, inner shade, gloss), both covering the outline box plus [pad] in glyph coordinates.
class _Baked {
  _Baked(this.side, this.face, this.rect);
  final ui.Image side, face;
  final Rect rect;
  late final Rect src = Rect.fromLTWH(
    0,
    0,
    side.width.toDouble(),
    side.height.toDouble(),
  );

  void dispose() {
    side.dispose();
    face.dispose();
  }
}

/// Bakes every letter of every word for one type size and pixel ratio; dropped when fonts change.
class SpringLettersArt {
  static const pad = 3.0;
  final _baked = <int, _Baked>{};
  double _size = -1, _dpr = -1;

  void clear() {
    for (final b in _baked.values) {
      b.dispose();
    }
    _baked.clear();
    _size = -1;
  }

  _Baked letter(SpringLettersGlyphs glyphs, int word, int i, double dpr) {
    if (glyphs.size != _size || dpr != _dpr) {
      clear();
      _size = glyphs.size;
      _dpr = dpr;
    }
    return _baked[word * 16 + i] ??= _bake(glyphs, word, i, dpr);
  }

  static _Baked _bake(SpringLettersGlyphs glyphs, int word, int i, double dpr) {
    final size = glyphs.size;
    final k = size / 100;
    final char = _P.words[word][i];
    final (minX, minY, w, h) = _S.ink[char]!;
    final rect = Rect.fromLTWH(
      minX * k - pad,
      minY * k - pad,
      w * k + pad * 2,
      h * k + pad * 2,
    );
    final pw = (rect.width * dpr).ceil();
    final ph = (rect.height * dpr).ceil();
    final drawn = Rect.fromLTWH(rect.left, rect.top, pw / dpr, ph / dpr);
    final face = _S.faces[i % _S.faces.length];

    TextPainter painter(Paint foreground) => TextPainter(
      text: TextSpan(text: char, style: _letterStyle(size, foreground)),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    void place(Canvas c, TextPainter p, double dx, double dy) => p.paint(
      c,
      Offset(
        dx,
        dy - p.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      ),
    );
    ui.Image record(void Function(Canvas c) draw) {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder)
        ..scale(dpr)
        ..translate(-drawn.left, -drawn.top);
      draw(c);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(pw, ph);
      picture.dispose();
      return image;
    }

    final silhouette = painter(Paint()..color = const Color(0xFFFFFFFF));
    final side = record((c) => place(c, silhouette, 0, 0));

    final top = minY * k;
    final fill = painter(
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top),
          Offset(0, top + h * k),
          [
            _S.mix(face, 0xffffff, .28),
            _S.mix(face, 0xffffff, 0),
            _S.mix(face, _S.sideShade, .08),
          ],
          [0, .55, 1],
        ),
    );
    final shade = painter(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeJoin = StrokeJoin.round
        ..color = _S.mix(face, _S.sideShade, .55).withValues(alpha: .35),
    );
    final gloss = painter(
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0x8CFFFFFF),
    );
    final faceImage = record((c) {
      c.saveLayer(drawn, Paint());
      place(c, fill, 0, 0);
      // Shade along the lower edges and gloss along the upper ones, both kept inside the letter.
      c.saveLayer(
        drawn,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 3,
            sigmaY: 3,
            tileMode: TileMode.decal,
          ),
      );
      place(c, shade, 3, 3.5);
      c.restore();
      c.saveLayer(
        drawn,
        Paint()
          ..blendMode = BlendMode.srcATop
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 1.6,
            sigmaY: 1.6,
            tileMode: TileMode.decal,
          ),
      );
      place(c, gloss, -2, -2.4);
      c.restore();
      c.restore();
    });
    for (final p in [silhouette, fill, shade, gloss]) {
      p.dispose();
    }
    return _Baked(side, faceImage, drawn);
  }
}

/// The stage: wall, the soft fold where wall meets floor, the floor, its pool of light, the hint.
class SpringLettersStagePainter extends CustomPainter {
  SpringLettersStagePainter({
    required this.floor,
    required this.letterHeight,
    required this.bottom,
    required this.hint,
  });
  final double floor, letterHeight, bottom;
  final String hint;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final horizon = floor - letterHeight * _S.horizonBehind;
    Paint linear(List<Color> colors, double y0, double y1) =>
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), colors);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, horizon),
      linear([rgb(_S.wallTop), rgb(_S.wallLow)], 0, horizon),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, width, height - horizon),
      linear([rgb(_S.floorFar), rgb(_S.floorNear)], horizon, height),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, horizon - 26, width, 26),
      linear(
        [const Color(0x005B3A6B), rgb(0x5b3a6b, .12)],
        horizon - 26,
        horizon,
      ),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, horizon, width, 1),
      Paint()..color = rgb(0xffffff, .7),
    );
    // A pool of light on the floor under the word, squashed into an ellipse.
    canvas.save();
    canvas.scale(1, .35);
    final centre = Offset(width / 2, (floor + 30) / .35);
    final r = width * .7;
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = ui.Gradient.radial(centre, r, [
          rgb(0xffffff, .45),
          const Color(0x00FFFFFF),
        ]),
    );
    canvas.restore();

    final style = typeStyle(
      13,
      rgb(_S.hint),
      weight: FontWeight.w600,
      kerning: .2,
      family: 'AvenirNext-DemiBold',
    ).copyWith(fontFamilyFallback: const ['Avenir Next']);
    final p = textPainter(
      hint,
      style,
      width: math.max(0, width - 48),
      align: TextAlign.center,
    );
    p.paint(canvas, Offset(24, height - bottom - 28 - p.height));
  }

  @override
  bool shouldRepaint(SpringLettersStagePainter old) =>
      old.floor != floor ||
      old.letterHeight != letterHeight ||
      old.bottom != bottom ||
      old.hint != hint;
}

/// Draws the moving letters, their shadows, the fingertip and the double tap's ring.
class SpringLettersLivePainter {
  final art = SpringLettersArt();
  final _paint = Paint();
  final _sidePaint = Paint();
  final _ring = Paint()..style = PaintingStyle.stroke;
  final _blurs = <int, MaskFilter>{};
  late final _sideFilters = [
    for (final face in _S.faces)
      [
        for (var k = 0; k <= _S.depth; k++)
          ColorFilter.mode(
            _S.mix(face, _S.sideShade, .38 + (.22 * k) / _S.depth),
            BlendMode.srcIn,
          ),
      ],
  ];

  MaskFilter _blur(double sigma) {
    final key = (sigma * 4).round();
    return _blurs[key] ??= MaskFilter.blur(BlurStyle.normal, key / 4);
  }

  void dispose() => art.clear();

  void _shadow(
    Canvas canvas,
    double x,
    double halfW,
    double lift,
    double floor,
    double scale,
    double alpha,
  ) {
    final far = math.min(1.0, math.max(0.0, lift) / 320);
    final w = halfW * scale * (1.05 - far * .35);
    _paint
      ..maskFilter = _blur(5 + far * 14)
      ..color = rgb(_S.shadow, .26 * (1 - far * .8) * alpha);
    canvas.drawOval(
      Rect.fromLTWH(x + 5 - w, floor - 4, w * 2, 12 + far * 6),
      _paint,
    );
    if (lift < 14) {
      _paint
        ..maskFilter = _blur(2.5)
        ..color = rgb(_S.shadow, .22 * (1 - lift / 14) * alpha);
      canvas.drawOval(
        Rect.fromLTWH(
          x - halfW * scale * .9,
          floor - 2,
          halfW * scale * 1.8 + 6,
          5,
        ),
        _paint,
      );
    }
    _paint.maskFilter = null;
  }

  void _letter(
    Canvas canvas,
    SpringLettersGlyphs glyphs,
    double dpr,
    int word,
    int i, {
    required double x,
    required double y,
    required double angle,
    required double scale,
    required double alpha,
  }) {
    if (alpha <= 0) return;
    final baked = art.letter(glyphs, word, i, dpr);
    final cx = glyphs.centres[word][i * 2];
    final cy = glyphs.centres[word][i * 2 + 1];
    final filters = _sideFilters[i % _S.faces.length];
    final a = alpha.clamp(0.0, 1.0);
    _sidePaint
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(255, 255, 255, a);
    for (var k = _S.depth; k >= 1; k--) {
      canvas.save();
      canvas.translate(x + k * _S.stepX, y + k * _S.stepY);
      canvas.rotate(angle);
      canvas.scale(scale);
      canvas.translate(-cx, -cy);
      _sidePaint.colorFilter = filters[k];
      canvas.drawImageRect(baked.side, baked.src, baked.rect, _sidePaint);
      canvas.restore();
    }
    _sidePaint.colorFilter = null;
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.scale(scale);
    canvas.translate(-cx, -cy);
    canvas.drawImageRect(baked.face, baked.src, baked.rect, _sidePaint);
    canvas.restore();
  }

  void paint(
    Canvas canvas,
    SpringLettersSim s,
    SpringLettersGlyphs glyphs,
    double dpr, {
    required bool still,
  }) {
    final shownAlpha = s.still ? math.min(1.0, s.arrive / .3) : 1.0;
    // Shadows first, so no letter is darkened by another's.
    for (var i = 0; i < s.count; i++) {
      if (s.wait[i] > 0) continue;
      _shadow(
        canvas,
        s.x[i],
        s.halfW[i],
        s.floor - (s.y[i] + s.halfH[i]),
        s.floor,
        1,
        shownAlpha,
      );
    }
    if (s.leaveAge >= 0) {
      final boxes = glyphs.boxes[s.leftWord];
      for (var i = 0; i < s.leftCount; i++) {
        final e = s.leaving(i);
        _shadow(
          canvas,
          s.lx[i],
          boxes[i * 2] / 2,
          s.floor - s.ly[i] - boxes[i * 2 + 1] / 2,
          s.floor,
          1 - .5 * e,
          1 - e,
        );
      }
      // The word leaving: each letter shrinks, turns and fades, one after another.
      for (var i = 0; i < s.leftCount; i++) {
        final e = s.leaving(i);
        if (e >= 1) continue;
        final eased = e * e;
        final turn = still ? 0.0 : (i.isEven ? -1 : 1) * .9 * eased;
        final shrink = still ? 1.0 : 1 - .55 * eased;
        final rise = still ? 0.0 : 46 * eased;
        _letter(
          canvas,
          glyphs,
          dpr,
          s.leftWord,
          i,
          x: s.lx[i],
          y: s.ly[i] - rise,
          angle: s.la[i] + turn,
          scale: shrink,
          alpha: 1 - e,
        );
      }
    }
    // The word, the held letter drawn last so it is on top.
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < s.count; i++) {
        if ((i == s.held) != (pass == 1)) continue;
        if (s.wait[i] > 0) continue;
        _letter(
          canvas,
          glyphs,
          dpr,
          s.word,
          i,
          x: s.x[i],
          y: s.y[i],
          angle: s.a[i],
          scale: 1,
          alpha: shownAlpha,
        );
      }
    }
    // The fingertip, real or scripted, and the ring of a double tap.
    if (s.down) {
      final c = Offset(s.fx, s.fy);
      _paint.color = rgb(0xffffff, .38);
      canvas.drawCircle(c, 22, _paint);
      _ring
        ..strokeWidth = 1.5
        ..color = rgb(0xffffff, .8);
      canvas.drawCircle(c, 22, _ring);
    }
    if (s.tapAge >= 0) {
      final t = s.tapAge / .6;
      final r = 18 + 50 * (1 - (1 - t) * (1 - t));
      _ring
        ..strokeWidth = 2
        ..color = rgb(0xffffff, .85 * (1 - t));
      canvas.drawCircle(Offset(s.tapX, s.tapY), r, _ring);
    }
  }
}
