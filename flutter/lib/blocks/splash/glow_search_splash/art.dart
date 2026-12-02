import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

enum _Kind {
  orb,
  blob,
  flower,
  poster,
  landscape,
  arches,
  checker,
  pills,
  ring,
}

/// A code-drawn artwork: [kind] picks the drawing, [colors] its palette (0xRRGGBB).
class _Spec {
  const _Spec(
    this.kind,
    this.colors, {
    this.words = const [],
    this.caption = '',
    this.seed = 0,
  });
  final _Kind kind;
  final List<int> colors;
  final List<String> words;
  final String caption;
  final double seed;
}

/// Four categories of ten artworks, in the order the placeholder names them.
const _categories = [
  [
    _Spec(_Kind.blob, [
      0x1E3BFF,
      0x6F8DFF,
      0xFFD1EE,
      0xFF5FC8,
      0xB01682,
    ], seed: 0.7),
    _Spec(_Kind.flower, [
      0xF3EFEA,
      0xFF8AD0,
      0xFF2EA6,
      0xB0005E,
      0xFFF3A0,
      0xFFD23F,
      0xE09400,
    ], seed: 0.2),
    _Spec(_Kind.landscape, [
      0xFF4FD8,
      0xFFC86B,
      0xC8F56A,
      0xFFF7D6,
      0x7BD88F,
      0x3FAE6A,
      0x1F7A4D,
    ], seed: 0.30),
    _Spec(
      _Kind.poster,
      [0xFF4A1C, 0xFFE9D6],
      words: ['Yes.'],
      caption: 'Edition 01',
    ),
    _Spec(_Kind.orb, [
      0x7CF0C8,
      0x22A893,
      0xFFE2B8,
      0xFF8A3D,
      0xB33F00,
    ], seed: 0.8),
    _Spec(_Kind.arches, [
      0xFFE3C2,
      0xFF4A1C,
      0xFF8A3D,
      0xFFC23D,
      0x3DB2FF,
      0x2346FF,
    ]),
    _Spec(_Kind.pills, [
      0x8E7BFF,
      0x4B2AE8,
      0xFFF6B0,
      0xFFD23F,
      0xD69A00,
      0xFFC4E6,
      0xFF5FC8,
      0xB01682,
      0xFFFFFF,
      0xE6E6F0,
      0x9A9AB8, //
    ]),
    _Spec(_Kind.checker, [0xFF8A3D, 0xFFB067, 0xFFFBD6, 0xFFE14D]),
    _Spec(_Kind.ring, [0x2346FF, 0x111A66, 0xFFF3C4, 0xFFC23D, 0xC27A00]),
    _Spec(_Kind.landscape, [
      0x1BC7FF,
      0xFFB6E1,
      0xFFE9A8,
      0xFFFFFF,
      0xFF8FB8,
      0xE0457B,
      0x8E1F4F,
    ], seed: 0.35),
  ],
  [
    _Spec(_Kind.landscape, [
      0x3A1C71,
      0xD76D77,
      0xFFAF7B,
      0xFFE8C8,
      0x9B4F96,
      0x5E2D79,
      0x2E1450,
    ], seed: 0.45),
    _Spec(_Kind.flower, [
      0x3B5BFF,
      0xFFFFFF,
      0xE8ECFF,
      0xA9B6FF,
      0xFFD9A0,
      0xFF8A3D,
      0xC2410C,
    ], seed: 0.5),
    _Spec(_Kind.arches, [
      0x2B2D6E,
      0xFFB3C7,
      0xFFD6A5,
      0xFDFFB6,
      0xCAFFBF,
      0x9BF6FF,
    ]),
    _Spec(_Kind.landscape, [
      0x5CCBFF,
      0xB7F0FF,
      0xFFF4C2,
      0xFFFFFF,
      0x7EE08A,
      0x2FB36B,
      0x147A4A,
    ], seed: 0.25),
    _Spec(_Kind.flower, [
      0xFFD6E8,
      0xFFC27A,
      0xFF7A00,
      0xC24A00,
      0xC6A8FF,
      0x6B2BFF,
      0x3A0CA3,
    ], seed: 0.0),
    _Spec(_Kind.checker, [0x1BB55C, 0x139447, 0xFFC4F0, 0xFF4FD8]),
    _Spec(_Kind.landscape, [
      0x0B1340,
      0x24308A,
      0x5E4BC9,
      0xFFF6C8,
      0x2A2F7A,
      0x1A1D52,
      0x0D0F33,
    ], seed: 0.22),
    _Spec(_Kind.arches, [
      0xFF5B3A,
      0xFFE14D,
      0xFFFFFF,
      0x2346FF,
      0x7C3AED,
      0xFFB3C7,
    ]),
    _Spec(_Kind.flower, [
      0x1E1B3A,
      0xFFE38A,
      0xFFC23D,
      0xC27A00,
      0xFFB3C7,
      0xFF4F8B,
      0xA3164A,
    ], seed: 0.3),
    _Spec(_Kind.checker, [0x2346FF, 0x1B37CC, 0xFFFBD6, 0xFFC23D]),
  ],
  [
    _Spec(
      _Kind.poster,
      [0xFF2D2D, 0xFFF1E0],
      words: ['BOLD'],
      caption: 'Weight 900',
    ),
    _Spec(
      _Kind.poster,
      [0x22C55E, 0x0B3D1E],
      words: ['Aa'],
      caption: 'Specimen',
    ),
    _Spec(
      _Kind.poster,
      [0x2346FF, 0xFFE14D],
      words: ['GO!'],
      caption: 'Vol. 03',
    ),
    _Spec(_Kind.poster, [0xFF8A00, 0x1A1A1A], words: ['47'], caption: 'No. 47'),
    _Spec(
      _Kind.poster,
      [0xF5F0E6, 0xE63B2E],
      words: ['Big', 'Idea'],
      caption: 'Display',
    ),
    _Spec(
      _Kind.poster,
      [0xFF5FC8, 0x2A0A3C],
      words: ['ZINE'],
      caption: 'Issue 12',
    ),
    _Spec(
      _Kind.poster,
      [0xFFE14D, 0x1A1A1A],
      words: ['Type', 'Set'],
      caption: 'Grotesk',
    ),
    _Spec(
      _Kind.poster,
      [0x7C3AED, 0xF5F0E6],
      words: ['Néo'],
      caption: 'Studio',
    ),
    _Spec(
      _Kind.poster,
      [0x00C2A8, 0x062A26],
      words: ['Hello'],
      caption: 'Sans Serif',
    ),
    _Spec(
      _Kind.poster,
      [0xFFB3C7, 0xB0005E],
      words: ['Wow'],
      caption: 'Headline',
    ),
  ],
  [
    _Spec(_Kind.orb, [
      0xFF7AC6,
      0xFFB8DD,
      0xC9E4FF,
      0x3D7BFF,
      0x1238A8,
    ], seed: 0.2),
    _Spec(_Kind.ring, [0x1C1C3A, 0x3A2B8F, 0xFFF0C2, 0xFFB547, 0xB8620B]),
    _Spec(_Kind.blob, [
      0xF2F2F5,
      0xD5D5E0,
      0xF3C8FF,
      0xB15CFF,
      0x5B1AA8,
    ], seed: 2.1),
    _Spec(_Kind.pills, [
      0x22D3EE,
      0x0284C7,
      0xFFFFFF,
      0xF0F0F5,
      0xA0A0B8,
      0xFFE1A8,
      0xFF8A3D,
      0xB33F00,
      0xC4F5D0,
      0x34D399,
      0x047857, //
    ]),
    _Spec(_Kind.ring, [0xFFD84D, 0xFF9F1C, 0xFFD1EE, 0xFF4FB3, 0xA3006B]),
    _Spec(_Kind.orb, [
      0x4B1FD1,
      0x7B5CFF,
      0xF4FFC2,
      0xB8F02A,
      0x5A8A00,
    ], seed: 0.9),
    _Spec(_Kind.blob, [
      0x0F172A,
      0x1E293B,
      0xC2FFF2,
      0x2EE6C5,
      0x0B7A6A,
    ], seed: 4.0),
    _Spec(_Kind.pills, [
      0xFF5B3A,
      0xFF9575,
      0xFFF6B0,
      0xFFD23F,
      0xD69A00,
      0xC9E4FF,
      0x3D7BFF,
      0x1238A8,
      0xFFFFFF,
      0xEDEDF5,
      0x9A9AB8, //
    ]),
    _Spec(_Kind.orb, [
      0xFFE14D,
      0xFFB800,
      0xFFD1EE,
      0xFF4FB3,
      0xA3006B,
    ], seed: 0.7),
    _Spec(_Kind.blob, [
      0xFF6A3D,
      0xFF9E7A,
      0xFFF6B0,
      0xFFD23F,
      0xC28E00,
    ], seed: 5.3),
  ],
];

