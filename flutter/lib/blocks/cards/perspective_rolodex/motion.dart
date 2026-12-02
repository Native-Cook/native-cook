import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';

/// How the cards already seen leave: lying back face up towards the viewer, or tipping forward.
enum PerspectiveRolodexFall { back, forward }

/// One card: its title, the word shown between "Because" and "Matters" while it is in front, the
/// line under its title once open, its bundled photo (about 1 : 0.93) and the flat colour shown
/// until the photo arrives.
class PerspectiveRolodexItem {
  const PerspectiveRolodexItem(
    this.title,
    this.category,
    this.caption,
    this.photo,
    this.tint,
  );
  final String title;
  final String category;
  final String caption;
  final String photo;
  final Color tint;

  static const samples = <PerspectiveRolodexItem>[
    PerspectiveRolodexItem(
      'Swell',
      'Ocean',
      'A wave held at the top of its curl.',
      'card00',
      Color(0xFF245D6E),
    ),
    PerspectiveRolodexItem(
      'Seat No. 4',
      'Design',
      'A black shell chair on white.',
      'card01',
      Color(0xFFDCDCDC),
    ),
    PerspectiveRolodexItem(
      'Ember',
      'Colour',
      'Red light, one face, no shadow.',
      'card02',
      Color(0xFFC42A1C),
    ),
    PerspectiveRolodexItem(
      'Red Room',
      'Light',
      'A neon cube left in the trees.',
      'card03',
      Color(0xFF5A1810),
    ),
    PerspectiveRolodexItem(
      'Open Field',
      'Space',
      'One cloud over a green hill.',
      'card04',
      Color(0xFF7DA35A),
    ),
    PerspectiveRolodexItem(
      'Plain Oak',
      'Craft',
      'A bentwood chair against yellow.',
      'card05',
      Color(0xFFD8B832),
    ),
    PerspectiveRolodexItem(
      'Bloom',
      'Nature',
      'Orange gerberas in a white jar.',
      'card06',
      Color(0xFF8AA3A6),
    ),
    PerspectiveRolodexItem(
      'Level −2',
      'Motion',
      'A white car under strip lights.',
      'card07',
      Color(0xFF3F3F3F),
    ),
    PerspectiveRolodexItem(
      'Signal',
      'Culture',
      'A sneaker drawn in pink neon.',
      'card08',
      Color(0xFF5B2A5C),
    ),
    PerspectiveRolodexItem(
      'Flare',
      'Fashion',
      'Red silk against a burning sky.',
      'card09',
      Color(0xFF7C6A6C),
    ),
    PerspectiveRolodexItem(
      'Tulip',
      'Form',
      'A white pedestal, a red seat.',
      'card10',
      Color(0xFFE4E1DC),
    ),
    PerspectiveRolodexItem(
      'Soft',
      'Beauty',
      'Skin, close, in morning light.',
      'card11',
      Color(0xFFCAA38C),
    ),
    PerspectiveRolodexItem(
      'Noon',
      'Style',
      'A black shirt against a yellow wall.',
      'card12',
      Color(0xFFF0C02A),
    ),
    PerspectiveRolodexItem(
      'Midnight',
      'Detail',
      'Dutch flowers out of the dark.',
      'card13',
      Color(0xFF2A2118),
    ),
    PerspectiveRolodexItem(
      'High Sky',
      'Freedom',
      'Red wool under a blue noon.',
      'card14',
      Color(0xFF2D55C8),
    ),
    PerspectiveRolodexItem(
      'Loop',
      'Material',
      'A ceramic ring in sand tones.',
      'card15',
      Color(0xFFD9D0C3),
    ),
    PerspectiveRolodexItem(
      'Navy',
      'Comfort',
      'One moulded chair, grey room.',
      'card16',
      Color(0xFFC9CCD0),
    ),
    PerspectiveRolodexItem(
      'Scarlet',
      'Feeling',
      'A hand to the cheek, red behind.',
      'card17',
      Color(0xFFB5201A),
    ),
    PerspectiveRolodexItem(
      'Arcs',
      'Balance',
      'Half circles leaning on a wall.',
      'card18',
      Color(0xFFC9A27A),
    ),
    PerspectiveRolodexItem(
      'Cut Out',
      'Shape',
      'Black wool on a white page.',
      'card19',
      Color(0xFFEFEFEF),
    ),
    PerspectiveRolodexItem(
      'Peach',
      'Warmth',
      'A tufted armchair, soft light.',
      'card20',
      Color(0xFFE8CDB2),
    ),
    PerspectiveRolodexItem(
      'Eclipse',
      'Mood',
      'A profile against blue light.',
      'card21',
      Color(0xFF0C1733),
    ),
  ];
}

