import 'dart:math' as math;

import '../../../shared/paint_kit.dart';

/// Layout, colours and copy (FerrofluidBlobMetrics in Swift).
abstract final class FfMetrics {
  // The camera looks down at the table from 38° above the horizon.
  static const cameraElevation = 38.0;
  static final sinE = math.sin(cameraElevation * math.pi / 180);
  static final cosE = math.cos(cameraElevation * math.pi / 180);
  // The dish: its radius (a share of the width, at most dishMax pt) and its centre (share of the height).
  static const dishShare = .47;
  static const dishMax = 215.0;
  static const dishAt = .56;
  // The fluid's resting level in pt, used to land a finger on its surface.
  static const level = 6.0;
  // After a touch the loop waits this long, then starts over from rest.
  static const userHold = 3.5;

  static final ink = rgb(0xE9E4DA);
  static final inkSoft = rgb(0xE9E4DA, .5);
  static final background = rgb(0x0B0B0C);

  static const title = 'FERROFLUID';
  static const subtitle = 'Magnetic study in a porcelain dish';
  static const hint = 'Hold to raise · Two fingers, two crowns · Tap to pulse';
  static const label =
      'A dish of ferrofluid. Touch to raise spikes, use two fingers for two crowns, tap to pulse.';
}

/// Where the dish sits on a screen of [width] × [height] (the whole screen, under the bars).
class FfLayout {
  FfLayout(this.width, this.height)
    : cx = width / 2,
      cy = height * FfMetrics.dishAt,
      dishR = math.min(width * FfMetrics.dishShare, FfMetrics.dishMax);

  final double width, height, cx, cy, dishR;

  /// A screen point, landed on the fluid's surface, in ground coordinates (dish centre = 0).
  (double, double) toGround(double x, double y) =>
      (x - cx, (y - cy + FfMetrics.level * FfMetrics.cosE) / FfMetrics.sinE);
}

/// The simulation's tuning (FerrofluidBlobTuning).
abstract final class FfTuning {
  static const magnets = 2;
  static const substep = 1 / 120;
  static const maxFrame = 1 / 30;
  static const followW = 15.0, followZ = .86;
  static const fieldW = 8.0, fieldZ = .62;
  static const spikeW = 11.0, spikeRiseZ = .5, spikeFallZ = .2;
  static const spikeMin = -.35, spikeMax = 1.7;
  static const leanPerSpeed = .03, leanMax = 9.0, leanRate = 12.0;
  static const pulseSpike = 7.5, pulseField = 2.2, tapLinger = .42;
  static const tapTime = .24, tapSlop = 12.0;
  static const eventRise = 1, eventPulse = 2;
  static const scriptID = -1000;
  static const loop = 12.0;
}

class FfMagnet {
  int touch = -1;
  bool scripted = false;
  double tx = 0, ty = 0, power = 0, linger = 0, downAt = 0, travel = 0;
  double lastX = 0, lastY = 0;
  double x = 0, y = 0, vx = 0, vy = 0;
  double field = 0, fieldV = 0, spike = 0, spikeV = 0, leanX = 0, leanY = 0;

  bool get settled =>
      touch == -1 &&
      linger <= 0 &&
      field.abs() + fieldV.abs() + spike.abs() + spikeV.abs() < 1e-4 &&
      vx.abs() + vy.abs() < .01 &&
      leanX.abs() + leanY.abs() < .01;
}

/// One autoplay key: a scripted finger's place in dish radii from [t] on.
class _Key {
  const _Key(this.t, this.x, this.y, this.on, this.power);
  final double t, x, y, power;
  final bool on;
}

/// The magnets and their springs, stepped in fixed substeps: a line-for-line port of
/// FerrofluidBlobSim.swift. Ground coordinates in pt, dish centre at the origin.
class FfSim {
  FfSim({required this.reduced});

  final m = List.generate(FfTuning.magnets, (_) => FfMagnet());
  double time = 0;
  bool reduced;
  int events = 0;
  bool eventsByUser = false;

  static double _sv = 0;

  /// One damped spring step toward [target]; the new velocity is left in [_sv].
  static double _springStep(
    double value,
    double velocity,
    double target,
    double w,
    double z,
    double h,
  ) {
    final a = w * w * (target - value) - 2 * z * w * velocity;
    _sv = velocity + a * h;
    return value + _sv * h;
  }

  int _freeMagnet() {
    var best = -1;
    var bestLeft = double.infinity;
    for (var i = 0; i < m.length; i++) {
      final g = m[i];
      if (g.touch != -1) continue;
      final left = g.field.abs() + g.spike.abs() + (g.linger > 0 ? 2 : 0);
      if (left < bestLeft) {
        bestLeft = left;
        best = i;
      }
    }
    return best;
  }