/// The card artworks: a sharp picture per card and category (rounded, with a hairline), and a tiny
/// image of the first category's that, drawn large, reads as a blur while the cards bloom in.
/// Built once and dropped when fonts change (the posters hold text).
class GlowSearchSplashArt {
  GlowSearchSplashArt._(this.sharp, this.soft);

  /// `sharp[category][card]`, in card points (0...w, 0...h).
  final List<List<ui.Picture>> sharp;

  /// `soft[card]`, about 9 % of the card's size in pixels.
  final List<ui.Image> soft;

  static GlowSearchSplashArt? _shared;
  static bool _watching = false;

  static GlowSearchSplashArt get shared {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(_drop);
    }
    return _shared ??= _make();
  }

  static void _drop() {
    final art = _shared;
    _shared = null;
    if (art == null) return;
    for (final row in art.sharp) {
      for (final p in row) {
        p.dispose();
      }
    }
    for (final i in art.soft) {
      i.dispose();
    }
  }

  static GlowSearchSplashArt _make() {
    const cards = GlowSearchSplashCard.all;
    final sharp = [
      for (final specs in _categories)
        [
          for (final card in cards)
            () {
              final recorder = ui.PictureRecorder();
              final canvas = Canvas(recorder);
              final bounds = Rect.fromLTWH(0, 0, card.width, card.height);
              canvas.save();
              canvas.clipRRect(
                RRect.fromRectAndRadius(
                  bounds,
                  const Radius.circular(GlowSearchSplashCard.radius),
                ),
              );
              _Painter(
                canvas,
                card.width,
                card.height,
              ).paint(specs[card.artIndex]);
              canvas.restore();
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  bounds.deflate(.5),
                  const Radius.circular(GlowSearchSplashCard.radius - .5),
                ),
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1
                  ..color = rgb(0xFFFFFF, .08),
              );
              return recorder.endRecording();
            }(),
        ],
    ];
    final soft = [
      for (final card in cards)
        () {
          final pw = (card.width * .09).roundToDouble(),
              ph = (card.height * .09).roundToDouble();
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          canvas.scale(pw / card.width, ph / card.height);
          _Painter(
            canvas,
            card.width,
            card.height,
          ).paint(_categories[0][card.artIndex]);
          final picture = recorder.endRecording();
          final image = picture.toImageSync(pw.toInt(), ph.toInt());
          picture.dispose();
          return image;
        }(),
    ];
    return GlowSearchSplashArt._(sharp, soft);
  }
}

