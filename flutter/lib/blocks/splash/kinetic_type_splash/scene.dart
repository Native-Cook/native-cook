import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'glyphs.dart';
import 'motion.dart';

typedef _M = KineticTypeSplashMetrics;

/// The bundled neon-sign photo (Swift fetches it from Unsplash at run time; nothing loads from the
/// network here).
abstract final class KineticTypeSplashResources {
  static ui.Image? photo;
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data = await rootBundle.load(
      'lib/blocks/splash/kinetic_type_splash/assets/neon.webp',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    photo = (await codec.getNextFrame()).image;
  }
}

/// A word laid out letter by letter: each letter's outline at the origin of its baseline, and its
/// left edge.
class KineticTypeSplashWord {
  KineticTypeSplashWord(this.paths, this.xs, this.path);
  final List<Path> paths;
  final List<double> xs;

  /// The whole word as one outline on its baseline.
  final Path path;
}

/// The type fitted to the screen's width (Swift `KineticTypeSplashType`), traced from the dumped
/// outlines of AvenirNextCondensed-Heavy.
class KineticTypeSplashType {
  KineticTypeSplashType(this.width, List<String> lines, List<String> words) {
    double advance(String text) {
      var sum = 0.0;
      for (final ch in text.split('')) {
        sum += kineticTypeSplashGlyphs[ch]?.$1 ?? 500;
      }
      return sum / 10; // at 100 pt
    }

    final widest = [...lines, ...words].map(advance).fold(1.0, math.max);
    size = math.min(_M.maxSize, 100 * (width - _M.margin * 2) / widest);
    cap = _outline('H').getBounds().height;
    this.lines = [for (final l in lines) _layout(l)];
    this.words = [for (final w in words) _layout(w)];
  }

  final double width;
  late final double size, cap;
  late final List<KineticTypeSplashWord> lines, words;

  Path _outline(String ch) {
    final k = size / 1000;
    final ops = kineticTypeSplashGlyphs[ch]?.$2 ?? const <double>[];
    final p = Path();
    var i = 0;
    while (i < ops.length) {
      switch (ops[i].toInt()) {
        case 0:
          p.moveTo(ops[i + 1] * k, ops[i + 2] * k);
          i += 3;
        case 1:
          p.lineTo(ops[i + 1] * k, ops[i + 2] * k);
          i += 3;
        case 2:
          p.quadraticBezierTo(
            ops[i + 1] * k,
            ops[i + 2] * k,
            ops[i + 3] * k,
            ops[i + 4] * k,
          );
          i += 5;
        case 3:
          p.cubicTo(
            ops[i + 1] * k,
            ops[i + 2] * k,
            ops[i + 3] * k,
            ops[i + 4] * k,
            ops[i + 5] * k,
            ops[i + 6] * k,
          );
          i += 7;
        default:
          p.close();
          i += 1;
      }
    }
    return p;
  }

  KineticTypeSplashWord _layout(String text) {
    final paths = <Path>[], xs = <double>[];
    final whole = Path();
    var x = _M.margin;
    for (final ch in text.split('')) {
      final p = _outline(ch);
      paths.add(p);
      xs.add(x);
      whole.addPath(p, Offset(x, 0));
      x += (kineticTypeSplashGlyphs[ch]?.$1 ?? 500) * size / 1000;
    }
    return KineticTypeSplashWord(paths, xs, whole);
  }
}

/// The copy and colours a frame draws.
class KineticTypeSplashCopy {
  const KineticTypeSplashCopy({
    required this.name,
    required this.title,
    required this.caption,
    required this.cta,
  });
  final String name, title, caption, cta;
}

/// Draws one frame: the lines, the reel, the photo through the last word, the welcome, the way out
/// (Swift `KineticTypeSplashPainter`).
class KineticTypeSplashScene {
  KineticTypeSplashScene(
    this.c,
    this.e,
    this.type,
    this.copy,
    this.size,
    this.top,
  );
  final Canvas c;
  final KineticTypeSplashEngine e;
  final KineticTypeSplashType type;
  final KineticTypeSplashCopy copy;
  final Size size;
  final double top;

  static final _typeColor = rgb(_M.type);
  static final _accent = rgb(_M.accent);
  static final _fill = Paint();
  static final _white = Paint()..color = const Color(0xFFFFFFFF);
  static final _photoPaint = Paint()..filterQuality = FilterQuality.medium;

