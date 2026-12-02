import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'tubes.dart';

/// The wall shader, loaded once.
abstract final class NeonSignFlickerResources {
  static ui.FragmentProgram? wall;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    wall = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/neon_sign_flicker/neon_sign_wall.frag',
    );
  }();
}

abstract final class NsfMetrics {
  static const core = [0xff6fae, 0x45dcff, 0xffc061, 0xd4ff70];
  static const hot = [0xffe6f1, 0xc9f6ff, 0xfff3da, 0xf7ffe2];
  static const haloGain = [1.0, .5, .85, .9];
  static const halo = [0xff2d7c, 0x14c4ff, 0xff8a1c, 0x8cff26];
  static const unlit = [0x4a3440, 0x2f4650, 0x4d4234, 0x3f4a32];
  static const spill = [
    [1.0, .2, .48],
    [.1, .62, 1.0],
    [1.0, .5, .14],
  ];

  static const double tube = 6,
      coreWidth = 4.4,
      hotWidth = 1.7,
      capLength = 3.6;
  static const haloLayers = [
    (26.0, 15.0, .3),
    (12.0, 5.5, .55),
    (6.0, 2.0, .85),
  ];
  static const double haloPad = 34, haloScale = 2;
  static const double spillScale = .2, spillMargin = 300;

  static const double panelPadX = 30, panelPadY = 30, panelRadius = 14;
  static const double hang = 96, chainInset = 20, link = 6.4, centerAt = .45;
  static const double maxSwing = .5, rubber = .35, maxSpin = 2, userHold = 4;
  static const int faultyWord = 1, faultyOrder = 2;
  static const int background = 0x0c0908;
}

typedef _M = NsfMetrics;

Color _c(int hex, [double a = 1]) =>
    Color(hex & 0xFFFFFF | (a.clamp(0.0, 1.0) * 255).round() << 24);

/// A SwiftUI blur radius as a Flutter sigma (SwiftUI's radius is the Gaussian's deviation, as in the Kotlin port).
double _sigma(double r) => r;

/// The sign's geometry: the tubes as paths, their electrode ends, the mounts and the panel.
class NsfScene {
  NsfScene._() {
    final (pieces, w, h) = NsfTubes.buildSign();
    this.pieces = pieces;
    paths = [
      for (final p in pieces) [for (final t in p.tubes) _path(t)],
    ];
    panel = Rect.fromLTWH(
      -w / 2 - _M.panelPadX,
      -h / 2 - _M.panelPadY,
      w + 2 * _M.panelPadX,
      h + 2 * _M.panelPadY,
    );
    for (final piece in pieces) {
      final t = piece.tubes[0];
      final n = t.length;
      final ends = <(double, double, double, double)>[
        if (piece.endStart) (t[0], t[1], t[2] - t[0], t[3] - t[1]),
        if (piece.endEnd)
          (t[n - 2], t[n - 1], t[n - 4] - t[n - 2], t[n - 3] - t[n - 1]),
      ];
      for (final (x, y, dx, dy) in ends) {
        final hh = math.sqrt(dx * dx + dy * dy);
        final len = hh == 0 ? 1 : hh;
        caps
          ..moveTo(x, y)
          ..lineTo(x + dx / len * _M.capLength, y + dy / len * _M.capLength);
      }
      final mid = (t.length ~/ 16) * 8;
      mounts.add(Offset(t[mid], t[mid + 1]));
    }
    faulty = pieces.indexWhere(
      (p) => p.word == _M.faultyWord && p.order == _M.faultyOrder,
    );
  }

  static final NsfScene shared = NsfScene._();

  late final List<NsfPiece> pieces;
  late final List<List<Path>> paths;
  final caps = Path();
  final mounts = <Offset>[];
  late final Rect panel;
  late final int faulty;

  static Path _path(List<double> s) {
    final p = Path()..moveTo(s[0], s[1]);
    for (var i = 0; i < s.length; i += 8) {
      p.cubicTo(s[i + 2], s[i + 3], s[i + 4], s[i + 5], s[i + 6], s[i + 7]);
    }
    return p;
  }
}

