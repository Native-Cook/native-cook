import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/*
 Dymo Label Input — the autoPlay script and the pose it produces. Every value is a pure function of
 the loop time t.

   0.0 – 1.2   rest: a blank stub of red tape out of the head, the wheel on A, an unlabelled jar.
   1.2 – 4.6   "OATS" is typed, 0.85 s a letter: the wheel spins to the letter (0.32 s, ease-in-out,
               a 1.5° click past it and back), the trigger is squeezed (0.16 s down, 0.2 s up), the
               letter whitens as it is pressed into the tape, and the tape advances one pitch (0.2 s).
   4.6 – 5.0   Return: the cutter snaps and the strip comes free.
   5.0 – 6.2   the strip flies onto the jar along an arc with a turn and a lift, and sticks with a
               squash (spring).
   6.2 – 7.4   hold.
   7.4 – 8.4   the jar slides off along the shelf and a fresh one slides in; new tape feeds out; the
               wheel spins back to A; the field clears.
   8.4 – 9.0   rest.
 */

/// An RGB triple in 0...1, as the Swift source writes colours.
typedef DymoRGB = (double, double, double);

Color dymoColor(DymoRGB c, [double a = 1]) => Color.from(
  alpha: a.clamp(0.0, 1.0),
  red: c.$1.clamp(0.0, 1.0),
  green: c.$2.clamp(0.0, 1.0),
  blue: c.$3.clamp(0.0, 1.0),
);

/// One frame's pose, filled in place (no allocation per frame).
class DymoLabelInputPose {
  /// Wheel rotation (deg): slot j is under the head when wheel = -j * step.
  double wheel = 0;
  double trigger = 0;

  /// Letters on the tape in the machine (the first [count] of [tape]), how white each is (0..1),
  /// how far each pops (0..1).
  String tape = '';
  int count = 0;
  final whiten = Float64List(DymoLabelInputMotion.maxLetters);
  final pop = Float64List(DymoLabelInputMotion.maxLetters);

  /// Tape advance in pitches, and blank tape beyond the first letter (pt).
  double advance = 0;
  double lead = 18;

  /// The cut strip: its letters, flight 0 (at the head) → 1 (on the jar), squash, cutter lever.
  String strip = '';
  double fly = 0;
  double squash = 0;
  double cutter = 0;

  /// The jar swap 0 → 1 (the labelled jar leaves, a fresh one arrives).
  double slide = 0;
  DymoRGB tapeRGB = DymoLabelInputMotion.tapes[0];
  DymoRGB stripRGB = DymoLabelInputMotion.tapes[0];
}

abstract final class DymoLabelInputMotion {
  static const loop = 9.0;
  static const word = 'OATS';
  static const maxLetters = 12;

  /// The wheel's characters, clockwise.
  static const wheelChars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-&. ';
  static final step = 360 / wheelChars.length;
  static const _letterFrom = 1.2;
  static const _letterEvery = .85;

  static const tapeNames = ['Red', 'Black', 'Blue', 'Green', 'Yellow'];
  static const List<DymoRGB> tapes = [
    (.76, .19, .23),
    (.17, .17, .19),
    (.18, .37, .65),
    (.18, .48, .35),
    (.9, .71, .21),
  ];

  static double seg(double t, double a, double b) =>
      math.min(1, math.max(0, (t - a) / (b - a)));
  static double easeInOut(double u) =>
      u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
  static double easeOut(double u) => 1 - math.pow(1 - u, 3).toDouble();

  /// Spin with a detent click: ease-in-out to the target, then a small damped overshoot.
  static double click(double u) {
    if (u <= 0) return 0;
    final base = easeInOut(math.min(1, u / .75));
    final after = math.max(0.0, (u - .75) / .25);
    return base + (u > .75 ? .06 * math.sin(after * math.pi) * (1 - after) : 0);
  }

  /// Squash on landing: 0 → 1 → settles back to 0 with a spring.
  static double squash(double u) {
    if (u <= 0 || u >= 1) return 0;
    return math.exp(-5 * u) * math.sin(u * math.pi * 2.5);
  }

  /// The shortest signed turn (deg) from slot a to slot b.
  static double slotTurn(int a, int b) {
    var d = (b - a) * step;
    while (d > 180) {
      d -= 360;
    }
    while (d < -180) {
      d += 360;
    }
    return d;
  }

  static int slotOf(String ch) {
    final i = wheelChars.indexOf(ch.toUpperCase());
    return i < 0 ? wheelChars.length - 1 : i;
  }

  static DymoRGB mix(DymoRGB a, DymoRGB b, double t) => (
    a.$1 + (b.$1 - a.$1) * t,
    a.$2 + (b.$2 - a.$2) * t,
    a.$3 + (b.$3 - a.$3) * t,
  );

