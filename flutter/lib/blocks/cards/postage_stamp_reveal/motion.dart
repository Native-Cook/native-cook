import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// One flat shape of a stamp's illustration: an SVG path in the 156 x 204 window.
class PostageStampLayer {
  PostageStampLayer(String svg, int color, this.depth)
    : color = rgb(color),
      shape = postageStampPath(svg);
  final Color color;

  /// 0 for the horizon, 1 for the foreground: nearer layers travel further.
  final double depth;
  final Path shape;
}

class PostageStampPlace {
  PostageStampPlace({
    required this.top,
    required this.bottom,
    required this.region,
    required this.caption,
    required this.paper,
    required this.ink,
    required this.regionInk,
    required this.sky,
    required this.ground,
    required this.layers,
    this.country = 'ITALIA',
  });

  final String top, bottom, country, region, caption;
  final Color paper, ink, regionInk, sky, ground;
  final List<PostageStampLayer> layers;
}

/// One value SwiftUI animates with `interpolatingSpring` (or the reduced timing curve): retargets
/// add up, so the shown value is `target - Σ delta * (1 - unit(now - start))`, a closed form.
class PostageStampTrack {
  double target = 0;
  final _moves = <_Move>[];

  bool get busy => _moves.isNotEmpty;

  double at(double now) {
    var v = target;
    for (final m in _moves) {
      v -= m.delta * (1 - m.unit(now - m.start));
    }
    return v;
  }

  /// A jump without animation (SwiftUI `disablesAnimations`): the finger or the loop's reset.
  void set(double value) {
    target = value;
    _moves.clear();
  }

  void spring(
    double now,
    double to,
    double stiffness,
    double damping, {
    double velocity = 0,
  }) {
    final delta = to - target;
    target = to;
    if (delta.abs() < 1e-12) return;
    _moves.add(
      _Move(
        delta,
        now,
        stiffness,
        damping / (2 * math.sqrt(stiffness)),
        velocity,
      ),
    );
  }

  void timing(double now, double to) {
    final delta = to - target;
    target = to;
    if (delta.abs() < 1e-12) return;
    _moves.add(_Move(delta, now, 0, 0, 0));
  }

  /// Drops moves that have settled (their remainder is far under a pixel).
  void prune(double now) => _moves.removeWhere((m) => now - m.start > m.settle);
}

class _Move {
  _Move(this.delta, this.start, this.stiffness, this.ratio, this.velocity)
    : settle = stiffness == 0
          ? PostageStampMotion.reducedDuration
          : springSettleTime(
              stiffness: stiffness,
              damping: ratio,
              epsilon: 1e-6,
            );
  final double delta, start, stiffness, ratio, velocity, settle;

  double unit(double t) {
    if (t <= 0) return 0;
    if (stiffness == 0)
      return ease(
        PostageStampMotion.reducedCurve,
        t / PostageStampMotion.reducedDuration,
      );
    if (t > settle) return 1;
    return spring(
      0,
      1,
      t,
      velocity: velocity,
      stiffness: stiffness,
      damping: ratio,
    );
  }
}

abstract final class PostageStampMotion {
  static const width = 340.0, height = 420.0, radius = 10.0;

  // The stamp with its perforated border, and the window its illustration shows through.
  static const stamp = Rect.fromLTWH(80, 96, 180, 228);
  static const window = Rect.fromLTWH(92, 108, 156, 204);
  static const pitch = 12.0, hole = 3.6;
  static const shadow = Offset(4, 7), shadowBlur = 6.0;
  static const miniShadow = Offset(3, 5), miniShadowBlur = 5.0;
  static const mini = Size(96, 120), miniBorder = 9.0, miniHole = 3.2;
  static const miniTopLeft = Offset(-34, -22),
      miniBottomRight = Offset(294, 350);
  static const miniTravel = Size(70, 80);

  static const openScale = 2.2, openLift = 14.0, openZoom = .14;
  static const pivot = Offset(78, 122);
  static const slideLag = 44.0;

  static const titleSize = 64.0,
      titleLine = 76.0,
      titleTop = 89.0,
      titleBottom = 332.0;
  static const openTitleTop = 68.0, openTitleBottom = 126.0;
  static const titleShift = 300.0, titleStagger = 1.2;

  static const dragSpan = 200.0;
  static const slideStiffness = 130.0, slideDamping = 19.0;
  static const openStiffness = 90.0, openDamping = 14.0;
  static const reducedCurve = Cubic(.23, 1, .32, 1);
  static const reducedDuration = .2;

  /// autoPlay (seconds): next place, open, close, next, next (the first place again).
  static const script = <(double, bool)>[
    (.8, false),
    (2.3, true),
    (4.3, true),
    (5.7, false),
    (7.0, false),
  ];
  static const loop = 8.4;
  static const idle = 2.5, settle = 1.2;

  static const grainCount = 700;
  static final cream = rgb(0xefe6cf);
  static final trail = rgb(0xf2c64f);

