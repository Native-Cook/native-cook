import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Archivo Black, bundled (OFL, `assets/ArchivoBlack-OFL.txt`).
const revolvingTextRingFamily = 'RevolvingTextRingArchivoBlackRegular';

/// The timeline and the colours, as Swift's `RevolvingTextRing` statics.
///
/// autoPlay (loop = 8 s): one turn every 4 s; light until 3.2 s, the colours invert over 0.8 s
/// (ease-in-out), dark until 7.2 s, back to light by 8 s.
abstract final class RevolvingTextRingMotion {
  static const loop = 8.0;
  static const turn = 4.0;
  static const tilt = 22 * math.pi / 180;
  static const focal = 1000.0;
  static const glide = .5;
  static const tick = math.pi / 6;
  static const paper = (.933, .929, .910); // #EEEDE8
  static const night = (.055, .055, .063); // #0E0E10

  static double easeInOut(double t) =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  static double smoothstep(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  /// The ring's angle in the loop at [e] seconds.
  static double angleAt(double e) => 2 * math.pi * e / turn;

  /// How dark the screen is (0 light ... 1 dark) in the loop at [e] seconds.
  static double darkAt(double e) {
    if (e < 3.2) return 0;
    if (e < 4) return easeInOut((e - 3.2) / .8);
    if (e < 7.2) return 1;
    return 1 - easeInOut((e - 7.2) / .8);
  }

  static Color mix(
    (double, double, double) a,
    (double, double, double) b,
    double t,
  ) => Color.from(
    alpha: 1,
    red: a.$1 + (b.$1 - a.$1) * t,
    green: a.$2 + (b.$2 - a.$2) * t,
    blue: a.$3 + (b.$3 - a.$3) * t,
  );
}

typedef _M = RevolvingTextRingMotion;

/// The ring's bands: every glyph's angle on the cylinder and its height, and each frame's tiles.
class RevolvingTextRingGeometry {
  /// [bigAdvances] and [smallAdvances] are each character's advance at 1 pt (no kerning).
  RevolvingTextRingGeometry({
    required String big,
    required String small,
    required double width,
    required List<double> bigAdvances,
    required List<double> smallAdvances,
  }) : radius = math.min(width * .39, 170) {
    final circumference = 2 * math.pi * radius;
    final bigSum = bigAdvances.fold(0.0, (a, b) => a + b);
    final smallSum = smallAdvances.fold(0.0, (a, b) => a + b);
    // Each band's size makes its text go round exactly once.
    bigSize = circumference / math.max(1e-6, bigSum);
    smallSize =
        circumference /
        math.max(1e-6, smallSum + smallTracking * smallAdvances.length);
    final hBig = capHeight * bigSize;
    final hSmall = capHeight * smallSize;
    final gap = .45 * hSmall;
    final yBig = -(hSmall + gap) / 2;
    final ySmall = (hBig + gap) / 2;
    var s = 0.0;
    for (var i = 0; i < big.length && i < bigAdvances.length; i++) {
      final w = bigAdvances[i] * bigSize;
      if (big[i] != ' ') {
        chars.add(big[i]);
        isBig.add(true);
        phi.add((s + w / 2) / radius);
        ys.add(yBig);
      }
      s += w;
    }
    s = 0;
    for (var i = 0; i < small.length && i < smallAdvances.length; i++) {
      final w = smallAdvances[i] * smallSize;
      if (small[i] != ' ') {
        chars.add(small[i]);
        isBig.add(false);
        phi.add((s + w / 2) / radius);
        ys.add(ySmall);
      }
      s += w + smallTracking * smallSize;
    }
    final n = chars.length;
    transforms = Float64List(n * 6);
    opacity = Float64List(n);
    depth = Float64List(n);
    order = List<int>.generate(n, (i) => i);
  }

  static const smallTracking = .32; // em
  static const capHeight = .688; // em, Archivo Black

  final double radius;
  late final double bigSize;
  late final double smallSize;
  final chars = <String>[];
  final isBig = <bool>[];
  final phi = <double>[];
  final ys = <double>[];

  /// Per tile, filled by [layout]: the affine map (a, b, c, d, tx, ty), opacity and depth, and
  /// the drawing order (back to front).
  late final Float64List transforms;
  late final Float64List opacity;
  late final Float64List depth;
  late final List<int> order;

  static double _px = 0, _py = 0, _pz = 0;

  /// Projects a point on the ring (x right, y down, z towards the viewer) seen from above.
  static void _project(double x, double y, double z, double cx, double cy) {
    const t = _M.tilt;
    final y2 = y * math.cos(t) + z * math.sin(t);
    final z2 = -y * math.sin(t) + z * math.cos(t);
    final p = _M.focal / (_M.focal - z2);
    _px = cx + x * p;
    _py = cy + y2 * p;
    _pz = z2;
  }

  /// Every glyph's tile at a rotation of [angle] about the ring's centre at ([cx], [cy]).
  void layout(double angle, double cx, double cy) {
    for (var i = 0; i < chars.length; i++) {
      final a = phi[i] - angle;
      final sp = math.sin(a);
      final cp = math.cos(a);
      final x = radius * sp;
      final z = radius * cp;
      _project(x, ys[i], z, cx, cy);
      final px = _px, py = _py;
      depth[i] = _pz;
      // The tile's axes: along the ring (tangent) and down the cylinder, by finite differences.
      _project(x + cp, ys[i], z - sp, cx, cy);
      final tx = _px, ty = _py;
      _project(x, ys[i] + 1, z, cx, cy);
      final j = i * 6;
      transforms[j] = tx - px;
      transforms[j + 1] = ty - py;
      transforms[j + 2] = _px - px;
      transforms[j + 3] = _py - py;
      transforms[j + 4] = px;
      transforms[j + 5] = py;
      // Facing: the outward normal's part towards the viewer after the tilt.
      final facing = cp * math.cos(_M.tilt);
      opacity[i] = .3 + .7 * _M.smoothstep(-.15, .35, facing);
    }
    order.sort((a, b) {
      final c = depth[a].compareTo(depth[b]);
      return c != 0 ? c : a.compareTo(b);
    });
  }
}
