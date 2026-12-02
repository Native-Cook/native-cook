import 'dart:math' as math;

/// Swift's `ClayPromptMotion`, `ClayPromptTheme` (copy, words, layout) and `ClayPromptSpring`.
///
/// loop = 11 s
///   0.4 – 3.0   "a cat on a sofa under the moon" is typed (0.085 s a character); each thing word
///               ("cat", "sofa", "moon") pops a clay token above the composer, with a trail of dust.
///   3.1 – 3.6   a finger presses Generate.
///   3.42 – 5.82 the tokens lift into the card, melt into one blob, and burst open as a night room
///               with the cat on the sofa under the moon.
///   7.0 – 8.1   a finger drags the picture down (it starts to melt back) and lets go: it springs back.
///   9.8 – 10.5  everything wipes away; 10.5 – 10.95 the picture folds back to nothing.
abstract final class ClayPromptMotion {
  static const loop = 11.0;
  static const char = .085;
  static const wordEnds = [5, 14, 30];
  static const prompt = 'a cat on a sofa under the moon';

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double smooth(double a, double b, double x) {
    final u = seg(x, a, b);
    return u * u * (3 - 2 * u);
  }

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double springStep(double x) => x <= 0
      ? 0
      : 1 - math.exp(-6 * x) * (math.cos(10 * x) + .6 * math.sin(10 * x));
  static double backOut(double x) {
    final u = x - 1;
    return 1 + 2.45 * u * u * u + 1.45 * u * u;
  }

  /// CSS `cubic-bezier(0.23, 0.32, …)` solved for x, then an ease-out cubic (Swift's `cssEaseOut`).
  static double cssEaseOut(double x) {
    var a = 0.0, b = 1.0;
    for (var i = 0; i < 20; i++) {
      final t = (a + b) / 2, u = 1 - t;
      final bx = 3 * u * u * t * .23 + 3 * u * t * t * .32 + t * t * t;
      if (bx < x) {
        a = t;
      } else {
        b = t;
      }
    }
    final t = (a + b) / 2;
    return 1 - math.pow(1 - t, 3).toDouble();
  }

  static ClayPromptLook look(double g) {
    final swell = 1 + .1 * math.sin(math.pi * seg(g, .4, .52));
    return ClayPromptLook(
      lift: easeInOut(seg(g, 0, .42)),
      spread: g <= .5 ? 0 : backOut(seg(g, .5, .86)),
      k: 2 + 30 * smooth(.12, .4, g) * (1 - smooth(.52, .8, g)),
      pull: smooth(.22, .46, g) * (1 - smooth(.5, .64, g)),
      blobR: 62 * smooth(.25, .46, g) * (1 - smooth(.5, .6, g)) * swell,
      reveal: easeOut(seg(g, .5, .8)),
      night: smooth(.55, .9, g),
    );
  }

  /// A token's place: from its slot above the composer, up into the blob, then out to its spot in the room.
  static (double x, double y, double size, double squash) poseAt(
    double g,
    double sx,
    double sy,
    double ss,
    double x,
    double y,
    double size,
    double cx,
    double cy,
  ) {
    final l = look(g);
    if (g <= .5) {
      final a = l.lift;
      return (
        sx + (cx - sx) * a,
        sy + (cy - sy) * a - 70 * math.sin(math.pi * a),
        ss + (40 - ss) * a,
        -.12 * math.sin(math.pi * a) * (1 - a),
      );
    }
    final b = l.spread;
    return (
      cx + (x - cx) * b,
      cy + (y - cy) * b,
      40 + (size - 40) * b,
      .08 * math.sin(math.pi * math.min(1, b)) * (1 - seg(g, .75, 1)),
    );
  }

  /// Where a thing sits in the finished room (x, y, size).
  static (double, double, double) composed(
    int kind,
    bool sofa,
    double x,
    double y,
    double w,
    double h,
  ) {
    if (kind == 1) return (x + .52 * w, y + .74 * h, .27 * w);
    if (kind == 0)
      return sofa
          ? (x + .42 * w, y + .6 * h, .14 * w)
          : (x + .46 * w, y + .72 * h, .16 * w);
    if (kind == 2) return (x + .72 * w, y + .25 * h, .125 * w);
    return (x + .14 * w, y + .74 * h, .115 * w);
  }

  static double slotX(int i, double n, double w, [double gap = 88]) =>
      w / 2 + (i - (n - 1) / 2) * gap;

  static double popTime(int i) => .4 + wordEnds[i] * char + .12;

  static void frameAt(double t, ClayPromptFrame f) {
    f.chars = math.max(0, math.min(30, ((t - .4) / char).floor() + 1));
    for (var i = 0; i < 3; i++) {
      f.pops[i] = springStep((t - popTime(i)) / .6);
    }
    f.pops[3] = 0;
    final pull = .42 * easeInOut(seg(t, 7.2, 7.9));
    final release = t > 7.9 ? springStep((t - 7.9) / .7) : 0.0;
    f.g =
        (seg(t, 3.42, 5.82) - pull * (1 - release)) *
        (1 - smooth(10.5, 10.95, t));
    f.clear = easeInOut(seg(t, 9.8, 10.5));
    f.press = easeOut(seg(t, 3.3, 3.38)) * (1 - easeOut(seg(t, 3.42, 3.6)));
    if (t < 3.8) {
      f.fingerAt = 0;
      f.finger = easeOut(seg(t, 3.12, 3.3)) * (1 - easeOut(seg(t, 3.44, 3.62)));
    } else {
      f.fingerAt = 1;
      f.finger = easeOut(seg(t, 7.02, 7.2)) * (1 - easeOut(seg(t, 7.9, 8.08)));
    }
    f.dragY = 130 * easeInOut(seg(t, 7.2, 7.9));
  }

