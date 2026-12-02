import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Every number of the Swift version (`MoodCardShuffleMetrics`), in points and seconds.
abstract final class MoodCardShuffleMetrics {
  static const count = 4;

  // The backdrop is the photo blurred once into a small `backdropW` × `backdropH` px image.
  static const backdropW = 120;
  static const backdropH = 260;
  static const backdropBlur = 9.0;
  static const backdropSaturation = .72;
  static const backdropFade = .52;
  static const imageFade = .35;

  static const cardShare = .68;
  static const cardMax = 300.0;
  static const cardAspect = .84;
  static const cardRadius = 26.0;
  static const perspective = 900.0;

  // The drum: a card's place is its signed distance s from the front (−2 … 2).
  static const peekX = .25;
  static const depthScale = .3;
  static const depthDrop = 18.0;
  static const peekTurn = 16.0;
  static const peekTilt = 1.6;
  static const depthDim = .62;
  static const swingX = .36;
  static const swingTurn = 26.0;
  static const swingLift = 14.0;
  static const swingDip = .08;
  static const headingEase = .12;
  static const ghostBand = .3;
  static const textFade = 3.0;
  static const regionTracking = .7;
  static const shadowBlur = 16.0;
  static const shadowDrop = 16.0;
  static const shadowAlpha = .34;

  // Reshuffling to a new mood.
  static const shuffleTime = 1.15;
  static const reducedShuffleTime = .6;
  static const gatherX = [0.0, .12, -.12, .06];
  static const gatherY = [0.0, -10.0, -20.0, -30.0];
  static const gatherScale = [.9, .87, .84, .81];
  static const gatherTilt = [0.0, 7.0, -7.0, 3.5];
  static const settleTime = .2;

  // Gestures.
  static const dragSpan = .72;
  static const throwTime = .18;
  static const rubber = .2;
  static const deckMass = 1.0;
  static const deckStiffness = 90.0;
  static const deckDamping = 17.0;
  static const panSlop = 12.0;
  static const panFail = 16.0;
  static const tapMaxDuration = .32;
  static const advanceTime = 1.15;
  static const reducedAdvanceTime = .32;
  static const advanceEase = Cubic(.5, 0, .25, 1);
  static const bookmarkPop = 1.28;
  static const pillDuration = .42;
  static const pillDampingRatio = .82;
  // SwiftUI's `.easeInOut(duration: 0.3)` scroll of the chip row.
  static const chipScrollTime = .3;
  static const chipScrollEase = Cubic(.42, 0, .58, 1);

  // autoPlay: two cards, a reshuffle to Nature, a card, a reshuffle to Wild, two cards, back to
  // Quiet and a rest. One period ends looking exactly as it started.
  static const loop = 14.0;
  static const cueAt = [1.0, 2.4, 3.8, 5.6, 7.0, 8.8, 10.2, 11.6];
  // −1: turn one card on; otherwise the mood to reshuffle to.
  static const cueMood = [-1, -1, 1, -1, 3, -1, -1, 0];
  static const userHold = 4.0;

  /// The front card's size for a screen [width] pt wide (whole points, like the RN layout).
  static (double, double) cardSize(double width) {
    if (!width.isFinite || width <= 0) return (0, 0);
    final w = math.min(cardMax, MoodCardShuffleMath.jsRound(width * cardShare));
    return (w, MoodCardShuffleMath.jsRound(w * cardAspect));
  }
}

typedef _M = MoodCardShuffleMetrics;

/// Where and how a card is drawn (filled in place, one per card, no allocation per frame).
class MoodCardShufflePose {
  double x = 0,
      y = 0,
      scale = 1,
      turn = 0,
      tilt = 0,
      dim = 0,
      text = 0,
      alpha = 1,
      key = 0;
}

/// The deck's geometry (`MoodCardShuffleMath`).
abstract final class MoodCardShuffleMath {
  static double clamp01(double x) =>
      x.isNaN ? 0 : (x < 0 ? 0 : (x > 1 ? 1 : x));

  static double smooth(double x) {
    final t = clamp01(x);
    return t * t * (3 - 2 * t);
  }

