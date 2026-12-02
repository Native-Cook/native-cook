import 'dart:math' as math;
import 'dart:ui' show Color;

// Owl Alarm Ruler: the theme and the motion of the Swift block, value for value. The ruler position is
// in ticks (one tick is five minutes); zero is the pin's 1:05 PM. The autoplay script, the poses and the
// live engine are deterministic functions of time or of the engine's fields.

/// Colours, copy, type and layout (pt; reference y values are "pin y / 3 − 62").
abstract final class OwlTheme {
  static const double pinInset = 62;
  static double pt(double px) => px / 3;
  static double y(double px) => px / 3 - pinInset;

  // Space.
  static const double screenInset = 26, backInset = 24, headerTop = 10;
  static const double ctaPadStart = 19,
      ctaPadEnd = 22.3,
      ctaBottom = 20,
      hit = 44;
  static const double ctaRadius = 18;

  // Colours.
  static const page = Color(0xFFEDEDED);
  static const band = Color(0xFFE3E3E3);
  static const shadow = Color(0xFFC4C4C5);
  static const backFill = Color(0xFFDADADA);
  static const ink = Color(0xFF000000);
  static const track = Color(0xFFCCCCCC);
  static const caption = Color(0xFF5F5F5F);
  static const cta = Color(0xFFBC4A20);
  static const white = Color(0xFFFFFFFF);
  static const needle = Color(0xFFCC3F20);
  static const tickDark = [44.0, 41.0, 38.0];
  static const tickLight = [194.0, 193.0, 192.0];
  static const lid = Color(0xFFF9F8F6);
  static const lash = Color(0xFF3A3A3A);

  // Copy.
  static const line1 = 'You chose your goal.';
  static const line2 = 'Now set the alarm.';
  static const captionText = 'We’ll begin with one alarm. No backups.';
  static const ctaText = 'Set alarm for';
  static const a11yRuler = 'Alarm time';
  static const a11yRulerHint = 'Swipe up or down to change by five minutes.';
  static const a11yBack = 'Back';

  /// SF: the baseline sits 0.953 em under the top of a line; a line is 1.193 em tall.
  static const double ascent = .953, lineEm = 1.193;

  // Type: size, tracking.
  static const double headlineSize = 30, headlineLs = -1.25;
  static const double timeSize = 78;
  static const double meridiemSize = 25;
  static const double captionSize = 14.2;
  static const double ctaSize = 20, ctaLs = .36;

  // Layout.
  static final double diagonalY0 = y(584);
  static const double diagonalSlope = 400.0 / 1206.0;
  static final double sundialPivotY = y(584.0 + 603.0 * (400.0 / 1206.0));
  static final double backD = pt(126);
  static final double arrowTipX = pt(110.5 - 72),
      arrowArmX = pt(129.5 - 72),
      arrowArmDy = pt(19.5);
  static final double arrowEndX = pt(158.9 - 72), arrowStroke = pt(6.3);
  static const double trackW = 180;
  static final double trackH = pt(33), trackFill = pt(196);
  static final double mascotW = pt(660), mascotH = pt(576);
  static final double mascotDx = pt(275) + pt(660) / 2 - 201, mascotY = y(414);
  static const double mascotPivotY = 563.0 / 576.0;
  static final eyes = [
    (cx: pt(224), cy: pt(246), r: pt(70.5)),
    (cx: pt(454), cy: pt(248), r: pt(72.5)),
  ];
  static final double pupilD = pt(60);
  static final pupilRest = [(x: pt(22), y: pt(24)), (x: pt(-22), y: pt(24))];
  static final double lashH = pt(12);
  static final double shadowDx = pt(588) - 201,
      shadowCy = y(947),
      shadowRx = pt(307),
      shadowRy = pt(50);
  static final headline = [y(1155), y(1253)];
  static final double timeBase = y(1564), timeDx = pt(17.5);
  static const double colonGap = 1.3, tight = -5.4;
  static final double colonRise = pt(21);
  static final double meridiemBase = y(1692);
  static const double meridiemDx = -.5, meridiemW = 60;
  static final double rulerSpacing = pt(34.7), rulerBase = y(1849);
  static const double tickW = 3, rulerFade = .6;
  static const double needleW = 7;
  static final double needleH = pt(93), needleCy = y(1816);
  static final double touchTop = y(1700), touchH = pt(230);
  static final double captionBase = y(2046);
  static final double ctaH = pt(196), ctaBase = pt(2384.0 - 2265.0);
  static final double ctaArrowShaft = pt(1036.0 - 997.5),
      ctaArrowStroke = pt(7.5);
  static final double ctaArrowHeadW = pt(30.5), ctaArrowHeadH = pt(37.5);
  static const double ctaArrowHeadR = 1;

