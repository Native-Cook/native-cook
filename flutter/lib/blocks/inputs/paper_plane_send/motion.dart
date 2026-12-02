import 'dart:math' as math;

// Paper Plane Send: the scene's fixed numbers and the film, ported from Swift's PaperPlaneSendMotion. One
// loop time drives everything: the typing, the 2D paper, the fold, the plane's pose on screen and the
// thread. Every value is a pure function of t (and of the screen's geometry), so t = loop gives the same
// frame as t = 0, and a finger only moves the clock (to the send) and sets the throw's size.
//
//  0.0 – 0.6   rest: three bubbles, an empty composer
//  0.6 – 2.3   the message types itself into the field (no keyboard); the send button lights up
//  2.3 – 2.6   a finger arrives on the send button, 2.6 it presses
//  2.7 – 3.1   the message leaves the field as a sheet of paper
//  3.06 – 3.16 hand-off: the 3D sheet fades in over the 2D paper, the 2D paper fades out
//  3.12 – 4.52 the fold; 4.52 – 5.72 the flight; 5.68 the sent bubble pops in; 6.0 "Delivered"
//  7.4 – 8.2   reset; 8.2 – 9.0 rest (last frame = first frame)

/// Every hinged panel of plane.glb: its node, where its hinge sits in its parent (metres), the hinge's
/// axis in the parent's frame, its folded angle (deg) and its fold step (span in seconds of the fold).
class PlaneHinge {
  const PlaneHinge(
    this.node,
    this.px,
    this.py,
    this.pz,
    this.ax,
    this.ay,
    this.az,
    this.deg,
    this.from,
    this.to,
  );
  final String node;
  final double px, py, pz, ax, ay, az, deg, from, to;
}

/// The screen's geometry the motion needs (pt): the screen, the sheet's centre and width, the centre of
/// the new message's place in the thread, and the throw's size (1 .. throwMax).
class PlaneGeo {
  PlaneGeo({
    this.w = 393,
    this.h = 852,
    this.sheetX = 196.5,
    this.sheetY = 655,
    this.slotX = 250,
    this.slotY = 713,
    this.sheetPt = 196.5,
    this.amp = 1,
  });
  double w, h, sheetX, sheetY, slotX, slotY, sheetPt, amp;
}

/// The plane on screen: x, y (pt), heading (deg, 0 = nose right, 90 = up), tilt (deg), roll (deg),
/// scale. Mutable and reused (no allocation per frame).
class PlanePose {
  double x = 0, y = 0, heading = 0, tilt = 0, roll = 0, scale = 1;
}

abstract final class PaperPlaneSendMotion {
  static const double loop = 9;

  // MARK: scene

  /// The sheet (metres): sheetL along the nose axis (+x), sheetW across (z).
  static const sheetL = .21;
  static const sheetW = .148;

  static const foldS = 1.4;
  static const _corner = (0.0, .42),
      _second = (.32, .76),
      _half = (.68, 1.08),
      _wing = (.98, 1.4);

  static final hinges = <PlaneHinge>[
    _h('KeelR', 0, -.0005, 0, 1, 0, 0, -86, _half),
    _h('WingR', .105, .00025, 0, -.992049, 0, .125849, -77, _wing),
    _h('FlapBKR', .105, .001, 0, -.92388, 0, .382683, 179, _second),
    _h('FlapBWR', 0, .00075, 0, -.92388, 0, .382683, 179, _second),
    _h('FlapC1KR', 0, -.0005, 0, -.707107, 0, .707107, 179, _corner),
    _h('FlapC1WR', 0, -.0005, 0, -.707107, 0, .707107, 179, _corner),
    _h('FlapC2KR', 0, -.0005, 0, -.382683, 0, .92388, -179, _second),
    _h('FlapC2WR', 0, -.0005, 0, -.382683, 0, .92388, -179, _second),
    _h('KeelL', 0, -.0005, 0, 1, 0, 0, 86, _half),
    _h('WingL', .105, .00025, 0, -.992049, 0, -.125849, 77, _wing),
    _h('FlapBKL', .105, .001, 0, -.92388, 0, -.382683, -179, _second),
    _h('FlapBWL', 0, .00075, 0, -.92388, 0, -.382683, -179, _second),
    _h('FlapC1KL', 0, -.0005, 0, -.707107, 0, -.707107, -179, _corner),
    _h('FlapC1WL', 0, -.0005, 0, -.707107, 0, -.707107, -179, _corner),
    _h('FlapC2KL', 0, -.0005, 0, -.382683, 0, -.92388, 179, _second),
    _h('FlapC2WL', 0, -.0005, 0, -.382683, 0, -.92388, 179, _second),
  ];

