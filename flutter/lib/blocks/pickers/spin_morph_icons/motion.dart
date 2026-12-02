import 'dart:math' as math;

/// SpinMorphIcons.swift: six 1.2 s steps (hold 0.55 s, morph 0.65 s, ease-in-out cubic), 120-ray outlines.
abstract final class SpinMotion {
  static const loop = 7.2, stepDuration = 1.2, morphStart = .55;
  static const rays = 120,
      iconSize = 96.0,
      miniSize = 13.0,
      perIcon = 90.0,
      snap = .35,
      hold = 2.0;

  static double clamp01(double x) => math.min(1, math.max(0, x));
  static double cubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double smooth(double x) {
    final u = clamp01(x);
    return u * u * (3 - 2 * u);
  }

  static double wrap(double index) => ((index % 6) + 6) % 6;

  /// JavaScript's Math.round.
  static double rounded(double index) => (index + .5).floorToDouble();

  static double indexAt(double t) {
    final k = (t / stepDuration).floorToDouble();
    final local = t - k * stepDuration;
    return k +
        cubic(clamp01((local - morphStart) / (stepDuration - morphStart)));
  }

  static int mixColor(int a, int b, double u) {
    int channel(int shift) {
      final x = (a >> shift) & 255, y = (b >> shift) & 255;
      return (x * (1 - u) + y * u + .5).floor();
    }

    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  static int blend(double index, List<int> key) {
    final base = index.floorToDouble();
    return mixColor(
      key[wrap(base).toInt()],
      key[wrap(base + 1).toInt()],
      index - base,
    );
  }

  /// The radii of every outline, ray-cast and smoothed once.
  static final List<List<double>> profiles = _profiles();

  static List<List<double>> _profiles() {
    final drop = _polygonProfile(
      _sampleCurve(
        (t) => (.82 * math.sin(t) * math.sin(t / 2), -.98 * math.cos(t) + .05),
      ),
      1,
    );
    const c = .634, radius = 1.184;
    final half = math.atan2(1.0, c);
    final leafPoints = <(double, double)>[];
    for (var i = 0; i <= 60; i++) {
      final a = -half + 2 * half * i / 60;
      leafPoints.add((-c + radius * math.cos(a), -radius * math.sin(a)));
    }
    for (var i = 0; i <= 60; i++) {
      final a = math.pi - half + 2 * half * i / 60;
      leafPoints.add((c + radius * math.cos(a), -radius * math.sin(a)));
    }
    final k = math.sqrt(.5);
    final leaf = _polygonProfile([
      for (final (x, y) in leafPoints)
        ((x * k - y * k) * .95, (x * k + y * k) * .95),
    ], 1);
    final sun = _profile(
      0,
      (a) => .7 + .2 * math.pow(math.max(0, math.cos(8 * a)), 2),
    );
    const puffs = [
      (-.5, .12, .42),
      (.02, -.16, .58),
      (.52, .14, .4),
      (0.0, .2, .42),
    ];
    final cloud = _profile(1, (a) {
      final dx = math.cos(a), dy = math.sin(a);
      var best = 0.0;
      for (final (x, y, r) in puffs) {
        final b = dx * x + dy * y;
        final disc = b * b - (x * x + y * y - r * r);
        if (disc >= 0) best = math.max(best, b + math.sqrt(disc));
      }
      if (dy > 0) best = math.min(best, .54 / dy);
      return best;
    });
    final heart = _polygonProfile(
      _sampleCurve((t) {
        final x = 16 * math.pow(math.sin(t), 3);
        final y =
            13 * math.cos(t) -
            5 * math.cos(2 * t) -
            2 * math.cos(3 * t) -
            math.cos(4 * t);
        return (x / 17, -y / 17 - .1);
      }),
      1,
    );
    final focus = _polygonProfile(const [
      (0, -.95),
      (.95, .68),
      (-.95, .68),
    ], 4);
    return [drop, leaf, sun, cloud, heart, focus];
  }

  static List<(double, double)> _sampleCurve(
    (double, double) Function(double) curve,
  ) => [for (var i = 0; i < 240; i++) curve(i / 240 * math.pi * 2)];

  static double _castPolygon(List<(double, double)> points, double angle) {
    final dx = math.cos(angle), dy = math.sin(angle);
    var best = 0.0;
    for (var i = 0; i < points.length; i++) {
      final (px, py) = points[i];
      final (qx, qy) = points[(i + 1) % points.length];
      final ex = qx - px, ey = qy - py;
      final den = dx * ey - dy * ex;
      if (den.abs() < 1e-9) continue;
      final t = (px * ey - py * ex) / den;
      final s = (px * dy - py * dx) / den;
      if (t > 0 && s >= 0 && s <= 1) best = math.max(best, t);
    }
    return best;
  }

  static List<double> _profile(int blur, double Function(double) radius) {
    final raw = [
      for (var i = 0; i < rays; i++)
        radius(i / rays * math.pi * 2 - math.pi / 2),
    ];
    if (blur <= 0) return raw;
    return [
      for (var i = 0; i < rays; i++)
        () {
          var sum = 0.0;
          for (var k = -blur; k <= blur; k++) {
            sum += raw[(i + k + rays) % rays];
          }
          return sum / (2 * blur + 1);
        }(),
    ];
  }

  static List<double> _polygonProfile(
    List<(double, double)> points,
    int blur,
  ) => _profile(blur, (a) => _castPolygon(points, a));
}

class SpinFocus {
  const SpinFocus(this.name, this.line, this.color, this.deep, this.tint);
  final String name, line;
  final int color, deep, tint;

  static const all = [
    SpinFocus(
      'Hydrate',
      'Eight glasses, one at a time.',
      0x19B5AE,
      0x0B5D59,
      0xDDF4F2,
    ),
    SpinFocus(
      'Grow',
      'Ten minutes of something new.',
      0x3DB66A,
      0x1D5E35,
      0xE2F3E7,
    ),
    SpinFocus(
      'Energy',
      'Move before you sit down.',
      0xFF9F1C,
      0x8A4B00,
      0xFFF0DA,
    ),
    SpinFocus('Rest', 'Lights out by eleven.', 0x8F7BF2, 0x3F2F9C, 0xECE8FD),
    SpinFocus(
      'Care',
      'Check in with someone you love.',
      0xFF5A64,
      0x9C1C27,
      0xFFE5E7,
    ),
    SpinFocus(
      'Focus',
      'One task, phone face down.',
      0x3D7BFF,
      0x153D9C,
      0xE2EBFF,
    ),
  ];
  static final colors = [for (final f in all) f.color];
  static final deeps = [for (final f in all) f.deep];
  static final tints = [for (final f in all) f.tint];
}
