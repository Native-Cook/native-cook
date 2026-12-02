import 'dart:math' as math;
import 'dart:typed_data';

/// Quick cards by stable id (Swift `PaddockWidgetBentoCardID`): 0 laps (violet), 1 reflex (orange),
/// 2 home cards (yellow).
abstract final class PwbCard {
  static const laps = 0, reflex = 1, homeCards = 2;
  static const all = [laps, reflex, homeCards];
}

/// Pit-stop tiles in reading order; the quick cards keep their ids 0-2.
abstract final class PwbTile {
  static const violet = 0, orange = 1, yellow = 2, pitcast = 3, stats = 4;
  static const glossary = 5, education = 6, hero = 7, guide = 8, banner = 9;
  static const count = 10;
}

enum PwbPhase {
  rest,
  pitStop,
  peel,
  editCue,
  reflow,
  previewHold,
  returnReflow,
  settle,
}

/// One sampled frame of the quick cards (Swift `Motion.Frame`). Mutable and reused: the controller
/// writes into it every frame.
class PwbFrame {
  PwbPhase phase = PwbPhase.rest;
  final order = <int>[0, 1, 2];
  final cardY = Float64List(3);
  final cardOpacity = Float64List(3)..fillRange(0, 3, 1);
  double handles = 0;
  int selected = -1;
  double selectedScale = 1, shadowRadius = PwbMotion.restShadow, rotation = 0;
  bool isDemo = false;

  /// Seconds into the loop while the demo plays, -1 otherwise.
  double loopTime = -1;

  void copyFrom(PwbFrame o) {
    phase = o.phase;
    for (var i = 0; i < 3; i++) {
      order[i] = o.order[i];
      cardY[i] = o.cardY[i];
      cardOpacity[i] = o.cardOpacity[i];
    }
    handles = o.handles;
    selected = o.selected;
    selectedScale = o.selectedScale;
    shadowRadius = o.shadowRadius;
    rotation = o.rotation;
    isDemo = o.isDemo;
    loopTime = o.loopTime;
  }
}

/// A tile's pit-stop pose (reused).
class PwbPose {
  double x = 0, y = 0, sx = 1, sy = 1, rotate = 0, speed = 0;
  void set(
    double x,
    double y,
    double sx,
    double sy,
    double rotate,
    double speed,
  ) {
    this.x = x;
    this.y = y;
    this.sx = sx;
    this.sy = sy;
    this.rotate = rotate;
    this.speed = speed;
  }
}

/// The sticker's state: corner pulled [distance] points along [angle] degrees; [slap] seconds into
/// the slap after a release (-1 = none).
class PwbPeel {
  double distance = 0, angle = PwbMotion.peelAngle, slap = -1;
  void set(double d, double a, double s) {
    distance = d;
    angle = a;
    slap = s;
  }
}

/// The analytic 9-second demo (Swift `PaddockWidgetBentoMotion`): pit stop, sticker peel and the
/// quick-card rearrangement, all pure functions of loop time.
abstract final class PwbMotion {
  static const loop = 9.0;
  static const slotY = [54.5, 128.5, 202.5];
  static const longPress = .320;
  static const targetHysteresis = 8.0;
  static const outsideCancelDistance = 44.0;
  static const defaultOrder = [0, 1, 2];
  static const reflowStiffness = 360.0, reflowDamping = 28.0, reflowMass = .9;
  static const settleStiffness = 420.0, settleDamping = 30.0, settleMass = .8;
  static const springSettleDuration = .60;
  static const quietReflowDuration = .12;
  static const liftScale = 1.025, liftShadow = 14.0, restShadow = 4.0;
  static const maxRotation = .7, rotationPerPoint = .012;
  static const restartDelay = 2.0;

  // Timeline of the arrangement demo.
  static const editStart = 4.75,
      editEnd = 5.0,
      reflowEnd = 5.8,
      settleEnd = 6.1;
  static const holdEnd = 6.3, returnEnd = 7.1, restEnd = 7.45;

