import 'dart:math' as math;

typedef _M = GlassPiggySavingsMotion;

/// The 7 s loop of Glass Piggy Savings (GlassPiggySavingsMotion.swift): a coin tossed from the
/// $20 chip turns over the pig, drops into the slot and sinks; the pig squashes and wobbles while
/// the total counts up and a receipt slides in.
abstract final class GlassPiggySavingsMotion {
  static const loop = 7.0;
  static const chips = [1, 5, 20];
  static const scale = 340.0 / 900;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double k) {
    final x = clamp(k);
    return x * x * (3 - 2 * x);
  }

  static double easeOut(double k) {
    final x = 1 - clamp(k);
    return 1 - x * x * x;
  }

  static double easeIn(double k) => math.pow(clamp(k), 3).toDouble();
  static double easeInOut(double k) {
    final x = clamp(k);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  static double back(double k, [double c = 1.7]) {
    final x = clamp(k) - 1;
    return 1 + (c + 1) * x * x * x + c * x * x;
  }

  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  static double total(double t) =>
      t >= 6.6 ? 1236 : 1236 + 20 * easeInOut(seg(t, 2.52, 3.3));
}

/// The pig's squash and wobble springs, stepped at 240 Hz.
class GlassPiggySavingsPig {
  double sq = 0, sv = 0, wob = 0, wv = 0;
  void step(double dt) {
    final n = math.max(1, (dt / (1 / 240)).ceil());
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      sv += (-sq * 330 - sv * 9) * h;
      sq += sv * h;
      wv += (-wob * 260 - wv * 7) * h;
      wob += wv * h;
    }
  }

  void reset() => sq = sv = wob = wv = 0;
  double get energy => sq.abs() + sv.abs() + wob.abs() + wv.abs();
}

/// A coin held by a finger, dropped into the slot or flying back to its chip.
class GlassPiggySavingsHeld {
  bool on = false;
  double x = 0, y = 0, dropAt = -10, fromX = 0, fromY = 0, backAt = -10;
  int chip = 2;
}

class GlassPiggySavingsLayout {
  GlassPiggySavingsLayout(this.w, this.h, this.top, this.bottom);
  final double w, h, top, bottom;
  double get pigX => w / 2 - 170 + 6;
  double get pigY => top + 250;
  double get slotX => pigX + 378 * GlassPiggySavingsMotion.scale;
  double get slotY => pigY + 116 * GlassPiggySavingsMotion.scale;
  double get chipY => h - bottom - 92;
  double chipX(int i) => w / 2 + (i - 1) * 112;
  bool same(GlassPiggySavingsLayout o) =>
      o.w == w && o.h == h && o.top == top && o.bottom == bottom;
}

/// One frame's state (GlassPiggySavingsMotion.Frame).
class GlassPiggySavingsFrame {
  double t = 0, now = 0, bonusAt = -10;
  final pig = GlassPiggySavingsPig();
  final held = GlassPiggySavingsHeld();
  int bonus = 0, plus = 20;

  double get total => GlassPiggySavingsMotion.total(t) + bonus;
  double get dip =>
      math.sin(GlassPiggySavingsMotion.seg(t, 6.35, 6.85) * math.pi);

  double get floatK {
    final a = t >= 2.5 && t < 3.6
        ? GlassPiggySavingsMotion.seg(t, 2.5, 3.6)
        : -1.0;
    final fb = now - bonusAt;
    final b = fb >= 0 && fb < 1.1 ? fb / 1.1 : -1.0;
    return math.max(a, b);
  }

  /// The receipt's (alpha, y offset).
  (double, double) get receipt {
    final a = t >= 2.6 && t < 4.9 ? t - 2.5 - .1 : -1.0;
    final fb = now - bonusAt - .05;
    final b = fb >= 0 && fb < 2.3 ? fb : -1.0;
    final k = math.max(a, b);
    if (k < 0) return (0, 90);
    final out = GlassPiggySavingsMotion.easeIn((k - 1.9) / .4);
    return (
      1 - out,
      (1 - GlassPiggySavingsMotion.back(k / .35)) * 90 + out * 40,
    );
  }

  double dot(int i) {
    var s = 1.0;
    if (i == 2) {
      if (t >= .9 && t < 2.5) {
        s = 0;
      } else if (t >= 2.5) {
        s = GlassPiggySavingsMotion.back(
          GlassPiggySavingsMotion.seg(t, 2.75, 3.05),
        );
      }
    }
    if (held.chip == i) {
      if (held.on) {
        s = 0;
      } else {
        final since = now - math.max(held.dropAt + .23, held.backAt + .45);
        if (since > -.5 && since < .35) {
          s = since < 0
              ? 0
              : math.min(s, GlassPiggySavingsMotion.back(since / .3));
        }
      }
    }
    return math.max(0, s);
  }

  void reset() {
    t = now = 0;
    bonusAt = -10;
    pig.reset();
    held
      ..on = false
      ..x = held.y = 0
      ..dropAt = -10
      ..backAt = -10
      ..fromX = held.fromY = 0
      ..chip = 2;
    bonus = 0;
    plus = 20;
  }
}

/// Where the coin is drawn.
class GlassPiggySavingsCoin {
  double x = 0, y = 0, alpha = 0, flip = 1, radius = 30;
  bool clipped = false;

  void of(GlassPiggySavingsFrame f, GlassPiggySavingsLayout l) {
    final t = f.t, now = f.now, hd = f.held;
    x = y = alpha = 0;
    flip = 1;
    radius = 30;
    clipped = false;
    if (hd.on) {
      x = hd.x;
      y = hd.y;
      alpha = 1;
      flip = math.cos(now * 9);
    } else if (hd.dropAt > 0 && now - hd.dropAt < .3) {
      final k = _M.easeIn(_M.seg(now - hd.dropAt, 0, .23));
      x = _M.mix(hd.fromX, l.slotX, math.min(1, k * 1.6));
      y = _M.mix(hd.fromY, l.slotY + 30, k);
      radius = _M.mix(30, 23, k);
      alpha = 1;
      clipped = true;
    } else if (hd.backAt > 0 && now - hd.backAt < .45) {
      final k = _M.back(_M.seg(now - hd.backAt, 0, .45));
      x = _M.mix(hd.fromX, l.chipX(hd.chip), k);
      y = _M.mix(hd.fromY, l.chipY, k);
      alpha = 1 - _M.smooth(_M.seg(now - hd.backAt, .3, .45));
      flip = math.cos((now - hd.backAt) * 14);
    } else if (t >= .9 && t < 2.5) {
      final pop = _M.back(_M.seg(t, .9, 1.06)), k = _M.seg(t, 1, 1.8);
      final rise = _M.easeOut(_M.seg(k, 0, .62)),
          fall = _M.easeIn(_M.seg(k, .62, 1));
      x = _M.mix(l.chipX(2), l.slotX, _M.easeInOut(k));
      y = _M.mix(l.chipY - 18 * pop, l.slotY - 118, rise) + fall * 78;
      y +=
          _M.back(_M.seg(t, 1.8, 2), 1.2) * 34 +
          _M.easeIn(_M.seg(t, 2.32, 2.5)) * 44;
      radius = _M.mix(30, 23, math.min(1, k * 1.3));
      alpha = math.min(1, pop * 1.4);
      flip = t < 1.8 ? math.cos(k * math.pi * 6) : 1;
      clipped = t >= 1.8;
    }
  }
}