  static PlaneHinge _h(
    String n,
    double px,
    double py,
    double pz,
    double ax,
    double ay,
    double az,
    double deg,
    (double, double) span,
  ) => PlaneHinge(n, px, py, pz, ax, ay, az, deg, span.$1, span.$2);

  /// Camera: straight at the plane z = 0.
  static const vfovDeg = 24.0;
  static const near = .05;
  static const far = 20.0;

  /// Palette (sRGB).
  static const bg = 0x191C22;
  static const bgTop = 0x20242C;
  static const field = 0x272B34;
  static const bubbleIn = 0x2D313B;
  static const bubbleOut = 0x2E6BE6;
  static const ink = 0xF2F3F5;
  static const mute = 0xAEB3BE;
  static const paper = 0xEFECE3;
  static const paperInk = 0x24262B;

  /// Copy: an invented chat app and a short thread.
  static const app = 'Pidgin';
  static const contact = 'Ines Varga';
  static const contactInitials = 'IV';
  static const thread = <(bool, String)>[
    (false, 'Are you boarding yet?'),
    (true, 'Just sat down. Window seat'),
    (false, 'Nice. What time do you land?'),
  ];
  static const message = 'Landing at 6:40, save me a seat';
  static const delivered = 'Delivered';

  // MARK: film

  static const type = .6, typeEnd = 2.3, tap = 2.6, lift = 2.7, liftEnd = 3.1;
  static const fold = 3.12, foldEnd = 3.12 + foldS;
  static const flight = 3.12 + foldS, flightEnd = 3.12 + foldS + 1.2;
  static const pop = 3.12 + foldS + 1.16;
  static const deliveredAtT = 6.0, reset = 7.4, resetEnd = 8.2;

