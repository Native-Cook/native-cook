import 'dart:math' as math;

/// The film of Swift's `FarliDotSplash`: every value a pure function of loop time t (0...8 s).
abstract final class FarliDotMotion {
  static const loop = 8.0;

  /// The frame Reduce Motion holds: the travel feed fully open.
  static const reducedTime = 4.8;

  /// Dragging maps the finger's x across the screen to 0...[scrubSpan] seconds.
  static const scrubSpan = 7.3;

  /// The launch beat (dot leaves the floor); a scrub crossing it gives a light haptic.
  static const launch = 2.82;

  /// A drag starts scrubbing after this many points of travel.
  static const scrubSlop = 8.0;

  /// After a release the frame holds for [hold] s, then eases back to 0 over [settle] s.
  static const hold = 2.0, settle = .6;

  /// A tap plays the launch from 2.45 s up to this time and holds it.
  static const tapEnd = 4.1, tapStart = 2.45;

  static const center = 196.5, middle = 426.0;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double out(double x) {
    final u = 1 - clamp(x);
    return 1 - u * u * u;
  }

  static double mix(double a, double b, double u) => a + (b - a) * u;

  /// The time shown while the hand still owns the block, [elapsed] seconds after the release.
  static double released(double held, double elapsed, bool launched) {
    final h = launched ? math.min(tapEnd, tapStart + elapsed) : held;
    if (elapsed < hold) return h;
    return h * (1 - smooth((elapsed - hold) / settle));
  }

  static double returning(double t) => smooth((t - 6.95) / .35);

  static double markOpacity(double t) =>
      t < 6.95 ? 1 - smooth((t - .9) / .45) : returning(t);

  static double markScale(double t) =>
      t < 6.95 ? 1 - .55 * smooth((t - .9) / .45) : mix(.45, 1, returning(t));

  /// Letter i of FARLI at its [slot] x: (opacity, x, scale), or null when hidden.
  static (double, double, double)? glyph(double t, int i, double slot) {
    if (t <= .98 || t >= 2.45) return null;
    final enter = out((t - .98 - i * .035) / .38);
    final exit = smooth((t - 1.95 - i * .025) / .39);
    final x = mix(center, slot, enter) * (1 - exit) + center * exit;
    return (enter * (1 - exit), x, mix(.65, 1, enter) * (1 - .82 * exit));
  }

  /// The paper dot: (y, radius, vertical stretch), or null when it is not drawn.
  static (double, double, double)? dot(double t) {
    var y = middle, radius = 5.0, stretch = 1.0;
    if (t >= 2.45 && t < 2.82) {
      final u = clamp((t - 2.45) / .37);
      y = mix(middle, 586, u * u);
      stretch = 1 + .7 * math.sin(math.pi * u) - .28 * math.pow(u, 8);
    } else if (t >= 2.82 && t < 3.38) {
      final u = out((t - 2.82) / .56);
      y = mix(586, 92, u);
      radius = mix(5, 11, u);
      final l = clamp((t - 2.82) / .56);
      stretch = .72 + .28 * smooth(l) + .6 * math.sin(math.pi * l);
    } else if (t >= 6.5) {
      final u = smooth((t - 6.5) / .45);
      y = mix(92, middle, u);
      radius = mix(11, 5, u) * (1 - returning(t));
    }
    if (!(t >= 2.25 && t < 3.38 || t >= 6.5 && t < 7.3)) return null;
    radius *= smooth((t - 2.25) / .2);
    return (y, radius, stretch);
  }

  /// The aperture's radius around (196.5, 92), or null outside 3.38...6.5 s.
  static double? aperture(double t) {
    if (t < 3.38 || t >= 6.5) return null;
    final open = out((t - 3.38) / .67) * (1 - smooth((t - 5.7) / .8));
    return mix(11, 950, open);
  }

  static double hintOpacity(double t) =>
      t < 1.2 ? 1 - smooth((t - .9) / .3) : smooth((t - 7.25) / .3);
}