/// Where the sign hangs on this screen.
class NsfLayout {
  NsfLayout(this.size, double top, Rect panel)
    : pivot = Offset(
        size.width / 2,
        math.max(
          top + 34,
          size.height * _M.centerAt - panel.height / 2 - _M.hang,
        ),
      ),
      pivotLocal = Offset(0, panel.top - _M.hang),
      anchors = [
        Offset(panel.left + _M.chainInset, panel.top + 11),
        Offset(panel.right - _M.chainInset, panel.top + 11),
      ];

  final Size size;
  final Offset pivot, pivotLocal;
  final List<Offset> anchors;

  /// The angle of [p] around the hook, measured from straight down, clockwise.
  double angleOf(Offset p) => math.atan2(-(p.dx - pivot.dx), p.dy - pivot.dy);
}

/// Seeded random in [0, 1): mulberry32 with 32-bit wrapping maths.
class NsfRandom {
  NsfRandom(int seed) : _a = seed & 0xffffffff;
  int _a;

  static int _mul(int a, int b) {
    final al = a & 0xffff, ah = (a >> 16) & 0xffff;
    return ((al * b) + (((ah * b) & 0xffff) << 16)) & 0xffffffff;
  }

  double next() {
    _a = (_a + 0x6d2b79f5) & 0xffffffff;
    var t = _a;
    t = _mul(t ^ (t >> 15), t | 1);
    t ^= (t + _mul(t ^ (t >> 7), t | 61)) & 0xffffffff;
    return ((t ^ (t >> 14)) & 0xffffffff) / 4294967296;
  }
}

/// Every image the sign is drawn with, rendered once when the size is known.
class NsfBakes {
  NsfBakes._(
    this.glows,
    this.glowRects,
    this.spill,
    this.spillRect,
    this.wall,
    this.wallSize,
  );

  final List<ui.Image> glows;
  final List<Rect> glowRects;
  final ui.Image spill;
  final Rect spillRect;
  final ui.Image wall;
  final Size wallSize;

  void dispose() {
    for (final g in glows) {
      g.dispose();
    }
    spill.dispose();
    wall.dispose();
  }

  static ui.Image _render(
    double w,
    double h,
    double scale,
    void Function(Canvas) draw,
  ) {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(scale);
    draw(c);
    final pic = rec.endRecording();
    final img = pic.toImageSync(
      math.max(1, (w * scale).ceil()),
      math.max(1, (h * scale).ceil()),
    );
    pic.dispose();
    return img;
  }