  /// The loop's pose at t, written into [p].
  static DymoLabelInputPose loopPose(double t, DymoLabelInputPose p) {
    const n = word.length;
    // Wheel: A → O → A → T → S, each spin in the first 0.32 s of its letter's slot; home to A at 7.4.
    var wheel = 0.0;
    var from = 0;
    for (var i = 0; i < n; i++) {
      final to = slotOf(word[i]);
      final a = _letterFrom + i * _letterEvery;
      wheel += slotTurn(from, to) * click(seg(t, a, a + .32));
      from = to;
    }
    wheel += slotTurn(from, 0) * click(seg(t, 7.4, 7.95));
    wheel = -wheel;

    var trigger = 0.0;
    var advance = 0.0;
    var pressed = 0;
    for (var i = 0; i < n; i++) {
      final a = _letterFrom + i * _letterEvery + .36;
      trigger = math.max(
        trigger,
        easeOut(seg(t, a, a + .16)) * (1 - easeInOut(seg(t, a + .16, a + .36))),
      );
      if (t >= a + .08) pressed = i + 1;
      p.whiten[i] = easeOut(seg(t, a + .08, a + .2));
      p.pop[i] = math.sin(math.pi * seg(t, a + .1, a + .34));
      advance += easeInOut(seg(t, a + .3, a + .5));
    }
    final cut = t >= 4.7;
    final slide = easeInOut(seg(t, 7.4, 8.4));
    // After the cut, the stub left in the machine is short; new tape feeds out with the jar swap.
    final feed = easeInOut(seg(t, 7.5, 8.3));
    return p
      ..wheel = wheel
      ..trigger = trigger
      ..tape = word
      ..count = cut ? 0 : pressed
      ..advance = cut ? 0 : advance
      ..lead = cut ? 4 + 14 * feed : 18
      ..strip = cut && slide < 1 ? word : ''
      ..fly = easeInOut(seg(t, 5.0, 6.0))
      ..squash = squash(seg(t, 5.95, 6.45))
      ..cutter = easeOut(seg(t, 4.6, 4.7)) * (1 - easeInOut(seg(t, 4.7, 4.9)))
      ..slide = slide
      ..tapeRGB = tapes[0]
      ..stripRGB = tapes[0];
  }

  /// How many letters of the word the field shows over the loop.
  static int loopText(double t) {
    if (t >= 7.4) return 0;
    var n = 0;
    for (var i = 0; i < word.length; i++) {
      if (t >= _letterFrom + i * _letterEvery + .44) n = i + 1;
    }
    return n;
  }

  /// The wheel angle (deg) nearest `from` that puts `slot` under the head.
  static double angleFor(int slot, double from) {
    final base = -slot * step;
    final k = ((from - base) / 360).roundToDouble();
    return base + k * 360;
  }

  static int slotAt(double angle) {
    final n = wheelChars.length;
    final r = (-angle / step).round();
    return ((r % n) + n) % n;
  }

  /// cubic-bezier(0.65, 0, 0.35, 1), the wheel's spin.
  static double spinEase(double u) {
    const x1 = .65, y1 = 0.0, x2 = .35, y2 = 1.0;
    if (u <= 0) return 0;
    if (u >= 1) return 1;
    double bx(double s) =>
        3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s;
    double by(double s) =>
        3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s;
    var lo = 0.0, hi = 1.0, s = u;
    for (var i = 0; i < 24; i++) {
      s = (lo + hi) / 2;
      if (bx(s) < u) {
        lo = s;
      } else {
        hi = s;
      }
    }
    return by(s);
  }
}

typedef _M = DymoLabelInputMotion;

/// The user's tape: what is on it, when each letter was struck, the cut strip.
class DymoLabelInputUserTape {
  String text = '';
  List<double> e = [];
  int colour = 0;
  int colourFrom = 0;
  double colourAt = -100;
  String strip = '';
  int stripColour = 0;
  double cutAt = -100;

  DymoLabelInputPose pose(
    double now,
    double wheel,
    bool reduced,
    DymoLabelInputPose p,
  ) {
    var trigger = 0.0;
    var advance = 0.0;
    for (var i = 0; i < e.length; i++) {
      final at = e[i];
      trigger = math.max(
        trigger,
        _M.easeOut(_M.seg(now, at - .08, at)) *
            (1 - _M.easeInOut(_M.seg(now, at, at + .2))),
      );
      p.whiten[i] = reduced ? 1 : _M.easeOut(_M.seg(now, at, at + .12));
      p.pop[i] = reduced
          ? 0
          : math.sin(math.pi * _M.seg(now, at + .02, at + .26));
      advance += reduced ? 1 : _M.easeInOut(_M.seg(now, at + .22, at + .42));
    }
    final c = cutAt;
    final live = c > 0 && now < c + 3.6;
    return p
      ..wheel = wheel
      ..trigger = trigger
      ..tape = text
      ..count = text.length
      ..advance = advance
      ..lead = text.isNotEmpty || c < 0
          ? 18
          : 4 + 14 * _M.easeInOut(_M.seg(now, c + .6, c + 1.3))
      ..strip = live ? strip : ''
      ..fly = reduced ? 1 : _M.easeInOut(_M.seg(now, c + .25, c + 1.25))
      ..squash = reduced ? 0 : _M.squash(_M.seg(now, c + 1.2, c + 1.7))
      ..cutter =
          _M.easeOut(_M.seg(now, c, c + .1)) *
          (1 - _M.easeInOut(_M.seg(now, c + .1, c + .3)))
      ..slide = live ? _M.easeInOut(_M.seg(now, c + 2.6, c + 3.6)) : 0
      ..tapeRGB = _M.mix(
        _M.tapes[colourFrom],
        _M.tapes[colour],
        _M.seg(now, colourAt, colourAt + .25),
      )
      ..stripRGB = _M.tapes[stripColour];
  }
}
