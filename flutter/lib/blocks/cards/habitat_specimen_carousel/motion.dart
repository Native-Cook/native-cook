import 'dart:math' as math;
import 'dart:typed_data';

// Clocks, timeline, poses and the rig of Habitat Specimen Carousel (HabitatMotion.kt and
// HabitatRig.kt of the Kotlin twin, the Swift build's HabitatSpecimenCarouselMotion/Rig): one
// ambient loop of 13.5 s for idle life; the carousel's timeline (3 s at rest, 1.5 s crossing per
// specimen); a move's progress (`power`, 1.8 s) and its effect clock (`fx`, to 3.9 s).

const double hscLoop = 13.5;
const double _hold = 3 / hscLoop;
const double _cross = 1.5 / hscLoop;
const double _slot = _hold + _cross;

/// Each specimen rests for 3 s, performs its signature move, then crosses for 1.5 s.
const List<double> hscSnapTimes = [0, _slot, _slot * 2];
const double hscSignatureMs = 1800;

/// One landing squash after a specimen arrives (landEnvelope).
const double hscLandMs = 620;
const double _signatureStart = .55 / hscLoop;
const double _signature = hscSignatureMs / 1000 / hscLoop;

/// How long a move's particles outlive the move itself (seconds from its start).
const double hscFxS = 3.9;

/// Choose Your Ball's drag rule: one wipe, one specimen.
const double hscPanReach = 1;
const double hscPanResist = 6;
const double hscFlingProjection = .18;

/// How far the specimens drift across a crossing, as a fraction of the screen width.
const double hscExchangeDrift = .16;

/// Margin around the art square, so a hop, a squash or a wing beat is never cut by the canvas.
const double hscCreaturePad = .14;

const double _tau = math.pi * 2;
const double _rad = math.pi / 180;

double hscClamp(double v, [double lo = 0, double hi = 1]) =>
    v < lo ? lo : (v > hi ? hi : v);

double hscWrap(double v) => ((v % 3) + 3) % 3;

double hscDistance(int index, double position) =>
    hscWrap(index - position + 1.5) - 1.5;

/// JavaScript's Math.round: halves go up, also below zero.
double hscRound(double v) => (v + .5).floorToDouble();

/// Round to the nearest slot index the way `Math.round(wrapPosition(p)) % 3` does.
int hscNearest(double position) => hscRound(hscWrap(position)).toInt() % 3;

double hscEaseCrossing(double x) {
  var t = hscClamp(x);
  for (var i = 0; i < 7; i++) {
    final a = 1 - t;
    final delta = 3 * a * a * t * .77 + 3 * a * t * t * .175 + t * t * t - x;
    final derivative =
        3 * a * a * .77 + 6 * a * t * (.175 - .77) + 3 * t * t * (1 - .175);
    if (derivative.abs() < .00001) break;
    t = hscClamp(t - delta / derivative);
  }
  return 3 * (1 - t) * t * t + t * t * t;
}

int _slotIndex(double progress) =>
    math.min(2, (hscClamp(progress) / _slot).floor());
double _slotLocal(double progress) =>
    hscClamp(progress) - _slotIndex(progress) * _slot;

double hscTimelinePosition(double progress) {
  final index = _slotIndex(progress), local = _slotLocal(progress);
  return local < _hold
      ? index.toDouble()
      : index + hscEaseCrossing((local - _hold) / _cross);
}

/// Signature progress (0..1) while a resting specimen performs; 0 otherwise.
double hscTimelineSignature(double progress) {
  final t = (_slotLocal(progress) - _signatureStart) / _signature;
  return t > 0 && t < 1 ? t : 0;
}

/// The specimen whose slot this is: it performs, and its particles stay its own.
int hscTimelinePerformer(double progress) => _slotIndex(progress);

/// Seconds since the resting specimen's move began; -1 outside a move and its afterlife.
double hscTimelineEffect(double progress) {
  final seconds = (_slotLocal(progress) - _signatureStart) * hscLoop;
  return seconds > 0 && seconds < hscFxS ? seconds : -1;
}

/// The demo visits every panel: About -> Base stats -> Evolution.
int hscTimelineTab(double progress) {
  final index = _slotIndex(progress), local = _slotLocal(progress);
  if (index == 0) return local < _hold - .5 / hscLoop ? 0 : 1;
  if (index == 1) return 1;
  if (local < .2 / hscLoop) return 1;
  return local < _hold ? 2 : 0;
}

