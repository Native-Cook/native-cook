import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/*
 Paper Cut Diorama Splash — layout and the six layers of cut paper (Swift
 `PaperCutDioramaSplashArt`), each baked once into its own image at 2x with the soft shadow it
 throws, plus the bloom of the cut-out logo. Back to front: a dusk sky with a paper moon and stars,
 far lavender hills, a row of teal pines, a meadow with a winding river, a grass edge, and the
 cream front frame with an arched window, the logo door and the wordmark "Fable" cut through it.
 Layers are 30 pt wider than the screen each side and run 40 pt past the bottom.
 */

abstract final class PaperCutPalette {
  static final bg = rgb(0xEFE6D6);
  static final ink = rgb(0x2A2230);
  static final mute = rgb(0x2A2230, .58);
  static final rust = rgb(0xB0663E);
}

Color _rgba(double r, double g, double b, double a) =>
    Color.from(alpha: a, red: r / 255, green: g / 255, blue: b / 255);

/// Where everything sits (Swift `PaperCutDioramaSplashLayout`).
class PaperCutLayout {
  PaperCutLayout(this.w, this.h, this.top, this.bottom) {
    x0 = 26;
    x1 = w - 26;
    r = (x1 - x0) / 2;
    winTop = top + 34;
    winBottom = math.max(winTop + r + 120, h * .67);
    const ew = 50.0, eh = 68.0;
    final ey = winBottom + 26;
    emblem = Rect.fromLTWH(w / 2 - ew / 2, ey, ew, eh);
    wordY = ey + eh + 60;
    tagY = ey + eh + 92;
  }

  final double w, h, top, bottom;
  late final double x0, x1, winTop, winBottom, r, wordY, tagY;
  late final Rect emblem;

  /// The point every layer scales about: inside the logo's door.
  double get ex => emblem.center.dx;
  double get ey => emblem.top + emblem.height * .62;

  bool same(PaperCutLayout o) =>
      o.w == w && o.h == h && o.top == top && o.bottom == bottom;
}

/// One baked layer and where it lies on screen.
class PaperCutLayer {
  PaperCutLayer(this.image, this.rect);
  final ui.Image image;
  final Rect rect;
}

abstract final class PaperCutArt {
  static const pad = 30.0;
  static const scale = 2.0;

  static double hash(double n) {
    final v = math.sin(n * 91.345 + 7.13) * 43758.5453;
    return v - v.floorToDouble();
  }

  static ui.Image? _grain;

  /// A 128 px tile of seeded grain (light, so a multiply darkens a little), drawn 64 pt wide.
  static ui.Image get grain => _grain ??= _makeGrain();