/// Core Graphics drawing of the artworks, in card coordinates (0...w, 0...h, y down).
class _Painter {
  _Painter(this.g, this.w, this.h);
  final Canvas g;
  final double w, h;
  double get m => math.min(w, h);

  static int shade(int hex, double factor) {
    final r = (((hex >> 16) & 255) * factor).toInt(),
        gr = (((hex >> 8) & 255) * factor).toInt();
    final b = ((hex & 255) * factor).toInt();
    return (r << 16) | (gr << 8) | b;
  }

  static List<double>? _stops(List<Color> colors, List<double>? stops) {
    if (stops != null) return stops;
    if (colors.length <= 2) return null;
    return [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];
  }

  void linear(
    Path path,
    List<Color> colors,
    List<double>? stops,
    Offset start,
    Offset end,
  ) {
    g.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          start,
          end,
          colors,
          _stops(colors, stops),
        ),
    );
  }

  void radial(
    Path path,
    List<Color> colors,
    List<double>? stops,
    Offset center,
    double radius,
  ) {
    g.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          colors,
          _stops(colors, stops),
        ),
    );
  }

  void fill(Path path, Color color) => g.drawPath(path, Paint()..color = color);
  Path circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
  Path oval(double x, double y, double rx, double ry) =>
      Path()..addOval(Rect.fromLTRB(x - rx, y - ry, x + rx, y + ry));
  Path get all => Path()..addRect(Rect.fromLTWH(0, 0, w, h));
  Color c(int hex, [double alpha = 1]) => rgb(hex, alpha);
  static final _white = rgb(0xFFFFFF), _black = rgb(0);
  Color white(double a) => _white.withValues(alpha: a);
  Color black(double a) => _black.withValues(alpha: a);

  void shadow(double x, double y, double rx, double ry, double alpha) => radial(
    oval(x, y, rx, ry),
    [black(alpha), black(0)],
    null,
    Offset(x, y),
    rx,
  );

  /// A glossy sphere lit from the upper left.
  void sphere(double x, double y, double r, int hi, int base, int deep) {
    radial(
      circle(x, y, r),
      [c(hi), c(base), c(deep)],
      const [0, .5, 1],
      Offset(x - .35 * r, y - .4 * r),
      1.45 * r,
    );
    final hx = x - .36 * r, hy = y - .42 * r;
    radial(
      circle(hx, hy, .26 * r),
      [white(.85), white(0)],
      null,
      Offset(hx, hy),
      .26 * r,
    );
  }

  Path _roundRect(double x, double y, double rw, double rh, double r) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x, y, rw, rh), Radius.circular(r)),
    );

  void paint(_Spec spec) {
    final k = spec.colors;
    switch (spec.kind) {
      case _Kind.orb:
        linear(all, [c(k[0]), c(k[1])], null, Offset.zero, Offset(0, h));
        final r = m * .32, x = w * .5, y = h * .5;
        shadow(x, y + r * 1.04, r * 1.05, r * .18, .38);
        sphere(x, y, r, k[2], k[3], k[4]);
        if (spec.seed > .5) sphere(w * .78, h * .2, m * .12, k[2], k[3], k[4]);
      case _Kind.blob:
        linear(all, [c(k[0]), c(k[1])], null, Offset.zero, Offset(w, h));
        final r = m * .36, x = w * .5, y = h * .5;
        final path = Path();
        for (var i = 0; i < 120; i++) {
          final a = i / 120 * 2 * math.pi;
          final rr =
              r *
              (1 +
                  .13 * math.sin(3 * a + spec.seed) +
                  .07 * math.sin(5 * a + 2 * spec.seed) +
                  .04 * math.cos(2 * a));
          final px = x + rr * math.cos(a), py = y + rr * math.sin(a);
          if (i == 0) {
            path.moveTo(px, py);
          } else {
            path.lineTo(px, py);
          }
        }
        path.close();
        shadow(x, y + r * 1.12, r * .9, r * .14, .3);
        radial(
          path,
          [c(k[2]), c(k[3]), c(k[4])],
          const [0, .48, 1],
          Offset(x - .3 * r, y - .38 * r),
          1.5 * r,
        );
        final hx = x - .34 * r, hy = y - .4 * r;
        radial(
          circle(hx, hy, .3 * r),
          [white(.7), white(0)],
          null,
          Offset(hx, hy),
          .3 * r,
        );
      case _Kind.flower:
        fill(all, c(k[0]));
        final x = w * .5, y = h * .5, l = m * .34;
        radial(
          circle(x, y, m * .6),
          [white(.35), white(0)],
          null,
          Offset(x, y),
          m * .6,
        );
        final sx = x + l * .12, sy = y + l * .18;
        radial(
          circle(sx, sy, l * 1.15),
          [black(.22), black(0)],
          null,
          Offset(sx, sy),
          l * 1.15,
        );
        for (var i = 0; i < 6; i++) {
          g
            ..save()
            ..translate(x, y)
            ..rotate((spec.seed * 60 + i * 60) * math.pi / 180);
          final petal = Path()
            ..addOval(Rect.fromLTWH(-.31 * l, -1.02 * l, .62 * l, .84 * l));
          radial(
            petal,
            [c(k[3]), c(k[2]), c(k[1])],
            const [0, .45, 1],
            Offset(0, -.12 * l),
            1.0 * l,
          );
          g.restore();
        }
        final r = .3 * l;
        radial(
          circle(x, y, r),
          [c(k[4]), c(k[5]), c(k[6])],
          const [0, .5, 1],
          Offset(x - .1 * l, y - .12 * l),
          .42 * l,
        );
        final hx = x - .32 * r, hy = y - .36 * r;
        radial(
          circle(hx, hy, .3 * r),
          [white(.7), white(0)],
          null,
          Offset(hx, hy),
          .3 * r,
        );
      case _Kind.poster:
        fill(all, c(k[0]));
        fill(circle(w * .86, h * .07 + 6, 5), c(k[1]));
        final caption = textPainter(
          spec.caption,
          typeStyle(
            10,
            c(k[1], .85),
            weight: FontWeight.w600,
            family: 'CupertinoSystemText',
          ),
        );
        paintBaseline(g, caption, w * .07, h * .07 + 10);
        fill(
          Path()..addRect(Rect.fromLTWH(w * .07, h * .07 + 17, w * .86, 1)),
          c(k[1], .5),
        );
        TextStyle style(double size) => typeStyle(
          size,
          c(k[1]),
          weight: FontWeight.w900,
          family: 'CupertinoSystemDisplay',
        );
        var widest = 1.0;
        for (final word in spec.words) {
          widest = math.max(widest, textPainter(word, style(100)).width);
        }
        final n = spec.words.length.toDouble();
        final size = math.min(100 * w * .86 / widest, h * .62 / (n * .82));
        final last = h - w * .08;
        for (var i = 0; i < spec.words.length; i++) {
          final baseline = last - (n - 1 - i) * size * .84;
          paintBaseline(
            g,
            textPainter(spec.words[i], style(size)),
            w * .07,
            baseline,
          );
        }
      case _Kind.landscape:
        linear(
          all,
          [c(k[0]), c(k[1]), c(k[2])],
          null,
          Offset.zero,
          Offset(0, h),
        );
        final sx = w * .64, sy = h * spec.seed;
        radial(
          circle(sx, sy, w * .42),
          [c(k[3], .55), c(k[3], 0)],
          null,
          Offset(sx, sy),
          w * .42,
        );
        fill(circle(sx, sy, w * .13), c(k[3]));
        for (var layer = 0; layer < 3; layer++) {
          final top = h * (.56 + .12 * layer),
              amp = h * .035 * (1 - .2 * layer);
          final freq = 1.2 + .5 * layer, phase = layer * 1.7 + spec.seed * 3;
          final path = Path()..moveTo(0, h);
          for (var j = 0; j <= 40; j++) {
            final u = j / 40;
            path.lineTo(
              w * u,
              top + amp * math.sin(u * 2 * math.pi * freq + phase),
            );
          }
          path
            ..lineTo(w, h)
            ..close();
          final hill = k[4 + layer];
          linear(
            path,
            [c(hill), c(shade(hill, .7))],
            null,
            Offset(0, top - amp),
            Offset(0, h),
          );
        }
      case _Kind.arches:
        fill(all, c(k[0]));
        fill(circle(w * .24, h * .2, m * .08), c(k[1]));
        final r0 = w * .62;
        for (var i = 0; i < 5; i++) {
          fill(circle(w * .5, h * .97, r0 * (1 - i * .17)), c(k[1 + i]));
        }
        fill(circle(w * .5, h * .97, r0 * .15), c(k[0]));
      case _Kind.checker:
        fill(all, c(k[0]));
        final s = w / 6;
        final checks = Paint()..color = c(k[1]);
        for (var row = 0; row < (h / s).ceil(); row++) {
          for (var col = 0; col < 6; col++) {
            if ((row + col).isEven)
              g.drawRect(Rect.fromLTWH(col * s, row * s, s, s), checks);
          }
        }
        final x = w * .5, y = h * .46, r = w * .3;
        radial(
          circle(x, y, r * 1.6),
          [c(k[3], .5), c(k[3], 0)],
          null,
          Offset(x, y),
          r * 1.6,
        );
        radial(
          circle(x, y, r),
          [c(k[2]), c(k[3])],
          null,
          Offset(x - .3 * r, y - .35 * r),
          1.4 * r,
        );
      case _Kind.pills:
        linear(all, [c(k[0]), c(k[1])], null, Offset.zero, Offset(0, h));
        final l = w * .64, t = w * .22;
        const spots = [(.40, .28), (.60, .52), (.40, .76)];
        for (var i = 0; i < 3; i++) {
          g
            ..save()
            ..translate(w * spots[i].$1, h * spots[i].$2)
            ..rotate(-35 * math.pi / 180);
          fill(
            _roundRect(-l / 2 + t * .12, -t / 2 + t * .28, l, t, t / 2),
            black(.2),
          );
          final body = _roundRect(-l / 2, -t / 2, l, t, t / 2);
          linear(
            body,
            [c(k[2 + i * 3]), c(k[3 + i * 3]), c(k[4 + i * 3])],
            const [0, .45, 1],
            Offset(0, -t / 2),
            Offset(0, t / 2),
          );
          fill(
            _roundRect(
              -l / 2 + t * .4,
              -t * .33,
              l - t * .8,
              t * .13,
              t * .065,
            ),
            white(.6),
          );
          g.restore();
        }
      case _Kind.ring:
        linear(all, [c(k[0]), c(k[1])], null, Offset.zero, Offset(0, h));
        final x = w * .5, y = h * .5, ro = m * .36, ri = m * .17;
        shadow(x, y + ro * 1.02, ro * .95, ro * .16, .3);
        final ring = Path()
          ..fillType = PathFillType.evenOdd
          ..addPath(circle(x, y, ro), Offset.zero)
          ..addPath(circle(x, y, ri), Offset.zero);
        linear(
          ring,
          [c(k[2]), c(k[3]), c(k[4])],
          const [0, .5, 1],
          Offset(x - ro, y - ro),
          Offset(x + ro, y + ro),
        );
        g.drawCircle(
          Offset(x, y),
          ri + (ro - ri) * .12,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (ro - ri) * .25
            ..color = c(k[4], .35),
        );
        final arc = Path(), mid = (ro + ri) / 2;
        for (var j = 0; j <= 20; j++) {
          final a = (200 + 55 * j / 20) * math.pi / 180;
          final px = x + mid * math.cos(a), py = y + mid * math.sin(a);
          if (j == 0) {
            arc.moveTo(px, py);
          } else {
            arc.lineTo(px, py);
          }
        }
        g.drawPath(
          arc,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = (ro - ri) * .2
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = white(.65),
        );
    }
  }
}