/// Anticipation and release envelope of a signature move.
double hscSignatureEnvelope(double t) {
  if (t <= 0 || t >= 1) return 0;
  final rise = hscClamp((t - .08) / .14);
  final fall = hscClamp((t - .6) / .4);
  return rise * rise * (3 - 2 * rise) * (1 - fall * fall * (3 - 2 * fall));
}

/// The exchange pose of one specimen: `role` 0 is outgoing, 1 incoming, -1 off stage.
class HscExchange {
  int role = -1;
  double f = 0, drift = 0, scale = 1;

  void set(int index, double position, bool reduced) {
    final p = hscWrap(reduced ? hscRound(position) : position);
    final from = p.floor() % 3;
    f = reduced ? 0 : p - p.floorToDouble();
    if (index == from) {
      role = 0;
      drift = -.5 * f * f;
      scale = 1 - .05 * f;
      return;
    }
    final u = 1 - f;
    if (index == (from + 1) % 3 && f > .0005) {
      role = 1;
      drift = u * u;
      scale = 1 + .05 * u * u;
      return;
    }
    role = -1;
    drift = 0;
    scale = 1;
  }
}

/// A signed current follows both the finger's travel and its velocity.
double hscInfluence(double translation, double velocity, double gap) =>
    hscClamp(
      velocity / (gap * 4) + hscClamp(translation / gap, -1, 1) * .18,
      -1,
      1,
    );

/// JS twin of the shaders' seam at one height (the incoming habitat enters from the right).
double hscSeamLine(double y, double f, double phase) {
  final bow = math.sin(math.pi * f);
  return 1.08 -
      1.16 * f +
      bow *
          (.04 * math.sin(y * 5.5 + phase) +
              .018 * math.sin(y * 14 - phase * 2 + 1.3));
}

/// Erase-then-type timing over one crossing, sampled from the carousel position.
class HscCrossing {
  int from = 0, to = 1;
  double erase = 1, type = 0;
  bool settled = true;

  void set(double position, int count) {
    final wrapped = ((position % count) + count) % count;
    from = wrapped.floor() % count;
    final f = wrapped - wrapped.floorToDouble();
    erase = 1 - hscClamp(f / .55);
    type = hscClamp((f - .38) / .62);
    to = (from + 1) % count;
    settled = f < .0005;
  }
}

// ---- The rig ----

class HscSway {
  const HscSway(this.degrees, this.cycles, this.phase);
  final double degrees, cycles, phase;
}

class HscJoint {
  const HscJoint(
    this.pivot,
    this.center,
    this.radius,
    this.sway, [
    this.twitch,
    this.twitchAt = const [],
  ]);
  final List<double> pivot, center;
  final double radius;
  final List<HscSway> sway;
  final double? twitch;
  final List<double> twitchAt;
}

class HscAccent {
  const HscAccent(this.joint, this.degrees, this.window, this.hz, this.phase);
  final int joint;
  final double degrees;
  final List<double> window;
  final double hz, phase;
}

class HscRig {
  const HscRig({
    required this.feet,
    required this.chest,
    required this.hips,
    required this.joints,
    required this.eyes,
    required this.blinks,
    required this.glowAt,
    required this.glowRadius,
    required this.glowColor,
    required this.faceAt,
    required this.faceRadius,
    required this.faceShift,
    this.flame,
    required this.yaw,
    required this.tilt,
    required this.actBlinks,
    required this.accents,
    required this.phase,
  });

  final double feet, hips, phase, glowRadius, faceRadius, faceShift;
  final List<double> chest, blinks, glowAt, glowColor, faceAt, actBlinks;
  final List<HscJoint> joints;
  final List<List<double>> eyes;

  /// base x, base y, height, area x, area y, radius x, radius y.
  final List<double>? flame;

  /// Acting keys (seconds, value) for the head's turn and tilt during the move.
  final List<double> yaw, tilt;
  final List<HscAccent> accents;
}

