import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// One loop time drives the film. The blades' speed is a sum of smooth ramps, and their angle is its exact
/// integral, scaled so the loop holds a whole number of turns: t = loop gives the same frame as t = 0.
///
///  0.00 - 0.80  rest: Off, blades still, head at its rest angle
///  0.80         level 1: spins up over 0.7 s
///  2.60         level 2
///  4.30         level 3: the peak, the camera has moved in a little
///  6.60         back to level 1
///  7.70         Off: the blades coast down for 1.7 s (to 9.4)
///  1.10 - 9.20  the head oscillates, two sweeps, under an envelope that eases in and out
///  9.40 - 10.0  rest; last frame = first frame
abstract final class DfsMotion {
  static const double loop = 10;

  /// Whole turns of the blades in one loop.
  static const double turns = 20;

  /// Blade speed for each level (turns a second, before the small scale that makes `turns` exact).
  static const List<double> speeds = [0, 1.5, 2.9, 4.4];

  /// The film's level changes: time, new level, ramp length (s).
  static const List<double> rampAt = [.8, 2.6, 4.3, 6.6, 7.7];
  static const List<int> rampLevel = [1, 2, 3, 1, 0];
  static const List<double> rampLen = [.7, .7, .7, .9, 1.7];

  /// The head: rest angle and the film's sweep (deg), its sweeps per loop and envelope.
  static const double yawRest = -10;
  static const double oscDeg = 24;
  static const double oscCycles = 2;
  static const double oscIn0 = 1.1, oscIn1 = 2.4;
  static const double oscOut0 = 7.4, oscOut1 = 9.2;

  /// A finger's aim: degrees for a drag across the screen, and the most it turns (rubber-banded past it).
  static const double aimSpan = 110;
  static const double aimMax = 42;

  /// A finger's speed changes: time constants (s) of the motor spinning up and coasting down.
  static const double spinUpTau = .42;
  static const double spinDownTau = .95;

  /// Airflow dashes: the pattern's length (pt) and how many patterns pass per blade turn.
  static const double flowPeriod = 72;
  static const double flowPerTurn = .5;

  /// A pressed key takes this long to go down (s, around its moment).
  static const double keyLead = .05;
  static const double keyFall = .09;

  // MARK: the scene (glTF space: y up, metres, the floor is y = 0, the fan faces +z)

  static const List<double> headPivot = [0, .285, 0];
  static const List<double> bladesPivot = [0, 0, .056];
  static const List<double> keyX = [-.05175, -.01725, .01725, .05175];
  static const double keyY = .052, keyZ = .082;
  static const double keyTravel = .0055;

  /// The blur disc's colour (linear), its alpha set per frame.
  static const List<double> blurRGB = [.69, .46, .15];

  static const List<double> target = [0, .215, 0];
  static const double dist = 1.35;
  static const double azRest = -16, azPeak = -10;
  static const double elRest = 9, elPeak = 8;
  static const double zoomPeak = .05;
  static const double frameW = .4, frameH = .5;
  static const double near = .04, far = 30;

  // MARK: palette and copy

  static const int backdrop = 0xE4D7BA;
  static const int panel = 0xFCFAF4;
  static const int card = 0xFFFFFF;
  static const int ink = 0x1F2A26;
  static const int mute = 0x6F7670;
  static const int green = 0x2F6657;

  static const String app = 'Breeze';
  static const String room = 'Bedroom fan';
  static const List<String> levels = ['Off', '1', '2', '3'];

  /// What each level reads as on the panel: motor rpm and watts.
  static const List<double> rpm = [0, 620, 1040, 1480];
  static const List<double> watts = [0, 14, 26, 41];