  /// JavaScript's Math.round: halves go up.
  static double jsRound(double x) => (x + .5).floorToDouble();

  /// A whole number of cards wrapped into 0 ..< count.
  static int wrap(double k) {
    if (!k.isFinite) return 0;
    const n = _M.count * 1.0;
    final r = k.remainder(n);
    return (r < 0 ? r + n : r).toInt() % _M.count;
  }

  static double inOutQuad(double t) =>
      t < .5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t);

  /// Linear interpolation through [values] at whole steps of [x], wrapping at the end.
  static double around(List<double> values, double x) {
    final n = values.length;
    if (n == 0 || !x.isFinite) return 0;
    final nn = n.toDouble();
    final at = (x.remainder(nn) + nn).remainder(nn);
    final i = math.min(n - 1, math.max(0, at.floor()));
    final f = at - i;
    return values[i] + (values[(i + 1) % n] - values[i]) * f;
  }

  /// A card's signed distance from the front, in (−2, 2].
  static double signedOf(int index, double progress) {
    const n = _M.count * 1.0;
    var s = (index - progress).remainder(n);
    if (s <= -2) s += n;
    if (s > 2) s -= n;
    return s;
  }

  /// 0 at rest, 1 for the riffled pile in the middle of a reshuffle.
  static double gatherOf(double shuffle) =>
      smooth(shuffle / .36) * (1 - smooth((shuffle - .64) / .36));

  /// Extra turn of the whole pile during a reshuffle: edge-on from 44% to 56%.
  static double shuffleTurnOf(double shuffle) =>
      90 * smooth((shuffle - .2) / .24) * (1 - smooth((shuffle - .56) / .24));

  /// Where card [index] is drawn, written into [out].
  static void poseOf(
    MoodCardShufflePose out,
    int index, {
    required double progress,
    required double heading,
    required double shuffle,
    required bool reduced,
    required double cardW,
  }) {
    final s = signedOf(index, progress);
    final a = s.abs();
    final side = s < 0 ? -1.0 : 1.0;
    final angle = s * math.pi / 2;
    final depth = (1 - math.cos(angle)) / 2;
    // Only the card going out on the side the deck turns towards swings (heading +1: to the left).
    final leaving = clamp01((1 - side * heading) / 2);
    final swing = !reduced && a < 1 ? math.sin(math.pi * a) * leaving : 0.0;
    var x =
        math.sin(angle) * _M.peekX * cardW + side * _M.swingX * cardW * swing;
    var y = _M.depthDrop * depth - _M.swingLift * swing;
    var scale = (1 - _M.depthScale * depth) * (1 - _M.swingDip * swing);
    var turn = math.sin(angle) * _M.peekTurn + side * _M.swingTurn * swing;
    var tilt = math.sin(angle) * _M.peekTilt;
    var alpha = 1.0;
    var key = -a;
    final g = reduced ? 0.0 : gatherOf(shuffle);
    if (g > 0) {
      // The pile, by each card's rank from the front: 0 front, 1 right, 2 back, 3 left.
      final d = s < 0 ? s + _M.count : s;
      x += (around(_M.gatherX, d) * cardW - x) * g;
      y += (around(_M.gatherY, d) - y) * g;
      scale += (around(_M.gatherScale, d) - scale) * g;
      tilt += (around(_M.gatherTilt, d) - tilt) * g;
      turn -= turn * g;
      key += (-d - key) * g;
    }
    turn += reduced ? 0 : shuffleTurnOf(shuffle);
    // Reduced motion: the deck dips out and back in while a reshuffle changes its faces.
    if (reduced && shuffle > 0)
      alpha = 1 - math.sin(math.pi * clamp01(shuffle));
    out
      ..x = x
      ..y = y
      ..scale = scale
      ..turn = turn
      ..tilt = tilt
      ..dim = _M.depthDim * depth + .1 * swing
      ..text = clamp01(1 - a * _M.textFade) * (1 - g)
      ..alpha = alpha
      ..key = key;
  }

  /// The card's perspective matrix as a Flutter column-major 4×4 (written into [out]): local
  /// coordinates centred on the card → stage points. Swift's 3×3 (row-major, column vectors)
  /// `[q0·a, −q0·b, tx; q1·a + b, −q1·b + a, ty; q2·a, −q2·b, 1]`.
  static void cardMatrix(
    List<double> out,
    MoodCardShufflePose p,
    double cx,
    double cy,
  ) {
    final t = p.turn * math.pi / 180;
    final r = p.tilt * math.pi / 180;
    final ct = math.cos(t), st = math.sin(t);
    final a = p.scale * math.cos(r), b = p.scale * math.sin(r);
    final tx = cx + p.x, ty = cy + p.y;
    final q0 = ct + tx * st / _M.perspective;
    final q1 = ty * st / _M.perspective;
    final q2 = st / _M.perspective;
    for (var i = 0; i < 16; i++) {
      out[i] = 0;
    }
    out[0] = q0 * a;
    out[4] = -q0 * b;
    out[12] = tx;
    out[1] = q1 * a + b;
    out[5] = -q1 * b + a;
    out[13] = ty;
    out[3] = q2 * a;
    out[7] = -q2 * b;
    out[15] = 1;
    out[10] = 1;
  }

  /// The bookmark's size [age] s after a tap: up to 1.28× over 0.11 s, then a damped wobble.
  static double pop(double age) {
    const extra = _M.bookmarkPop - 1;
    if (age < .11) return 1 + extra * smooth(age / .11);
    return 1 + extra * math.exp(-(age - .11) * 7) * math.cos((age - .11) * 18);
  }
}