  // Pit stop.
  static const pitLoopStart = .55;
  static const brace = .14,
      braceScale = .965,
      exit = .24,
      exitPower = 2.2,
      gap = .1;
  static const omega = 17.0,
      zeta = .85,
      launch = .9,
      settle = .62,
      margin = 46.0;
  static const pitWidth = <double>[
    186.0,
    186,
    186,
    186,
    382,
    186,
    186,
    382,
    382,
    382,
  ];
  static const pitDelay = <double>[
    0.0,
    .07,
    .14,
    .03,
    .1,
    .19,
    .21,
    .27,
    .33,
    .39,
  ];
  static const pitSide = <double>[-1.0, -1, -1, 1, 1, -1, 1, -1, 1, -1];
  static const pitRise = <double>[-26.0, 0, 22, -34, 10, 16, -16, 24, -20, 40];
  static const pitTilt = <double>[-6.0, -5, -6, 5, 3, -5, 5, -3, 3, -2.5];
  static const stretchPerSpeed = 1 / 22000, maxStretch = .18;
  static const squashPerAccel = 1 / 700000, maxSquash = .08;
  static const ghosts = 4.0,
      ghostStep = .016,
      ghostAlpha = .55,
      ghostSpeed = 2400.0;
  static const arrive = brace + exit + gap;
  static const pitDuration = arrive + .39 + settle;
  static const pitWindowEnd = pitLoopStart + pitDuration;

  // Sticker.
  static const peelStart = 2.45,
      peelTease = 2.62,
      peelFull = 3.22,
      peelHold = 3.55;
  static const peelSnap = 3.8, peelEnd = 4.35;
  static const cornerX = 324.0, cornerY = 124.0, peelAngle = -153.4;
  static const teaseDistance = 26.0,
      maxDistance = 236.0,
      touchMaxDistance = 290.0;
  static const flutter = 7.0, flutterHz = 2.6, wobble = 4.0;
  static const release = .24;
  static const slapPress = .03, slapPressTime = .16;
  static const shake = 2.2, shakeHz = 16.0, shakeDecay = .07, slapEnd = .55;
  static const lines = 7,
      lineInner = 10.0,
      lineReach = 26.0,
      lineLength = 12.0,
      lineTime = .3;
  static const foldShade = 34.0,
      border = 6.0,
      shadowBlur = 5.0,
      shadowOffset = 5.0,
      hint = 16.0;

  // Jiggle, goo, pull.
  static const jiggleAmplitude = 1.2, jiggleHz = 5.6, jigglePhase = 2.1;
  static const gooBlur = 6.5, gooGain = 18.0, gooBias = 8.0, gooPad = 28.0;
  static const pullTrigger = 72.0, pullFlick = 900.0, pullFlickShare = .5;

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double smooth(double v) {
    final t = clamp(v);
    return t * t * (3 - 2 * t);
  }

  static double easeOut(double v) {
    final t = clamp(v);
    return 1 - (1 - t) * (1 - t) * (1 - t);
  }

  static double _coord(double t, double a, double b) {
    final u = 1 - t;
    return 3 * u * u * t * a + 3 * u * t * t * b + t * t * t;
  }

  /// The source's bisection bezier (14 steps), kept so values match the recording.
  static double cubicBezier(
    double value,
    double x1,
    double y1,
    double x2,
    double y2,
  ) {
    final x = clamp(value);
    var low = 0.0, high = 1.0, t = x;
    for (var i = 0; i < 14; i++) {
      final current = _coord(t, x1, x2);
      if ((current - x).abs() < .00001) break;
      if (current < x) {
        low = t;
      } else {
        high = t;
      }
      t = (low + high) * .5;
    }
    return _coord(t, y1, y2);
  }

  static double curve(double t) => cubicBezier(t, .32, .72, 0, 1);

  static bool isValid(List<int> order) =>
      order.length == 3 &&
      order.contains(0) &&
      order.contains(1) &&
      order.contains(2);

  /// Writes each card's slot top for [order] into [out].
  static void slots(List<int> order, Float64List out) {
    for (var i = 0; i < 3; i++) {
      out[order[i]] = slotY[i];
    }
  }

  static final _initial = Float64List(3), _preview = Float64List(3);
  static final _previewOrder = <int>[0, 1, 2];