  /// Replays the loop's script from rest into [pos] and [open] (clock times `base + at`) up to [t].
  /// Returns the index of the next step.
  static int replay(
    PostageStampTrack pos,
    PostageStampTrack open,
    double base,
    double t,
  ) {
    pos.set(0);
    open.set(0);
    var i = 0;
    for (; i < script.length && script[i].$1 <= t; i++) {
      fire(pos, open, base + script[i].$1, script[i].$2);
    }
    return i;
  }

  static void fire(
    PostageStampTrack pos,
    PostageStampTrack open,
    double at,
    bool opens,
  ) {
    if (opens) {
      open.spring(at, open.target < .5 ? 1 : 0, openStiffness, openDamping);
    } else {
      pos.spring(
        at,
        pos.target.roundToDouble() + 1,
        slideStiffness,
        slideDamping,
      );
    }
  }

  static final edge = perforated(stamp, pitch, hole);
  static final miniEdge = perforated(Offset.zero & mini, pitch, miniHole);
  static final miniGround = postageStampPath(
    'M0 70 C24 54 60 50 96 66 L96 120 L0 120 Z',
  );
  static final trailPath = postageStampPath(
    'M-10 236 C4 200 22 192 34 216 C44 238 60 240 66 216 C72 190 92 186 110 214',
  );

  /// The trail dashed once (dash 5.5, gap 6.5), as the stroke style draws it.
  static final trailDashes = () {
    final out = Path();
    for (final metric in trailPath.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 12) {
        out.addPath(
          metric.extractPath(d, math.min(d + 5.5, metric.length)),
          Offset.zero,
        );
      }
    }
    return out;
  }();

  /// Two sets of one-point specks from a fixed Park–Miller sequence (seed 7): (light, dark).
  static final grain = () {
    var seed = 7.0;
    double next() {
      seed = (seed * 16807) % 2147483647;
      return seed / 2147483647;
    }

    final light = Path(), dark = Path();
    for (var i = 0; i < grainCount * 2; i++) {
      final speck = Rect.fromLTWH(next() * width, next() * height, 1, 1);
      (i.isEven ? light : dark).addRect(speck);
    }
    return (light, dark);
  }();

  /// A rectangle and a circle on every perforation; filled even-odd and clipped to the rectangle.
  static Path perforated(Rect rect, double pitch, double hole) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(rect);
    void punch(double x, double y) =>
        path.addOval(Rect.fromCircle(center: Offset(x, y), radius: hole));
    for (var i = 0; i < (rect.width / pitch).round(); i++) {
      final x = rect.left + pitch * (i + .5);
      punch(x, rect.top);
      punch(x, rect.bottom);
    }
    for (var i = 0; i < (rect.height / pitch).round(); i++) {
      final y = rect.top + pitch * (i + .5);
      punch(rect.left, y);
      punch(rect.right, y);
    }
    return path;
  }
}

