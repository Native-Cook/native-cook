import 'dart:math' as math;

/// The scripted moments of the card: freeze (with its centre), melt, shred, reissue, fly out.
class FrostCardEvents {
  FrostCardEvents({
    this.freeze = -99,
    this.cx = 46,
    this.cy = 186,
    this.melt = -99,
    this.shred = -99,
    this.reissue = -99,
    this.out = -99,
  });
  double freeze, cx, cy, melt, shred, reissue, out;
}

class FrostCardFrame {
  double frost = 0, melt = 0, drips = -1, cx = 46, cy = 186;
  double frozenLabel = 0, spin = 0, shred = -1, card = 1, drop = 1;
  double shine = -1, out = 0;
  final press = [0.0, 0.0, 0.0];
}

class FrostCardDriver {
  double t = 0;
  int mode = 0;
  double last = -10, amb = 0;
  FrostCardEvents ev = FrostCardEvents();
  bool frozen = false;
  double busy = -1;
  final press = [0.0, 0.0, 0.0];
  final pressAim = [0.0, 0.0, 0.0];
  double tiltX = 0, tiltY = 0, aimX = 0, aimY = 0;
}

/// FrostCardControlsMotion.swift: the 9 s script and the live driver a finger takes over.
abstract final class FrostCardControlsMotion {
  static const loop = 9.0;
  static const resume = 2.0;
  static const grow = 1.25;
  static const meltTime = 1.15;
  static const dripsTime = 1.3;
  static const shredTime = 1.15;
  static const reissueTime = .9;
  static const autoFreeze = 1.12,
      autoMelt = 3.72,
      autoShred = 5.45,
      autoReissue = 6.75;
  static final auto = FrostCardEvents(
    freeze: autoFreeze,
    melt: autoMelt,
    shred: autoShred,
    reissue: autoReissue,
  );
  static const presses = [(1.0, 1.12, 0), (3.6, 3.72, 0), (5.3, 5.42, 2)];

  static double clamp01(double x) => math.min(1, math.max(0, x));
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double easeOut(double x) => 1 - math.pow(1 - clamp01(x), 5).toDouble();
  static double easeIn(double x) => math.pow(clamp01(x), 2).toDouble();
  static double easeInOut(double x) {
    final p = clamp01(x);
    return p < .5
        ? 16 * math.pow(p, 5).toDouble()
        : 1 - math.pow(-2 * p + 2, 5) / 2;
  }

  static double smooth(double x) {
    final p = clamp01(x);
    return p * p * (3 - 2 * p);
  }

  static double spring(double tau, double response, double damping) {
    if (tau <= 0) return 0;
    final w = 2 * math.pi / response;
    final zw = damping * w;
    final wd = w * math.sqrt(1 - damping * damping);
    return 1 -
        math.exp(-zw * tau) *
            (math.cos(wd * tau) + zw / wd * math.sin(wd * tau));
  }

  static void frameFor(
    double t,
    FrostCardEvents e,
    List<double> press,
    FrostCardFrame f,
  ) {
    final fz = t - e.freeze;
    final ml = t - e.melt;
    final meltOn = e.melt > e.freeze && ml >= 0;
    final frozen = fz >= 0 && !(meltOn && ml >= meltTime);
    final frost = fz >= 0 ? 1.2 * easeOut(fz / grow) : 0.0;
    final sh = t - e.shred;
    final re = t - e.reissue;
    final reOn = e.reissue > -98 && re >= 0;
    final gone =
        e.shred > -98 && sh >= shredTime && !(reOn && e.reissue > e.shred);
    f
      ..frost = frozen || (meltOn && ml < meltTime) ? frost : 0
      ..melt = meltOn ? easeInOut(ml / meltTime) : 0
      ..drips = meltOn && ml > .15 && ml < .15 + dripsTime
          ? (ml - .15) / dripsTime
          : -1
      ..cx = e.cx
      ..cy = e.cy
      ..frozenLabel = frozen
          ? smooth(seg(fz, .2, .5)) * (meltOn ? 1 - smooth(ml / .3) : 1)
          : 0
      ..spin = fz >= 0
          ? 360 * easeOut(fz / .8) - (meltOn ? 360 * easeOut(ml / .8) : 0)
          : 0
      ..shred = e.shred > -98 && sh >= 0 && sh < shredTime ? sh / shredTime : -1
      ..card = gone || (reOn && re < 0) ? 0 : 1
      ..drop = reOn ? spring(re, .55, .7) : 1
      ..shine = reOn && re > .55 && re < 1.15 ? (re - .55) / .6 : -1
      ..out = e.out > -98 ? easeIn(seg(t, e.out, e.out + .4)) : 0;
    for (var i = 0; i < 3; i++) {
      f.press[i] = press[i];
    }
  }