  /// The demo frame at [elapsed] seconds for the committed [order], written into [out].
  static void sample(double elapsed, List<int> order, PwbFrame out) {
    final valid = isValid(order) ? order : defaultOrder;
    final t = elapsed % loop;
    final selected = valid[2];
    _previewOrder[0] = selected;
    _previewOrder[1] = valid[0];
    _previewOrder[2] = valid[1];
    slots(valid, _initial);
    slots(_previewOrder, _preview);
    var phase = PwbPhase.rest;
    var handles = 0.0, scale = 1.0, shadow = restShadow, rotation = 0.0;
    var from = _initial, to = _initial;
    var p = 0.0;
    if (t >= pitLoopStart && t < pitWindowEnd) {
      phase = PwbPhase.pitStop;
    } else if (t >= peelStart && t < peelEnd) {
      phase = PwbPhase.peel;
    } else if (t >= editStart && t < editEnd) {
      phase = PwbPhase.editCue;
      final e = smooth((t - editStart) / (editEnd - editStart));
      handles = e;
      scale = 1 + (liftScale - 1) * e;
      shadow = restShadow + (liftShadow - restShadow) * e;
      rotation = maxRotation * e;
    } else if (t >= editEnd && t < reflowEnd) {
      phase = PwbPhase.reflow;
      p = curve((t - editEnd) / (reflowEnd - editEnd));
      to = _preview;
      handles = 1;
      scale = liftScale;
      shadow = liftShadow;
      rotation = maxRotation * (1 - p);
    } else if (t >= reflowEnd && t < settleEnd) {
      phase = PwbPhase.settle;
      from = to = _preview;
      final e = smooth((t - reflowEnd) / (settleEnd - reflowEnd));
      handles = 1;
      scale = liftScale - (liftScale - 1) * e;
      shadow = liftShadow - (liftShadow - restShadow) * e;
    } else if (t >= settleEnd && t < holdEnd) {
      phase = PwbPhase.previewHold;
      from = to = _preview;
      handles = 1;
    } else if (t >= holdEnd && t < returnEnd) {
      phase = PwbPhase.returnReflow;
      p = curve((t - holdEnd) / (returnEnd - holdEnd));
      from = _preview;
      handles = 1;
      scale = liftScale - (liftScale - 1) * p;
      shadow = liftShadow - (liftShadow - restShadow) * p;
    } else if (t >= returnEnd && t < restEnd) {
      phase = PwbPhase.settle;
      handles = 1 - smooth((t - returnEnd) / (restEnd - returnEnd));
    }
    for (var i = 0; i < 3; i++) {
      out.cardY[i] = from[i] + (to[i] - from[i]) * p;
      out.cardOpacity[i] = 1;
    }
    final showsPreview =
        phase == PwbPhase.reflow ||
        (phase == PwbPhase.settle && t < settleEnd) ||
        phase == PwbPhase.previewHold ||
        phase == PwbPhase.returnReflow;
    final holds = phase == PwbPhase.editCue || showsPreview;
    final shown = showsPreview ? _previewOrder : valid;
    for (var i = 0; i < 3; i++) {
      out.order[i] = shown[i];
    }
    out
      ..phase = phase
      ..handles = handles
      ..selected = holds ? selected : -1
      ..selectedScale = scale
      ..shadowRadius = shadow
      ..rotation = rotation
      ..isDemo = true
      ..loopTime = t;
  }

  /// The resting frame for [order].
  static void rest(List<int> order, PwbFrame out) {
    final valid = isValid(order) ? order : defaultOrder;
    slots(valid, out.cardY);
    for (var i = 0; i < 3; i++) {
      out.order[i] = valid[i];
      out.cardOpacity[i] = 1;
    }
    out
      ..phase = PwbPhase.rest
      ..handles = 0
      ..selected = -1
      ..selectedScale = 1
      ..shadowRadius = restShadow
      ..rotation = 0
      ..isDemo = false
      ..loopTime = -1;
  }

  // MARK: pit stop