  void touchDown(
    int id,
    double x,
    double y, {
    required bool scripted,
    double power = 1,
  }) {
    final i = _freeMagnet();
    if (i < 0) return;
    final g = m[i];
    // A magnet whose crown has melted starts right under the finger instead of gliding over.
    if (g.field.abs() + g.spike.abs() < .08 && g.linger <= 0) {
      g
        ..x = x
        ..y = y
        ..vx = 0
        ..vy = 0
        ..leanX = 0
        ..leanY = 0;
    }
    g
      ..touch = id
      ..scripted = scripted
      ..tx = x
      ..ty = y
      ..power = power
      ..linger = 0
      ..downAt = time
      ..travel = 0
      ..lastX = x
      ..lastY = y;
    if (!scripted) {
      events |= FfTuning.eventRise;
      eventsByUser = true;
    }
  }

  void touchMove(int id, double x, double y, {double power = 1}) {
    for (final g in m) {
      if (g.touch != id) continue;
      g
        ..travel += math.sqrt(
          (x - g.lastX) * (x - g.lastX) + (y - g.lastY) * (y - g.lastY),
        )
        ..lastX = x
        ..lastY = y
        ..tx = x
        ..ty = y
        ..power = power;
    }
  }

  void _pulse(FfMagnet g, {required bool byUser}) {
    g
      ..spikeV += FfTuning.pulseSpike * (reduced ? .4 : 1)
      ..fieldV += FfTuning.pulseField
      ..linger = math.max(g.linger, FfTuning.tapLinger);
    events |= FfTuning.eventPulse;
    if (byUser) eventsByUser = true;
  }

  void touchUp(int id) {
    for (final g in m) {
      if (g.touch != id) continue;
      final tap =
          time - g.downAt < FfTuning.tapTime && g.travel < FfTuning.tapSlop;
      g.touch = -1;
      if (tap) _pulse(g, byUser: !g.scripted);
    }
  }

  void _pulseScripted(int id) {
    for (final g in m) {
      if (g.touch == id) _pulse(g, byUser: false);
    }
  }

  /// A real finger takes over: the script's fingers let go where they are.
  void cancelScripted() {
    for (final g in m) {
      if (g.scripted && g.touch != -1) g.touch = -1;
    }
  }

  bool get userHolding => m.any((g) => g.touch != -1 && !g.scripted);
  bool get settled => m.every((g) => g.settled);

  void step(double frame) {
    final dt = math.min(frame, FfTuning.maxFrame);
    final n = math.max(1, (dt / FfTuning.substep - 1e-6).ceil());
    final h = dt / n;
    final calm = reduced;
    for (var k = 0; k < n; k++) {
      time += h;
      for (final g in m) {
        if (g.linger > 0) g.linger = math.max(0, g.linger - h);
        final on = g.touch != -1 || g.linger > 0;
        final power = on ? g.power : 0.0;
        if (g.touch != -1) {
          if (calm) {
            g
              ..x = g.tx
              ..y = g.ty
              ..vx = 0
              ..vy = 0;
          } else {
            g.x = _springStep(
              g.x,
              g.vx,
              g.tx,
              FfTuning.followW,
              FfTuning.followZ,
              h,
            );
            g.vx = _sv;
            g.y = _springStep(
              g.y,
              g.vy,
              g.ty,
              FfTuning.followW,
              FfTuning.followZ,
              h,
            );
            g.vy = _sv;
          }
        } else {
          // Let go, the magnet coasts to a stop where it was.
          final keep = math.exp(-8 * h);
          g
            ..vx *= keep
            ..vy *= keep
            ..x += g.vx * h
            ..y += g.vy * h;
        }
        g.field = _springStep(
          g.field,
          g.fieldV,
          power,
          FfTuning.fieldW,
          calm ? 1 : FfTuning.fieldZ,
          h,
        );
        g.fieldV = _sv;
        final z = calm
            ? 1.0
            : power > g.spike
            ? FfTuning.spikeRiseZ
            : FfTuning.spikeFallZ;
        final sp = _springStep(g.spike, g.spikeV, power, FfTuning.spikeW, z, h);
        final spv = _sv;
        g.spike = math.min(FfTuning.spikeMax, math.max(FfTuning.spikeMin, sp));
        g.spikeV = sp == g.spike ? spv : 0;
        // Lean against the motion, eased.
        var lx = -g.vx * FfTuning.leanPerSpeed;
        var ly = -g.vy * FfTuning.leanPerSpeed;
        final len = math.sqrt(lx * lx + ly * ly);
        if (len > FfTuning.leanMax) {
          lx *= FfTuning.leanMax / len;
          ly *= FfTuning.leanMax / len;
        }
        final e = 1 - math.exp(-FfTuning.leanRate * h);
        g
          ..leanX += (lx - g.leanX) * e
          ..leanY += (ly - g.leanY) * e;
      }
    }
  }

