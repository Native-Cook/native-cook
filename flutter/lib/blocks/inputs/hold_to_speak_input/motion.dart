import 'dart:math' as math;

/// Swift's `Metrics` of `HoldToSpeakInput`: the pill, the chips, the hint, the bars and the timings.
abstract final class HoldToSpeakMotion {
  static const width = 350.0;
  static const height = 52.0;
  static const radius = 22.0;

  /// Text and level bars start this far from the pill's ends.
  static const inset = 22.0;

  /// The aurora overflows the pill by this much on every side.
  static const bleed = 40.0;

  static const chipHeight = 36.0;
  static const chipGap = 8.0;
  static const chipsToPill = 16.0;

  /// Top of the pill: three rows of chips and the gap under them.
  static const pillY = chipHeight * 3 + chipGap * 2 + chipsToPill;
  static const chipRise = 10.0;

  /// The rows come back one after another, the bottom one first; they leave together.
  static const chipsIn = .6;
  static const chipsOut = .22;
  static const chipStagger = .22;

  static const hintWidth = 160.0;
  static const hintHeight = 36.0;
  static const hintGap = 14.0;

  static const barWidth = 2.0;
  static const barPitch = 7.0;
  static const barMin = 3.0;
  static const barMax = 14.0;

  /// A press shorter than this is a tap, which focuses the field.
  static const holdDelay = .18;
  static const armAt = -40.0;
  static const disarmAt = -28.0;
  static const maxLift = 72.0;
  static const sideSlack = 20.0;
  static const micMargin = 30.0;
  static const transcriptHold = 1.4;
  static const dropFrom = 12.0;

  static const restX = .6;
  static const restSway = .1;
  static const restGlow = .5;
  static const restPulse = .1;
  static const restSpread = 1.7;
  static const restSink = 4.0;
  static const glowReach = 110.0;
  static const breath = 3.2;
  static const blink = 1.2;

  /// autoPlay period, seconds: the aurora breathes three times and the caret blinks eight times in it.
  static const loop = 9.6;

  /// After a touch, or while the field has the focus, the loop waits this long before starting over.
  static const resume = 3.0;

  /// Swift clamps a frame to this.
  static const maxStep = .064;

  static const tau = 2 * math.pi;

  static const placeholder = 'Start typing or hold to speak.';
  static const suggestionRows = [
    ['Plan my day'],
    ['Schedule', 'Reschedule'],
    ['Find time', 'Create todo list'],
  ];
  static const highlighted = 'Plan my day';
  static const listeningLabel = 'Listening';
  static const slideHint = 'Slide up to cancel';
  static const cancelHint = 'Release to cancel';
  static const transcript = 'Plan my day around the 3 pm review';

  static const glowColors = [0x2fd6c3, 0x7be36a, 0xf2d94a];
  static const cancelColors = [0xff8a3d, 0xff4d4f, 0xff3b6b];

  static const barRates = [9.1, 7.3, 11.2, 8.4, 10.3];
  static const barRipples = [17.0, 13.6, 19.3, 15.1, 12.2];
  static const barPhases = [.3, 1.9, 4.1, 2.6, 5.2];

  /// The scripted finger: (seconds, x as a share of the width, y in points, up negative). The first
  /// pass speaks and lets go; the second slides up and cancels.
  static const _passes = [
    [
      (.8, .8, 0.0),
      (1.5, .8, 0.0),
      (2.1, .22, 0.0),
      (2.5, .22, 0.0),
      (3.0, .56, 0.0),
      (3.4, .56, 0.0),
    ],
    [
      (6.0, .76, 0.0),
      (6.6, .76, 0.0),
      (7.0, .6, 0.0),
      (7.4, .6, -64.0),
      (8.0, .6, -64.0),
    ],
  ];

  /// Where the scripted finger is at loop time [t], written to [out] (x share, y); false when up.
  static bool finger(double t, List<double> out) {
    for (final pass in _passes) {
      if (t < pass.first.$1 || t >= pass.last.$1) continue;
      for (var i = 1; i < pass.length; i++) {
        if (t >= pass[i].$1) continue;
        final a = pass[i - 1], b = pass[i];
        final u = (t - a.$1) / (b.$1 - a.$1);
        final e = u * u * (3 - 2 * u);
        out[0] = a.$2 + (b.$2 - a.$2) * e;
        out[1] = a.$3 + (b.$3 - a.$3) * e;
        return true;
      }
    }
    return false;
  }

  /// One level bar, 0...1.
  static double level(int i, double time) {
    final v =
        .5 +
        .34 * math.sin(time * barRates[i] + barPhases[i]) +
        .22 * math.sin(time * barRipples[i] + barPhases[4 - i]);
    return v < 0 ? 0 : (v > 1 ? 1 : v);
  }

  /// Moves [x] towards [target], the same share of the distance in the same time at any frame rate.
  static double approach(double x, double target, double rate, double dt) =>
      x + (target - x) * (1 - math.exp(-rate * dt));

  static double micSlot(double x) =>
      math.min(math.max(x, micMargin), width - micMargin);

  /// How far a row of chips has come in, 0...1: [order] 0 is the first to arrive.
  static double rowProgress(double progress, int order, int rows) {
    final window = 1 - chipStagger * (rows - 1);
    final p = ((progress - order * chipStagger) / window).clamp(0.0, 1.0);
    final q = 1 - p;
    return 1 - q * q * q;
  }
}

/// A value that follows its target like a spring (mass 1, stiffness omega², damping 2·zeta·omega),
/// stepped per frame as in Swift.
class Chase {
  Chase(this.x);
  double x;
  double v = 0;

  void reset(double value) {
    x = value;
    v = 0;
  }

  void step(double target, double omega, double zeta, double dt) {
    v += (omega * omega * (target - x) - 2 * zeta * omega * v) * dt;
    x += v * dt;
  }

  void copyFrom(Chase o) {
    x = o.x;
    v = o.v;
  }
}
