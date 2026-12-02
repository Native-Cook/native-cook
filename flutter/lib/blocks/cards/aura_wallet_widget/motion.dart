import 'dart:math' as math;

// The score of Aura Wallet Widget, in design points (a 362-point square) and milliseconds, as in
// the Swift and Kotlin builds (`AuraFlow`, `AuraPalette`). Pure functions write into small
// reusable result objects, so the frame loop allocates nothing.

abstract final class AuraDesign {
  static const design = 362.0;
  static const maximum = 362.0;
  static const margin = 20.0;
  static const bleed = 64.0;
  static const radius = 44.0;
  static const inset = 12.0;
  static const tight = -0.25;
  static const faceZoom = 1.24;
  static const faceLift = 0.04;

  // Page
  static const lift = 48.0;
  static const hintGap = 24.0;
  static const hintSize = 13.0;
  static const hintLine = 18.0;

  // Touch
  static const touchMinimum = 44.0;
  static const retention = 20.0;

  // Hero cushion
  static const heroX = 12.0, heroY = 12.0, heroW = 338.0, heroH = 156.0;
  static const heroRadiusTop = 32.0, heroRadiusBottom = 40.0;

  // Lip
  static const lipCy = 164.0;
  static const avatar = 36.0;
  static const ring = 3.0;
  static const pitch = 50.0;
  static const count = 5;

  // Actions
  static const actionsY = 298.0;
  static const actionsH = 52.0;
  static const actionsGap = 6.0;
  static const settingsWidth = 52.0;
  static const swapWidth = 52.0;
  static const receiveWidth = 120.0;
  static const sendWidth = 96.0;

  // Motion
  static const pressIn = 90.0;
  static const pressScale = .96;
  static const releaseDuration = 300.0;
  static const releaseDampingRatio = .7;
}

abstract final class AuraTone {
  static const page = 0x040116;
  static const lampLeftCore = 0xD9A8DC;
  static const lampLeftEdge = 0xA25CD8;
  static const lampLowCore = 0x5A12B8;
  static const lampLowEdge = 0x2D065F;
  static const lampHigh = 0x1B075C;
  static const shell = 0x17142A;
  static const shellClear = .3;
  static const heroCore = 0xB98FF5;
  static const heroMid = 0x8A4FD8;
  static const heroLeft = 0x6928CA;
  static const heroEdge = 0x5411C1;
  static const pillowTop = 0x3E3C4A;
  static const pillowMid = 0x2B273E;
  static const pillowLow = 0x211D30;
  static const pillowShine = 0x7B7986;
  static const accentTop = 0x8655CB;
  static const accentMid = 0x6330B9;
  static const accentLow = 0x5829A9;
  static const accentShine = 0xEBD9FF;
  static const ink = 0xFFFFFF;
}

abstract final class AuraFlow {
  // Drop
  static const halo = 6.0;
  static const haloFull = 9.5;
  static const weighDuration = 220.0;
  static const weighDampingRatio = .6;
  static const sag = 6.0;
  static const othersScale = .92;
  static const othersOpacity = .55;
  static const aside = 3.0;
  static const formDuration = 400.0;
  static const formDampingRatio = .7;

  // Pull
  static const dead = 12.0;
  static const perStep = 6.5;
  static const amountStep = 10.0;
  static const amountMax = 100.0;
  static const amountDefault = 60.0;
  static const sideways = 28.0;
  static const rubber = .3;

  // Neck
  static const neckRoot = 13.0;
  static const neckRootLong = 19.0;
  static const waistShort = 9.0;
  static const waistLong = 4.0;
  static const blend = 12.0;

  // Send
  static const snap = 140.0;
  static const hang = 90.0;
  static const gravity = 1700.0;
  static const fallMin = 140.0;
  static const stretch = .12;
  static const flatten = .22;
  static const squash = 50.0;
  static const ringDecay = 110.0;
  static const ringPeriod = 300.0;
  static const absorbAfter = 60.0;
  static const absorb = 220.0;
  static const sinkBy = 3.0;
  static const shrinkTo = .86;
  static const rippleSpeed = 460.0;
  static const rippleLife = 700.0;
  static const rimFlash = 2.2;
  static const lipKick = 3.0;
  static const lipRingDuration = 500.0;
  static const lipRingDampingRatio = .45;
  static const cushionDip = .06;
  static const cushionRecover = 600.0;
  static const waveSpeed = 330.0;
  static const waveLife = 520.0;
  static const budDelay = 380.0;
  static const budFrom = .5;
  static const budDuration = 520.0;
  static const budDampingRatio = .55;
  static const unlock = 300.0;
  static const sink = 300.0;