/// The numbers of the Swift block (`PerspectiveRolodexMetrics`).
abstract final class PerspectiveRolodexMetrics {
  // The camera: focal length in screen widths, and the height (share of the screen) it looks along.
  static const focal = 2.24;
  static const eye = 0.42;
  // A card is one unit wide; its height and corner radius.
  static const aspect = 0.93;
  static const radius = 0.06;
  static const frontZ = 4.0;

  static const nearFrom = -5;
  static const _backY = [1.4, 1.3, 1.16, 1.0, 0.74, 0.0];
  static const _backZ = [0.95, 1.4, 1.9, 2.45, 3.25, frontZ];
  static const _backPitch = [-78.0, -75.0, -72.0, -68.0, -62.0, -4.0];
  static const _fwdY = [2.6, 1.85, 1.36, 1.04, 0.82, 0.0];
  static const _fwdZ = [1.15, 1.55, 1.98, 2.32, 2.62, frontZ];
  static const _fwdPitch = [70.0, 62.0, 52.0, 46.0, 40.0, -4.0];
  static List<double> nearY(PerspectiveRolodexFall f) =>
      f == PerspectiveRolodexFall.back ? _backY : _fwdY;
  static List<double> nearZ(PerspectiveRolodexFall f) =>
      f == PerspectiveRolodexFall.back ? _backZ : _fwdZ;
  static List<double> nearPitch(PerspectiveRolodexFall f) =>
      f == PerspectiveRolodexFall.back ? _backPitch : _fwdPitch;

  static const nearShade = 0.14;
  static const nearShadeMax = 0.45;
  static const bottomFade = 240.0;
  static const farY = -0.13;
  static const farZ = 4.3;
  static const farStepY = -0.19;
  static const farStepZ = 0.31;
  static const farPitch = -7.0;
  static const tipLag = 1.8;
  static const farShade = 0.035;
  static const farShadeMax = 0.42;
  static const wrapFrom = -4.5;
  static const farFade = 1.5;
  static const nearClip = 0.2;

  static const dragStep = 0.8;
  static const dragSlop = 6.0;
  static const stiffness = 170.0;
  static const damping = 24.0;
  static const throwTime = 0.18;
  static const tapMaxDuration = 0.4;

  static const stepEvery = 1.4;
  static const stepTime = 0.46;
  static const userHold = 3.0;

  static const openAt = 0.4;
  static const openMargin = 20.0;
  static const openDuration = 0.56;
  static const openDampingRatio = 0.86;
  static const openRise = 1.4;
  static const openDrop = 1.2;
  static const dismissShare = 0.45;
  static const dismissSpeed = 600.0;
  static const dismissKeep = 0.65;
  static const openRubber = 0.2;
  static const captionRise = 18.0;

  static const labelSize = 12.0;
  static const line = 16.0;
  static const imageFade = 0.35;

  /// One self-playing step: the wait, then the turn (Swift's clock stands still while a step runs).
  static const autoPeriod = stepEvery + stepTime;
}

/// A card the camera sees: the matrix that maps its face (100 units wide, about its middle) onto
/// the screen, its corners there, how faded and how dark it is.
class PerspectiveRolodexShown {
  PerspectiveRolodexShown(
    this.index,
    this.z,
    this.matrix,
    this.quad,
    this.alpha,
    this.shade,
  );
  final int index;
  final double z;

  /// Column-major 4×4 for `canvas.transform`.
  final Float64List matrix;
  final List<double> quad;
  final double alpha;
  final double shade;
}

typedef _M = PerspectiveRolodexMetrics;

/// The path the cards follow (Swift's `PerspectiveRolodexPath`).
abstract final class PerspectiveRolodexPath {
  /// [x] moved by whole turns of [n] into [from, from + n).
  static double wrap(double x, int n, double from) =>
      x - n * ((x - from) / n).floorToDouble();

  static int wrapIndex(int k, int n) => ((k % n) + n) % n;

  /// JavaScript's Math.round: halves go up.
  static double round(double x) => (x + .5).floorToDouble();

  static double easeInOut(double p) =>
      p < .5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;

  static (double, double, double) _key(int i, PerspectiveRolodexFall fall) {
    if (i <= 0) {
      final k = math.max(0, i - _M.nearFrom);
      return (_M.nearY(fall)[k], _M.nearZ(fall)[k], _M.nearPitch(fall)[k]);
    }
    return (
      _M.farY + _M.farStepY * (i - 1),
      _M.farZ + _M.farStepZ * (i - 1),
      _M.farPitch,
    );
  }