  // MARK: autoplay. Two scripted fingers in dish radii from the centre (negative y is the far side).

  /// The first magnet sweeps an arc over the far side, flinches, glides to the near right and lifts.
  static const _keysA = [
    _Key(0, -.46, .06, false, 0),
    _Key(.9, -.46, .06, true, .85),
    _Key(1.6, -.42, -.08, true, 1),
    _Key(2.5, -.18, -.3, true, 1),
    _Key(3.4, .16, -.3, true, 1),
    _Key(4.3, .38, -.06, true, 1),
    _Key(5.6, .38, -.06, true, 1),
    _Key(6.8, .3, .22, true, 1),
    _Key(8.4, .22, .16, true, 1),
    _Key(9.6, .22, .16, false, 0),
  ];

  /// The second comes down on the left while the first is still there: two crowns.
  static const _keysB = [
    _Key(0, -.34, .1, false, 0),
    _Key(6.6, -.34, .1, true, .9),
    _Key(7.6, -.3, -.02, true, 1),
    _Key(8.6, -.22, .12, true, 1),
    _Key(10.3, -.22, .12, false, 0),
  ];

  /// Taps: (time, finger).
  static const _pulses = [(5.0, 0), (8.9, 0), (9.1, 1)];

  static double _smooth01(double p) {
    final t = clamp01(p);
    return t * t * (3 - 2 * t);
  }

  static (double, double, bool, double) _keyAt(List<_Key> keys, double t) {
    var i = 0;
    while (i + 1 < keys.length && keys[i + 1].t <= t) {
      i++;
    }
    final a = keys[i];
    if (i + 1 >= keys.length) return (a.x, a.y, a.on, a.power);
    final b = keys[i + 1];
    final e = _smooth01((t - a.t) / (b.t - a.t));
    return (
      a.x + (b.x - a.x) * e,
      a.y + (b.y - a.y) * e,
      a.on,
      a.power + (b.power - a.power) * e,
    );
  }

  static bool _passed(double before, double now, double at) =>
      now >= before ? before < at && now >= at : at > before || at <= now;

  /// Drives the scripted fingers from the loop clock, which moved from [before] to [now].
  void script(double before, double now, double radius) {
    for (var f = 0; f < 2; f++) {
      final (x, y, on, power) = _keyAt(f == 0 ? _keysA : _keysB, now);
      final id = FfTuning.scriptID + f;
      final held = m.any((g) => g.touch == id);
      final px = x * radius, py = y * radius;
      if (on && !held) {
        touchDown(id, px, py, scripted: true, power: power);
      } else if (on) {
        touchMove(id, px, py, power: power);
      } else if (held) {
        touchMove(id, px, py, power: power);
        // A scripted lift is never a tap; taps are listed in `_pulses`.
        for (final g in m) {
          if (g.touch == id) g.touch = -1;
        }
      }
    }
    for (final (at, finger) in _pulses) {
      if (_passed(before, now, at)) _pulseScripted(FfTuning.scriptID + finger);
    }
  }
}

/// The autoplay clock and the user's hold around one [FfSim] (FerrofluidBlobEngine).
class FfEngine {
  FfEngine({required bool reduced}) : sim = FfSim(reduced: reduced);

  FfSim sim;
  double clock = 0, hold = 0;
  bool? _wasAuto;

  /// One frame of [frame] seconds. Returns the haptic events the user caused (0 if none).
  int step(double frame, {required bool auto, required double radius}) {
    if (_wasAuto != auto) {
      _wasAuto = auto;
      clock = 0;
      hold = 0;
    }
    final dt = math.min(math.max(frame, 0.0), FfTuning.maxFrame);
    var felt = 0;
    if (radius > 0 && dt > 0) {
      // A finger resting on the dish keeps the script away.
      if (sim.userHolding) hold = FfMetrics.userHold;
      if (hold > 0) {
        hold -= dt;
        if (hold <= 0) clock = 0;
      } else if (auto) {
        final before = clock;
        final now = (before + dt) % FfTuning.loop;
        clock = now;
        sim.script(before, now, radius);
      }
      sim.step(dt);
      if (sim.events != 0) {
        if (sim.eventsByUser) felt = sim.events;
        sim
          ..events = 0
          ..eventsByUser = false;
      }
    }
    return felt;
  }

  void touched() {
    hold = FfMetrics.userHold;
    sim.cancelScripted();
  }
}