  // Pills
  static const sendWide = 164.0;
  static const receiveRound = 52.0;
  static const kiss = 8.0;
  static const morphDuration = 400.0;
  static const morphDampingRatio = .85;

  // Nudge
  static const nudgeDepth = 4.0;
  static const nudgeStagger = 45.0;
  static const nudgeEach = 320.0;

  // Enter
  static const enterHold = 260.0;
  static const enterSmooth = 50.0;
  static const enterReveal = 140.0;
  static const enterDelay = 60.0;
  static const enterStagger = 55.0;

  // Cue (ms)
  static const cueFirst = 2400;
  static const cueEvery = 6000;

  // Views
  static const pullSlop = 6.0;
  static const routeTravel = 14.0;
  static const routeDuration = 220.0;
  static const chipFade = 180.0;
  static const hintFade = 160.0;
  static const sentHold = 2000;
  static const arrowExit = 12.0;
  static const arrowExitTime = 160.0;
  static const arrowEnter = 8.0;
  static const arrowEnterTime = 200.0;
  static const arrowEnterDelay = 60.0;
  static const receiptFade = 180.0;
  static const departureFade = 150.0;
  static const rollDuration = 300.0;
  static const rollFade = 180.0;
}

const auraLandY = 241.0;

double auraClamp(double v, [double lo = 0, double hi = 1]) =>
    v < lo ? lo : (v > hi ? hi : v);

double auraSlotX(int index) => 181.0 + (index - 2) * AuraDesign.pitch;

double auraEase(double value) {
  final t = auraClamp(value);
  return t * t * (3 - 2 * t);
}

double auraSpring(double elapsed, double duration, double dampingRatio) {
  if (elapsed <= 0) return 0;
  final time = elapsed / duration;
  const omega = 2 * math.pi;
  final zeta = auraClamp(dampingRatio, .05, .999);
  final damped = omega * math.sqrt(1 - zeta * zeta);
  final envelope = math.exp(-zeta * omega * time);
  return 1 -
      envelope *
          (math.cos(damped * time) +
              zeta * omega / damped * math.sin(damped * time));
}

double auraRubber(double travel, double limit) =>
    travel <= limit ? travel : limit + (travel - limit) * AuraFlow.rubber;

double auraPullLimit() =>
    AuraFlow.dead +
    (AuraFlow.amountMax / AuraFlow.amountStep - .5) * AuraFlow.perStep;

double auraAmountAt(double depth) {
  if (depth < AuraFlow.dead) return 0;
  final steps =
      ((depth - AuraFlow.dead) / AuraFlow.perStep).floorToDouble() + 1;
  return auraClamp(
    steps * AuraFlow.amountStep,
    AuraFlow.amountStep,
    AuraFlow.amountMax,
  );
}

double auraDepthFor(double amount) =>
    AuraFlow.dead +
    (auraClamp(amount, AuraFlow.amountStep, AuraFlow.amountMax) /
                AuraFlow.amountStep -
            .5) *
        AuraFlow.perStep;

double auraDropHalo(double weight) =>
    AuraFlow.halo +
    (AuraFlow.haloFull - AuraFlow.halo) * auraClamp(weight, 0, 1.15);

double auraNeckRoot(double depth) =>
    AuraFlow.neckRoot +
    (AuraFlow.neckRootLong - AuraFlow.neckRoot) *
        auraEase(depth / auraPullLimit());

double auraSinkDepth(double elapsed, double depth) {
  final time = auraClamp(elapsed / AuraFlow.sink);
  final answer = 1 - (1 - time) * (1 - time) * (1 - time);
  return depth * (.2 * answer + .8 * math.pow(time, 2.4));
}

double auraEnterLength() =>
    AuraFlow.enterDelay +
    AuraFlow.enterStagger * (AuraDesign.count - 1) +
    AuraFlow.budDuration;

double auraEnterScale(int index, double elapsed) {
  final since = elapsed - AuraFlow.enterDelay - index * AuraFlow.enterStagger;
  if (since <= 0) return 0;
  return AuraFlow.budFrom +
      (1 - AuraFlow.budFrom) *
          auraSpring(since, AuraFlow.budDuration, AuraFlow.budDampingRatio);
}

double auraEnterOpacity(int index, double elapsed) => auraClamp(
  (elapsed - AuraFlow.enterDelay - index * AuraFlow.enterStagger) / 120,
);

double auraNeckWaist(double depth) {
  final stretched = auraClamp(depth / auraPullLimit());
  return AuraFlow.waistShort +
      (AuraFlow.waistLong - AuraFlow.waistShort) * auraEase(stretched);
}

