import 'dart:math' as math;

/// What the art and the interface show at one moment.
class DollhouseFloorsFrame {
  DollhouseFloorsFrame({this.e = 0, this.sel = -1, List<double>? selK})
    : selK = selK ?? [0, 0, 0];

  /// How far the floors are pulled apart (0 stacked, 1 open; overshoots while dragged).
  double e;

  /// The focused floor (0 ground, 1 first, 2 roof) or -1.
  int sel;

  /// How much each floor is dimmed because another one is focused.
  final List<double> selK;
}

/// The script and the spring of the Swift `DollhouseFloorsMotion` and `DollhouseFloorsDriver`.
abstract final class DollhouseFloorsMotion {
  static const loop = 9.0;
  static const userHold = 3.5, maxWall = .5, maxStep = .05;
  static const stiffness = 140.0, dampingRatio = .72, pull = 220.0;

  static double clamp(double x) => x.clamp(0.0, 1.0);
  static double smoother(double k) {
    final x = clamp(k);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  /// Opens over 1 to 2.2 s, focuses the ground floor at 2.7 s, the first floor at 4.1 s,
  /// lets go at 5.5 s and stacks the floors again over 6.3 to 7.5 s.
  static void script(double time, DollhouseFloorsFrame f) {
    final t = time % loop;
    var e = 0.0;
    if (t >= 1 && t < 2.2) {
      e = smoother((t - 1) / 1.2);
    } else if (t >= 2.2 && t < 6.3) {
      e = 1;
    } else if (t >= 6.3 && t < 7.5) {
      e = 1 - smoother((t - 6.3) / 1.2);
    }
    f
      ..e = e
      ..sel = t >= 2.7 && t < 4.1
          ? 0
          : t >= 4.1 && t < 5.5
          ? 1
          : -1;
  }

  /// A still moment: the dimming has already reached the focused floor.
  static void pinned(double t, DollhouseFloorsFrame f) {
    script(t, f);
    for (var i = 0; i < 3; i++) {
      f.selK[i] = f.sel >= 0 && f.sel != i ? 1 : 0;
    }
  }

  /// How far the first floor and the roof are lifted, in model units.
  static (double, double) lifts(double e, bool reduced) {
    if (reduced) return (0, 0);
    final a = 1.3 * smoother((e - .15) / .85);
    return (a, 1.3 * smoother(e / .8) + a);
  }
}

/// The native driver, step for step: the script while nobody touches, a spring after a touch.
class DollhouseFloorsDriver {
  double e = 0, v = 0, target = 0, e0 = 0;
  bool drag = false, scripted = false;
  int sel = -1;
  final selK = [0.0, 0.0, 0.0];
  double lastTouch = -100, loopT = 0, now = 0;

  bool get canResumeAuto => scripted || (e < .001 && sel == -1);

  void step(double wall, bool auto, DollhouseFloorsFrame out) {
    final dt = math.min(wall, DollhouseFloorsMotion.maxStep);
    now += wall;
    if (auto &&
        !drag &&
        now - lastTouch > DollhouseFloorsMotion.userHold &&
        canResumeAuto) {
      if (!scripted) {
        scripted = true;
        loopT = 0;
      }
      loopT = (loopT + wall) % DollhouseFloorsMotion.loop;
      DollhouseFloorsMotion.script(loopT, out);
      e = out.e;
      sel = out.sel;
      target = e > .5 ? 1 : 0;
    } else {
      scripted = false;
      if (!drag) {
        const k = DollhouseFloorsMotion.stiffness;
        final c = 2 * DollhouseFloorsMotion.dampingRatio * math.sqrt(k);
        v += (k * (target - e) - c * v) * dt;
        e += v * dt;
      }
    }
    final ease = 1 - math.exp(-10 * dt);
    for (var i = 0; i < 3; i++) {
      final want = sel >= 0 && sel != i ? 1.0 : 0.0;
      selK[i] += (want - selK[i]) * ease;
      out.selK[i] = selK[i];
    }
    out
      ..e = e
      ..sel = sel;
  }

  /// A chip: a floor focuses (or lets go), -1 opens or stacks the floors.
  void pick(int i) {
    scripted = false;
    lastTouch = now;
    if (i < 0) {
      target = target > .5 ? 0 : 1;
      sel = -1;
    } else {
      target = 1;
      sel = sel == i ? -1 : i;
    }
  }

  void panStart() {
    drag = true;
    scripted = false;
    e0 = e;
    v = 0;
  }

  void pan(double y) {
    final raw = e0 - y / DollhouseFloorsMotion.pull;
    e = raw < 0
        ? raw * .2
        : raw > 1
        ? 1 + (raw - 1) * .25
        : raw;
    lastTouch = now;
  }

  void panEnd(double vy) {
    if (!drag) return;
    drag = false;
    target = vy < -400
        ? 1
        : vy > 400
        ? 0
        : e > .5
        ? 1
        : 0;
    if (target == 0) sel = -1;
    v = -vy / DollhouseFloorsMotion.pull;
    lastTouch = now;
  }

  /// A tap on the model: opens the floors, or focuses the floor nearest the finger.
  bool tap(double y, double width, double height) {
    lastTouch = now;
    scripted = false;
    if (e < .5) {
      target = 1;
      return false;
    }
    final (lift1, lift2) = DollhouseFloorsMotion.lifts(e, false);
    final scale = (width * .074).roundToDouble(),
        base = (height * .63).roundToDouble();
    var best = 0;
    var bestDistance = double.infinity;
    for (final (i, z) in [.8, 2.65 + lift1 + .8, 5.3 + lift2 + .6].indexed) {
      final d = (y - (base - 3.5 * scale * .5 - z * scale)).abs();
      if (d < bestDistance) {
        bestDistance = d;
        best = i;
      }
    }
    sel = sel == best ? -1 : best;
    return true;
  }

  bool get settled {
    if (drag || (e - target).abs() >= 1e-6 || v.abs() >= 1e-6) return false;
    for (var i = 0; i < 3; i++) {
      if ((selK[i] - (sel >= 0 && sel != i ? 1 : 0)).abs() >= 1e-6)
        return false;
    }
    return true;
  }
}
