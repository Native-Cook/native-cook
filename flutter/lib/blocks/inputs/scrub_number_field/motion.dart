import 'dart:math' as math;

// Scrub Number Field: the fields, the film and the odometer, as pure functions (Swift's
// ScrubNumberFieldMotion).
//
// A field's value is one number, `pos`: the value counted in steps (Exposure +0.35 at 0.05 a step
// is pos 7). While a finger scrubs, pos is continuous; on release a spring snaps it to a whole
// step. The photo's shader, the ruler under the number and the rolling digits are all drawn from pos.

enum ScrubNumberFieldSymbol { plusMinusCircle, thermometer, dashedCircle }

class ScrubNumberFieldSpec {
  const ScrubNumberFieldSpec({
    required this.label,
    required this.symbol,
    required this.step,
    required this.unitsPerStep,
    required this.decimals,
    required this.signed,
    required this.min,
    required this.max,
    required this.rest,
    required this.peak,
    required this.unit,
  });

  final String label;
  final ScrubNumberFieldSymbol symbol;
  final double step; // value of one step
  final int unitsPerStep; // one step in units of the last digit shown
  final int decimals;
  final bool signed;
  final double min, max; // in steps
  final double
  rest; // what the screen opens on, and what a double tap returns to
  final double peak; // where the film scrubs it to
  final String unit;
}

abstract final class ScrubNumberFieldMotion {
  static const loop = 9.0;

  static const fields = [
    ScrubNumberFieldSpec(
      label: 'Exposure',
      symbol: ScrubNumberFieldSymbol.plusMinusCircle,
      step: .05,
      unitsPerStep: 5,
      decimals: 2,
      signed: true,
      min: -40,
      max: 40,
      rest: 7,
      peak: 23,
      unit: 'stops',
    ),
    ScrubNumberFieldSpec(
      label: 'Warmth',
      symbol: ScrubNumberFieldSymbol.thermometer,
      step: 1,
      unitsPerStep: 1,
      decimals: 0,
      signed: true,
      min: -100,
      max: 100,
      rest: 12,
      peak: 46,
      unit: '',
    ),
    ScrubNumberFieldSpec(
      label: 'Vignette',
      symbol: ScrubNumberFieldSymbol.dashedCircle,
      step: 1,
      unitsPerStep: 1,
      decimals: 0,
      signed: false,
      min: 0,
      max: 100,
      rest: 40,
      peak: 62,
      unit: 'percent',
    ),
  ];
  static const fieldCount = 3;
  static const rest = [7.0, 12.0, 40.0];
  static const _peak = [23.0, 46.0, 62.0];

  /// Swift's `.rounded()`: half away from zero.
  static double round(double x) => x.roundToDouble();

  /// The value a field shows at a whole step, e.g. "+0.35".
  static String formatValue(ScrubNumberFieldSpec spec, double pos) {
    final v = round(pos) * spec.step;
    final body = v.abs().toStringAsFixed(spec.decimals);
    if (!spec.signed || round(pos) == 0) return body;
    return (v > 0 ? '+' : '−') + body;
  }

  // ------------------------------------------------------------ scrubbing

  static const tick = 8.0; // pt of ruler per step
  static const majorEvery = 5;
  static const gainMax = 4.0;
  static const gainFrom = 250.0;
  static const gainTo = 1100.0;
  static const rubberSteps = 5.0;
  static const project = .1;
  static const stretchSpeed = 900.0;
  static const stretchMax = .045;
  static const squashMax = .012;
  static const blurFrom = 14.0;
  static const blurTo = 90.0;
  static const blurMax = 7.0;
  static const speedTau = .06;
  static const lift = 8.0;

  // The snap on release: .spring(response: 0.38, dampingFraction: 0.72).
  static const snapResponse = .38;
  static const snapDamping = .72;
  static final double _omega = 2 * math.pi / snapResponse;
  static final double _omegaD =
      _omega * math.sqrt(1 - snapDamping * snapDamping);
  static final double _decay = snapDamping * _omega;

  static const resetS = .8;
  static const resetStagger = .06;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double clamp(double x, double lo, double hi) =>
      x < lo ? lo : (x > hi ? hi : x);