  static double ascent = 1.0,
      descent = .366; // per em, AvenirNextCondensed-Heavy

  void draw() {
    final w = size.width, h = size.height;
    final reduced = e.reduced;
    final cap = type.cap;
    final pad = type.size * _M.pad;
    final windowH = cap + pad * 2;
    final pitch = cap * _M.leading + pad;
    // Baselines of the three lines, the block centred a little above the middle.
    final blockTop = h * .45 - (pitch * 2 + cap) / 2;
    final baselines = [for (var i = 0; i < 3; i++) blockTop + cap + i * pitch];
    final full = Offset.zero & size;
    c.drawRect(full, _fill..color = rgb(_M.background));
    final intro = e.intro.value, outro = e.outro.value;

    // The lines that stay: each letter rises out of its baseline, and leaves upwards for the reveal.
    for (var line = 0; line < type.lines.length && line < 2; line++) {
      final word = type.lines[line];
      c
        ..save()
        ..clipRect(Rect.fromLTWH(0, baselines[line] - cap - pad, w, windowH));
      for (var i = 0; i < word.paths.length; i++) {
        final from = line * _M.lineLag + i * _M.letterLag;
        final enter = _M.seg(intro, from, from + _M.letterTime);
        final away = _M.seg(
          outro,
          i * _M.letterLag,
          i * _M.letterLag + _M.letterTime,
        );
        var dy = 0.0;
        var alpha = 1.0;
        if (reduced) {
          alpha = enter * (1 - away);
          if (alpha <= 0) continue;
        } else {
          dy = (1 - _M.easeOut(enter)) * windowH - _M.easeInOut(away) * windowH;
          if (dy >= windowH + pad || dy <= -windowH - pad) continue;
        }
        c
          ..save()
          ..translate(word.xs[i], baselines[line] + dy)
          ..drawPath(
            word.paths[i],
            _fill..color = _typeColor.withValues(alpha: alpha),
          )
          ..restore();
      }
      c.restore();
    }

    // The reel: every word's letters on their own columns, so a word rolls letter after letter.
    final reelAlpha = 1 - e.fill.value;
    if (reelAlpha > 0) {
      final window = Rect.fromLTWH(0, baselines[2] - cap - pad, w, windowH);
      c
        ..save()
        ..clipRect(window);
      paintGroup(c, window, reelAlpha, () {
        if (reduced) {
          _reelReduced(baselines[2], windowH, intro);
        } else {
          _neon(window, () => _reelShapes(baselines[2], windowH, intro));
        }
      });
      c.restore();
    }

    final last = type.words.last;
    final fill = e.fill.value, zoom = e.zoom.value, fin = e.finale.value;
    // The halo stays under the photo-filled word until it starts to grow.
    final halo = .7 * fill * (1 - _M.seg(zoom, 0, .25));
    if (halo > 0) {
      final sigma = _M.glowBlur * 1.4 / 2;
      c.saveLayer(
        full,
        Paint()
          ..color = rgb(0xFFFFFF, halo)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.decal,
          ),
      );
      c
        ..translate(0, baselines[2])
        ..drawPath(last.path, _fill..color = _accent)
        ..restore();
    }

    // The last word as a window onto the photo, growing about its first stem until it is the screen.
    final photoInType = fill * (reduced ? 1 - zoom : 1);
    if (photoInType > 0) {
      c.saveLayer(full, Paint()..color = rgb(0xFFFFFF, photoInType));
      final z = reduced
          ? 1.0
          : math.pow(_M.zoomMax, _M.easeInOut(zoom)).toDouble();
      final focus = Offset(_M.margin + cap * .12, baselines[2] - cap * .45);
      c
        ..save()
        ..translate(focus.dx, focus.dy)
        ..scale(z)
        ..translate(-focus.dx, -focus.dy + baselines[2])
        ..drawPath(last.path, _white)
        ..restore();
      _photo(full, BlendMode.srcIn);
      c.restore();
    }
    final photoFull = reduced ? zoom : _M.seg(zoom, .9, 1);
    if (photoFull > 0) {
      paintGroup(c, full, photoFull, () => _photo(full, BlendMode.srcOver));
    }
    if (fin > 0) {
      c.drawRect(
        full,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = ui.Gradient.linear(
            Offset(0, h * .4),
            Offset(0, h),
            [
              Color.fromRGBO(8, 6, 10, 0),
              Color.fromRGBO(8, 6, 10, .72 * fin),
              Color.fromRGBO(8, 6, 10, .95 * fin),
            ],
            const [0, .42, 1],
          ),
      );
      _fill.shader = null;
      _welcome();
    }

