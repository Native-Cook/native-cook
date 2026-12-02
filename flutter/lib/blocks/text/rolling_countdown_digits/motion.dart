import 'dart:math' as math;

/// How a change of the shown value is eased.
enum RollingCountdownCurve { easeOut, easeInOut }

/// A change of the shown value, starting at [time] (seconds into the loop, or on the block's clock).
class RollingCountdownChange {
  const RollingCountdownChange(
    this.time,
    this.from,
    this.to,
    this.duration,
    this.curve,
  );
  final double time;
  final int from;
  final int to;
  final double duration;
  final RollingCountdownCurve curve;
}

/// One digit window: rolling from [from] to [to], [progress] 0-1, [up] when the value grows.
class RollingCountdownCell {
  const RollingCountdownCell(this.from, this.to, this.progress, this.up);
  const RollingCountdownCell.still(int digit) : this(digit, digit, 1, false);
  final int from;
  final int to;
  final double progress;
  final bool up;
}

/// Swift's `RollingCountdownDigitsMotion`: the 9 s film as pure functions of loop time.
///
/// 0.0-0.6 rest at 01:02; ticks at 0.6, 1.6 ... 5.6 down to 00:56 (0.42 s, ease-out cubic, the
/// colon dipping to 0.45 over 0.5 s); 7.4-8.1 the restart rolls back to 01:02 (0.7 s, ease-in-out).
abstract final class RollingCountdownDigitsMotion {
  static const loop = 9.0;
  static const rest = 62;

  /// The value the bar is full at.
  static const total = 90.0;
  static const tickDuration = .42;
  static const stepDuration = .3;
  static const restartDuration = .7;
  static const stagger = .05;
  static const colonDip = .55;
  static const colonDuration = .5;

  /// A roll moves each digit this many windows; the digits stretch by up to [stretch] mid-roll.
  static const travel = 1.12;
  static const stretch = .1;

  /// The live dot breathes once every [pulse] seconds.
  static const pulse = 1.5;

  /// Points of drag per second.
  static const dragStep = 24.0;
  static const userHold = 2.0;

  static final changes = <RollingCountdownChange>[
    for (var i = 0; i < 6; i++)
      RollingCountdownChange(
        .6 + i,
        rest - i,
        rest - i - 1,
        tickDuration,
        RollingCountdownCurve.easeOut,
      ),
    const RollingCountdownChange(
      7.4,
      rest - 6,
      rest,
      restartDuration,
      RollingCountdownCurve.easeInOut,
    ),
  ];

  static double clamp(double x) => math.min(1, math.max(0, x));

  static double ease(double t, RollingCountdownCurve curve) => switch (curve) {
    RollingCountdownCurve.easeOut => 1 - math.pow(1 - t, 3).toDouble(),
    RollingCountdownCurve.easeInOut =>
      t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2,
  };

  /// The four digits of [value] seconds as m:ss: [m tens, m ones, s tens, s ones].
  static List<int> digits(int value) {
    final m = value ~/ 60, s = value % 60;
    return [m ~/ 10, m % 10, s ~/ 10, s % 10];
  }

  /// The window [index] under [change] started [elapsed] seconds ago, or null when the change
  /// leaves that digit alone. Changed digits start from the right, [stagger] apart.
  static RollingCountdownCell? cell(
    int index,
    RollingCountdownChange change,
    double elapsed,
  ) {
    final a = digits(change.from), b = digits(change.to);
    if (a[index] == b[index]) return null;
    var rank = 0;
    for (var j = index + 1; j < 4; j++) {
      if (a[j] != b[j]) rank++;
    }
    final p = clamp((elapsed - rank * stagger) / change.duration);
    return RollingCountdownCell(
      a[index],
      b[index],
      ease(p, change.curve),
      change.to > change.from,
    );
  }

  /// The four windows [t] seconds into the loop.
  static List<RollingCountdownCell> cells(double t) {
    final cells = [for (final d in digits(rest)) RollingCountdownCell.still(d)];
    for (final change in changes) {
      if (change.time > t) continue;
      for (var i = 0; i < 4; i++) {
        final c = cell(i, change, t - change.time);
        if (c != null) cells[i] = c;
      }
    }
    return cells;
  }

  /// The colon's opacity [t] seconds into the loop: it dips on every tick.
  static double colon(double t) {
    var dip = 0.0;
    for (final change in changes) {
      if (change.curve != RollingCountdownCurve.easeOut) continue;
      final u = (t - change.time) / colonDuration;
      if (u > 0 && u < 1) dip = math.max(dip, math.sin(math.pi * u));
    }
    return 1 - colonDip * dip;
  }

  /// The bar's fill: the shown value, moving with the ones digit's roll.
  static double value(double t) {
    var v = rest.toDouble();
    for (final change in changes) {
      if (change.time > t) continue;
      final p = ease(clamp((t - change.time) / change.duration), change.curve);
      v = change.from + (change.to - change.from) * p;
    }
    return v;
  }

  /// The live dot: 0.35-1, a cosine that starts full at the loop's start.
  static double live(double t) =>
      .35 + .65 * (.5 + .5 * math.cos(2 * math.pi * t / pulse));
}

/// Anton's metrics (units per em 2048), read from the bundled font: Swift lays the digits out from
/// the glyphs' advances and the ink box of "0".
abstract final class RollingCountdownDigitsFont {
  static const family = 'RollingCountdownDigitsAntonRegular';
  static const unitsPerEm = 2048.0;
  static const digitAdvance = 1012.0;
  static const oneAdvance = 677.0;
  static const colonAdvance = 495.0;
  static const zeroInkTop = 1776.0;
  static const zeroInkBottom = -16.0;

  static double advance(int digit) =>
      (digit == 1 ? oneAdvance : digitAdvance) / unitsPerEm;
}