  // Theme: words that become things (0 cat, 1 sofa, 2 moon, 3 plant).
  static const words = [
    ['cat', 'cats', 'kitten', 'kitty'],
    ['sofa', 'couch', 'sofas'],
    ['moon', 'crescent'],
    ['plant', 'plants', 'cactus', 'fern'],
  ];

  static int? kind(String word) {
    final w = String.fromCharCodes(
      word.toLowerCase().runes.where((r) => r >= 0x61 && r <= 0x7A),
    );
    for (var k = 0; k < words.length; k++) {
      if (words[k].contains(w)) return k;
    }
    return null;
  }

  static List<int> kinds(String text) {
    final out = <int>[];
    for (final w in text.split(RegExp(r'\s+'))) {
      if (w.isEmpty) continue;
      final k = kind(w);
      if (k != null && !out.contains(k) && out.length < 4) out.add(k);
    }
    return out;
  }
}

class ClayPromptLook {
  const ClayPromptLook({
    required this.lift,
    required this.spread,
    required this.k,
    required this.pull,
    required this.blobR,
    required this.reveal,
    required this.night,
  });
  final double lift, spread, k, pull, blobR, reveal, night;
}

/// One frame of the scene (Swift's `ClayPromptMotion.Frame`), filled in place.
class ClayPromptFrame {
  int chars = 0;
  final pops = [0.0, 0.0, 0.0, 0.0];
  double g = 0, clear = 0, press = 0, finger = 0, fingerAt = 0, dragY = 0;

  void copyFrom(ClayPromptFrame o) {
    chars = o.chars;
    for (var i = 0; i < 4; i++) {
      pops[i] = o.pops[i];
    }
    g = o.g;
    clear = o.clear;
    press = o.press;
    finger = o.finger;
    fingerAt = o.fingerAt;
    dragY = o.dragY;
  }
}

/// Swift's `ClayPromptTheme.Layout`.
class ClayPromptLayout {
  ClayPromptLayout(this.w, this.h, double top, double bottom)
    : barTop = top + 8,
      composerTop = h - bottom - 12 - 120 {
    tokenY = composerTop - 56;
    cardY = barTop + 56;
    cardW = w - 32;
    cardH = math.min(cardW * 1.18, tokenY - 60 - cardY);
    captionTop = cardY + cardH + 16;
  }
  final double w, h, barTop, composerTop;
  late final double tokenY, cardY, cardW, cardH, captionTop;
  double get cx => w / 2;
  double get cy => cardY + cardH * .52;

  bool same(ClayPromptLayout? o) =>
      o != null &&
      o.w == w &&
      o.h == h &&
      o.barTop == barTop &&
      o.composerTop == composerTop;
}

/// Reanimated 4's duration spring (mass 4, energy threshold 6e-9, perceptual factor 1.5), evaluated in
/// closed form (Swift's `ClayPromptSpring`). `sample(t).$1` is the displacement from the target.
class ClayPromptSpring {
  ClayPromptSpring({
    required double duration,
    required this.damping,
    this.displacement = -1,
    this.velocity = 0,
  }) {
    var lo = 2.220446049250313e-16, hi = 8000.0;
    final time = duration * 1.5;
    const mass = 4.0, threshold = 6e-9;
    for (var i = 0; i < 100; i++) {
      final k = (lo + hi) / 2,
          w = math.sqrt(k / mass) * damping,
          e = math.exp(-w * time);
      final x = (displacement + (velocity + displacement * w) * time) * e;
      final v = -w * x + (velocity + displacement * w) * e;
      final initial =
          .5 * k * displacement * displacement +
          .5 * mass * velocity * velocity;
      final fraction =
          (.5 * k * x * x + .5 * mass * v * v) / math.max(initial, 4.9e-324);
      if ((fraction - threshold).abs() < threshold * 1e-3) {
        lo = k;
        hi = k;
        break;
      }
      if (fraction > threshold) {
        lo = k;
      } else {
        hi = k;
      }
    }
    omega = math.sqrt((lo + hi) / 2 / mass);
  }

  final double damping, displacement, velocity;
  late final double omega;

  (double, double) sample(double t) {
    if (t <= 0) return (displacement, velocity);
    double x, v;
    if (damping < 1) {
      final wd = omega * math.sqrt(1 - damping * damping),
          e = math.exp(-damping * omega * t);
      final s = math.sin(wd * t), c = math.cos(wd * t);
      x =
          e *
          (s * ((velocity + damping * omega * displacement) / wd) +
              displacement * c);
      v =
          -damping * omega * x +
          e *
              (c * (velocity + damping * omega * displacement) -
                  wd * displacement * s);
    } else {
      final e = math.exp(-omega * t);
      x = e * (displacement + (velocity + omega * displacement) * t);
      v = -omega * x + e * (velocity + omega * displacement);
    }
    final energy = omega * omega * x * x + v * v;
    final initial =
        omega * omega * displacement * displacement + velocity * velocity;
    return energy <= initial * 6e-9 ? (0, 0) : (x, v);
  }

  static final pop = ClayPromptSpring(duration: .52, damping: .5);
  static final move = ClayPromptSpring(duration: .42, damping: .8);
}