  static double _spline(double a, double b, double c, double d, double t) {
    final t2 = t * t, t3 = t2 * t;
    return .5 *
        (2 * b +
            (c - a) * t +
            (2 * a - 5 * b + 4 * c - d) * t2 +
            (3 * b - a - 3 * c + d) * t3);
  }

  /// Where a card sits for [d] (its index minus the scroll): (y, z, pitch).
  static (double, double, double) place(double d, PerspectiveRolodexFall fall) {
    final i = d.floor();
    final t = d - i;
    final a = _key(i - 1, fall),
        b = _key(i, fall),
        c = _key(i + 1, fall),
        e = _key(i + 2, fall);
    var pitch = _spline(a.$3, b.$3, c.$3, e.$3, t);
    if (d > -1 && d < 0) {
      // Falling out of the front: the lean follows the fall late.
      final s = math.pow(-d, _M.tipLag).toDouble();
      final lean = _M.nearPitch(fall);
      pitch = lean[-1 - _M.nearFrom] * s + lean[-_M.nearFrom] * (1 - s);
    }
    return (
      _spline(a.$1, b.$1, c.$1, e.$1, t),
      _spline(a.$2, b.$2, c.$2, e.$2, t),
      pitch,
    );
  }

  /// Every card the camera sees, far to near (the open card last).
  static List<PerspectiveRolodexShown> frame({
    required int count,
    required double scroll,
    required double open,
    required int openIndex,
    required Size size,
    required PerspectiveRolodexFall fall,
  }) {
    final width = size.width, height = size.height;
    final f = width * _M.focal;
    final cx = width / 2, cy = height * _M.eye;
    final shown = <PerspectiveRolodexShown>[];
    final farEnd = _M.wrapFrom + count;
    for (var index = 0; index < count; index++) {
      final d = wrap(index - scroll, count, _M.wrapFrom);
      var (y, z, pitch) = place(d, fall);
      var alpha = _clamp01((farEnd - d) / _M.farFade);
      var shade = d > 0
          ? math.min(_M.farShadeMax, math.max(0.0, d - .5) * _M.farShade)
          : math.min(_M.nearShadeMax, -d * _M.nearShade);
      if (open > 0) {
        final o = math.min(open, 1.0);
        if (index == openIndex) {
          // Upright, nearly the width of the screen, a little above the middle.
          final openZ = f / (width - _M.openMargin * 2);
          final openY = ((height * _M.openAt - cy) * openZ) / f;
          y += (openY - y) * open;
          z += (openZ - z) * open;
          pitch *= 1 - o;
          shade *= 1 - o;
        } else {
          y += (d > 0 ? -_M.openRise : _M.openDrop) * o;
          alpha *= math.max(0.0, 1 - o * 1.4);
        }
      }
      if (alpha <= .004) continue;
      final rad = pitch * math.pi / 180;
      final s = math.sin(rad), c = math.cos(rad);
      const k = 1.0 / 100;
      // Rows of Swift's 3×3: x' = (a0 u + a1 v + a2) / w, y' = (a4 v + a5) / w, w = a7 v + 1.
      final a0 = f * k / z, a1 = cx * k * s / z, a2 = cx;
      final a4 = (cy * k * s + f * k * c) / z, a5 = cy + f * y / z;
      final a7 = k * s / z;
      const hw = 50.0, hh = 50 * _M.aspect;
      final quad = <double>[];
      var behind = false;
      for (final (u, v) in const [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)]) {
        final w = a7 * v + 1;
        if (w * z <= _M.nearClip) behind = true;
        quad
          ..add((a0 * u + a1 * v + a2) / w)
          ..add((a4 * v + a5) / w);
      }
      if (behind) continue;
      final top = math.min(
        math.min(quad[1], quad[3]),
        math.min(quad[5], quad[7]),
      );
      final bottom = math.max(
        math.max(quad[1], quad[3]),
        math.max(quad[5], quad[7]),
      );
      if (bottom < 0 || top > height) continue;
      final matrix = Float64List(16)
        ..[0] = a0
        ..[4] = a1
        ..[12] = a2
        ..[5] = a4
        ..[13] = a5
        ..[10] = 1
        ..[7] = a7
        ..[15] = 1;
      shown.add(
        PerspectiveRolodexShown(
          index,
          index == openIndex && open > .01 ? 0 : z,
          matrix,
          quad,
          alpha,
          shade,
        ),
      );
    }
    // Stable, far first (Swift's sort; ties keep index order).
    _stableSort(shown, compare: (a, b) => b.z.compareTo(a.z));
    return shown;
  }

  /// Whether a point lies inside a convex quad given corner by corner.
  static bool inside(List<double> quad, double x, double y) {
    var sign = 0.0;
    for (var i = 0; i < 4; i++) {
      final j = (i + 1) % 4;
      final cross =
          (quad[j * 2] - quad[i * 2]) * (y - quad[i * 2 + 1]) -
          (quad[j * 2 + 1] - quad[i * 2 + 1]) * (x - quad[i * 2]);
      if (cross == 0) continue;
      if (sign == 0) {
        sign = cross > 0 ? 1 : -1;
      } else if ((cross > 0 ? 1.0 : -1.0) != sign) {
        return false;
      }
    }
    return true;
  }

  /// The self-playing scroll [c] seconds after the loop started from card 0: a wait of 1.4 s, then
  /// a 0.46 s ease-in-out turn to the next card. Returns (scroll, the card it is heading to).
  static (double, double) autoScroll(double c) {
    final k = (c / _M.autoPeriod).floorToDouble();
    final r = c - k * _M.autoPeriod;
    if (r < _M.stepEvery) return (k, k);
    final p = _clamp01((r - _M.stepEvery) / _M.stepTime);
    return (k + easeInOut(p), k + 1);
  }
}