/// One friend's pose on the lip: offset, scale, opacity and halo (design points).
class AuraPose {
  double dx = 0, dy = 0, scale = 1, opacity = 1, halo = 0;

  void _set(double x, double y, double s, double o, double h) {
    dx = x;
    dy = y;
    scale = s;
    opacity = o;
    halo = h;
  }
}

void auraFriendPose(AuraPose out, int index, int chosen, double formed) {
  if (chosen < 0 || formed == 0) return out._set(0, 0, 1, 1, 0);
  if (index == chosen) {
    return out._set(
      0,
      AuraFlow.sag * formed,
      1,
      1,
      AuraFlow.halo * auraClamp(formed, 0, 1.2),
    );
  }
  final away = (index - chosen).toDouble();
  final back = auraClamp(formed);
  out._set(
    away.sign * AuraFlow.aside * formed / away.abs(),
    0,
    1 + (AuraFlow.othersScale - 1) * back,
    1 + (AuraFlow.othersOpacity - 1) * back,
    0,
  );
}

void auraLipPose(
  AuraPose out,
  int index,
  int chosen,
  double formed,
  int leaving,
  double unformed,
) {
  if (index == leaving && index != chosen) {
    return out._set(
      0,
      AuraFlow.sag * unformed,
      1,
      1,
      AuraFlow.halo * auraClamp(unformed, 0, 1.2),
    );
  }
  auraFriendPose(out, index, chosen, formed);
  if (index == chosen || leaving < 0) return;
  final back = auraClamp(math.max(formed, unformed));
  out.scale = 1 + (AuraFlow.othersScale - 1) * back;
  out.opacity = 1 + (AuraFlow.othersOpacity - 1) * back;
}

double auraNudgeLength() =>
    AuraFlow.nudgeStagger * (AuraDesign.count - 1) + AuraFlow.nudgeEach;

double auraNudgeDip(int index, double elapsed) {
  final local = (elapsed - index * AuraFlow.nudgeStagger) / AuraFlow.nudgeEach;
  if (elapsed < 0 || local <= 0 || local >= 1) return 0;
  return AuraFlow.nudgeDepth * math.sin(math.pi * local);
}

/// The moments of one send, from the height the drop let go at.
class AuraMoments {
  double fallStart = 0, fallTime = 0, impact = 0, unlock = 0, bud = 0, end = 0;

  AuraMoments of(double fromY) {
    final fall = math.max(auraLandY - fromY, 0.0);
    fallTime = math.max(
      math.sqrt(2 * fall / AuraFlow.gravity) * 1000,
      AuraFlow.fallMin,
    );
    fallStart = AuraFlow.hang;
    impact = AuraFlow.hang + fallTime;
    unlock = impact + AuraFlow.unlock;
    bud = impact + AuraFlow.budDelay;
    end = math.max(
      math.max(bud + AuraFlow.budDuration, impact + AuraFlow.rippleLife),
      math.max(
        AuraFlow.snap + AuraFlow.cushionRecover,
        AuraFlow.snap + AuraFlow.waveLife,
      ),
    );
    return this;
  }
}

/// Every value of the falling drop at one moment of a send.
class AuraSendPose {
  final _m = AuraMoments();
  double neck = 1,
      lipKick = 0,
      y = 0,
      tall = 1,
      wide = 1,
      presence = 1,
      taken = 0;
  double rippleRadius = 0, rippleStrength = 0, rim = 1, cushion = 1;
  double waveRadius = 0, waveStrength = 0, bud = 0, budOpacity = 0;