  /// Pose of pit-stop tile [index] at [t] seconds into the pit stop (rest outside 0...duration).
  static void pitTile(int index, double t, PwbPose out) {
    if (t < 0 || t >= pitDuration) {
      out.set(0, 0, 1, 1, 0, 0);
      return;
    }
    final dx = pitSide[index] * (pitWidth[index] + margin);
    final dy = pitRise[index];
    final tilt = pitTilt[index];
    if (t < brace) {
      final b = 1 - (1 - braceScale) * easeOut(t / brace);
      out.set(0, 0, b, b, 0, 0);
      return;
    }
    if (t < brace + exit) {
      final e = (t - brace) / exit;
      final f = math.pow(e, exitPower).toDouble();
      final speed = dx.abs() * exitPower * math.pow(e, exitPower - 1) / exit;
      final stretch = 1 + math.min(maxStretch, speed * stretchPerSpeed);
      out.set(
        dx * f,
        dy * f,
        braceScale * stretch,
        braceScale / math.sqrt(stretch),
        tilt * f,
        speed,
      );
      return;
    }
    final tau = t - arrive - pitDelay[index];
    if (tau < 0) {
      out.set(dx, dy, 1, 1, tilt, 0);
      return;
    }
    // Launched spring from 1 to 0: position, velocity, acceleration.
    final wd = omega * math.sqrt(1 - zeta * zeta);
    final b = (-launch * omega + zeta * omega) / wd;
    final ex = math.exp(-zeta * omega * tau);
    final c = math.cos(wd * tau), s = math.sin(wd * tau);
    final f = c + b * s;
    final df = wd * (-s + b * c);
    final pos = ex * f;
    final vel = ex * (df - zeta * omega * f);
    final acc =
        ex *
        ((zeta * zeta * omega * omega - wd * wd) * f - 2 * zeta * omega * df);
    final speed = (dx * vel).abs();
    final stretch = math.min(maxStretch, speed * stretchPerSpeed);
    final squash = pos < 0
        ? math.min(maxSquash, (dx * acc).abs() * squashPerAccel)
        : 0.0;
    final along = 1 + stretch - squash;
    out.set(dx * pos, dy * pos, along, 1 / math.sqrt(along), tilt * pos, speed);
  }

  /// Opacity at the head of the smear behind a tile moving at [speed] points per second.
  static double smearAlpha(double speed) =>
      ghostAlpha * clamp(speed / ghostSpeed);

  // MARK: sticker

  static void peelDemo(double t, PwbPeel out) {
    if (t < peelStart || t >= peelEnd) return out.set(0, peelAngle, -1);
    if (t < peelTease) {
      return out.set(
        teaseDistance * easeOut((t - peelStart) / (peelTease - peelStart)),
        peelAngle,
        -1,
      );
    }
    if (t < peelFull) {
      final p = cubicBezier(
        (t - peelTease) / (peelFull - peelTease),
        .77,
        0,
        .175,
        1,
      );
      return out.set(
        teaseDistance + (maxDistance - teaseDistance) * p,
        peelAngle,
        -1,
      );
    }
    if (t < peelHold) {
      final local = t - peelFull;
      final fade = 1 - local / (peelHold - peelFull);
      final wave = math.sin(2 * math.pi * flutterHz * local);
      return out.set(
        maxDistance + flutter * wave * fade,
        peelAngle +
            wobble * math.sin(2 * math.pi * flutterHz * local + .6) * fade,
        -1,
      );
    }
    if (t < peelSnap) {
      final e = (t - peelHold) / (peelSnap - peelHold);
      return out.set(maxDistance * (1 - e * e * e), peelAngle, -1);
    }
    out.set(0, peelAngle, t - peelSnap);
  }

  /// A released finger: the corner falls back from [distance] over [release], then slaps.
  static void peelRelease(
    double distance,
    double angle,
    double since,
    PwbPeel out,
  ) {
    if (since < release) {
      final e = since / release;
      return out.set(distance * (1 - e * e * e), angle, -1);
    }
    final slap = since - release;
    out.set(0, angle, slap < slapEnd ? slap : -1);
  }

  /// The resting curl: the corner never lies flatter than [hint].
  static void withHint(PwbPeel p) {
    if (p.distance >= hint) return;
    p.angle = p.distance > .5 ? p.angle : peelAngle;
    p.distance = hint;
  }

  /// The slap: lettering press (scale).
  static double slapPress_(double slap) => slap < 0
      ? 1
      : 1 - slapPress * math.sin(math.pi * clamp(slap / slapPressTime));

  /// The slap: card shake (points).
  static double slapShake(double slap) => slap < 0
      ? 0
      : shake *
            math.exp(-slap / shakeDecay) *
            math.sin(2 * math.pi * shakeHz * slap);

  /// The slap: impact-line progress 0...1, -1 = none.
  static double slapLines(double slap) =>
      slap < 0 || slap >= lineTime ? -1 : slap / lineTime;

  /// Rotation (degrees) of a quick card that is not held while the cards are being arranged.
  static double jiggle(int id, double time, double handles) {
    final direction = id.isEven ? 1.0 : -1.0;
    return handles *
        jiggleAmplitude *
        direction *
        math.sin(2 * math.pi * jiggleHz * time + id * jigglePhase);
  }
}