double _clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

/// Insertion-stable sort (a handful of cards).
void _stableSort<T>(List<T> list, {required int Function(T, T) compare}) {
  for (var i = 1; i < list.length; i++) {
    final item = list[i];
    var j = i - 1;
    while (j >= 0 && compare(list[j], item) > 0) {
      list[j + 1] = list[j];
      j--;
    }
    list[j + 1] = item;
  }
}

/// Reanimated's `withSpring` with a duration and a damping ratio (Swift's `PerspectiveRolodexSpring`):
/// the stiffness is solved so the energy falls to the threshold after 1.5 × the duration, and each
/// frame moves along the exact solution from where the last one left it.
class PerspectiveRolodexSpring {
  PerspectiveRolodexSpring({
    required double from,
    required this.target,
    required double velocity,
    required double carried,
    required double duration,
    required double dampingRatio,
  }) {
    var v = carried + velocity;
    if ((target > from && v < 0) || (target < from && v > 0)) v = 0;
    this.velocity = v;
    final x0 = from - target;
    final zeta = dampingRatio;
    final settling = duration * 1.5;
    double energy(double x, double v, double k) => .5 * k * x * x + .5 * v * v;
    double difference(double k) {
      final w = math.sqrt(k) * zeta;
      final xt = (x0 + (v + x0 * w) * settling) * math.exp(-w * settling);
      final vt =
          (x0 + (v + x0 * w) * settling) * math.exp(-w * settling) * -w +
          (v + x0 * w) * math.exp(-w * settling);
      return energy(xt, vt, k) / energy(x0, v, k) - _threshold;
    }

    var low = 2.220446049250313e-16, high = 8e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while ((difference(k)).abs() > _threshold * 1e-3 && left > 0) {
      left--;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    if (!k.isFinite) k = 170;
    _stiffness = k;
    _zeta = zeta;
    _omega0 = math.sqrt(k);
    _omega1 = zeta < 1 ? _omega0 * math.sqrt(1 - zeta * zeta) : 0;
    // Swift measures the start energy with the raw velocity argument (not the carried sum).
    _initialEnergy = energy(x0, velocity, k);
  }

  static const _threshold = 6e-9;
  final double target;
  late double velocity;
  late final double _zeta, _omega0, _omega1, _stiffness, _initialEnergy;

  /// The value [dt] seconds on from [value]; [done] turns true once it rests on the target.
  bool done = false;
  double step(double value, double dt) {
    if (_initialEnergy == 0) {
      done = true;
      return target;
    }
    final x0 = value - target, v0 = velocity, t = dt;
    double next;
    if (_zeta < 1) {
      final sin1 = math.sin(_omega1 * t), cos1 = math.cos(_omega1 * t);
      final envelope = math.exp(-_zeta * _omega0 * t);
      final frag =
          envelope *
          (sin1 * ((v0 + _zeta * _omega0 * x0) / _omega1) + x0 * cos1);
      next = target + frag;
      velocity =
          -_zeta * _omega0 * frag +
          envelope * (cos1 * (v0 + _zeta * _omega0 * x0) - _omega1 * x0 * sin1);
    } else {
      final envelope = math.exp(-_omega0 * t);
      next = target + envelope * (x0 + (v0 + _omega0 * x0) * t);
      velocity =
          envelope * -_omega0 * (x0 + (v0 + _omega0 * x0) * t) +
          envelope * (v0 + _omega0 * x0);
    }
    final now =
        .5 * _stiffness * (target - next) * (target - next) +
        .5 * velocity * velocity;
    if (now / _initialEnergy <= _threshold) {
      velocity = 0;
      done = true;
      return target;
    }
    return next;
  }
}
