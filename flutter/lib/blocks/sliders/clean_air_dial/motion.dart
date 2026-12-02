import 'dart:math' as math;
import 'dart:typed_data';

// The Swift `CleanAirDialMotion` (cad-motion.ts): the loop's timeline and the finger's integrator.
// Coordinates are the original 670 px drawing (`CleanAirDialTheme`).

class CadQuality {
  const CadQuality(this.max, this.word, this.color);
  final double max;
  final String word;
  final int color;
}

class CadLevel {
  const CadLevel(this.name, this.ticks, this.omega, this.target);
  final String name;
  final double ticks, omega, target;
}

abstract final class CadTheme {
  static const double refW = 402, s = 402 / 670, x0 = 265, y0 = 220;
  static const dust = 300, baseDust = 260;

  static const bg = 0x121212, tick = 0x4A4A4A, green = 0x29AB65;
  static const diskTop = 0x070707, diskBot = 0x101010, rim = 0x1A1A1A;
  static const divider = 0x202020, label = 0x868686, white = 0xF4F4F4;
  static const unit = 0x9A9A9A, sub = 0x6B6B6B, chip = 0x1D1D1D;
  static const blue = 0x3F6AF5, purple = 0x5E55F2, power = 0xF1F1F1;
  static const dustInk = 0xD8C6A8, capInk = 0x0B2E14;

  static const quality = [
    CadQuality(6.5, 'Good', 0x4FD6C8),
    CadQuality(15.5, 'Moderate', 0x18B063),
    CadQuality(999, 'Poor', 0xF2994A),
  ];
  static const levels = [
    CadLevel('Low', 6, .35, -.5),
    CadLevel('Medium', 12, .7, 0),
    CadLevel('High', 21, 1.6, .62),
    CadLevel('Turbo', 30, 2.5, .88),
  ];

  static const title = 'Air Purifier', room = 'Living room', pm = 'PM 2.5';
  static const statValue = ['7', '64', '12'], statUnit = ['°C', '%', '%'];
  static const chips = ['Speed', 'Timer', 'Scenes'];
  static const timerOn = '30 mins · On', timerOff = '30 mins · Off';

  static const headerY = -200.0, headerSub = -160.0;
  static const dialX = 600.0, dialY = 282.0, r0 = 247.0, r1 = 270.0, ticks = 60;
  static const disk = 230.0, tickW = 4.6;
  static const pmY = 140.0, pmValue = 212.0, dividerY = 283.0;
  static const statX = [470.0, 600.0, 728.0], statV = 335.0, statIcon = 388.0;
  static const statDiv = [537.0, 665.0], statDivY = [313.0, 407.0];
  static const capCy = 622.0, capR = 185.0, capText = 474.0;
  static const chipX = [400.0, 600.0, 800.0],
      chipY = 648.0,
      chipW = 142.0,
      chipH = 78.0;
  static const chipLabel = 716.0, chipSub = 748.0;
  static const bottomX = [400.0, 600.0, 800.0], bottomY = 845.0;
}

typedef _T = CadTheme;

abstract final class CadMotion {
  static const double loop = 9,
      resume = 2,
      fHigh = .62,
      tau = math.pi * 2,
      step = .01;
  static const upAt = [1.0, 1.7],
      pull = [1.8, 4.4],
      down = [5.0, 5.6],
      back = [5.8, 8.4];
  static const levels = _T.levels;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double smooth(double x) {
    final p = clamp01(x);
    return p * p * (3 - 2 * p);
  }

  static double easeInOut(double x) {
    final p = clamp01(x);
    return p < .5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
  }

  static double easeOutBack(double x) {
    final p = clamp01(x) - 1;
    return 1 + 2.4 * p * p * p + 1.4 * p * p;
  }

  static double omegaAt(double g) {
    if (g <= levels[0].ticks)
      return levels[0].omega * math.max(0, g) / levels[0].ticks;
    for (var i = 0; i < levels.length - 1; i++) {
      final a = levels[i], b = levels[i + 1];
      if (g <= b.ticks)
        return mix(a.omega, b.omega, (g - a.ticks) / (b.ticks - a.ticks));
    }
    return levels.last.omega;
  }

  static int levelAt(double g) {
    var best = 0;
    for (var i = 1; i < levels.length; i++) {
      if ((g - levels[i].ticks).abs() < (g - levels[best].ticks).abs())
        best = i;
    }
    return best;
  }

  static double loopG(double t) {
    if (t < down[0]) {
      return mix(
        levels[1].ticks,
        levels[2].ticks,
        easeOutBack(seg(t, upAt[0], upAt[1])),
      );
    }
    return mix(
      levels[2].ticks,
      levels[1].ticks,
      easeInOut(seg(t, down[0], down[1])),
    );
  }

  static double loopF(double t) {
    if (t < back[0]) return fHigh * easeInOut(seg(t, pull[0], pull[1]));
    return fHigh * (1 - easeInOut(seg(t, back[0], back[1])));
  }

  /// Midpoint integration and whole-turn normalisation preserve the air phase at the loop seam.
  static final Float64List phiTable = () {
    final n = (loop / step).round();
    final out = Float64List(n + 1);
    var acc = 0.0;
    for (var i = 1; i <= n; i++) {
      acc += omegaAt(loopG((i - .5) * step)) * step;
      out[i] = acc;
    }
    final turns = math.max(1.0, (acc / tau).roundToDouble());
    for (var i = 0; i <= n; i++) {
      out[i] = out[i] * turns * tau / acc;
    }
    return out;
  }();