const hscRigs = <HscRig>[
  // Charizard: wings beat out of step, the tail flame flickers on two periods.
  HscRig(
    feet: 495,
    chest: [256, 392, 96],
    hips: 440,
    phase: 0,
    joints: [
      HscJoint([268, 300], [245, 150], 88, [HscSway(1.6, 3, .1)]),
      HscJoint([226, 276], [95, 245], 122, [
        HscSway(2.6, 4, 0),
        HscSway(.9, 7, .3),
      ]),
      HscJoint([292, 280], [420, 250], 122, [
        HscSway(-2.4, 4, .37),
        HscSway(-.8, 7, .71),
      ]),
      HscJoint([396, 446], [452, 372], 62, [
        HscSway(3.4, 18, .2),
        HscSway(2.0, 12, .55),
      ]),
    ],
    eyes: [
      [239, 136, 9, 5.5],
      [0, 0, 0, 0],
    ],
    blinks: [1.2, 4.6, 8.1, 8.42, 11.6],
    glowAt: [452, 380],
    glowRadius: 150,
    glowColor: [1, .55, .2],
    faceAt: [250, 140],
    faceRadius: 52,
    faceShift: 5,
    flame: [452, 402, 110, 451, 345, 38, 68],
    yaw: [
      0,
      0,
      .18,
      0,
      .55,
      .85,
      1.15,
      .85,
      1.7,
      .2,
      2.3,
      -.25,
      3.2,
      -.1,
      3.9,
      0,
    ],
    tilt: [0, 0, .5, -2, 1.2, -3, 2, -4, 2.8, -1, 3.9, 0],
    actBlinks: [.2, 1.72],
    accents: [
      HscAccent(1, 4, [.2, .45, 1.1, 1.6], 2.2, 0),
      HscAccent(2, -3.5, [.2, .45, 1.1, 1.6], 2.2, .12),
    ],
  ),
  // Blastoise: a heavy body, so its head and arm move least and slowest.
  HscRig(
    feet: 500,
    chest: [300, 330, 112],
    hips: 405,
    phase: .31,
    joints: [
      HscJoint([300, 166], [320, 104], 78, [HscSway(1.8, 3, .4)]),
      HscJoint([372, 252], [432, 292], 62, [
        HscSway(3.0, 3, .6),
        HscSway(.8, 6, .1),
      ]),
      HscJoint([112, 262], [88, 266], 26, [HscSway(-3.0, 3, .85)]),
      HscJoint([0, 0], [0, 0], 0, []),
    ],
    eyes: [
      [309, 94, 11, 7],
      [0, 0, 0, 0],
    ],
    blinks: [2.1, 5.6, 5.95, 9.4, 12.6],
    glowAt: [409, 196],
    glowRadius: 140,
    glowColor: [.5, .85, 1],
    faceAt: [318, 100],
    faceRadius: 58,
    faceShift: 6,
    yaw: [0, 0, .15, 0, .4, -.45, 1.05, -.45, 1.5, .15, 2.1, .4, 3, .3, 3.9, 0],
    tilt: [0, 0, .3, 1.5, 1, 1.5, 1.6, 3, 2.6, 3, 3.9, 0],
    actBlinks: [.4, 1.5],
    accents: [
      HscAccent(1, 3, [.2, .32, 1, 1.4], 0, 0),
      HscAccent(2, -3, [.24, .36, 1, 1.45], 0, 0),
    ],
  ),
  // Bulbasaur: the bulb sways and its tip follows a beat later; one ear twitches now and then.
  HscRig(
    feet: 492,
    chest: [292, 420, 122],
    hips: 432,
    phase: .62,
    joints: [
      HscJoint([258, 432], [190, 300], 152, [HscSway(1.3, 3, .15)]),
      HscJoint([330, 236], [345, 168], 96, [HscSway(2.6, 3, .3)]),
      HscJoint([350, 162], [366, 146], 42, [HscSway(3.2, 3, .45)]),
      HscJoint(
        [116, 240],
        [106, 214],
        27,
        [HscSway(1.5, 6, .2)],
        -9,
        [2.6, 9.9],
      ),
    ],
    eyes: [
      [86, 300, 20, 32],
      [251, 308, 40, 29],
    ],
    blinks: [.4, 3.9, 7.3, 10.6, 10.94, 12.9],
    glowAt: [377, 152],
    glowRadius: 190,
    glowColor: [.8, 1, .45],
    faceAt: [172, 300],
    faceRadius: 132,
    faceShift: 9,
    yaw: [0, 0, .3, 0, .6, .5, 1.3, .5, 1.8, -.3, 2.7, -.45, 3.4, -.2, 3.9, 0],
    tilt: [0, 0, .5, 1.5, 1.3, 2, 2, -1.5, 2.8, -2, 3.9, 0],
    actBlinks: [.62, 1.85],
    accents: [
      HscAccent(1, -2, [.5, .62, 1.2, 1.6], 0, 0),
      HscAccent(2, 3, [.55, .68, 1.3, 1.9], 3, .2),
    ],
  ),
];