    // The way out: a panel of the background rises over everything (fades in, under reduced motion).
    final exit = e.exit.value;
    if (exit > 0) {
      if (reduced) {
        c.drawRect(full, _fill..color = rgb(_M.background, exit));
      } else {
        final y = h * (1 - _M.easeInOut(exit));
        c.drawRect(
          Rect.fromLTWH(0, y, w, h),
          _fill..color = rgb(_M.background),
        );
      }
    }
  }

  /// The rolling letters at their columns' offsets.
  void _reelShapes(double baseline, double windowH, double intro) {
    for (var wi = 0; wi < type.words.length; wi++) {
      final word = type.words[wi];
      for (var i = 0; i < word.paths.length; i++) {
        final from = 2 * _M.lineLag + i * _M.letterLag;
        final enter = _M.easeOut(_M.seg(intro, from, from + _M.letterTime));
        final offset = wi - e.cols[math.min(i, e.cols.length - 1)];
        if (offset.abs() > 1.05) continue;
        final dy = offset * windowH + (1 - enter) * windowH;
        c
          ..save()
          ..translate(word.xs[i], baseline + dy)
          ..drawPath(word.paths[i], _fill)
          ..restore();
      }
    }
  }

  /// Letters fade in place and crossfade between words.
  void _reelReduced(double baseline, double windowH, double intro) {
    for (var wi = 0; wi < type.words.length; wi++) {
      final word = type.words[wi];
      for (var i = 0; i < word.paths.length; i++) {
        final from = 2 * _M.lineLag + i * _M.letterLag;
        final offset = wi - e.cols[math.min(i, e.cols.length - 1)];
        final alpha =
            math.max(0.0, 1 - offset.abs()) *
            _M.seg(intro, from, from + _M.letterTime);
        if (alpha <= 0) continue;
        final box = Rect.fromLTWH(
          word.xs[i] - 40,
          baseline - windowH,
          type.size + 80,
          windowH * 2,
        );
        paintGroup(c, box, alpha, () {
          _neon(box, () {
            c
              ..save()
              ..translate(word.xs[i], baseline)
              ..drawPath(word.paths[i], _fill)
              ..restore();
          });
        });
      }
    }
  }

  /// A soft neon halo under the letters, then the letters, both in the accent.
  void _neon(Rect bounds, void Function() shapes) {
    const sigma = _M.glowBlur / 2;
    c.saveLayer(
      bounds.inflate(3 * sigma),
      Paint()
        ..color = rgb(0xFFFFFF, .45)
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.decal,
        ),
    );
    _fill.color = _accent;
    shapes();
    c.restore();
    _fill.color = _accent;
    shapes();
  }

  /// The photo, screen-sized and cropped to cover, drifting in a little as the welcome settles; a
  /// gradient in the accent stands in until it has loaded.
  void _photo(Rect full, BlendMode mode) {
    final photo = KineticTypeSplashResources.photo;
    if (photo == null) {
      c.drawRect(
        full,
        Paint()
          ..blendMode = mode
          ..shader = ui.Gradient.linear(Offset.zero, full.bottomRight, [
            _accent,
            rgb(0x5B2BFF),
          ]),
      );
      return;
    }
    final scale =
        1.08 -
        .08 *
            _M.easeOut(_M.seg(e.zoom.value, .3, 1) * .6 + e.finale.value * .4);
    final iw = photo.width.toDouble(), ih = photo.height.toDouble();
    final s = math.max(full.width / iw, full.height / ih);
    final pw = iw * s, ph = ih * s;
    c
      ..save()
      ..clipRect(full)
      ..translate(full.center.dx, full.center.dy)
      ..scale(scale)
      ..translate(-full.center.dx, -full.center.dy);
    c.drawImageRect(
      photo,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromLTWH(full.center.dx - pw / 2, full.center.dy - ph / 2, pw, ph),
      _photoPaint..blendMode = mode,
    );
    c.restore();
  }

  // MARK: welcome

  /// A welcome element's fade and rise: in from [from] of the welcome, out in the first 40 % of the
  /// way out.
  (double, double) _rise(double from, double distance) {
    final p = _M.easeOut(_M.seg(e.finale.value, from, from + .6));
    final alpha =
        _M.seg(e.finale.value, from, from + .4) *
        (1 - _M.seg(e.exit.value, 0, .4));
    return (alpha, e.reduced ? 0 : (1 - p) * distance);
  }

  static TextStyle _avenir(double size, double kerning) => TextStyle(
    fontFamily: _M.fontName,
    fontFamilyFallback: _M.fontFallback,
    fontWeight: FontWeight.w800,
    fontSize: size,
    letterSpacing: kerning,
    color: _typeColor,
  );

  static final nameStyle = _avenir(17, 3);
  static final titleStyle = _avenir(38, -.3);
  static final captionStyle = typeStyle(
    16,
    rgb(_M.type, 0xC0 / 255),
    weight: FontWeight.w500,
  );
  static final ctaStyle = typeStyle(17, rgb(0x0A0A0B), weight: FontWeight.w700);

  /// The copy broken into lines that fit [width], word by word (Swift `wrap`).
  static List<String> wrap(String text, double width) {
    final lines = <String>[];
    var line = '';
    for (final word in text.split(' ')) {
      if (word.isEmpty) continue;
      final candidate = line.isEmpty ? word : '$line $word';
      if (line.isNotEmpty &&
          textPainter(candidate, captionStyle).width > width) {
        lines.add(line);
        line = word;
      } else {
        line = candidate;
      }
    }
    if (line.isNotEmpty) lines.add(line);
    return lines;
  }

  void _welcome() {
    final w = size.width;
    final ctaTop = e.ctaTop;

    final (nameAlpha, nameDy) = _rise(0, 10);
    if (nameAlpha > 0) {
      final painter = textPainter(copy.name, nameStyle);
      final at = Offset(_M.margin, top + 16 + nameDy);
      paintGroup(c, at & painter.size, nameAlpha, () => painter.paint(c, at));
    }

    // The title and the caption sit together 30 pt above the button.
    final titleLines = copy.title.split('\n');
    final captionLines = wrap(copy.caption, math.min(320, w - _M.margin * 2));
    final captionTop = ctaTop - 30 - 22 * captionLines.length;
    final titleTop = captionTop - 12 - 40 * titleLines.length;

    final (titleAlpha, titleDy) = _rise(.1, 30);
    if (titleAlpha > 0) {
      final box = Rect.fromLTWH(
        0,
        titleTop + titleDy - 20,
        w,
        40.0 * titleLines.length + 40,
      );
      paintGroup(c, box, titleAlpha, () {
        // Each line sits in a 40 pt box, its glyphs centred in it.
        final glyphs = (ascent + descent) * 38;
        for (var i = 0; i < titleLines.length; i++) {
          final baseline =
              titleTop + i * 40 + (40 - glyphs) / 2 + ascent * 38 + titleDy;
          paintBaseline(
            c,
            textPainter(titleLines[i], titleStyle),
            _M.margin,
            baseline,
          );
        }
      });
    }

    final (captionAlpha, captionDy) = _rise(.22, 24);
    if (captionAlpha > 0) {
      final lineHeight = textPainter('Ag', captionStyle).height;
      final y0 = captionTop + (22 - lineHeight) / 2 + captionDy;
      final box = Rect.fromLTWH(0, y0 - 4, w, 22.0 * captionLines.length + 8);
      paintGroup(c, box, captionAlpha, () {
        for (var i = 0; i < captionLines.length; i++) {
          textPainter(
            captionLines[i],
            captionStyle,
          ).paint(c, Offset(_M.margin, y0 + i * 22));
        }
      });
    }

    final (buttonAlpha, buttonDy) = _rise(.32, 50);
    if (buttonAlpha > 0) {
      final width = w - _M.margin * 2;
      final center = Offset(w / 2, ctaTop + 28 + buttonDy);
      final scale = 1 - e.press.value * .03;
      paintGroup(
        c,
        Rect.fromCenter(center: center, width: width + 4, height: 60),
        buttonAlpha,
        () {
          c
            ..save()
            ..translate(center.dx, center.dy)
            ..scale(scale);
          c.drawRSuperellipse(
            RSuperellipse.fromRectAndRadius(
              Rect.fromLTWH(-width / 2, -28, width, 56),
              const Radius.circular(28),
            ),
            _fill..color = _typeColor,
          );
          final label = textPainter(copy.cta, ctaStyle);
          label.paint(c, Offset(-label.width / 2, -label.height / 2));
          c.restore();
        },
      );
    }
  }
}