  static Paint _stroke(double width, Color color, {double blur = 0}) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    if (blur > 0)
      p.maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(blur));
    return p;
  }

  static NsfBakes make(NsfScene scene, Size size, double wallScale) {
    final glows = <ui.Image>[];
    final rects = <Rect>[];
    for (var i = 0; i < scene.pieces.length; i++) {
      final piece = scene.pieces[i];
      final b = piece.box;
      final w = b.width + 2 * _M.haloPad, h = b.height + 2 * _M.haloPad;
      glows.add(
        _render(w, h, _M.haloScale, (c) {
          c.translate(_M.haloPad - b.left, _M.haloPad - b.top);
          for (var k = 0; k < _M.haloLayers.length; k++) {
            final (width, blur, alpha) = _M.haloLayers[k];
            final hex = k == _M.haloLayers.length - 1
                ? _M.core[piece.tone]
                : _M.halo[piece.tone];
            final paint = _stroke(
              width,
              _c(hex, alpha * _M.haloGain[piece.tone]),
              blur: blur,
            )..blendMode = BlendMode.plus;
            for (final path in scene.paths[i]) {
              c.drawPath(path, paint);
            }
          }
        }),
      );
      rects.add(Rect.fromLTWH(b.left - _M.haloPad, b.top - _M.haloPad, w, h));
    }

    // The light thrown on the wall, one word per channel, in the sign's frame.
    final box = scene.panel.deflate(_M.panelPadX);
    final x0 = box.left - _M.spillMargin, y0 = box.top - _M.spillMargin;
    final sw = box.width + 2 * _M.spillMargin,
        sh = box.height + 2 * _M.spillMargin;
    const channel = [Color(0xFFFF0000), Color(0xFF00FF00), Color(0xFF0000FF)];
    final spill = _render(sw, sh, _M.spillScale, (c) {
      c
        ..drawRect(
          Rect.fromLTWH(0, 0, sw, sh),
          Paint()..color = const Color(0xFF000000),
        )
        ..translate(-x0, -y0);
      for (var word = 0; word < 3; word++) {
        Rect? bounds;
        for (var i = 0; i < scene.pieces.length; i++) {
          final piece = scene.pieces[i];
          if (piece.word != word) continue;
          for (final path in scene.paths[i]) {
            for (final (width, alpha, blur) in const [
              (34.0, .5, 52.0),
              (18.0, .55, 20.0),
            ]) {
              c.drawPath(
                path,
                _stroke(
                  width,
                  channel[word].withValues(alpha: alpha),
                  blur: blur,
                )..blendMode = BlendMode.plus,
              );
            }
          }
          bounds = bounds == null
              ? piece.box
              : bounds.expandToInclude(piece.box);
        }
        final ctr = bounds!.center;
        c.drawCircle(
          ctr,
          260,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(ctr, 260, [
              channel[word].withValues(alpha: .3),
              const Color(0x00000000),
            ]),
        );
      }
    });
    final spillRect = Rect.fromLTWH(
      x0,
      y0,
      spill.width / _M.spillScale,
      spill.height / _M.spillScale,
    );
    final wall = _render(
      size.width,
      size.height,
      wallScale,
      (c) => _bakeWall(c, size),
    );
    return NsfBakes._(glows, rects, spill, spillRect, wall, size);
  }

  /// The brick wall's own colour, without light: running bond, each brick a little different.
  static void _bakeWall(Canvas c, Size size) {
    final width = size.width, height = size.height;
    final rand = NsfRandom(7121);
    Color rgb3(double r, double g, double b) => Color.fromARGB(
      255,
      r.round().clamp(0, 255),
      g.round().clamp(0, 255),
      b.round().clamp(0, 255),
    );
    final fill = Paint();
    c.drawRect(Offset.zero & size, fill..color = _c(0x7a7166));
    for (var i = 0; i < 1600; i++) {
      final light = rand.next() > .5;
      final x = rand.next() * width, y = rand.next() * height;
      final r = .3 + rand.next() * .6;
      c.drawCircle(
        Offset(x, y),
        r,
        fill..color = _c(light ? 0xa49a8c : 0x4a443d, .5),
      );
    }
    const row = 25.0, mortar = 3.4, brick = 62.0;
    const tones = [
      [150.0, 70.0, 50.0],
      [134.0, 60.0, 44.0],
      [162.0, 84.0, 60.0],
      [120.0, 56.0, 44.0],
      [100.0, 48.0, 40.0],
      [172.0, 98.0, 72.0],
      [142.0, 76.0, 58.0],
    ];
    final blurred = Paint()
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(4));
    final shade = _stroke(1, const Color.fromRGBO(0, 0, 0, .32));
    final lit = _stroke(.8, _c(0xffd9c4, .12));
    for (var r = 0; r * row < height + row; r++) {
      final y = r * row + mortar / 2;
      const h = row - mortar;
      final shift = (r % 2) * (brick / 2) + (rand.next() - .5) * 6;
      for (var x = -brick + shift; x < width + brick; x += brick) {
        final w = brick - mortar + (rand.next() - .5) * 2;
        final tone = tones[(rand.next() * tones.length).floor()];
        final k = .85 + rand.next() * .25;
        final br = tone[0] * k, bg = tone[1] * k, bb = tone[2] * k;
        final rect = Rect.fromLTWH(x + mortar / 2, y, w, h);
        c.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(2.4)),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, y),
              Offset(0, y + h),
              [
                rgb3(br * 1.1, bg * 1.1, bb * 1.1),
                rgb3(br, bg, bb),
                rgb3(br * .78, bg * .78, bb * .78),
              ],
              const [0, .35, 1],
            ),
        );
        for (var f = 0; f < 16; f++) {
          final dark = rand.next() > .35;
          final fx = x + mortar / 2 + rand.next() * w;
          final fy = y + rand.next() * h;
          final fr = .35 + rand.next() * 1.1;
          final col = dark
              ? rgb3(br * .6, bg * .6, bb * .6)
              : rgb3(
                  math.min(255, br * 1.35),
                  math.min(255, bg * 1.35),
                  math.min(255, bb * 1.35),
                );
          c.drawCircle(
            Offset(fx, fy),
            fr,
            fill..color = col.withValues(alpha: .45),
          );
        }
        if (rand.next() > .72) {
          final bx = x + mortar / 2 + rand.next() * w;
          final by = y + rand.next() * h;
          final rr = 4 + rand.next() * 7;
          c.drawCircle(Offset(bx, by), rr, blurred..color = _c(0x2a1410, .22));
        }
        if (rand.next() > .85) {
          final cx = rand.next() > .5 ? x + mortar / 2 : x + mortar / 2 + w;
          final cy = y + (rand.next() > .5 ? 0 : h);
          final cr = 2.5 + rand.next() * 2;
          c.drawCircle(Offset(cx, cy), cr, fill..color = _c(0x6d655b));
        }
        c
          ..drawLine(
            Offset(x + mortar / 2 + 2, y + h - .4),
            Offset(x + mortar / 2 + w - 2, y + h - .4),
            shade,
          )
          ..drawLine(
            Offset(x + mortar / 2 + 2, y + .5),
            Offset(x + mortar / 2 + w - 2, y + .5),
            lit,
          );
      }
    }
    final stain = Paint()
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(36));
    for (var i = 0; i < 9; i++) {
      final sx = rand.next() * width, sy = rand.next() * height;
      final sr = 40 + rand.next() * 90;
      c.drawCircle(Offset(sx, sy), sr, stain..color = _c(0x120a08, .16));
    }
  }
}