/// Absolute SVG commands M, L, Q, C and Z.
Path postageStampPath(String svg) {
  final path = Path();
  final tokens = RegExp(
    r'[MLQCZ]|-?\d*\.?\d+',
  ).allMatches(svg).map((m) => m.group(0)!).toList();
  var i = 0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    switch (tokens[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'Q':
        path.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}

/// A snowy hill with a hut, rock towers at sunset, and sea stacks.
final postageStampPlaces = <PostageStampPlace>[
  PostageStampPlace(
    top: 'MONTE',
    bottom: 'TOMBA',
    region: 'MONTI LESSINI',
    caption: 'BOSCO CHIESANUOVA · N 45°41′31″ · E 11°03′27″',
    paper: rgb(0x5d8fc0),
    ink: rgb(0xe58bb5),
    regionInk: rgb(0x3f6fc4),
    sky: rgb(0x5b97ea),
    ground: rgb(0xf4f1e8),
    layers: [
      PostageStampLayer(
        'M-40 124 C0 106 40 100 80 110 C120 120 160 102 200 98 L200 250 L-40 250 Z',
        0x86b4f1,
        .25,
      ),
      PostageStampLayer(
        'M106.4 50 L107.6 50 L107.6 72 L106.4 72 Z',
        0x2e1f6e,
        .6,
      ),
      PostageStampLayer('M103 55 L111 55 L111 56.2 L103 56.2 Z', 0x2e1f6e, .6),
      PostageStampLayer(
        'M104.5 60 L109.5 60 L109.5 61.2 L104.5 61.2 Z',
        0x2e1f6e,
        .6,
      ),
      PostageStampLayer('M100 80 L114 80 L114 110 L100 110 Z', 0x5a3fb5, .6),
      PostageStampLayer('M114 80 L127 84 L127 110 L114 110 Z', 0xd77fb4, .6),
      PostageStampLayer('M98 81 L107 71 L116 81 Z', 0x2e1f6e, .6),
      PostageStampLayer('M107 71 L120 75 L129 85 L116 81 Z', 0x40298c, .6),
      PostageStampLayer(
        'M-40 140 C10 120 60 100 104 99 C140 98 170 106 200 116 L200 250 L-40 250 Z',
        0xf4f1e8,
        1,
      ),
      PostageStampLayer(
        'M-40 186 C30 160 90 162 200 184 L200 250 L-40 250 Z',
        0xe2e8f3,
        1,
      ),
    ],
  ),
  PostageStampPlace(
    top: 'CINQUE',
    bottom: 'TORRI',
    region: 'DOLOMITI',
    caption: "CORTINA D'AMPEZZO · N 46°30′38″ · E 12°03′07″",
    paper: rgb(0xcf7fae),
    ink: rgb(0xf2c44e),
    regionInk: rgb(0xfbe9d2),
    sky: rgb(0xef9a76),
    ground: rgb(0x8a2f55),
    layers: [
      PostageStampLayer(
        'M124 40 C131.73 40 138 46.27 138 54 C138 61.73 131.73 68 124 68 C116.27 68 110 61.73 110 54 C110 46.27 116.27 40 124 40 Z',
        0xfde2b4,
        .1,
      ),
      PostageStampLayer(
        'M-40 138 L-6 112 L18 126 L46 100 L70 122 L104 104 L134 126 L160 108 L200 130 L200 250 L-40 250 Z',
        0xdc7a80,
        .3,
      ),
      PostageStampLayer(
        'M26 160 L30 104 L41 94 L52 102 L54 160 Z',
        0xee9dbd,
        .65,
      ),
      PostageStampLayer('M52 102 L61 109 L62 160 L54 160 Z', 0xa94a76, .65),
      PostageStampLayer(
        'M64 160 L68 70 L81 60 L94 70 L97 160 Z',
        0xee9dbd,
        .65,
      ),
      PostageStampLayer('M94 70 L105 80 L107 160 L97 160 Z', 0xa94a76, .65),
      PostageStampLayer(
        'M112 160 L115 110 L124 102 L133 110 L135 160 Z',
        0xee9dbd,
        .65,
      ),
      PostageStampLayer('M133 110 L141 117 L142 160 L135 160 Z', 0xa94a76, .65),
      PostageStampLayer(
        'M-40 150 C10 140 50 152 90 146 C130 140 160 150 200 142 L200 250 L-40 250 Z',
        0xc4577a,
        .85,
      ),
      PostageStampLayer(
        'M-40 178 C20 160 70 176 110 170 C150 164 170 176 200 168 L200 250 L-40 250 Z',
        0x8a2f55,
        1,
      ),
    ],
  ),
  PostageStampPlace(
    top: 'ISOLA',
    bottom: 'BELLA',
    region: 'TAORMINA',
    caption: 'BAIA DI TAORMINA · N 37°51′02″ · E 15°18′01″',
    paper: rgb(0x3f9c80),
    ink: rgb(0xf4a3c6),
    regionInk: rgb(0xffffff),
    sky: rgb(0xa8dde0),
    ground: rgb(0x2389a0),
    layers: [
      PostageStampLayer(
        'M118 43 C126.28 43 133 49.72 133 58 C133 66.28 126.28 73 118 73 C109.72 73 103 66.28 103 58 C103 49.72 109.72 43 118 43 Z',
        0xfff4cf,
        .1,
      ),
      PostageStampLayer('M-40 124 L200 124 L200 250 L-40 250 Z', 0x2389a0, .3),
      PostageStampLayer(
        'M22 160 L28 100 L40 88 L58 92 L64 108 L68 160 Z',
        0x3f5c94,
        .65,
      ),
      PostageStampLayer(
        'M58 92 L70 100 L78 160 L68 160 L64 108 Z',
        0x24365e,
        .65,
      ),
      PostageStampLayer(
        'M28 100 L40 88 L58 92 L52 99 L38 102 Z',
        0x5cc08a,
        .65,
      ),
      PostageStampLayer(
        'M88 160 L92 72 L101 62 L110 72 L112 160 Z',
        0x3f5c94,
        .65,
      ),
      PostageStampLayer('M110 72 L118 81 L120 160 L112 160 Z', 0x24365e, .65),
      PostageStampLayer('M92 72 L101 62 L110 72 L103 76 Z', 0x5cc08a, .65),
      PostageStampLayer(
        'M126 160 L128 122 L135 115 L142 122 L144 160 Z',
        0x3f5c94,
        .65,
      ),
      PostageStampLayer('M142 122 L148 128 L149 160 L144 160 Z', 0x24365e, .65),
      PostageStampLayer(
        'M-40 158 C0 150 30 164 70 157 C110 150 140 164 200 154 L200 250 L-40 250 Z',
        0x45b5b0,
        1,
      ),
      PostageStampLayer(
        'M-40 158 C0 150 30 164 70 157 C110 150 140 164 200 154 L200 158 C140 168 110 154 70 161 C30 168 0 154 -40 162 Z',
        0xeefaf3,
        1,
      ),
    ],
  ),
];