  // MARK: helpers

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double x) => x * x * (3 - 2 * x);

  /// The integral of smooth(x) from 0 to x.
  static double smoothIntegral(double x) => x * x * x - x * x * x * x / 2;

  /// JavaScript's Math.round: halves go up.
  static double jsRound(double x) => (x + .5).floorToDouble();

  /// The turns of the film's speed profile from 0 to t, before scaling.
  static double rawTurns(double t) {
    var total = 0.0, prev = 0.0;
    for (var i = 0; i < rampAt.length; i++) {
      final to = speeds[rampLevel[i]];
      final dv = to - prev;
      prev = to;
      final at = rampAt[i], len = rampLen[i];
      if (t <= at) continue;
      if (t >= at + len) {
        total += dv * (t - at - len / 2);
      } else {
        total += dv * len * smoothIntegral((t - at) / len);
      }
    }
    return total;
  }

  static final double turnScale = turns / rawTurns(loop);

  // MARK: the film

  /// The film's blade angle, in turns (0 .. 20): a pure function of the loop time.
  static double filmTurns(double t) => rawTurns(t) * turnScale;

  /// The film's blade speed (turns a second).
  static double filmSpeed(double t) {
    var v = 0.0, prev = 0.0;
    for (var i = 0; i < rampAt.length; i++) {
      final to = speeds[rampLevel[i]];
      v += (to - prev) * smooth(seg(t, rampAt[i], rampAt[i] + rampLen[i]));
      prev = to;
    }
    return v * turnScale;
  }

  /// The level the film has selected.
  static int filmLevel(double t) {
    var level = 0;
    for (var i = 0; i < rampAt.length; i++) {
      if (t >= rampAt[i]) level = rampLevel[i];
    }
    return level;
  }

  /// The film's head angle (deg).
  static double filmYaw(double t) {
    final env =
        smooth(seg(t, oscIn0, oscIn1)) * (1 - smooth(seg(t, oscOut0, oscOut1)));
    return yawRest +
        oscDeg * env * math.sin(2 * math.pi * oscCycles * t / loop);
  }

  /// How far key i is down in the film, 0..1.
  static double filmKey(double t, int i) {
    var v = i == 0 ? 1.0 : 0.0;
    var prev = 0;
    for (var r = 0; r < rampAt.length; r++) {
      final e = smooth(seg(t, rampAt[r] - keyLead, rampAt[r] + keyFall));
      if (rampLevel[r] == i) v += e;
      if (prev == i) v -= e;
      prev = rampLevel[r];
    }
    return clamp01(v);
  }

  static void filmKeys(double t, List<double> out) {
    for (var i = 0; i < 4; i++) {
      out[i] = filmKey(t, i);
    }
  }

  /// The film's finger on the segmented control: the ramp it is nearest.
  static int ghostRamp(double t) {
    var best = 0;
    var d = 1e9;
    for (var k = 0; k < rampAt.length; k++) {
      if ((t - rampAt[k]).abs() < d) {
        d = (t - rampAt[k]).abs();
        best = k;
      }
    }
    return best;
  }

  static double ghostOpacity(double t) {
    final at = rampAt[ghostRamp(t)];
    return seg(t, at - .3, at - .08) * (1 - seg(t, at + .1, at + .3));
  }

  static double ghostPressed(double t) {
    final at = rampAt[ghostRamp(t)];
    return seg(t, at - .08, at) * (1 - seg(t, at + .04, at + .16));
  }

  static int ghostLevel(double t) => rampLevel[ghostRamp(t)];

  // MARK: the segmented control's thumb (UISegmentedControl slides it on every change)

  static const double thumbDur = .32;
  static const Cubic thumbCurve = Cubic(.3, 0, .2, 1);

  /// The thumb's position (in cells) [since] seconds after it left [from] for [to].
  static double thumbAt(double from, double to, double since) =>
      lerp(from, to, thumbCurve.transform(clamp01(since / thumbDur)));

  /// The film's thumb at loop time t.
  static double filmThumb(double t) {
    var from = 0, to = 0;
    var at = -100.0;
    for (var i = 0; i < rampAt.length; i++) {
      if (t >= rampAt[i]) {
        from = i == 0 ? 0 : rampLevel[i - 1];
        to = rampLevel[i];
        at = rampAt[i];
      }
    }
    return thumbAt(from.toDouble(), to.toDouble(), t - at);
  }

  // MARK: what the speed reads as

  /// How much the blades are a blur at this speed, 0..1.
  static double blurAt(double speed) => smooth(seg(speed, .9, 3.6)) * .85;

  /// A reading between the levels' values, from the blade speed.
  static double readAt(double speed, List<double> table) {
    for (var i = 0; i < speeds.length - 1; i++) {
      if (speed <= speeds[i + 1])
        return lerp(
          table[i],
          table[i + 1],
          seg(speed, speeds[i], speeds[i + 1]),
        );
    }
    return table.last;
  }

  static int rpmAt(double speed) =>
      (jsRound(readAt(speed, rpm) / 10) * 10).toInt();
  static int wattsAt(double speed) => jsRound(readAt(speed, watts)).toInt();

  // MARK: camera

  /// tan(half the vertical field of view) that keeps frameW x frameH around the target in a stage of this aspect.
  static double tanHalfFovY(double aspect) =>
      math.max(frameH / 2, frameW / 2 / aspect) / dist;

  /// The camera's eye for a blade speed (it leans in as the fan works). It looks at `target`.
  static void eye(double speed, List<double> out) {
    final k = smooth(clamp01(speed / speeds[3]));
    final az = lerp(azRest, azPeak, k) * math.pi / 180;
    final el = lerp(elRest, elPeak, k) * math.pi / 180;
    final d = dist * (1 - zoomPeak * k);
    out[0] = target[0] + d * math.cos(el) * math.sin(az);
    out[1] = target[1] + d * math.sin(el);
    out[2] = target[2] + d * math.cos(el) * math.cos(az);
  }

  /// A finger's aim from its drag (pt), rubber-banded past aimMax either side of the centre.
  static double aimFromDrag(double from, double dx, double width) {
    final a = from + dx / width * aimSpan;
    final m = a.abs();
    if (m <= aimMax) return a;
    final over = m - aimMax;
    return (a < 0 ? -1 : 1) * (aimMax + over * 12 / (over + 12));
  }
}

/// What the stage shows at one instant: blade angle (turns), blade speed (turns a second), head angle (deg),
/// and how far each key is down (0..1).
class DfsPose {
  double turns = 0;
  double speed = 0;
  double yaw = DfsMotion.yawRest;
  final List<double> keys = [1, 0, 0, 0];
}