  static final _autoPress = [0.0, 0.0, 0.0];

  static void frameAt(double t, FrostCardFrame f) {
    _autoPress[0] = _autoPress[1] = _autoPress[2] = 0;
    for (final (a, b, index) in presses) {
      final k = seg(t, a, b + .14);
      if (k > 0 && k < 1) _autoPress[index] = math.sin(math.pi * k);
    }
    frameFor(t, auto, _autoPress, f);
  }

  static double follow(double cur, double aim, double k, double dt) =>
      cur + (aim - cur) * (1 - math.exp(-dt * k));

  static void stepDriver(FrostCardDriver d, double dt, double now, bool auto) {
    d.amb = (d.amb + dt) % loop;
    for (var i = 0; i < 3; i++) {
      d.press[i] = follow(
        d.press[i],
        d.pressAim[i],
        d.pressAim[i] > 0 ? 40 : 16,
        dt,
      );
    }
    d.tiltX = follow(d.tiltX, d.aimX, 10, dt);
    d.tiltY = follow(d.tiltY, d.aimY, 10, dt);
    if (d.mode == 0) {
      if (auto) d.t = (d.t + dt) % loop;
      return;
    }
    if (auto && now - d.last >= resume && now > d.busy) {
      d.mode = 0;
      d.t = d.frozen ? 2.6 : 8.2;
    }
  }

  static void takeOver(FrostCardDriver d, double now) {
    d.last = now;
    if (d.mode == 2) return;
    final t = d.t;
    d.mode = 2;
    final off = now - t;
    d.frozen = t >= autoFreeze && t < autoMelt + meltTime * .5;
    d.ev = FrostCardEvents(
      freeze: d.frozen ? math.min(autoFreeze, t - grow) + off : -99,
    );
    if (t >= autoShred && t < autoReissue + reissueTime + .4) {
      d.ev.shred = autoShred + off;
      d.ev.reissue = autoReissue + off;
      d.busy = d.ev.reissue + reissueTime + .4;
    }
  }

  static void freezeAt(FrostCardDriver d, double now, double cx, double cy) {
    d.ev
      ..freeze = now
      ..cx = cx
      ..cy = cy
      ..melt = -99;
    d.frozen = true;
  }

  static void meltNow(FrostCardDriver d, double now) {
    d.ev.melt = now;
    d.frozen = false;
  }

  static void shredNow(FrostCardDriver d, double now) {
    d.ev
      ..shred = now
      ..reissue = now + shredTime + .2
      ..out = -99
      ..freeze = -99
      ..melt = -99;
    d.frozen = false;
    d.busy = now + shredTime + .2 + reissueTime + .4;
  }

  static void reissueNow(FrostCardDriver d, double now) {
    d.ev
      ..out = now
      ..reissue = now + .42
      ..shred = -99
      ..freeze = -99
      ..melt = -99;
    d.frozen = false;
    d.busy = now + .42 + reissueTime + .4;
  }

  static void liveFrame(FrostCardDriver d, double now, FrostCardFrame f) {
    if (d.mode == 0) {
      frameAt(d.t, f);
      for (var i = 0; i < 3; i++) {
        f.press[i] = math.max(f.press[i], d.press[i]);
      }
      return;
    }
    frameFor(now, d.ev, d.press, f);
    if (d.ev.out > -98 && now >= d.ev.reissue) f.out = 0;
  }
}