  static double loopPhi(double t) {
    final x = math.max(0.0, math.min(loop, t)) / step;
    final i = math.min(phiTable.length - 2, x.floor());
    return mix(phiTable[i], phiTable[i + 1], x - i);
  }

  static double pmOf(double f) => math.max(0, 12 - 13 * f);

  static void frameAt(double t, double phi0, CadFrame f) {
    f
      ..amb = t
      ..g = loopG(t)
      ..phi = loopPhi(t) + phi0
      ..f = loopF(t)
      ..ret = t >= down[0] ? 1 : 0
      ..power = 1
      ..timer = 0
      ..timerAt = 10
      ..scenes = 1
      ..auto = 0
      ..drag = -1
      ..press = -1
      ..pressK = 0
      ..hush = 0;
  }

  static void takeOver(CadDriver d, double now, CadFrame scratch) {
    d.last = now;
    d.homing = 0;
    if (d.mode == 2) return;
    frameAt(d.t, d.phi0, scratch);
    d
      ..mode = 2
      ..g = scratch.g
      ..gv = 0
      ..level = d.t >= upAt[0] && d.t < down[0] ? 2 : 1
      ..f = scratch.f
      ..ret = scratch.ret
      ..phi = scratch.phi
      ..power = true
      ..timer = false
      ..scenes = true
      ..auto = false;
  }

  /// One frame: [loopDt] runs the film, [dt] (capped at 50 ms) the finger's integrator.
  static void stepDriver(
    CadDriver d,
    double loopDt,
    double dt,
    double now,
    bool auto,
  ) {
    d.amb = (d.amb + loopDt) % loop;
    if (d.mode == 0) {
      if (auto) {
        d.t = (d.t + loopDt) % loop;
        if (loop - d.t < 1e-9) d.t = 0;
      }
      return;
    }
    if (d.auto && d.power && d.dragging == 0) d.level = pmOf(d.f) > 7 ? 2 : 1;
    if (auto &&
        d.dragging == 0 &&
        d.press < 0 &&
        now - d.last >= resume &&
        d.homing == 0) {
      d
        ..homing = 1
        ..level = 1;
      if (!d.power) {
        d
          ..power = true
          ..powerAt = now;
      }
      if (d.timer) {
        d
          ..timer = false
          ..timerAt = now;
      }
      if (!d.scenes) {
        d
          ..scenes = true
          ..scenesAt = now;
      }
      if (d.auto) {
        d
          ..auto = false
          ..autoAt = now;
      }
    }
    final target = d.dragging == 1
        ? d.dragG
        : (d.power ? levels[d.level].ticks : 0.0);
    if (d.dragging == 1) {
      d.g += (target - d.g) * math.min(1, dt * 22);
      d.gv = 0;
    } else {
      const k = 140.0;
      final c = 2 * .62 * math.sqrt(140.0);
      d.gv += (-k * (d.g - target) - c * d.gv) * dt;
      d.g += d.gv * dt;
    }
    final fTarget = d.power ? levels[levelAt(math.max(0, d.g))].target : -.5;
    final om = d.power ? omegaAt(math.max(0, d.g)) : 0.0;
    if (fTarget > d.f) {
      d.f = math.min(fTarget, d.f + (fTarget - d.f + .05) * .24 * om * dt);
      d.ret = 0;
    } else if (fTarget < d.f) {
      d.f = math.max(fTarget, d.f - (d.f - fTarget + .05) * .32 * dt);
      d.ret = 1;
    }
    d.phi += om * dt;
    if (d.homing == 1 &&
        (d.g - levels[1].ticks).abs() < .05 &&
        d.gv.abs() < .2 &&
        d.f.abs() < .004) {
      d
        ..mode = 0
        ..t = 0
        ..phi0 = d.phi % tau
        ..homing = 0;
    }
  }

  static double _fade(bool on, double at, double dur, double now) =>
      on ? smooth((now - at) / dur) : 1 - smooth((now - at) / dur);

  static void frameOf(CadDriver d, double now, CadFrame f) {
    if (d.mode == 0) return frameAt(d.t, d.phi0, f);
    f
      ..amb = d.amb
      ..g = d.g
      ..phi = d.phi
      ..f = d.f
      ..ret = d.ret
      ..power = _fade(d.power, d.powerAt, .35, now)
      ..timer = _fade(d.timer, d.timerAt, .25, now)
      ..timerAt = now - d.timerAt
      ..scenes = _fade(d.scenes, d.scenesAt, .25, now)
      ..auto = _fade(d.auto, d.autoAt, .25, now)
      ..drag = d.dragging == 1 ? d.dragG : -1
      ..press = d.press >= 0 ? d.press : d.pressLast
      ..pressK = d.press >= 0
          ? smooth((now - d.pressAt) / .1)
          : 1 - smooth((now - d.releaseAt) / .16)
      ..hush = 1 - _fade(d.power, d.powerAt, .35, now);
  }
}

class CadFrame {
  double amb = 0, g = 12, phi = 0, f = 0, ret = 0;
  double power = 1, timer = 0, timerAt = 10, scenes = 1, auto = 0;
  double drag = -1, pressK = 0, hush = 0;
  int press = -1;
}

class CadDriver {
  double t = 0, last = -10, amb = 0, phi0 = 0;
  int mode = 0, level = 1, dragging = 0, homing = 0, press = -1, pressLast = 0;
  double g = CadTheme.levels[1].ticks,
      gv = 0,
      dragG = 0,
      f = 0,
      ret = 0,
      phi = 0;
  bool power = true, timer = false, scenes = true, auto = false;
  double powerAt = -10, timerAt = -10, scenesAt = -10, autoAt = -10;
  double pressAt = -10, releaseAt = -10;
}