  AuraSendPose of(double elapsed, double fromY) {
    final m = _m.of(fromY);
    final time = math.max(elapsed, 0.0);
    final falling = auraClamp((time - m.fallStart) / m.fallTime);
    final sinceImpact = time - m.impact;
    final landed = sinceImpact >= 0;
    final yy = fromY + (auraLandY - fromY) * falling * falling;
    final stretch = AuraFlow.stretch * math.sin(math.pi * falling);
    final ringing = math.max(sinceImpact - AuraFlow.squash, 0.0);
    final flat = landed
        ? AuraFlow.flatten *
              auraEase(sinceImpact / AuraFlow.squash) *
              math.exp(-ringing / AuraFlow.ringDecay) *
              math.cos(2 * math.pi * ringing / AuraFlow.ringPeriod)
        : 0.0;
    taken = landed
        ? auraEase((sinceImpact - AuraFlow.absorbAfter) / AuraFlow.absorb)
        : 0.0;
    final ripple = landed ? auraClamp(sinceImpact / AuraFlow.rippleLife) : 0.0;
    final sinceSnap = time - AuraFlow.snap;
    final wave = auraClamp(sinceSnap / AuraFlow.waveLife);
    final sinceBud = time - m.bud;
    neck = 1 - auraEase(time / AuraFlow.snap);
    lipKick = sinceSnap > 0
        ? -AuraFlow.lipKick *
              (1 -
                  auraSpring(
                    sinceSnap,
                    AuraFlow.lipRingDuration,
                    AuraFlow.lipRingDampingRatio,
                  ))
        : 0.0;
    y = yy + AuraFlow.sinkBy * taken;
    tall = (1 + stretch - flat) * (1 + (AuraFlow.shrinkTo - 1) * taken);
    wide =
        (1 - stretch * .7 + flat * .9) * (1 + (AuraFlow.shrinkTo - 1) * taken);
    presence = 1 - taken;
    rippleRadius = landed ? AuraFlow.rippleSpeed * sinceImpact / 1000 : 0.0;
    rippleStrength = landed ? (1 - ripple) * (1 - ripple) : 0.0;
    rim = landed
        ? 1 + (AuraFlow.rimFlash - 1) * (1 - ripple) * (1 - ripple)
        : 1.0;
    cushion = sinceSnap > 0
        ? 1 -
              AuraFlow.cushionDip *
                  (1 - auraEase(sinceSnap / AuraFlow.cushionRecover))
        : 1 - AuraFlow.cushionDip * auraEase(time / AuraFlow.snap);
    waveRadius = sinceSnap > 0 ? AuraFlow.waveSpeed * sinceSnap / 1000 : 0.0;
    waveStrength = sinceSnap > 0 ? (1 - wave) * (1 - wave) : 0.0;
    bud = sinceBud > 0
        ? AuraFlow.budFrom +
              (1 - AuraFlow.budFrom) *
                  auraSpring(
                    sinceBud,
                    AuraFlow.budDuration,
                    AuraFlow.budDampingRatio,
                  )
        : 0.0;
    budOpacity = auraClamp(sinceBud / 120);
    return this;
  }
}

/// The four pillows' x and width while Send widens and Receive turns round, plus the cheeks' kiss.
class AuraActionFrames {
  final xs = List<double>.filled(4, 0);
  final widths = List<double>.filled(4, 0);
  double kiss = 0;

  AuraActionFrames of(double wide) {
    final receive =
        AuraDesign.receiveWidth +
        (AuraFlow.receiveRound - AuraDesign.receiveWidth) * wide;
    final send =
        AuraDesign.sendWidth +
        (AuraFlow.sendWide - AuraDesign.sendWidth) * wide;
    xs[0] = AuraDesign.inset;
    xs[1] = xs[0] + AuraDesign.settingsWidth + AuraDesign.actionsGap;
    xs[2] = xs[1] + AuraDesign.swapWidth + AuraDesign.actionsGap;
    xs[3] = xs[2] + receive + AuraDesign.actionsGap;
    widths[0] = AuraDesign.settingsWidth;
    widths[1] = AuraDesign.swapWidth;
    widths[2] = receive;
    widths[3] = send;
    kiss = AuraFlow.kiss * math.sin(math.pi * auraClamp(wide));
    return this;
  }
}

/// Width of the widget on a screen: the largest even width up to 362 with 20-point margins.
double auraWidth(double screen) =>
    (math.min(screen - AuraDesign.margin * 2, AuraDesign.maximum) / 2)
        .floorToDouble() *
    2;

/// The two cubic Béziers of the timing animations (ease-out .23,1,.32,1 and ease-in-out .77,0,.175,1).
double auraBezier(double t, {bool inOut = false}) {
  final x = auraClamp(t);
  if (x == 0 || x == 1) return x;
  final x1 = inOut ? .77 : .23;
  final x2 = inOut ? .175 : .32;
  var lower = 0.0, upper = 1.0, u = x;
  for (var i = 0; i < 26; i++) {
    final m = 1 - u;
    final v = 3 * m * m * u * x1 + 3 * m * u * u * x2 + u * u * u;
    if (v < x) {
      lower = u;
    } else {
      upper = u;
    }
    u = (lower + upper) / 2;
  }
  final m = 1 - u;
  return inOut
      ? 3 * m * u * u + u * u * u
      : 3 * m * m * u + 3 * m * u * u + u * u * u;
}

/// `52,002.50`, with a minus sign for negative amounts.
String auraCents(int cents) {
  final absolute = cents.abs();
  final whole = (absolute ~/ 100).toString();
  final grouped = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
    grouped.write(whole[i]);
  }
  return '${cents < 0 ? '−' : ''}$grouped.${(absolute % 100).toString().padLeft(2, '0')}';
}
