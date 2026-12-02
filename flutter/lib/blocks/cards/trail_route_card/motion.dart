import 'dart:math' as math;

/// Timing and shapes of Trail Route Card (Swift `Metrics`, `TrailRouteCardState`). Everything the
/// card draws is a function of how far into the walk it is ([TrailRouteCardMotion.state]).
abstract final class TrailRouteCardMotion {
  // A walk, in seconds from the tap: the figures drop to zero, the trail is walked, the flag pops,
  // and after a look at the result the route fades back to its outline.
  static const hikeAt = .1, hikeTime = 4.0, paceRamp = .15, flagAt = 3.8;
  static const resetAt = 5.4, resetTime = .7, runTime = resetAt + resetTime;
  static const inkFade = .25, riseTime = .6, statsDip = .35, statsFade = .3;
  static const zoom = .08;
  static const flagMass = 1.0, flagStiffness = 260.0, flagDamping = 14.0;

  /// autoPlay: the loop's finger presses the pill at [pressAt] for [pressTime]; the walk starts as
  /// it lifts. After a walk started by hand the loop waits [userHold] and restarts.
  static const pressAt = .8, pressTime = .14, loop = 8.0, userHold = 2.0;

  /// How fast the pill follows the loop's finger, per second, and how far it presses in.
  static const pressRate = 22.0, pressScale = .96;

  static const barAt = [.06, .42, .78];
  static const barFade = .04, barBump = .3;

  /// Heights of the trail at even steps along it, 0...1.
  static const profile = [
    .1,
    .22,
    .18,
    .4,
    .55,
    .48,
    .72,
    .9,
    1.0,
    .7,
    .46,
    .3,
  ];

  /// The route in the map's own points: its start, then three points for each cubic curve.
  static const route = <double>[
    24.0, 54, //
    16, 50, 16, 44, 22, 40,
    28, 34, 30, 24, 40, 26,
    48, 28, 48, 36, 56, 34,
    64, 32, 68, 26, 76, 30,
    84, 34, 88, 40, 84, 44,
    80, 50, 74, 58, 66, 56,
    58, 54, 52, 48, 44, 52,
  ];
  static const routeSteps = 16;

  /// The walk of the loop at loop time [t], or null at rest.
  static double? filmRun(double t) {
    final run = t - pressAt - pressTime;
    return run >= 0 && run < runTime ? run : null;
  }

  /// How far the loop's finger has pressed the pill in at [t] (an exponential follow).
  static double filmPress(double t) {
    if (t < pressAt) return 0;
    if (t < pressAt + pressTime)
      return 1 - math.exp(-(t - pressAt) * pressRate);
    final held = 1 - math.exp(-pressTime * pressRate);
    return held * math.exp(-(t - pressAt - pressTime) * pressRate);
  }

  static double clamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

  static double smooth(double t) {
    final p = clamp01(t);
    return p * p * (3 - 2 * p);
  }

  static double easeOut(double t) {
    final p = 1 - clamp01(t);
    return 1 - p * p * p;
  }

  /// The walk's pace, 0...1: a short run-up, a steady stride and a short slow-down.
  static double pace(double t) {
    final p = clamp01(t);
    const r = paceRamp;
    if (p < r) return p * p / (2 * r * (1 - r));
    if (p > 1 - r) return 1 - (1 - p) * (1 - p) / (2 * r * (1 - r));
    return (p - r / 2) / (1 - r);
  }

  /// A spring let go at 0 and settling at 1, [t] seconds on: it overshoots by about a fifth.
  static double pop(double t) {
    if (t <= 0) return 0;
    const decay = flagDamping / (2 * flagMass);
    final omega = math.sqrt(flagStiffness / flagMass - decay * decay);
    return 1 -
        math.exp(-decay * t) *
            (math.cos(omega * t) + decay / omega * math.sin(omega * t));
  }

  /// Share of the whole climb done at [progress] along the trail: only the way up counts.
  static double climbShare(double progress) {
    final at = clamp01(progress) * (profile.length - 1);
    var climbed = 0.0, total = 0.0;
    for (var i = 0; i < profile.length - 1; i++) {
      final gain = math.max(0.0, profile[i + 1] - profile[i]);
      total += gain;
      climbed += gain * clamp01(at - i);
    }
    return climbed / total;
  }

  static String distanceText(double km) {
    final tenths = (km * 10).round();
    return '${tenths ~/ 10}.${tenths % 10}km';
  }

  static String durationText(int minutes) =>
      '${minutes ~/ 60}h ${minutes % 60}m';
}

typedef _M = TrailRouteCardMotion;

/// Everything the card draws, worked out from how far into the walk it is (reused, no allocation).
class TrailRouteCardState {
  double progress = 0, share = 1, statsOpacity = 1, ink = 0, rise = 1, dot = 1;
  double flag = 0, zoom = 1;
  bool dotAtStart = true, running = false;

  void set(double? run, {required bool reduced}) {
    progress = 0;
    share = 1;
    statsOpacity = 1;
    ink = 0;
    rise = 1;
    dot = 1;
    dotAtStart = true;
    flag = 0;
    zoom = 1;
    running = run != null;
    if (run == null) return;
    // Under reduced motion nothing travels: the finished route fades in, then out.
    progress = reduced ? 1 : _M.pace((run - _M.hikeAt) / _M.hikeTime);
    final reset = _M.smooth((run - _M.resetAt) / _M.resetTime);
    share = progress;
    statsOpacity = reduced
        ? 1
        : _M.statsDip + (1 - _M.statsDip) * _M.smooth(run / _M.statsFade);
    ink = _M.smooth(run / _M.inkFade) * (1 - reset);
    rise = reduced ? 1 : _M.easeOut(run / _M.riseTime);
    dot = (1 - 2 * reset).abs();
    dotAtStart = reset >= .5;
    flag =
        (reduced ? _M.smooth(run / _M.inkFade) : _M.pop(run - _M.flagAt)) *
        (1 - reset);
    zoom = reduced ? 1 : 1 + _M.zoom * progress * (1 - reset);
  }

  /// 0...1 for a difficulty bar: all lit at rest, lighting one by one along the walk.
  double barLight(int bar) =>
      running ? _M.clamp01((progress - _M.barAt[bar]) / _M.barFade) : 1;
}