/// Acting curve: a monotone cubic through (seconds, value) keys that never overshoots one.
double hscFlow(double t, List<double> k) {
  final n = k.length ~/ 2;
  double s(int i) => k[i * 2];
  double v(int i) => k[i * 2 + 1];
  if (t <= s(0)) return v(0);
  if (t >= s(n - 1)) return v(n - 1);
  var i = 0;
  while (s(i + 1) < t) {
    i++;
  }
  double slope(int j) => (v(j + 1) - v(j)) / (s(j + 1) - s(j));
  double tangent(int j) {
    if (j == 0 || j == n - 1) return 0;
    final a = slope(j - 1), b = slope(j);
    if (a * b <= 0) return 0;
    final w0 = 2 * (s(j + 1) - s(j)) + (s(j) - s(j - 1));
    final w1 = (s(j + 1) - s(j)) + 2 * (s(j) - s(j - 1));
    return (w0 + w1) / (w0 / a + w1 / b);
  }

  final h = s(i + 1) - s(i);
  final u = (t - s(i)) / h, u2 = u * u, u3 = u2 * u;
  return (2 * u3 - 3 * u2 + 1) * v(i) +
      (u3 - 2 * u2 + u) * h * tangent(i) +
      (-2 * u3 + 3 * u2) * v(i + 1) +
      (u3 - u2) * h * tangent(i + 1);
}

/// 0 -> 1 over [a, b], held, then back to 0 over [c, d].
double hscRises(double x, double a, double b, double c, double d) {
  final rise = hscClamp((x - a) / (b - a));
  final fall = hscClamp((x - c) / (d - c));
  return rise * rise * (3 - 2 * rise) * (1 - fall * fall * (3 - 2 * fall));
}

const _petBlinks = [.22, .56];

/// Eyelid closure (0 open, 1 shut): close 110 ms, hold 40 ms, reopen 190 ms with an ease-out.
double hscLidAt(double seconds, List<double> blinks) {
  var lid = 0.0;
  for (final blink in blinks) {
    var d = seconds - blink;
    if (d < -hscLoop / 2) d += hscLoop;
    if (d > hscLoop / 2) d -= hscLoop;
    var v = 0.0;
    if (d >= 0 && d < .11) {
      final u = d / .11;
      v = u * u * (3 - 2 * u);
    } else if (d >= .11 && d < .15) {
      v = 1;
    } else if (d >= .15 && d < .34) {
      final u = 1 - (d - .15) / .19;
      v = u * u * u;
    }
    lid = math.max(lid, v);
  }
  return lid;
}

double _twitchAt(double seconds, List<double> at) {
  var v = 0.0;
  for (final time in at) {
    final d = seconds - time;
    if (d >= 0 && d < .09) {
      v = math.max(v, math.sin((d / .09) * math.pi / 2));
    } else if (d >= .09 && d < .35) {
      final u = 1 - (d - .09) / .26;
      v = math.max(v, u * u * (3 - 2 * u));
    }
  }
  return v;
}

/// Height of the incoming specimen's hop across a crossing, as a fraction of its size.
const double hscHopHeight = .11;

double hscHopLift(double f) {
  final u = hscClamp((f - .3) / .62);
  return 4 * u * (1 - u);
}

/// Contact squash after a landing (0 -> 1 over LAND_MS): a fast squash, one overshoot, then rest.
double hscLandEnvelope(double progress) {
  if (progress <= 0 || progress >= 1) return 0;
  final s = progress * (hscLandMs / 1000);
  if (s < .05) {
    final u = s / .05;
    return u * u * (3 - 2 * u);
  }
  return math.exp(-(s - .05) * 7.5) * math.cos((s - .05) * 15);
}