  /// 1:05 PM in minutes after midnight; five minutes a tick.
  static const double restMinutes = 13 * 60 + 5,
      stepMinutes = 5,
      ticksPerDay = (24 * 60) / stepMinutes;
}

/// Everything that moves, as numbers.
class OwlFrame {
  double pos = 0,
      vel = 0,
      attention = 0,
      blink = 0,
      startle = -1,
      press = 0,
      flip = 0;

  void rest() {
    pos = vel = attention = blink = press = flip = 0;
    startle = -1;
  }

  void copyFrom(OwlFrame f) {
    pos = f.pos;
    vel = f.vel;
    attention = f.attention;
    blink = f.blink;
    startle = f.startle;
    press = f.press;
    flip = f.flip;
  }
}

/// What the painter needs, derived from a frame.
class OwlPose {
  double y = 0,
      sx = 1,
      sy = 1,
      rot = 0,
      pupil = 1,
      blink = 0,
      lift = 0,
      arrow = 0;
  double lean = 0,
      jumpY = 0,
      pupilDX = 0,
      pupilDY = 0,
      pupilScale = 1,
      needle = 0,
      sundial = 0;

  void reset() {
    y = rot = blink = lift = arrow = lean = jumpY = pupilDX = pupilDY = needle =
        sundial = 0;
    sx = sy = pupil = pupilScale = 1;
  }
}

/// The live engine's fields (Swift's `Engine` struct, mutated in place).
class OwlEngine {
  int mode = OwlMotion.live;
  double autoStart = 0;
  bool autoPlay = false, still = false, dragging = false;
  double pos = 0, dragFrom = 0, dragVel = 0;
  double glideAt = -1, glideFrom = 0, glideTo = 0, glideV = 0, glideDur = 1;
  double fx = 0, fv = 0, attention = 0;
  double lastTouch = -1e9, liveSince = 0, handoffT = -1, startleAt = -1e9;
  double pressInAt = -1e9, releaseAt = -1e9, pressFrom = 0;
  double flipFrom = 0, flipTo = 0, flipAt = -1e9, lastClock = 0;
}

class _Piece {
  const _Piece(this.a, this.b, this.p0, this.p1, this.m0, this.m1);
  final double a, b, p0, p1, m0, m1;
}

class _Crossing {
  const _Crossing(this.t, this.dir);
  final double t, dir;
}

abstract final class OwlMotion {
  static const double loop = 10;

  /// After the last touch the screen waits this long, eases home, and the loop restarts.
  static const double resumeAfter = 2;

  /// Release: the glide lands on round(pos + v · projection) and takes 3·|distance|/|v| seconds.
  static const double projection = .385;
  static const double glideMin = .25, glideMax = 1.2, glideStill = .28;
  static const double returnBase = .55, returnPerTick = .012, returnMax = 1.3;
  static const double filterOmega = 9, filterZeta = .55;
  static const double leanMax = 5.5, leanSoft = 30;
  static const double eyesX = 5, eyesSoft = 26, eyesAttention = 3;
  static const double needleMax = 7, needleSoft = 32;
  static const double attentionTau = .16;
  static const double sundialAmp = 9;
  static const double flipOmega = 17, flipZeta = .68;
  static const double riser = .36;
  static const double pressScale = .97, pressIn = .1, pressOut = .2;
  static const double labelGap = .09, hapticGap = .045;