/// Draws one frame of the sign.
class NsfPainter {
  final _wallPaint = Paint();
  ui.FragmentShader? _shader;

  void dispose() => _shader?.dispose();
  final _shadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .32)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(12));
  final _plateShadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .5)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(3));
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _halo = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;
  final _link = Rect.fromLTWH(-4.6, -2.6, 9.2, 5.2);
  final _linkShine = Path()
    ..addArc(
      const Rect.fromLTWH(-4, -2.1, 8, 4.2),
      200 * math.pi / 180,
      90 * math.pi / 180,
    );
  late final _plateFill = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, 12),
      [_c(0x4a4b50), _c(0x26272b), _c(0x151518)],
      const [0, .5, 1],
    );

  static double _mix(double a, double b, double t) => a + (b - a) * t;

  Paint _stroke(double width, Color color) => _line
    ..strokeWidth = width
    ..color = color;

  void _enterSign(Canvas c, NsfLayout layout, double theta) {
    c
      ..translate(layout.pivot.dx, layout.pivot.dy)
      ..rotate(theta)
      ..translate(-layout.pivotLocal.dx, -layout.pivotLocal.dy);
  }

  void draw(
    Canvas canvas,
    NsfLayout layout,
    NsfScene scene,
    NsfBakes? bakes,
    List<double> level,
    List<double> levels,
    double theta,
  ) {
    final size = layout.size;
    if (bakes == null || NeonSignFlickerResources.wall == null) {
      canvas.drawRect(Offset.zero & size, _fill..color = _c(_M.background));
      return;
    }
    final panel = scene.panel;

    // The wall, lit by the street and by the sign.
    final s = _shader ??= NeonSignFlickerResources.wall!.fragmentShader();
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, bakes.wallSize.width)
      ..setFloat(3, bakes.wallSize.height)
      ..setFloat(4, bakes.spillRect.left)
      ..setFloat(5, bakes.spillRect.top)
      ..setFloat(6, bakes.spillRect.width)
      ..setFloat(7, bakes.spillRect.height)
      ..setFloat(8, layout.pivot.dx)
      ..setFloat(9, layout.pivot.dy)
      ..setFloat(10, layout.pivotLocal.dx)
      ..setFloat(11, layout.pivotLocal.dy)
      ..setFloat(12, math.cos(theta))
      ..setFloat(13, math.sin(theta))
      ..setFloat(14, levels[0])
      ..setFloat(15, levels[1])
      ..setFloat(16, levels[2]);
    var k = 17;
    for (final sp in _M.spill) {
      for (final v in sp) {
        s.setFloat(k++, v);
      }
    }
    s
      ..setImageSampler(0, bakes.wall, filterQuality: FilterQuality.low)
      ..setImageSampler(1, bakes.spill, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, _wallPaint..shader = s);

    // The light the sign gives off, as a colour: tints its chains and the panel's edge.
    var lr = 0.0, lg = 0.0, lb = 0.0;
    for (var w = 0; w < 3; w++) {
      lr += _M.spill[w][0] * levels[w];
      lg += _M.spill[w][1] * levels[w];
      lb += _M.spill[w][2] * levels[w];
    }
    final glow = math.min(1.0, (levels[0] + levels[1] + levels[2]) / 1.6);
    final peak = math.max(math.max(lr, lg), math.max(lb, .001));
    final tr = lr / peak, tg = lg / peak, tb = lb / peak;

    // Its soft shadow from the street light above.
    canvas
      ..save()
      ..translate(0, 14);
    _enterSign(canvas, layout, theta);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(panel, const Radius.circular(_M.panelRadius)),
        _shadow,
      )
      ..restore()
      ..save();
    _enterSign(canvas, layout, theta);

    // Chains: links alternately seen face-on and edge-on.
    final steel = Color.from(
      alpha: 1,
      red: _mix(.42, tr, .55 * glow),
      green: _mix(.43, tg, .55 * glow),
      blue: _mix(.46, tb, .55 * glow),
    );
    const shine = Color.fromRGBO(255, 255, 255, .35);
    final pl = layout.pivotLocal;
    for (final a in layout.anchors) {
      final dx = a.dx - pl.dx, dy = a.dy - pl.dy;
      final len = math.sqrt(dx * dx + dy * dy);
      final ux = dx / len, uy = dy / len;
      final count = (len / _M.link).floor();
      final ang = math.atan2(uy, ux);
      for (var i = 0; i < count; i++) {
        final cx = pl.dx + ux * (i + .5) * _M.link,
            cy = pl.dy + uy * (i + .5) * _M.link;
        if (i.isEven) {
          canvas
            ..save()
            ..translate(cx, cy)
            ..rotate(ang)
            ..drawOval(_link, _stroke(1.5, steel)..strokeCap = StrokeCap.butt)
            ..drawPath(
              _linkShine,
              _stroke(.6, shine)..strokeCap = StrokeCap.round,
            )
            ..restore();
        } else {
          canvas.drawLine(
            Offset(cx - ux * 3.6, cy - uy * 3.6),
            Offset(cx + ux * 3.6, cy + uy * 3.6),
            _stroke(2.1, steel),
          );
        }
      }
    }

    // The clear acrylic panel: barely there, but its edges carry the neon's light.
    final panelR = RRect.fromRectAndRadius(
      panel,
      const Radius.circular(_M.panelRadius),
    );
    canvas
      ..drawRRect(
        panelR,
        _fill..color = const Color.fromRGBO(255, 255, 255, .035),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          panel.deflate(3),
          const Radius.circular(_M.panelRadius - 3),
        ),
        _stroke(.7, const Color.fromRGBO(255, 255, 255, .08)),
      )
      ..drawRRect(
        panelR,
        _stroke(
          1.4,
          Color.from(
            alpha: .16 + .5 * glow,
            red: _mix(.8, tr, glow),
            green: _mix(.82, tg, glow),
            blue: _mix(.86, tb, glow),
          ),
        ),
      );
    for (final a in layout.anchors) {
      canvas
        ..drawCircle(a, 4.2, _fill..color = _c(0x0a0a0c, .9))
        ..drawCircle(a, 4.2, _stroke(1.3, _c(0x9a9ca2, .9)))
        ..drawLine(
          Offset(a.dx, a.dy - 4.2),
          Offset(a.dx, a.dy - 1),
          _stroke(2, _c(0xb9bbc0)),
        );
    }

    // Standoffs under the tubes.
    for (final m in scene.mounts) {
      canvas
        ..drawCircle(m, 4.4, _fill..color = _c(0xc9d2da, .16))
        ..drawCircle(
          m,
          4.4,
          _stroke(.6, const Color.fromRGBO(255, 255, 255, .25)),
        );
    }

    // The tubes: coated glass, the lit gas, its white-hot centre and a glint on the glass.
    for (var i = 0; i < scene.pieces.length; i++) {
      final piece = scene.pieces[i];
      final l = level[i];
      final unlit = _c(_M.unlit[piece.tone]);
      final core = Color.lerp(unlit, _c(_M.core[piece.tone]), l)!;
      final hot = _c(_M.hot[piece.tone], math.min(1, l * l * 1.1));
      for (final path in scene.paths[i]) {
        canvas
          ..drawPath(path, _stroke(_M.tube, unlit))
          ..drawPath(path, _stroke(_M.coreWidth, core));
        if (l > .02) canvas.drawPath(path, _stroke(_M.hotWidth, hot));
      }
      canvas
        ..save()
        ..translate(-.9, -1.2);
      final glint = Color.fromRGBO(255, 255, 255, .34 * (1 - .75 * l));
      for (final path in scene.paths[i]) {
        canvas.drawPath(path, _stroke(.9, glint));
      }
      canvas.restore();
    }
    canvas.drawPath(scene.caps, _stroke(_M.tube + .4, _c(0x141216)));

    // The halos, added on top as light.
    for (var i = 0; i < scene.pieces.length; i++) {
      final l = level[i];
      if (l < .01) continue;
      final img = bakes.glows[i];
      _halo.color = Color.fromRGBO(
        255,
        255,
        255,
        math.min(1, math.pow(l, 1.4).toDouble()),
      );
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        bakes.glowRects[i],
        _halo,
      );
    }
    canvas.restore();

    // The hook: a small iron plate screwed to the wall, and the ring the chains hang from.
    final px = layout.pivot.dx, py = layout.pivot.dy;
    canvas
      ..drawRRect(
        RRect.fromLTRBR(
          px - 18,
          py - 10,
          px + 18,
          py + 2,
          const Radius.circular(3),
        ),
        _plateShadow,
      )
      ..save()
      ..translate(px - 18, py - 13)
      ..drawRRect(
        RRect.fromLTRBR(0, 0, 36, 12, const Radius.circular(3)),
        _plateFill,
      )
      ..restore();
    for (final sx in const [-11.0, 11.0]) {
      canvas
        ..drawCircle(Offset(px + sx, py - 7), 2.2, _fill..color = _c(0x6b6d72))
        ..drawLine(
          Offset(px + sx - 1.5, py - 7),
          Offset(px + sx + 1.5, py - 7),
          _stroke(.8, _c(0x1a1a1d)),
        );
    }
    canvas
      ..drawCircle(Offset(px, py - 1), 4.6, _stroke(2, _c(0x8c8f95)))
      ..drawArc(
        Rect.fromLTWH(px - 4.6, py - 5.6, 9.2, 9.2),
        200 * math.pi / 180,
        80 * math.pi / 180,
        false,
        _stroke(.7, const Color.fromRGBO(255, 255, 255, .5)),
      );
  }
}