  static const reducedT = 6.8;
  static const handoff = .06;
  static const tiltFold = 38.0, rollFold = -16.0, rise = 26.0, dip = 9.0;
  static const tiltFly = 20.0, bank = 34.0, scaleEnd = .2;
  static const popZ = 13.0, popW = 24.0, popFrom = .55;
  static const throwMax = 1.35;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double k) => a + (b - a) * k;
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeInOutSine(double x) => -(math.cos(math.pi * x) - 1) / 2;
  static double smooth(double x) => x * x * (3 - 2 * x);

  static double popStep(double tau) {
    if (tau <= 0) return 0;
    return 1 -
        math.exp(-popZ * tau) *
            (math.cos(popW * tau) + popZ / popW * math.sin(popW * tau));
  }

  // the composer

  /// How many characters of the message the field shows.
  static int typedCount(double t) {
    if (t >= lift) return 0;
    return (seg(t, type, typeEnd) * message.length + 1e-6).floor();
  }

  /// The film's finger on the send button: opacity.
  static double ghostOpacity(double t) =>
      seg(t, tap - .3, tap - .06) * (1 - seg(t, tap + .12, tap + .36));

  /// The film's finger on the send button: pressed 0..1.
  static double ghostPressed(double t) =>
      seg(t, tap - .06, tap + .02) * (1 - seg(t, tap + .06, tap + .18));

  // the 2D paper and the hand-off

  static double liftAt(double t) => easeInOutCubic(seg(t, lift, liftEnd));
  static double paperAlpha(double t) =>
      seg(t, lift, lift + .06) *
      (1 - seg(t, liftEnd + .02, liftEnd + .02 + handoff));
  static double wordsAlpha(double t) => 1 - seg(t, lift + .1, liftEnd - .08);

  /// The 3D layer's opacity: in over the flat 2D paper, out into the bubble's pop.
  static double stageAlpha(double t) =>
      seg(t, liftEnd - .04, liftEnd - .04 + handoff) *
      (1 - seg(t, pop - .02, pop + .06));

  /// Whether the 3D part of the film is on.
  static bool stageOn(double t) => t >= liftEnd - .1 && t <= flightEnd + .1;
  static double foldTime(double t) => math.min(foldS, math.max(0, t - fold));

  // the flight

  static final _xs = List<double>.filled(5, 0), _ys = List<double>.filled(5, 0);

  /// The flight path at s (0..1), screen points, and its tangent, written into [out] (x, y, dx, dy).
  static void pathAt(double s, PlaneGeo g, List<double> out) {
    final a = g.amp;
    final x0 = g.sheetX, y0 = g.sheetY - rise;
    _xs
      ..[0] = x0
      ..[1] = x0 - .16 * g.w * a
      ..[2] = x0 + .02 * g.w
      ..[3] = x0 + .3 * g.w
      ..[4] = g.slotX;
    _ys
      ..[0] = y0
      ..[1] = y0 - .22 * g.h * a
      ..[2] = y0 - .4 * g.h * a
      ..[3] = y0 - .27 * g.h * a
      ..[4] = g.slotY;
    final f = clamp01(s) * 4;
    final i = math.min(3, f.floor());
    final u = f - i;
    final xa = i == 0 ? 2 * _xs[0] - _xs[1] : _xs[i - 1];
    final ya = i == 0 ? 2 * _ys[0] - _ys[1] : _ys[i - 1];
    final xd = i == 3 ? 2 * _xs[4] - _xs[3] : _xs[i + 2];
    final yd = i == 3 ? 2 * _ys[4] - _ys[3] : _ys[i + 2];
    out[0] = _catV(xa, _xs[i], _xs[i + 1], xd, u);
    out[1] = _catV(ya, _ys[i], _ys[i + 1], yd, u);
    out[2] = _catD(xa, _xs[i], _xs[i + 1], xd, u);
    out[3] = _catD(ya, _ys[i], _ys[i + 1], yd, u);
  }

  static double _catV(double p0, double p1, double p2, double p3, double u) {
    final a = -p0 + 3 * p1 - 3 * p2 + p3,
        b = 2 * p0 - 5 * p1 + 4 * p2 - p3,
        c = p2 - p0;
    return .5 * (a * u * u * u + b * u * u + c * u + 2 * p1);
  }

  static double _catD(double p0, double p1, double p2, double p3, double u) {
    final a = -p0 + 3 * p1 - 3 * p2 + p3,
        b = 2 * p0 - 5 * p1 + 4 * p2 - p3,
        c = p2 - p0;
    return .5 * (3 * a * u * u + 2 * b * u + c);
  }

  static double flightAt(double t) => smooth(seg(t, flight, flightEnd));

  static final _p = List<double>.filled(4, 0);

  /// The plane's pose at t, written into [o]. The flat sheet is (sheet centre, 0, 0, 0, 1).
  static void poseAt(double t, PlaneGeo g, PlanePose o) {
    if (t < flight) {
      pathAt(0, g, _p);
      final launch = math.atan2(-_p[3], _p[2]) * 180 / math.pi;
      final k = easeInOutCubic(seg(t, fold, foldEnd));
      o
        ..x = g.sheetX
        ..y =
            g.sheetY -
            rise * k +
            dip * math.sin(math.pi * seg(t, foldEnd - .24, foldEnd))
        ..heading = launch * k
        ..tilt = tiltFold * easeInOutSine(seg(t, fold, fold + .9))
        ..roll = rollFold * k
        ..scale = 1;
      return;
    }
    final s = flightAt(t);
    pathAt(s, g, _p);
    o
      ..x = _p[0]
      ..y = _p[1]
      ..heading = math.atan2(-_p[3], _p[2]) * 180 / math.pi
      ..tilt = lerp(tiltFold, tiltFly, s)
      ..roll = rollFold * (1 - clamp01(s * 3)) + bank * math.sin(math.pi * s)
      ..scale = 1 - (1 - scaleEnd) * math.pow(s, 2.2);
  }

  static final _shadowPose = PlanePose();

  /// The plane's soft shadow on the chat: centre, radii (pt), opacity, written into [out] (x, y, rx, ry, a).
  static void shadowAt(double t, PlaneGeo g, List<double> out) {
    final p = _shadowPose;
    poseAt(t, g, p);
    final s = t < flight ? 0.0 : flightAt(t);
    final f = seg(t, fold, foldEnd);
    final up = f * .35 + s * .65;
    final size = g.sheetPt * p.scale;
    final r = easeInOutSine(seg(t, fold + .1, fold + .7));
    out[0] = p.x + 28 * up * p.scale;
    out[1] = p.y + (22 * r + 40 * up) * p.scale;
    out[2] = size * lerp(.3, .42, r) * lerp(1, .8, f);
    out[3] = size * lerp(.2, .3, r) * lerp(1, .7, f);
    out[4] = stageAlpha(t) * r * lerp(.7, .3, up);
  }

  // the thread

  static double shiftAt(double t) =>
      easeInOutCubic(seg(t, flightEnd - .3, flightEnd)) -
      easeInOutCubic(seg(t, reset, resetEnd));
  static double bubbleOpacity(double t) =>
      seg(t, pop, pop + .08) * (1 - seg(t, reset, reset + .4));
  static double bubbleScale(double t) =>
      popFrom + (1 - popFrom) * popStep(t - pop);
  static double deliveredAt(double t) =>
      seg(t, deliveredAtT, deliveredAtT + .25) *
      (1 - seg(t, reset, reset + .3));

  /// The send button: lit while there is something to send.
  static double sendLitAt(double t) =>
      seg(t, type, type + .18) * (1 - seg(t, lift, lift + .18));
}
