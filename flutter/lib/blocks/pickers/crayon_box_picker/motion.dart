import 'dart:math' as math;
import 'dart:ui';

/*
 Crayon Box Picker — the autoPlay script. Every value is a pure function of the loop time t.

   0.0 – 1.2   rest: twelve crayons standing in their box, Sky is the colour, its swatch on the paper.
   1.2 – 2.4   Tangerine is pulled up against the box's friction (ease-out, 0.7 s), wobbles as it
               comes free, its neighbours lean into the gap.
   2.4 – 2.75  it swings down onto the paper (arc, turning to a writing angle, a little lift).
   2.75 – 3.75 it scribbles a swatch: back and forth in wax, rows working down; the Sky swatch fades.
   3.75        Tangerine becomes the colour (the name rolls).
   3.8 – 4.6   it goes home: back up along the arc, then slides down into its slot (spring settle).
   4.8 – 8.0   the same for Sky.
   8.0 – 9.0   rest.
 */

class CbpCrayon {
  const CbpCrayon(this.name, this.r, this.g, this.b);
  final String name;
  final double r, g, b;
  Color get color => Color.from(alpha: 1, red: r, green: g, blue: b);
}

/// One pick, as times: pull from, pull to, fly to paper end, scribble end, fly home end, settle end.
class CbpPick {
  const CbpPick(this.crayon, this.times);
  final int crayon;
  final List<double> times;
}

/// Where a pick is: phase 0 = in its slot, 1 = pulling (amount = pull 0..1), 2 = flying to the
/// paper, 3 = scribbling, 4 = flying home, 5 = settling into the slot (amount 1 → 0 pull).
class CbpPhase {
  const CbpPhase(this.phase, this.amount, this.wobble);
  final int phase;
  final double amount;
  final double wobble;
  static const rest = CbpPhase(0, 0, 0);
}

/// Swatches on the paper: old colour, old alpha, new colour, new progress 0..1.
typedef CbpSwatch = (int, double, int, double);

/// The chosen colour's name: from, to, roll 0..1.
typedef CbpColour = (int, int, double);

abstract final class CbpMotion {
  static const loop = 9.0;

  static const crayons = [
    CbpCrayon('Cherry', .82, .23, .26),
    CbpCrayon('Tangerine', .94, .48, .16),
    CbpCrayon('Lemon', .95, .77, .19),
    CbpCrayon('Lime', .53, .72, .23),
    CbpCrayon('Moss', .31, .48, .23),
    CbpCrayon('Ocean', .12, .44, .62),
    CbpCrayon('Sky', .36, .7, .9),
    CbpCrayon('Grape', .48, .31, .69),
    CbpCrayon('Bubblegum', .94, .55, .71),
    CbpCrayon('Coral', .95, .53, .43),
    CbpCrayon('Cocoa', .48, .29, .17),
    CbpCrayon('Midnight', .17, .2, .31),
  ];
  static const tangerine = 1;
  static const sky = 6;
  static const restColour = sky;

  static const loopPicks = [
    CbpPick(tangerine, [1.2, 2.4, 2.75, 3.75, 4.25, 4.6]),
    CbpPick(sky, [4.8, 5.8, 6.15, 7.0, 7.45, 8.0]),
  ];

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));
  static double easeInOut(double u) =>
      u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
  static double easeOut(double u) => 1 - math.pow(1 - u, 3).toDouble();

  /// A settle with one soft overshoot (spring-like), 0 → 1.
  static double settle(double u) {
    if (u <= 0) return 0;
    if (u >= 1) return 1;
    return 1 - math.exp(-6 * u) * math.cos(u * 8);
  }

  static CbpPhase pickPhase(List<double> T, double t) {
    if (t < T[0] || t >= T[5]) return CbpPhase.rest;
    if (t < T[1]) {
      // Friction: quick at first, then it drags; free after 60 % of the window, where it wobbles.
      final u = seg(t, T[0], T[0] + (T[1] - T[0]) * .6);
      final free = seg(t, T[0] + (T[1] - T[0]) * .6, T[1]);
      final pull = easeOut(u) * .97 + .03 * math.sin(u * 12) * (1 - u);
      return CbpPhase(
        1,
        pull,
        math.sin(free * math.pi * 3) * (1 - free) * (u >= 1 ? 1 : 0),
      );
    }
    if (t < T[2]) return CbpPhase(2, easeInOut(seg(t, T[1], T[2])), 0);
    if (t < T[3]) return CbpPhase(3, seg(t, T[2], T[3]), 0);
    if (t < T[4]) return CbpPhase(4, easeInOut(seg(t, T[3], T[4])), 0);
    return CbpPhase(5, 1 - settle(seg(t, T[4], T[5])), 0);
  }

  static CbpSwatch loopSwatch(double t) {
    final a = seg(t, 2.75, 3.75);
    final b = seg(t, 6.15, 7.0);
    if (t < 2.75) return (sky, 1, sky, 1);
    if (t < 3.75) return (sky, 1 - a, tangerine, a);
    if (t < 6.15) return (tangerine, 1, tangerine, 1);
    if (t < 7.0) return (tangerine, 1 - b, sky, b);
    return (sky, 1, sky, 1);
  }

  static CbpColour loopColour(double t) {
    if (t < 3.75) return (tangerine, sky, 1);
    if (t < 7.0) return (sky, tangerine, easeInOut(seg(t, 3.75, 4.1)));
    return (tangerine, sky, easeInOut(seg(t, 7.0, 7.35)));
  }

  /// Which pick is under way at t and its phase.
  static (int, CbpPhase) loopPick(double t) {
    for (final p in loopPicks) {
      final ph = pickPhase(p.times, t);
      if (ph.phase != 0) return (p.crayon, ph);
    }
    return (-1, CbpPhase.rest);
  }
}