/// Reanimated's `withSpring` arithmetic (`MoodCardShuffleSpring`).
abstract final class MoodCardShuffleSpring {
  static const energyThreshold = 6e-9;

  /// The stiffness Reanimated solves for a mass-1 spring of [duration] and damping ratio [zeta].
  static double stiffness(double duration, double zeta) {
    const x0 = 1.0, v = 0.0;
    final settling = duration * 1.5;
    double energy(double x, double v, double k) => .5 * k * x * x + .5 * v * v;
    double difference(double k) {
      final w = math.sqrt(k) * zeta;
      final e = math.exp(-w * settling);
      final xt = (x0 + (v + x0 * w) * settling) * e;
      final vt = (x0 + (v + x0 * w) * settling) * e * -w + (v + x0 * w) * e;
      return energy(xt, vt, k) / energy(x0, v, k) - energyThreshold;
    }

    var low = 2.220446049250313e-16;
    var high = 8e3;
    final rising = difference(high) >= difference(low);
    var k = (low + high) / 2;
    var left = 100;
    while (difference(k).abs() > energyThreshold * 1e-3 && left > 0) {
      left -= 1;
      if ((difference(k) < 0) == rising) {
        low = k;
      } else {
        high = k;
      }
      k = (low + high) / 2;
    }
    return k.isFinite && k > 0 ? k : 170;
  }

  static double? _x, _v;

  /// Moves a spring on by [t] s along its exact solution; read [x] and [v] afterwards.
  static void step(
    double x0,
    double v0,
    double k,
    double c,
    double m,
    double t,
  ) {
    final omega0 = math.sqrt(k / m);
    final zeta = c / (2 * math.sqrt(k * m));
    if (zeta < 1) {
      final omega1 = omega0 * math.sqrt(1 - zeta * zeta);
      final sin1 = math.sin(omega1 * t), cos1 = math.cos(omega1 * t);
      final envelope = math.exp(-zeta * omega0 * t);
      final frag =
          envelope * (sin1 * ((v0 + zeta * omega0 * x0) / omega1) + x0 * cos1);
      _v =
          -zeta * omega0 * frag +
          envelope * (cos1 * (v0 + zeta * omega0 * x0) - omega1 * x0 * sin1);
      _x = frag;
      return;
    }
    final envelope = math.exp(-omega0 * t);
    _x = envelope * (x0 + (v0 + omega0 * x0) * t);
    _v =
        envelope * -omega0 * (x0 + (v0 + omega0 * x0) * t) +
        envelope * (v0 + omega0 * x0);
  }

  static double get x => _x ?? 0;
  static double get v => _v ?? 0;
}
