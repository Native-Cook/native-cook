import 'dart:math' as math;
import 'dart:typed_data';

/// The film's numbers (Swift's `RopeTextTrail` statics).
abstract final class RopeTextTrailMotion {
  static const loop = 10.0;
  static const moveStart = 1.5;
  static const moveEnd = 7.7;
  static const fontSize = 32.0;
  static const dotGap = 9.0;
  static const margin = 20.0;

  /// Instrument Serif's x-height (510 / 1000 em), from its OS/2 table.
  static const xHeightEm = .51;
  static const regularFamily = 'RopeTextTrailInstrumentSerifRegular';
  static const italicFamily = 'RopeTextTrailInstrumentSerifItalic';

  /// Touch: the release spring's span and the head's glide time constant.
  static const relaxSpan = 1.2;
  static const follow = .14;

  /// Without the loop the resting rope sways once every [idleSway] seconds.
  static const idleSway = 3.8;

  /// The sway's amount over its window, phi = 0 ... 1: a sag and a lift that start and end still.
  static double sway(double phi) =>
      math.sin(2 * math.pi * phi) * math.sin(math.pi * phi) / .77;

  static double easeInOutSine(double t) => -(math.cos(math.pi * t) - 1) / 2;

  /// A damped spring from 0 to 1 over x = 0 ... 1, with a 4 % overshoot; exactly 0 before and 1 after.
  static double spring(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    return 1 - math.exp(-6 * x) * math.cos(5.65 * x);
  }
}

/// A polyline measured by arc length; points along it are sampled with a smoothed tangent. Grows
/// in place, so a frame never allocates once it has its capacity.
class RopePolyline {
  RopePolyline([int capacity = 64])
    : xs = Float64List(capacity),
      ys = Float64List(capacity),
      ls = Float64List(capacity);

  Float64List xs, ys, ls;
  int n = 0;

  /// The last [pointAt] / [sample] result.
  double ox = 0, oy = 0, angle = 0;

  void clear() => n = 0;

  void add(double x, double y) {
    if (n == xs.length) {
      final cap = n * 2;
      xs = Float64List(cap)..setRange(0, n, xs);
      ys = Float64List(cap)..setRange(0, n, ys);
      ls = Float64List(cap)..setRange(0, n, ls);
    }
    xs[n] = x;
    ys[n] = y;
    ls[n] = n == 0
        ? 0
        : ls[n - 1] +
              math.sqrt(
                (x - xs[n - 1]) * (x - xs[n - 1]) +
                    (y - ys[n - 1]) * (y - ys[n - 1]),
              );
    n++;
  }

  /// Drops the first [count] points (the arc lengths are rebased).
  void dropFirst(int count) {
    if (count <= 0) return;
    final base = ls[count];
    for (var i = count; i < n; i++) {
      xs[i - count] = xs[i];
      ys[i - count] = ys[i];
      ls[i - count] = ls[i] - base;
    }
    n -= count;
  }

  double get length => n == 0 ? 0 : ls[n - 1];

  void pointAt(double s) {
    if (n < 2) {
      ox = n == 0 ? 0 : xs[0];
      oy = n == 0 ? 0 : ys[0];
      return;
    }
    s = math.min(math.max(s, 0), length);
    var lo = 0, hi = n - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (ls[mid] <= s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final span = ls[hi] - ls[lo];
    final t = span > 0 ? (s - ls[lo]) / span : 0.0;
    ox = xs[lo] + (xs[hi] - xs[lo]) * t;
    oy = ys[lo] + (ys[hi] - ys[lo]) * t;
  }

  /// The point at arc length [s] and the tangent's angle, taken over +-4 pt so corners stay smooth.
  void sample(double s) {
    pointAt(s - 4);
    final ax = ox, ay = oy;
    pointAt(s + 4);
    angle = math.atan2(oy - ay, ox - ax);
    pointAt(s);
  }
}

/// Every letter's place, turn, scale and opacity, and the head.
class RopeTextTrailRope {
  RopeTextTrailRope(int n)
    : x = Float64List(n),
      y = Float64List(n),
      angle = Float64List(n),
      scale = Float64List(n),
      opacity = Float64List(n);

  final Float64List x, y, angle, scale, opacity;
  double headX = 0, headY = 0;