  static ui.Image _makeGrain() {
    const n = 128;
    final buckets = List<List<double>>.generate(256, (_) => <double>[]);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final h = math.sin(x * 12.9898 + y * 78.233) * 43758.5453;
        final v = (110 + (h - h.floorToDouble()) * 145).clamp(0, 255).toInt();
        buckets[v]
          ..add(x + .5)
          ..add(y + .5);
      }
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = false;
    for (var v = 0; v < 256; v++) {
      final b = buckets[v];
      if (b.isEmpty) continue;
      paint.color = Color.fromARGB(255, v, v, v);
      canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(b), paint);
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(n, n);
    picture.dispose();
    return image;
  }

  /// Multiplies the grain over everything drawn in the current clip at [alpha].
  static void drawGrain(Canvas c, Rect area, double alpha) {
    final m = Float64List(16)
      ..[0] = .5
      ..[5] = .5
      ..[10] = 1
      ..[15] = 1;
    c.drawRect(
      area,
      Paint()
        ..color = Color.fromRGBO(255, 255, 255, alpha)
        ..blendMode = BlendMode.multiply
        ..shader = ImageShader(grain, TileMode.repeated, TileMode.repeated, m),
    );
  }

  // MARK: shapes

  /// An arch: straight sides from [bottom] up to the half circle over the top.
  static Path arch(double x0, double x1, double top, double bottom) {
    final r = (x1 - x0) / 2, cx = x0 + r, cy = top + r;
    final p = Path()
      ..moveTo(x0, bottom)
      ..lineTo(x0, cy);
    for (var i = 1; i <= 96; i++) {
      final th = math.pi * (1 + i / 96);
      p.lineTo(cx + r * math.cos(th), cy + r * math.sin(th));
    }
    return p
      ..lineTo(x1, bottom)
      ..close();
  }

  static Path windowPath(PaperCutLayout l) =>
      arch(l.x0, l.x1, l.winTop, l.winBottom);
  static Path doorPath(PaperCutLayout l) =>
      arch(l.emblem.left, l.emblem.right, l.emblem.top, l.emblem.bottom);

  static const _plain = [
    ui.FontFeature.disable('liga'),
    ui.FontFeature.disable('calt'),
  ];

  /// "Fable" in Georgia Bold 46, centred, its baseline at wordY.
  static void paintWord(Canvas c, PaperCutLayout l, Paint foreground) {
    final painter = TextPainter(
      text: TextSpan(
        text: 'Fable',
        style: TextStyle(
          fontFamily: 'Georgia',
          fontFamilyFallback: const ['Georgia-Bold', 'serif'],
          fontWeight: FontWeight.w700,
          fontSize: 46,
          fontFeatures: _plain,
          foreground: foreground,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    paintBaseline(c, painter, l.w / 2 - painter.width / 2, l.wordY);
    painter.dispose();
  }

  // MARK: baking helpers

  static ui.Image _bake(Rect rect, void Function(Canvas c) body) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.scale(scale);
    c.translate(-rect.left, -rect.top);
    body(c);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (rect.width * scale).ceil(),
      (rect.height * scale).ceil(),
    );
    picture.dispose();
    return image;
  }

  /// A layer surface from screen y to 40 pt past the bottom, 30 pt wider each side.
  static PaperCutLayer _surface(
    PaperCutLayout l,
    double y,
    void Function(Canvas c) body,
  ) {
    final rect = Rect.fromLTWH(-pad, y, l.w + pad * 2, l.h + 40 - y);
    return PaperCutLayer(_bake(rect, body), rect);
  }

  /// Fills the current clip with a vertical gradient.
  static void _vgrad(
    Canvas c,
    Rect area,
    double y0,
    double y1,
    List<int> colors,
    List<double> stops,
  ) {
    c.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), [
          for (final h in colors) rgb(h),
        ], stops),
    );
  }

  /// A cut-paper shape: its blurred shadow (σ 7, 3 pt up as in Swift), the paper, grain, a lit edge.
  static void _paper(
    Canvas c,
    Path path, {
    double shadow = .32,
    bool lit = true,
    required void Function(Canvas c, Rect area) fill,
  }) {
    c.save();
    c.translate(0, -3);
    c.drawPath(
      path,
      Paint()
        ..color = _rgba(24, 16, 30, shadow)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    c.restore();
    final area = path.getBounds().inflate(2);
    c.save();
    c.clipPath(path);
    fill(c, area);
    drawGrain(c, area, .1);
    if (lit) {
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _rgba(255, 248, 236, .22),
      );
    }
    c.restore();
  }

  static Path _ridge(PaperCutLayout l, double Function(double x) y0) {
    final p = Path()..moveTo(-pad, l.h + 40);
    for (var x = -pad; x <= l.w + pad; x += 6) {
      p.lineTo(x, y0(x));
    }
    return p
      ..lineTo(l.w + pad, l.h + 40)
      ..close();
  }

  // MARK: the diorama

  /// The six layers, back to front, and the logo's bloom.
  static (List<PaperCutLayer>, PaperCutLayer) bake(PaperCutLayout l) {
    final w = l.w;
    final span = l.winBottom - l.winTop;
    double at(double f) => l.winTop + span * f;
    final layers = <PaperCutLayer>[];

    // 1. Sky with a paper moon and stars.
    layers.add(
      _surface(l, l.winTop - 60, (c) {
        final sky = Rect.fromLTWH(
          -pad,
          l.winTop - 60,
          w + pad * 2,
          l.h + 100 - l.winTop,
        );
        _vgrad(
          c,
          sky,
          l.winTop,
          l.winBottom,
          [0x26315A, 0x5B4F86, 0xB07A9C, 0xF0AE88, 0xF7D3A4],
          [0, .32, .55, .78, 1],
        );
        final my = at(.4);
        final moon = Path()
          ..addOval(Rect.fromLTWH(w * .67 - 30, my - 30, 60, 60));
        _paper(
          c,
          moon,
          shadow: .25,
          fill: (c, a) => _vgrad(
            c,
            a,
            my - 30,
            my + 30,
            [0xFFF4DC, 0xFBE3BC, 0xF4D2A4],
            [0, .6, 1],
          ),
        );
        for (var i = 0; i < 9; i++) {
          final x = 46 + hash(i.toDouble()) * (w - 92);
          final y = l.winTop + 30 + hash(i + 9.0) * span * .32;
          final r = 2.2 + hash(i + 19.0) * 3.2;
          final s = Path()
            ..moveTo(x, y - r * 2)
            ..quadraticBezierTo(x, y, x + r * 2, y)
            ..quadraticBezierTo(x, y, x, y + r * 2)
            ..quadraticBezierTo(x, y, x - r * 2, y)
            ..quadraticBezierTo(x, y, x, y - r * 2)
            ..close();
          _paper(
            c,
            s,
            shadow: .2,
            fill: (c, a) => c.drawRect(a, Paint()..color = rgb(0xF7E7C6)),
          );
        }
      }),
    );

    // 2. Far hills.
    layers.add(
      _surface(l, at(.5) - 20, (c) {
        final path = _ridge(l, (x) {
          final dx = x - w * .3;
          return at(.6) +
              16 * math.sin(x / 52 + 1) +
              9 * math.sin(x / 23 + .4) -
              22 * math.exp(-dx * dx / 3000);
        });
        _paper(
          c,
          path,
          fill: (c, a) => _vgrad(
            c,
            a,
            at(.55),
            at(.8),
            [0x9A8BC0, 0x7F74A8, 0x6A6394],
            [0, .5, 1],
          ),
        );
      }),
    );

    // 3. A row of pines on a low ridge.
    layers.add(
      _surface(l, at(.52), (c) {
        double base(double x) => at(.71) + 9 * math.sin(x / 41 + 2.2);
        final p = Path()..moveTo(-pad, l.h + 40);
        for (var x = -pad; x <= w + pad; x += 4) {
          p.lineTo(x, base(x));
        }
        p
          ..lineTo(w + pad, l.h + 40)
          ..close();
        for (var i = 0; i * 23 - pad < w + pad; i++) {
          final tx = -pad + i * 23 + hash(i + 3.0) * 8;
          final h =
              34 +
              hash(i + 31.0) * 52 * (tx > w * .38 && tx < w * .62 ? .55 : 1);
          final y = base(tx) + 4;
          final tw0 = 9 + h * .2;
          // Three tiers of a paper pine.
          for (var k = 0; k < 3; k++) {
            final ty = y - h + k * h * .28;
            final tw = tw0 * (.55 + k * .28);
            p
              ..moveTo(tx, ty)
              ..lineTo(tx + tw, ty + h * .42)
              ..lineTo(tx - tw, ty + h * .42)
              ..close();
          }
          p.addRect(Rect.fromLTWH(tx - 1.5, y - 6, 3, 8));
        }
        // Overlapping tiers: non-zero fill, no lit edge.
        _paper(
          c,
          p,
          lit: false,
          fill: (c, a) => _vgrad(
            c,
            a,
            at(.55),
            at(.8),
            [0x3F6470, 0x34545F, 0x2B4652],
            [0, .5, 1],
          ),
        );
      }),
    );

    // 4. Meadow with a winding river.
    final meadowTop = at(.735);
    layers.add(
      _surface(l, meadowTop - 20, (c) {
        double edge(double x) =>
            meadowTop + 7 * math.sin(x / 60 + 2) + 4 * math.sin(x / 19);
        _paper(
          c,
          _ridge(l, edge),
          fill: (c, a) => _vgrad(
            c,
            a,
            meadowTop,
            l.winBottom + 60,
            [0x7E9C68, 0x678A57, 0x4F7347],
            [0, .5, 1],
          ),
        );
        final vx = w * .44;
        final vy = edge(vx) + 2;
        final yb = l.h + 40;
        final river = Path()
          ..moveTo(vx - 3, vy)
          ..cubicTo(vx - 26, vy + 20, w * .7, vy + 40, w * .5, vy + 70)
          ..cubicTo(w * .3, vy + 100, w * .18, vy + 120, w * .08, yb)
          ..lineTo(w * .62, yb)
          ..cubicTo(w * .5, vy + 130, w * .6, vy + 100, w * .74, vy + 66)
          ..cubicTo(w * .86, vy + 38, vx + 26, vy + 18, vx + 3, vy)
          ..close();
        _paper(
          c,
          river,
          shadow: .22,
          fill: (c, a) => _vgrad(
            c,
            a,
            vy,
            l.winBottom,
            [0xB4D5D9, 0x86B7C6, 0x5F94AB],
            [0, .4, 1],
          ),
        );
        c.save();
        c.clipPath(river);
        final ripples = Path();
        for (var i = 0; i < 7; i++) {
          final y = vy + 18 + i * 16;
          final x = w * (.48 + .12 * math.sin(i * 1.7) - i * .03);
          ripples
            ..moveTo(x - 14, y)
            ..lineTo(x + 14, y + 1);
        }
        c.drawPath(
          ripples,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = _rgba(255, 250, 238, .55),
        );
        c.restore();
      }),
    );

    // 5. Grass edge with blades.
    final grassTop = at(.925);
    layers.add(
      _surface(l, grassTop - 40, (c) {
        final p = Path()..moveTo(-pad, l.h + 40);
        var i = 0;
        for (var x = -pad; x <= w + pad; x += 9) {
          final g = grassTop + 10 * math.sin(x / 70 + .6);
          final h = 8 + hash(i + 7.0) * 20;
          final lean = (hash(i + 77.0) - .5) * 7;
          p
            ..lineTo(x, g)
            ..lineTo(x + 4.5 + lean, g - h)
            ..lineTo(x + 9, g);
          i++;
        }
        p
          ..lineTo(w + pad, l.h + 40)
          ..close();
        _paper(
          c,
          p,
          shadow: .38,
          fill: (c, a) => _vgrad(
            c,
            a,
            grassTop - 20,
            l.h,
            [0x3E6545, 0x2F5137, 0x22402B],
            [0, .3, 1],
          ),
        );
      }),
    );

    // 6. The front frame: cream paper with the window, the door and the wordmark cut out.
    final window = windowPath(l);
    final door = doorPath(l);
    layers.add(
      _surface(l, 0, (c) {
        final full = Rect.fromLTWH(-pad, 0, w + pad * 2, l.h + 40);
        c.saveLayer(full, Paint());
        _vgrad(c, full, 0, l.h, [0xF6EEDF, 0xF1E6D3, 0xE8DAC2], [0, .6, 1]);
        drawGrain(c, full, .09);
        final clear = Paint()..blendMode = BlendMode.clear;
        c
          ..drawPath(window, clear)
          ..drawPath(door, clear);
        // The word is cut through a dstOut layer of opaque glyphs, not by drawing the text with
        // BlendMode.clear: Impeller (iOS) drops a clear text draw, so the letters never opened.
        c.saveLayer(
          Rect.fromLTRB(-pad, l.wordY - 70, w + pad, l.wordY + 30),
          Paint()..blendMode = BlendMode.dstOut,
        );
        paintWord(c, l, Paint()..color = const Color(0xFF000000));
        c.restore();
        c.restore();
        // The frame's own shadow falling inwards on the scene, and a lit lip on the cut edge.
        c.save();
        c.clipPath(window);
        c.translate(0, 4);
        c.drawPath(
          window,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14
            ..color = _rgba(30, 18, 24, .42)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
        );
        c.restore();
        final lip = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _rgba(255, 252, 244, .85);
        c
          ..drawPath(window, lip)
          ..drawPath(door, lip);
        // The tagline, tracked 2.2 pt per letter.
        final style = TextStyle(
          fontFamily: systemFamily(13),
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: _rgba(120, 96, 70, .8),
        );
        const tagline = 'STORIES FOR SMALL HOURS';
        final glyphs = [
          for (var k = 0; k < tagline.length; k++)
            TextPainter(
              text: TextSpan(text: tagline[k], style: style),
              textDirection: TextDirection.ltr,
              textScaler: TextScaler.noScaling,
            )..layout(),
        ];
        var total = 0.0;
        for (final g in glyphs) {
          total += g.width + 2.2;
        }
        var tx = w / 2 - total / 2;
        for (final g in glyphs) {
          paintBaseline(c, g, tx, l.tagY);
          tx += g.width + 2.2;
          g.dispose();
        }
      }),
    );

    // The light through the cut-outs, blurred (σ 12), screened over the frame.
    final glowRect = door
        .getBounds()
        .expandToInclude(
          Rect.fromLTRB(l.w / 2 - 80, l.wordY - 46, l.w / 2 + 80, l.wordY + 14),
        )
        .inflate(12 * 3 + 2);
    final glowColor = _rgba(255, 170, 90, .85);
    final bloom = PaperCutLayer(
      _bake(glowRect, (c) {
        c.saveLayer(
          glowRect,
          Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        );
        c.drawPath(door, Paint()..color = glowColor);
        paintWord(c, l, Paint()..color = glowColor);
        c.restore();
      }),
      glowRect,
    );
    return (layers, bloom);
  }
}