  /// 0 before a, 1 after b.
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));

  static double smooth(double x) {
    final c = clamp01(x);
    return c * c * (3 - 2 * c);
  }

  static double easeInOutCubic(double x) {
    final c = clamp01(x);
    if (c < .5) return 4 * c * c * c;
    final u = -2 * c + 2;
    return 1 - u * u * u / 2;
  }

  static double easeInOutQuad(double x) {
    final c = clamp01(x);
    if (c < .5) return 2 * c * c;
    final u = -2 * c + 2;
    return 1 - u * u / 2;
  }

  /// The snap spring from `from` towards `to`, s seconds after a release with velocity v0.
  static double snapTo(double from, double to, double s, {double v0 = 0}) {
    if (s <= 0) return from;
    final a = from - to;
    final b = (v0 + _decay * a) / _omegaD;
    return to +
        math.exp(-_decay * s) *
            (a * math.cos(_omegaD * s) + b * math.sin(_omegaD * s));
  }

  /// How many steps one tick of finger travel is worth at this finger speed (pt/s).
  static double scrubGain(double speed) =>
      1 + (gainMax - 1) * smooth((speed - gainFrom) / (gainTo - gainFrom));

  /// A value pulled past its limits gives way less and less.
  static double rubber(double raw, double min, double max) {
    if (raw > max) {
      final over = raw - max;
      return max + over / (1 + over / rubberSteps);
    }
    if (raw < min) {
      final over = min - raw;
      return min - over / (1 + over / rubberSteps);
    }
    return raw;
  }

  /// Vertical blur of the rolling digits (pt) for a value moving at `speed` steps per second.
  static double digitBlur(double speed) =>
      blurMax * clamp01((speed - blurFrom) / (blurTo - blurFrom));

  // ------------------------------------------------------------ the odometer

  /// Position of the last digit's strip for |value| = x (in units of that digit), in glyphs.
  static double odoLow(double x, int unitsPerStep) {
    final n = 10.0 / unitsPerStep;
    final p = x / unitsPerStep;
    return p - (p / n).floorToDouble() * n;
  }

  /// Position of the strip of digit k >= 1, unwrapped.
  static double odoHigh(double x, int k, int unitsPerStep) {
    final m = math.pow(10, k).toDouble();
    final base = (x / m).floorToDouble();
    final rem = x - base * m;
    final start = m - unitsPerStep;
    return base + (rem > start ? (rem - start) / unitsPerStep : 0);
  }

  static const rollFrom = .25;
  static const rollTo = .75;

  /// A strip position with the turn squeezed into the middle of each step.
  static double rollEase(double v) {
    final base = v.floorToDouble();
    return base + smooth((v - base - rollFrom) / (rollTo - rollFrom));
  }

  // ------------------------------------------------------------ the film

  static const dragA = [.95, 3.0, 4.75];
  static const dragB = [2.35, 3.75, 5.75];
  static const dragPx = [128.0, 170.0, 140.0];
  static const pressLead = .14;
  static const releaseOff = .4;
  static const tap1 = 6.75;
  static const tap2 = 6.95;
  static const resetT = 7.0;

  /// pos of field i at loop time t.
  static double filmPos(int i, double t) {
    final b = dragB[i];
    final double p;
    if (t <= b) {
      p =
          rest[i] +
          (_peak[i] + releaseOff - rest[i]) *
              easeInOutCubic(seg(t, dragA[i], b));
    } else {
      p = snapTo(_peak[i] + releaseOff, _peak[i], t - b);
    }
    final start = resetT + i * resetStagger;
    final back = easeInOutCubic(seg(t, start, start + resetS));
    return p + (rest[i] - p) * back;
  }

  /// 0..1: field i is pressed (ruler shown, number lifted).
  static double filmActive(int i, double t) {
    final a = dragA[i], b = dragB[i];
    return smooth(seg(t, a - pressLead, a - .02)) *
        (1 - smooth(seg(t, b, b + .3)));
  }

  /// pt the ghost finger has travelled on field i.
  static double filmFinger(int i, double t) =>
      dragPx[i] * easeInOutCubic(seg(t, dragA[i], dragB[i]));

  /// -1..1: the field's stretch, from the ghost finger's speed.
  static double filmStretch(int i, double t) {
    const dt = 1.0 / 120;
    final v = (filmFinger(i, t) - filmFinger(i, t - dt)) / dt;
    return clamp(v / stretchSpeed, -1, 1);
  }

  /// The smoothed speed of field i (steps per second) at loop time t, replayed over the last 0.4 s.
  static double filmSpeed(int i, double t) {
    const dt = 1.0 / 120;
    final k = 1 - math.exp(-dt / speedTau);
    var s = 0.0;
    var prev = filmPos(i, t - 48 * dt);
    for (var n = 47; n >= 0; n--) {
      final p = filmPos(i, t - n * dt);
      s += ((p - prev).abs() / dt - s) * k;
      prev = p;
    }
    return s < .05 ? 0 : s;
  }

  /// Opacity of the ghost finger over field i.
  static double filmDotAlpha(int i, double t) {
    final a = dragA[i] - pressLead, b = dragB[i];
    return smooth(seg(t, a - .2, a)) * (1 - smooth(seg(t, b + .05, b + .3)));
  }

  /// Opacity of the ghost finger over the photo, for the double tap.
  static double filmTapAlpha(double t) =>
      smooth(seg(t, tap1 - .3, tap1 - .08)) *
      (1 - smooth(seg(t, tap2 + .1, tap2 + .35)));

  static double _tapBump(double t, double e) =>
      smooth(seg(t, e - .07, e)) * (1 - smooth(seg(t, e + .03, e + .12)));

  /// 0..1: how far the ghost finger is pressed during the double tap.
  static double filmTapPress(double t) =>
      math.max(_tapBump(t, tap1), _tapBump(t, tap2));
}

enum ScrubNumberFieldTrackKind { hold, spring, cubic, quad }

/// A number on its way somewhere: read against the clock, so nothing is written per frame.
class ScrubNumberFieldTrack {
  const ScrubNumberFieldTrack({
    this.kind = ScrubNumberFieldTrackKind.hold,
    this.from = 0,
    this.to = 0,
    this.v0 = 0,
    this.t0 = 0,
    this.duration = 0,
  });

  const ScrubNumberFieldTrack.hold(double v) : this(from: v, to: v);

  final ScrubNumberFieldTrackKind kind;
  final double from, to, v0;
  final double t0; // may lie ahead: the value waits at `from`
  final double duration;

  double value(double now) {
    final s = now - t0;
    switch (kind) {
      case ScrubNumberFieldTrackKind.hold:
        return to;
      case ScrubNumberFieldTrackKind.spring:
        return ScrubNumberFieldMotion.snapTo(from, to, s, v0: v0);
      case ScrubNumberFieldTrackKind.cubic:
        return from +
            (to - from) *
                ScrubNumberFieldMotion.easeInOutCubic(
                  duration > 0 ? s / duration : 1,
                );
      case ScrubNumberFieldTrackKind.quad:
        return from +
            (to - from) *
                ScrubNumberFieldMotion.easeInOutQuad(
                  duration > 0 ? s / duration : 1,
                );
    }
  }
}