  // The startle after the button.
  static const double stCrouch = .1,
      stAir = .4,
      stHeight = 30,
      stCrouchSy = .07,
      stCrouchSx = .05;
  static const double stStretch = .07,
      stRattleDeg = 4,
      stRattleHz = 14,
      stLandSquash = .08;
  static const double stLandDecay = 5,
      stLandFreq = 18,
      stPupil = .28,
      stBlinkAt = .98,
      stArrow = 6,
      stEnd = 1.15;

  static const double blinkClose = .07,
      blinkHold = .03,
      blinkOpen = .1,
      blinkPeriod = 3.9,
      blinkJitter = 1.4;

  // MARK: helpers

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double p) => a + (b - a) * p;

  /// JavaScript's modulo for a positive modulus: never negative.
  static double mod(double a, double n) => (a.remainder(n) + n).remainder(n);

  /// JavaScript Math.round: ties go up.
  static double jsRound(double v) => (v + .5).floorToDouble();

  static double tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  static double _bezier(double p, double x1, double y1, double x2, double y2) {
    final x = clamp01(p);
    if (x == 0 || x == 1) return x;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 18; i++) {
      final m = (lo + hi) / 2, u = 1 - m;
      final at = 3 * u * u * m * x1 + 3 * u * m * m * x2 + m * m * m;
      if (at < x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    final m = (lo + hi) / 2, u = 1 - m;
    return 3 * u * u * m * y1 + 3 * u * m * m * y2 + m * m * m;
  }

  /// cubic-bezier(0.23, 1, 0.32, 1).
  static double easeOut(double p) => _bezier(p, .23, 1, .32, 1);

  /// cubic-bezier(0.77, 0, 0.175, 1).
  static double easeInOut(double p) => _bezier(p, .77, 0, .175, 1);

  static double smooth(double p) {
    final x = clamp01(p);
    return x * x * (3 - 2 * x);
  }

  static double hermite(double p0, double p1, double m0, double m1, double u) {
    final u2 = u * u, u3 = u2 * u;
    return (2 * u3 - 3 * u2 + 1) * p0 +
        (u3 - 2 * u2 + u) * m0 +
        (-2 * u3 + 3 * u2) * p1 +
        (u3 - u2) * m1;
  }

  static double hermiteSlope(
    double p0,
    double p1,
    double m0,
    double m1,
    double u,
  ) {
    final u2 = u * u;
    return (6 * u2 - 6 * u) * p0 +
        (3 * u2 - 4 * u + 1) * m0 +
        (-6 * u2 + 6 * u) * p1 +
        (3 * u2 - 2 * u) * m1;
  }

  /// A damped spring from 0 to 1, [tau] seconds after it starts.
  static double unitSpring(double tau, double omega, double zeta) {
    if (tau <= 0) return 0;
    final wd = omega * math.sqrt(1 - zeta * zeta);
    final env = math.exp(-zeta * omega * tau);
    if (env < 1e-4) return 1;
    return 1 -
        env * (math.cos(wd * tau) + (zeta * omega) / wd * math.sin(wd * tau));
  }

  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  // MARK: release and glide

  static double _planTarget = 0, _planDur = 0;

  /// Where a release at [pos] with velocity [vel] (ticks/s) lands ([_planTarget]) and how long it takes.
  static void glidePlan(double pos, double vel) {
    final target = jsRound(pos + vel * projection);
    final dist = target - pos;
    var dur = glideStill;
    if (vel.abs() > .5)
      dur = math.min(glideMax, math.max(glideMin, 3 * dist.abs() / vel.abs()));
    _planTarget = target;
    _planDur = dur;
  }

  // MARK: the autoplay script

  static final List<_Piece> _script = () {
    const drags = [
      (1.3, 1.85, 0.0, 6.0, 15.6),
      (3.45, 3.9, 12.0, 4.0, -52.0),
      (5.55, 6.45, -16.0, -3.0, 8.0),
    ];
    final out = <_Piece>[];
    for (final (a, b, from, to, v) in drags) {
      final duration = b - a;
      out.add(_Piece(a, b, from, to, 0, v * duration));
      glidePlan(to, v);
      out.add(_Piece(b, b + _planDur, to, _planTarget, v * _planDur, 0));
    }
    return out;
  }();

  static const double pressAt = 7.95, releaseAt = 8.05;
  static const blinksAt = [.75, 5.2];
  static const attentionIn = [1.3, 1.6], attentionOut = [7.6, 7.95];

  /// The script's velocity at the last [scriptPos] call (ticks/s).
  static double scriptV = 0;

  /// Ruler position at loop time [t] (ticks); the velocity is left in [scriptV].
  static double scriptPos(double t) {
    final s = mod(t, loop);
    var p = 0.0;
    for (final k in _script) {
      if (s < k.a) {
        scriptV = 0;
        return p;
      }
      if (s < k.b) {
        final duration = k.b - k.a, u = (s - k.a) / duration;
        scriptV = hermiteSlope(k.p0, k.p1, k.m0, k.m1, u) / duration;
        return hermite(k.p0, k.p1, k.m0, k.m1, u);
      }
      p = k.p1;
    }
    scriptV = 0;
    return p;
  }

  static const double _kernelDt = 1 / 60;
  static final List<double> _kernel = () {
    const omega = filterOmega, zeta = filterZeta;
    final wd = omega * math.sqrt(1 - zeta * zeta);
    final w = <double>[];
    var sum = 0.0;
    for (var n = 0; n < 61; n++) {
      final tau = n * _kernelDt;
      final h =
          omega *
          omega /
          wd *
          math.exp(-zeta * omega * tau) *
          math.sin(wd * tau);
      w.add(h);
      sum += h;
    }
    return [for (final h in w) h / sum];
  }();

  /// The velocity spring's output at loop time [t] (ticks/s).
  static double scriptVel(double t) {
    var x = 0.0;
    for (var n = 0; n < _kernel.length; n++) {
      scriptPos(t - n * _kernelDt);
      x += _kernel[n] * scriptV;
    }
    return x;
  }

  /// 1 on the AM side of the pin's day, 0 on the PM side.
  static int meridiem(double pos) {
    final m = mod(
      OwlTheme.restMinutes / OwlTheme.stepMinutes + jsRound(pos),
      OwlTheme.ticksPerDay,
    );
    return m < OwlTheme.ticksPerDay / 2 ? 1 : 0;
  }

  static final List<_Crossing> _crossings = () {
    final out = <_Crossing>[];
    var previous = jsRound(scriptPos(0));
    for (var i = 1; i <= (loop * 1000).toInt(); i++) {
      final t = i / 1000;
      final rounded = jsRound(scriptPos(t));
      if (rounded != previous) {
        if (meridiem(rounded) != meridiem(previous))
          out.add(_Crossing(t, rounded > previous ? 1 : -1));
        previous = rounded;
      }
    }
    return out;
  }();

  /// The AM/PM card's angle in degrees: 0 = PM face, ±180 = AM face.
  static double scriptFlip(double t) {
    var angle = 0.0;
    for (final c in _crossings) {
      if (t >= c.t)
        angle += c.dir * 180 * unitSpring(t - c.t, flipOmega, flipZeta);
    }
    return angle;
  }

  /// One blink [tau] seconds after it starts: 0 open, 1 closed, 0.
  static double blinkAt(double tau) {
    if (tau <= 0) return 0;
    if (tau < blinkClose) return smooth(tau / blinkClose);
    if (tau < blinkClose + blinkHold) return 1;
    return 1 -
        easeOut(
          seg(tau, blinkClose + blinkHold, blinkClose + blinkHold + blinkOpen),
        );
  }

  /// Seeded blinks under a finger.
  static double liveBlink(double tau) {
    final k = (tau / blinkPeriod).floorToDouble();
    final start = k * blinkPeriod + 1 + hash(k) * blinkJitter;
    return blinkAt(tau - start);
  }

  static double scriptPress(double t) {
    if (t < releaseAt) return easeOut(seg(t, pressAt, pressAt + pressIn));
    return 1 - easeOut(seg(t, releaseAt, releaseAt + pressOut));
  }

  static double scriptAttention(double t) =>
      easeOut(seg(t, attentionIn[0], attentionIn[1])) *
      (1 - easeInOut(seg(t, attentionOut[0], attentionOut[1])));

  /// The film at loop time [t], written into [f].
  static void frameAt(double t, OwlFrame f) {
    final s = mod(t, loop);
    var blink = 0.0;
    for (final b in blinksAt) {
      blink = math.max(blink, blinkAt(s - b));
    }
    f
      ..pos = scriptPos(s)
      ..vel = scriptVel(s)
      ..attention = scriptAttention(s)
      ..blink = blink
      ..startle = s >= releaseAt && s < releaseAt + stEnd ? s - releaseAt : -1
      ..press = scriptPress(s)
      ..flip = scriptFlip(s);
  }

  // MARK: poses

  /// The startle's pose [tau] s after the button's release, written into [p] (distances in pt).
  static void startlePose(double tau, OwlPose p) {
    p.reset();
    if (tau < 0 || tau >= stEnd) return;
    var y = 0.0, sx = 1.0, sy = 1.0, rot = 0.0;
    if (tau < stCrouch) {
      final c = easeOut(tau / stCrouch);
      sy = 1 - stCrouchSy * c;
      sx = 1 + stCrouchSx * c;
    } else if (tau < stCrouch + stAir) {
      final u = (tau - stCrouch) / stAir;
      y = -stHeight * 4 * u * (1 - u);
      final out = easeOut(seg(u, 0, .18));
      final rise = u < .5
          ? stStretch * (1 - 2 * u)
          : .4 * stStretch * (2 * u - 1);
      sy = lerp(1 - stCrouchSy, 1 + rise, out);
      sx = lerp(1 + stCrouchSx, 1 - rise * .6, out);
      rot =
          stRattleDeg *
          math.sin(2 * math.pi * stRattleHz * (tau - stCrouch)) *
          math.sin(math.pi * u);
    } else {
      final l = tau - stCrouch - stAir;
      final sq =
          stLandSquash * math.exp(-stLandDecay * l) * math.cos(stLandFreq * l);
      sy = 1 - sq;
      sx = 1 + sq * .7;
    }
    final shock =
        easeOut(seg(tau, .04, .16)) * (1 - easeInOut(seg(tau, .6, .95)));
    p
      ..y = y
      ..sx = sx
      ..sy = sy
      ..rot = rot
      ..pupil = 1 - stPupil * shock
      ..blink = blinkAt(tau - stBlinkAt)
      ..lift = -y / stHeight
      ..arrow =
          stArrow * (easeOut(seg(tau, 0, .14)) - easeInOut(seg(tau, .14, .5)));
  }

  /// Everything the painter needs from [f], into [p]. [still] = Reduce Motion: no lean, eyes, bend or jump.
  static void poseOf(OwlFrame f, bool still, OwlPose p) {
    final k = still ? 0.0 : 1.0;
    startlePose(still ? -1 : f.startle, p);
    final rot = p.rot, y = p.y;
    p
      ..y = 0
      ..pupilScale = p.pupil
      ..blink = still ? 0 : math.max(f.blink, p.blink)
      ..lean = -leanMax * tanh(f.vel / leanSoft) * k + rot
      ..jumpY = y
      ..pupilDX = -eyesX * tanh(f.vel / eyesSoft) * k
      ..pupilDY = eyesAttention * f.attention * k
      ..needle = -needleMax * tanh(f.vel / needleSoft) * k
      ..sundial = still
          ? 0
          : sundialAmp * math.sin(2 * math.pi * f.pos / OwlTheme.ticksPerDay);
  }

  // MARK: digit wheels

  static double wheelOnes = 0, wheelTens = 0, wheelHour = 0;

  /// The digit wheels at a ruler position, into [wheelOnes], [wheelTens], [wheelHour].
  static void wheels(double pos) {
    final k = pos.floorToDouble(), fr = pos - k;
    final g = k + smooth((fr - .5) / riser + .5);
    final m = mod(
      OwlTheme.restMinutes / OwlTheme.stepMinutes + g,
      OwlTheme.ticksPerDay,
    );
    final mi = m.floorToDouble(), mf = m - mi;
    final tens = (mi / 2).floorToDouble() + (mi.remainder(2) == 1 ? mf : 0);
    final hour = (mi / 12).floorToDouble() + (mi.remainder(12) == 11 ? mf : 0);
    wheelOnes = mod(m, 2);
    wheelTens = mod(tens, 6);
    wheelHour = mod(hour, 12);
  }

  /// The label at the nearest tick, e.g. "1:05 PM".
  static String timeLabel(double pos) {
    final minutes =
        mod(
          OwlTheme.restMinutes / OwlTheme.stepMinutes + jsRound(pos),
          OwlTheme.ticksPerDay,
        ) *
        OwlTheme.stepMinutes;
    final hour24 = (minutes / 60).floor();
    final minute = minutes.remainder(60).toInt();
    final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
    return '$hour:${minute < 10 ? '0' : ''}$minute ${hour24 < 12 ? 'AM' : 'PM'}';
  }

  // MARK: ruler ticks

  static const _tickH = [59 / 3, 50 / 3, 36 / 3, 24 / 3, 16 / 3, 15 / 3];
  static final List<double> _tickSlope = () {
    const n = 6;
    final d = [for (var i = 0; i < n - 1; i++) _tickH[i + 1] - _tickH[i]];
    final s = <double>[d[0]];
    for (var i = 1; i < n - 1; i++) {
      s.add(d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]));
    }
    s.add(0);
    return s;
  }();

  /// Tick height (pt) by distance from the needle.
  static double tickHeight(double dist) {
    final d = dist.abs();
    if (d >= 5) return _tickH[5];
    final i = d.floor();
    return hermite(
      _tickH[i],
      _tickH[i + 1],
      _tickSlope[i],
      _tickSlope[i + 1],
      d - i,
    );
  }

  /// Tick ink: 0 dark up to 2 ticks from the needle, 1 light grey at 9.
  static double tickShade(double dist) => clamp01((dist.abs() - 2) / 7);

  // MARK: the live engine

  static const int auto = 0, live = 1, home = 2;

  static OwlEngine createEngine(double now, bool autoPlay, bool still) =>
      OwlEngine()
        ..mode = autoPlay && !still ? auto : live
        ..autoStart = now
        ..autoPlay = autoPlay
        ..still = still
        ..liveSince = now
        ..lastClock = now;

  static double _flipNow(OwlEngine e, double now) => lerp(
    e.flipFrom,
    e.flipTo,
    unitSpring(now - e.flipAt, flipOmega, flipZeta),
  );

  static double _pressNow(OwlEngine e, double now) {
    if (e.releaseAt < e.pressInAt)
      return easeOut(seg(now - e.pressInAt, 0, pressIn));
    return e.pressFrom * (1 - easeOut(seg(now - e.releaseAt, 0, pressOut)));
  }

  static double _glideV = 0;
  static bool _glideDone = false;

  /// The ruler's position from a running glide; velocity in [_glideV], end in [_glideDone].
  static double _glideNow(OwlEngine e, double now) {
    final u = clamp01((now - e.glideAt) / e.glideDur);
    final m0 = e.glideV * e.glideDur;
    _glideV = u >= 1
        ? 0
        : hermiteSlope(e.glideFrom, e.glideTo, m0, 0, u) / e.glideDur;
    _glideDone = u >= 1;
    return hermite(e.glideFrom, e.glideTo, m0, 0, u);
  }

  static double _faceAngle(double angle, int face) {
    final k = jsRound((angle - face * 180) / 360);
    return k * 360 + face * 180;
  }

  static final _scratch = OwlFrame();

  /// The finger takes over: what autoplay shows at this instant becomes live state.
  static void takeOver(OwlEngine e, double now) {
    if (e.mode != auto) {
      e
        ..mode = live
        ..lastTouch = now;
      return;
    }
    final t = mod(now - e.autoStart, loop);
    final f = _scratch;
    frameAt(t, f);
    final previous = scriptVel(t - 1 / 240);
    final inStartle = f.startle >= 0;
    final flip = mod(f.flip + 180, 360) - 180;
    final sp = scriptPos(t), sv = scriptV;
    final moving = sv.abs() > .01 || (sp - jsRound(sp)).abs() > 1e-3;
    glidePlan(sp, sv);
    e
      ..mode = live
      ..pos = f.pos
      ..glideAt = moving ? now : -1
      ..glideFrom = sp
      ..glideTo = _planTarget
      ..glideV = sv
      ..glideDur = _planDur
      ..fx = f.vel
      ..fv = (f.vel - previous) * 240
      ..attention = f.attention
      ..lastTouch = now
      ..liveSince = now
      ..handoffT = t
      ..startleAt = inStartle ? now - f.startle : -1e9
      ..pressInAt = -1e9
      ..releaseAt = now
      ..pressFrom = f.press
      ..flipFrom = flip
      ..flipTo = _faceAngle(flip, meridiem(f.pos))
      ..flipAt = now;
  }

  /// Touch down on the ruler: catch a glide where it is.
  static void rulerDown(OwlEngine e, double now) {
    takeOver(e, now);
    final pos = e.glideAt >= 0 ? _glideNow(e, now) : e.pos;
    e
      ..mode = live
      ..pos = pos
      ..glideAt = -1
      ..dragging = false
      ..dragFrom = pos
      ..dragVel = 0
      ..lastTouch = now;
  }

  static void dragStart(OwlEngine e, double now) => e
    ..dragging = true
    ..dragFrom = e.pos
    ..dragVel = 0
    ..lastTouch = now;

  /// [dx], [vx]: the finger's translation (pt) and velocity (pt/s); [spacing]: pt per tick. Left = later.
  static void dragMove(
    OwlEngine e,
    double now,
    double dx,
    double vx,
    double spacing,
  ) {
    if (!e.dragging) return;
    e
      ..pos = e.dragFrom - dx / spacing
      ..dragVel = -vx / spacing
      ..lastTouch = now;
  }

  /// Let go (or a touch that never dragged): glide to the projected tick.
  static void release(OwlEngine e, double now, double vx, double spacing) {
    final velocity = e.dragging ? -vx / spacing : 0.0;
    glidePlan(e.pos, e.still ? 0 : velocity);
    e
      ..dragging = false
      ..dragVel = 0
      ..glideAt = now
      ..glideFrom = e.pos
      ..glideTo = _planTarget
      ..glideV = e.still ? 0 : velocity
      ..glideDur = _planDur
      ..lastTouch = now;
  }

  /// Accessibility: one tick later (+1) or earlier (−1).
  static void stepBy(OwlEngine e, double now, double dir) {
    takeOver(e, now);
    final from = e.glideAt >= 0 ? _glideNow(e, now) : e.pos;
    e
      ..mode = live
      ..pos = from
      ..glideAt = now
      ..glideFrom = from
      ..glideTo = jsRound(from) + dir
      ..glideV = 0
      ..glideDur = glideStill
      ..lastTouch = now;
  }

  static void pressDown(OwlEngine e, double now) {
    takeOver(e, now);
    e
      ..pressInAt = now
      ..lastTouch = now;
  }

  static void pressUp(OwlEngine e, double now, bool commit) {
    final from = _pressNow(e, now);
    e
      ..releaseAt = now
      ..pressFrom = from
      ..lastTouch = now;
    if (commit && !e.still) e.startleAt = now;
  }

  /// Autoplay or Reduce Motion changed. [fresh]: before the first frame (Swift's `lastClock == 0`).
  static OwlEngine setAutoPlay(
    OwlEngine e,
    bool autoPlay,
    bool still,
    double now, {
    bool fresh = false,
  }) {
    if (fresh || (still && !e.still)) return createEngine(now, autoPlay, still);
    if (autoPlay && !still) {
      if (e.mode == auto && e.autoPlay && !e.still) return e;
      return e
        ..autoPlay = autoPlay
        ..still = still
        ..mode = live
        ..lastTouch = now - resumeAfter;
    }
    if (e.mode == auto) {
      e
        ..autoPlay = autoPlay
        ..still = still;
      takeOver(e, now);
      return e..lastTouch = -1e9;
    }
    return e
      ..autoPlay = autoPlay
      ..still = still;
  }

  static double _fsX = 0, _fsV = 0;

  /// Exact step of the velocity spring over [dt] with input [u] held constant.
  static void _filterStep(double x, double v, double u, double dt) {
    const omega = filterOmega, zeta = filterZeta;
    final wd = omega * math.sqrt(1 - zeta * zeta);
    const a = zeta * omega;
    final e0 = x - u,
        env = math.exp(-a * dt),
        c = math.cos(wd * dt),
        s = math.sin(wd * dt);
    final b = (v + a * e0) / wd;
    _fsX = u + env * (e0 * c + b * s);
    _fsV = env * (-a * (e0 * c + b * s) + (-e0 * wd * s + b * wd * c));
  }

  /// Advances [e] to [now] and writes the frame to draw into [f]; returns whether a tick may buzz.
  static bool step(OwlEngine e, double now, OwlFrame f) {
    if (e.mode == auto) {
      e.lastClock = now;
      frameAt(now - e.autoStart, f);
      return false;
    }
    final dt = math.min(.05, math.max(0.0, now - e.lastClock));

    var pos = e.pos, u = 0.0;
    var moving = e.dragging;
    if (e.dragging) {
      u = e.dragVel;
    } else if (e.glideAt >= 0) {
      pos = _glideNow(e, now);
      u = _glideV;
      moving = !_glideDone;
      if (_glideDone) e.glideAt = -1;
    }

    // Idle long enough: ease home (the nearest copy of the rest tick), then hand back to autoplay.
    final startleLeft = e.startleAt + stEnd - now;
    if (e.mode == live &&
        e.autoPlay &&
        !e.still &&
        !e.dragging &&
        !moving &&
        now - e.lastTouch >= resumeAfter &&
        startleLeft <= 0) {
      final from =
          mod(pos + OwlTheme.ticksPerDay / 2, OwlTheme.ticksPerDay) -
          OwlTheme.ticksPerDay / 2;
      e
        ..mode = home
        ..glideAt = now
        ..glideFrom = from
        ..glideTo = 0
        ..glideV = 0
        ..glideDur = math.min(
          returnMax,
          returnBase + returnPerTick * from.abs(),
        );
      pos = from;
      moving = true;
    }

    // AM/PM: a crossing starts a flip from wherever the card is.
    if (meridiem(e.pos) != meridiem(pos)) {
      final dir = jsRound(pos) > jsRound(e.pos) ? 1.0 : -1.0;
      e
        ..flipFrom = _flipNow(e, now)
        ..flipTo = e.flipTo + dir * 180
        ..flipAt = now;
    }

    _filterStep(e.fx, e.fv, e.still ? 0 : u, dt);
    final engaged = e.dragging || moving;
    final target = engaged || now - e.lastTouch < .5 ? 1.0 : 0.0;
    final attention = lerp(target, e.attention, math.exp(-dt / attentionTau));

    // A blink in progress when the finger took over finishes; then seeded blinks.
    final since = now - e.liveSince;
    var blink = liveBlink(since);
    if (e.handoffT >= 0 && since < .3) {
      for (final b in blinksAt) {
        blink = math.max(blink, blinkAt(e.handoffT + since - b));
      }
    }

    e
      ..pos = pos
      ..fx = _fsX
      ..fv = _fsV
      ..attention = attention
      ..lastClock = now;

    final startle = now - e.startleAt;
    f
      ..pos = pos
      ..vel = _fsX
      ..attention = attention
      ..blink = blink
      ..startle = startle >= 0 && startle < stEnd ? startle : -1
      ..press = _pressNow(e, now)
      ..flip = _flipNow(e, now);

    // Home and settled: the loop restarts at its rest frame.
    if (e.mode == home &&
        e.glideAt < 0 &&
        e.fx.abs() < .05 &&
        e.fv.abs() < .5 &&
        attention < .01 &&
        (mod(f.flip + 180, 360) - 180).abs() < .5 &&
        f.press < .001) {
      e
        ..mode = auto
        ..autoStart = now
        ..pos = 0
        ..fx = 0
        ..fv = 0
        ..attention = 0;
      f.rest();
      return false;
    }
    return e.mode == live && engaged;
  }
}