  void copyFrom(RopeTextTrailRope o) {
    x.setAll(0, o.x);
    y.setAll(0, o.y);
    angle.setAll(0, o.angle);
    scale.setAll(0, o.scale);
    opacity.setAll(0, o.opacity);
    headX = o.headX;
    headY = o.headY;
  }
}

typedef _M = RopeTextTrailMotion;

/// The sentence measured and the paths it lies on, for one screen size.
class RopeTextTrailLayout {
  RopeTextTrailLayout({
    required this.chars,
    required this.accentMask,
    required this.advances,
    required double width,
    required double height,
  }) {
    final count = chars.length;
    centers = Float64List(count);
    var s = 0.0;
    for (var i = 0; i < count; i++) {
      centers[i] = s + advances[i] / 2;
      s += advances[i];
    }
    textLength = s;
    x0 = _M.margin;
    x1 = width - _M.margin;
    cy = height * .5;
    final ropeLength = s + _M.dotGap + 4;
    // Solve the amplitude so the curve is the rope's length plus 20 pt.
    final target = ropeLength + 20;
    final probe = RopePolyline(401);
    var lo = 0.0, hi = 160.0;
    for (var k = 0; k < 40; k++) {
      final mid = (lo + hi) / 2;
      _curve(probe, 0, mid, 0, 400);
      if (probe.length < target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    amp = (lo + hi) / 2;
    _curve(rest, cy, amp, 0, 200);
    tailStart = (rest.length - ropeLength) / 2;
    headRest = tailStart + s + _M.dotGap;

    // The autoplay path: a lead-in, the resting curve up to the head, the drawn loops, the curve again.
    final w = width, h = height;
    final pts = RopePolyline(1024);
    final sx = rest.xs[0], sy = rest.ys[0];
    rest.sample(0);
    final a0 = rest.angle;
    for (var k = 240.0; k > 0; k -= 20) {
      pts.add(sx - math.cos(a0) * k, sy - math.sin(a0) * k);
    }
    for (var i = 0; i < rest.n; i++) {
      if (_arcOf(rest.xs[i]) < headRest) pts.add(rest.xs[i], rest.ys[i]);
    }
    rest.pointAt(headRest);
    pts.add(rest.ox, rest.oy);
    final leadIn = pts.length;
    List<double> at(double s) {
      rest.pointAt(s);
      return [rest.ox, rest.oy];
    }

    final controls = <List<double>>[
      at(headRest - 40),
      at(headRest),
      [.89 * w, .375 * h],
      [.78 * w, .235 * h],
      [.56 * w, .18 * h],
      [.34 * w, .22 * h],
      [.22 * w, .33 * h],
      [.30 * w, .45 * h],
      [.55 * w, .535 * h],
      [.76 * w, .63 * h],
      [.78 * w, .76 * h],
      [.62 * w, .835 * h],
      [.38 * w, .82 * h],
      [.19 * w, .73 * h],
      [.11 * w, .615 * h],
      at(0),
      at(40),
    ];
    for (var seg = 1; seg < controls.length - 2; seg++) {
      final p0 = controls[seg - 1],
          p1 = controls[seg],
          p2 = controls[seg + 1],
          p3 = controls[seg + 2];
      for (var k = 1; k <= 24; k++) {
        final t = k / 24, t2 = t * t, t3 = t2 * t;
        double f(int c) =>
            .5 *
            ((2 * p1[c]) +
                (-p0[c] + p2[c]) * t +
                (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t2 +
                (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t3);
        pts.add(f(0), f(1));
      }
    }
    // The drawn part ends on the resting curve's first point, so from there the arc runs as on the curve.
    final drawn = pts.length;
    for (var i = 1; i < rest.n; i++) {
      if (_arcOf(rest.xs[i]) < headRest + 60) pts.add(rest.xs[i], rest.ys[i]);
    }
    master = pts;
    masterStart = leadIn;
    masterEnd = drawn + headRest;
  }

  final List<String> chars;
  final List<bool> accentMask;
  final Float64List advances;
  late final Float64List centers;
  late final double textLength,
      x0,
      x1,
      cy,
      amp,
      tailStart,
      headRest,
      masterStart,
      masterEnd;
  final rest = RopePolyline(201);
  late final RopePolyline master;
  final _swayed = RopePolyline(121);

  double get xHeight => _M.xHeightEm * _M.fontSize;

  void _curve(RopePolyline out, double cy, double amp, double sway, int count) {
    out.clear();
    for (var i = 0; i <= count; i++) {
      final u = i / count;
      out.add(
        x0 + (x1 - x0) * u,
        cy - amp * math.sin(2 * math.pi * u) + 9 * sway * math.sin(math.pi * u),
      );
    }
  }

  /// The resting curve's points are evenly spaced in x, so a point's index gives its arc length.
  double _arcOf(double x) {
    final u = (x - rest.xs[0]) / (rest.xs[rest.n - 1] - rest.xs[0]);
    final i = (u * (rest.n - 1)).round();
    return rest.ls[math.min(math.max(i, 0), rest.n - 1)];
  }

  /// The rope lying on the resting curve, swayed by [sway] (-1 ... 1).
  void restRope(double sway, RopeTextTrailRope out) {
    var line = rest;
    if (sway != 0) {
      _curve(_swayed, cy, amp, sway, 120);
      line = _swayed;
    }
    for (var i = 0; i < chars.length; i++) {
      line.sample(tailStart + centers[i]);
      out.x[i] = line.ox;
      out.y[i] = line.oy;
      out.angle[i] = line.angle;
      out.scale[i] = 1;
      out.opacity[i] = 1;
    }
    line.pointAt(headRest);
    out.headX = line.ox;
    out.headY = line.oy;
  }

  /// The rope at [e] seconds into the autoplay loop.
  void autoRope(double e, RopeTextTrailRope out) {
    const a = _M.moveStart, b = _M.moveEnd;
    if (e < a || e >= b) {
      final phi = (e >= b ? e - b : e + _M.loop - b) / (_M.loop - (b - a));
      restRope(_M.sway(phi), out);
      return;
    }
    final tau = (e - a) / (b - a);
    final head =
        masterStart + _M.easeInOutSine(tau) * (masterEnd - masterStart);
    final speed =
        (masterEnd - masterStart) *
        math.pi /
        2 *
        math.sin(math.pi * tau) /
        (b - a);
    ropeOn(master, head, math.min(1, speed / 700), out);
  }

  /// The rope along a drawn line whose head is at arc length [head], moving with [m] (0 ... 1).
  void ropeOn(RopePolyline line, double head, double m, RopeTextTrailRope out) {
    final stretch = 1 + .10 * m;
    final n = math.max(chars.length - 1, 1);
    for (var i = 0; i < chars.length; i++) {
      line.sample(head - _M.dotGap - (textLength - centers[i]) * stretch);
      final tail = 1 - i / n;
      out.x[i] = line.ox;
      out.y[i] = line.oy;
      out.angle[i] = line.angle;
      out.scale[i] = 1 - .18 * m * tail;
      out.opacity[i] = 1 - .40 * m * tail;
    }
    line.pointAt(head);
    out.headX = line.ox;
    out.headY = line.oy;
  }
}