/// Squash on the ground, recoil, then a damped settle (sx, sy, tx, ty). Origin is the feet.
void _signaturePose(double t, int index, Float64List out) {
  if (t <= 0 || t >= 1) {
    out
      ..[0] = 1
      ..[1] = 1
      ..[2] = 0
      ..[3] = 0;
    return;
  }
  final crouch = hscClamp(t / .11);
  final anticipation = t < .12
      ? crouch * crouch
      : 1 - hscClamp((t - .12) / .04);
  final seconds = math.max(0.0, t - .12) * (hscSignatureMs / 1000);
  final spring = t < .12
      ? 0.0
      : math.exp(-seconds * 6.5) * math.sin(seconds * 21);
  final lift = index == 0 ? 1.5 : (index == 2 ? 1.2 : .6);
  out
    ..[0] = 1 + .024 * anticipation - .018 * spring
    ..[1] = 1 - .042 * anticipation + .034 * spring * lift
    ..[2] = index == 1 ? -5 * spring : 0
    ..[3] = 2.5 * anticipation - 5 * math.max(0.0, spring) * lift;
}

/// One creature's pose for one frame (LifePose).
class HscPose {
  double sy = 1,
      sx = 1,
      lean = 0,
      tx = 0,
      ty = 0,
      lift = 0,
      headShift = 0,
      yaw = 0,
      breath = 0;
  double shift = 0,
      hang = 0,
      lid = 0,
      squint = 0,
      flameGrow = 0,
      flameStretch = 0;
  final angles = Float64List(4);
  final _sig = Float64List(4);

  /// Every channel of one creature for one frame: key poses from the exchange, the press and the
  /// move; an idle layer (breath, sway, weight, head) keeps even a held pose alive.
  void set({
    required double t,
    required bool reduced,
    required int role,
    required double f,
    required double press,
    required double look,
    required double pet,
    required double petClock,
    required double land,
    required double signature,
    required double fx,
    required int index,
  }) {
    final rig = hscRigs[index];
    final live = reduced ? 0.0 : 1.0;
    final seconds = t * hscLoop;
    double wave(double cycles, double phase, [double? at]) =>
        math.sin(_tau * ((at ?? t) * cycles + phase + rig.phase));
    double leanAt(double at) => .7 * wave(3, .2, at);
    lean =
        live * (leanAt(t) + pet * 1.6 * math.sin(petClock * _tau * 1.6)) * _rad;
    final acting = fx >= 0;
    for (var j = 0; j < 4; j++) {
      final joint = rig.joints[j];
      var degrees = 0.0;
      for (final sway in joint.sway) {
        degrees += sway.degrees * wave(sway.cycles, sway.phase);
      }
      final twitch = joint.twitch;
      if (twitch != null)
        degrees += twitch * _twitchAt(seconds, joint.twitchAt);
      if (acting) {
        for (final accent in rig.accents) {
          if (accent.joint != j) continue;
          final w = accent.window;
          degrees +=
              accent.degrees *
              hscRises(fx, w[0], w[1], w[2], w[3]) *
              (accent.hz > 0
                  ? math.sin(_tau * (fx * accent.hz + accent.phase))
                  : 1);
        }
      }
      if (j == 0) {
        degrees +=
            -.45 * leanAt(t - .11 / hscLoop) +
            look * 5 +
            pet * 4 +
            (acting ? hscFlow(fx, rig.tilt) : 0);
      }
      angles[j] = live * degrees * _rad;
    }
    breath = live * .012 * (.5 + .5 * wave(4, 0));
    lift = live * (role == 1 ? hscHopLift(f) : 0);
    _signaturePose(signature, index, _sig);
    final wiggle = pet * (.5 + .5 * math.sin(petClock * _tau * 3.2));
    final air = live * .05 * math.sin(math.pi * math.min(1.0, lift));
    final squash =
        (1 - .035 * press) *
        (1 - .15 * land) *
        (1 - .03 * live * wiggle) *
        (1 + air) *
        (1 + .005 * live * wave(4, .1));
    sy = squash * _sig[1];
    sx = _sig[0] / math.pow(squash, .6);
    tx = live * _sig[2];
    ty = live * _sig[3];
    headShift = live * look * 4;
    yaw =
        live *
        (.2 * wave(2, .15) + (acting ? hscFlow(fx, rig.yaw) : 0) + look * .35);
    shift = live * 4 * wave(3, .35);
    hang = .07 * lift;
    lid = reduced
        ? 0
        : math.max(
            hscLidAt(seconds, rig.blinks),
            math.max(
              pet > 0 ? hscLidAt(petClock, _petBlinks) : 0.0,
              acting ? hscLidAt(fx, rig.actBlinks) : 0.0,
            ),
          );
    squint = 0;
    flameGrow = acting
        ? hscRises(fx / (hscSignatureMs / 1000), .1, .28, .6, .96)
        : 0;
    flameStretch = live * (.03 * wave(19, .1) + .02 * wave(12, .4));
  }
}

/// Where one creature stands this frame, as one affine about the feet (Placement).
class HscPlacement {
  double k = 1,
      fx = 0,
      fy = 0,
      z = 1,
      ox = 0,
      oy = 0,
      c = 1,
      s = 0,
      originX = 0,
      originY = 0;

  void set({
    required int index,
    required double size,
    required double pad,
    required double left,
    required double top,
    required double heroTop,
    required double width,
    required double scale,
    required HscExchange exchange,
    required HscPose pose,
  }) {
    k = size / 512;
    fx = size / 2;
    fy = hscRigs[index].feet * k;
    final view = size + pad * 2;
    z = exchange.scale;
    ox = pad + fx + pose.tx * scale;
    oy = pad + fy + pose.ty * scale - pose.lift * hscHopHeight * size;
    c = math.cos(pose.lean);
    s = math.sin(pose.lean);
    originX =
        left -
        pad +
        (view / 2) * (1 - z) +
        exchange.drift * hscExchangeDrift * width;
    originY = heroTop + top - pad + (view / 2) * (1 - z);
  }
}

double _smooth(double a, double b, double x) {
  final t = hscClamp((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

/// Where a point of the source art is on screen this frame: the creature shader's warp run
/// forwards. Writes x, y into [out] at [at].
void hscBodyPoint(
  int index,
  HscPlacement p,
  HscPose pose,
  double scale,
  double x,
  double y,
  Float64List out,
  int at,
) {
  final rig = hscRigs[index];
  final k = p.k;
  final ax = x * k, ay = y * k;
  var dx = 0.0, dy = 0.0;
  for (var j = 0; j < 4; j++) {
    final joint = rig.joints[j];
    if (joint.radius <= 0) continue;
    final r = joint.radius * k;
    final w =
        1 -
        _smooth(
          r * .45,
          r * 1.1,
          _hypot(ax - joint.center[0] * k, ay - joint.center[1] * k),
        );
    if (w <= 0) continue;
    final t = pose.angles[j] * w;
    final px = ax - joint.pivot[0] * k, py = ay - joint.pivot[1] * k;
    dx += math.cos(t) * px - math.sin(t) * py - px;
    dy += math.sin(t) * px + math.cos(t) * py - py;
    if (j == 0) dx += pose.headShift * scale * w;
  }
  dx +=
      pose.yaw *
      rig.faceShift *
      k *
      (1 -
          _smooth(
            rig.faceRadius * k * .15,
            rig.faceRadius * k * .95,
            _hypot(ax - rig.faceAt[0] * k, ay - rig.faceAt[1] * k),
          ));
  final chest =
      1 -
      _smooth(
        rig.chest[2] * k * .3,
        rig.chest[2] * k * 1.25,
        _hypot(ax - rig.chest[0] * k, ay - rig.chest[1] * k),
      );
  dx += (ax - rig.chest[0] * k) * .5 * pose.breath * chest;
  dy += (ay - p.fy) * pose.breath * chest;
  final hips = rig.hips * k;
  dx += pose.shift * k * (1 - _smooth(hips - 10 * k, p.fy, ay));
  dy += math.max(ay - hips, 0.0) * pose.hang;
  final u = (ax + dx - p.fx) * pose.sx;
  final v = (ay + dy - p.fy) * pose.sy;
  out[at] = p.originX + (p.ox + p.c * u - p.s * v) * p.z;
  out[at + 1] = p.originY + (p.oy + p.s * u + p.c * v) * p.z;
}

// ---- Leaves (the analytic physics of a frozen frame; the live world is particles.dart) ----

const int hscLeaves = 12;

double _hash(double n) {
  final s = math.sin(n * 127.1 + 311.7) * 43758.5453;
  return s - s.floorToDouble();
}

double _leafFall(int i, double unit) => (210 + 70 * _hash(i * 7.31 + 5)) * unit;

final _path = Float64List(4);

void _leafPath(int i, double t, double unit) {
  double h(int k) => _hash(i * 7.31 + k);
  final launch =
      -math.pi / 2 + ((i + .5) / hscLeaves - .5) * 2.6 + (h(2) - .5) * .24;
  final speed = (220 + 90 * h(3)) * unit;
  final drag = 2.3 + .8 * h(4);
  final fall = _leafFall(i, unit);
  final wind = (14 + 14 * h(6)) * unit;
  final omega = _tau / (.85 + .45 * h(7));
  final phase = _tau * h(8);
  final swing = (11 + 11 * h(9)) * unit;
  final decay = math.exp(-drag * t);
  final spent = (1 - decay) / drag;
  final flutter = (1 - decay) * (1 - decay);
  final sway = omega * t + phase;
  final spin = (h(10) - .5) * 24;
  final tumble = h(11) * _tau + spin * spent;
  final flat = hscRound(tumble / math.pi) * math.pi;
  _path
    ..[0] =
        (math.cos(launch) * speed - wind) * spent +
        wind * t +
        swing * flutter * math.sin(sway)
    ..[1] =
        (math.sin(launch) * speed - fall) * spent +
        fall * t +
        swing * .22 * flutter * math.cos(2 * sway)
    ..[2] = tumble + (flat - tumble) * flutter + .55 * flutter * math.cos(sway)
    ..[3] = (h(12) - .5) * 18 * spent + .75 * flutter * math.sin(sway);
}

/// Every leaf for one frame into [leaf] (x, y, angle, roll) and [state] (opacity, size, settled,
/// layer), 4 floats each.
void hscLeafUniforms(
  double seconds,
  double originX,
  double originY,
  double floorY,
  double unit,
  Float32List leaf,
  Float32List state,
) {
  leaf.fillRange(0, leaf.length, 0);
  state.fillRange(0, state.length, 0);
  final ending = 1 - _smooth(hscFxS - .5, hscFxS, seconds);
  for (var i = 0; i < hscLeaves; i++) {
    double h(int k) => _hash(i * 7.31 + k);
    final born = .56 + .022 * i + .02 * h(1);
    final age = seconds - born;
    if (age <= 0 || ending <= 0) continue;
    final behind = h(13) < .4;
    final depth = (behind ? -(4 + 14 * h(14)) : 3 + 18 * h(14)) * unit;
    final ground = floorY + depth - originY;
    final fall = _leafFall(i, unit);
    var landed = math.max(.3, ground / fall);
    for (var k = 0; k < 5; k++) {
      _leafPath(i, landed, unit);
      final y = _path[1] - ground;
      _leafPath(i, landed + .01, unit);
      final slope = (_path[1] - ground - y) / .01;
      landed = math.max(.3, landed - y / math.max(slope, fall * .2));
    }
    final scale =
        (1 + depth / (260 * unit)) * (.62 + .38 * _smooth(0, .14, age));
    final o = i * 4;
    if (age < landed) {
      _leafPath(i, age, unit);
      leaf[o] = originX + _path[0];
      leaf[o + 1] = originY + _path[1];
      leaf[o + 2] = _path[2];
      leaf[o + 3] = _path[3];
      state[o] = _smooth(0, .06, age) * ending;
      state[o + 1] = scale;
      state[o + 2] = 0;
      state[o + 3] = behind ? 0 : 1;
      continue;
    }
    _leafPath(i, landed + .02, unit);
    final afterX = _path[0];
    _leafPath(i, landed, unit);
    final rest =
        1 - math.pow(1 - math.min(1.0, (age - landed) / .26), 3).toDouble();
    final lying = hscRound(_path[2] / math.pi) * math.pi + (h(15) - .5) * .5;
    final rock = .14 * math.sin(rest * _tau) * (1 - rest);
    final roll =
        _path[3] +
        ((math.cos(_path[3]).sign > 0 ? 1.05 : math.pi - 1.05) - _path[3]) *
            rest;
    leaf[o] = originX + _path[0] + (afterX - _path[0]) * 2.5 * rest;
    leaf[o + 1] = originY + ground;
    leaf[o + 2] = _path[2] + (lying - _path[2]) * rest + rock;
    leaf[o + 3] = roll;
    state[o] = (1 - _smooth(.55, 1.05, age - landed)) * ending;
    state[o + 1] = scale;
    state[o + 2] = rest;
    state[o + 3] = behind ? 0 : 1;
  }
}
