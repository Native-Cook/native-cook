import 'dart:math' as math;

/// The film and the chomp (Swift `MonsterAgePickerMotion`, a direct translation of the RN worklets).
abstract final class MonsterAgePickerMotion {
  static const double loop = 9;

  static double clamp(double x) => math.min(1.0, math.max(0.0, x));

  static double smoother(double k) {
    final x = clamp(k);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  /// The jaw over the 0.7 s of a chomp: shut in 0.16 s, hold 0.12 s, reopen with a small overshoot.
  static double chomp(double u) {
    if (u < 0 || u > .7) return 0;
    if (u < .16) return smoother(u / .16);
    if (u < .28) return 1;
    final k = (u - .28) / .42;
    return (1 - k) * (1 - k) * math.cos(k * 4.2);
  }

  /// The row's offset (tooth index, 2 = age 5) at loop time [time].
  static double scriptOff(double time) {
    final t = time % loop;
    if (t >= 1 && t < 2.6) return 2 + 3 * smoother((t - 1) / 1.6);
    if (t >= 2.6 && t < 6.2) return 5;
    if (t >= 6.2 && t < 7.8) return 5 - 3 * smoother((t - 6.2) / 1.6);
    return 2;
  }

  static double scriptJaw(double time) => chomp(time % loop - 3.4);

  /// The tooth the line under the question names at a frozen moment (−1: none), replayed from the
  /// start of the loop as the RN pin hook would have seen it.
  static int pinnedChosen(double time) {
    final end = math.max(0.0, time % loop);
    var t = 0.0, previousJaw = 0.0;
    var tick = 2, chosen = -1;
    while (t < end) {
      t = math.min(end, t + 1 / 60);
      final next = scriptOff(t).round();
      final jaw = scriptJaw(t);
      if (next != tick) {
        tick = next;
        chosen = -1;
      }
      if (jaw > .5 && previousJaw <= .5) chosen = next;
      previousJaw = jaw;
    }
    return chosen;
  }
}

/// The live model (Swift `MonsterAgePickerClock`): the row's spring, the drag, the chomp, the blink
/// and the film. Advanced by [step]; the widget owns haptics and the screen.
class MonsterAgePickerModel {
  // The frame.
  double off = 2, v = 0, jaw = 0, look = 0, blink = 0;

  /// Seconds of motion; [blinkBase] adds the time the clock was parked, so the blink keeps its beat.
  double now = 0, blinkBase = 0;
  double target = 2, _off0 = 2;
  double jawT = -10, lastTouch = -100, loopT = 0;
  bool dragging = false, scripted = false;
  int lastTick = 2;

  /// Set when a new tooth reaches the middle (age) and when the jaw shuts on one (chosen).
  int age = 5, chosen = -1;

  /// Set by [step] when a tooth passed the middle outside the film (a selection haptic).
  bool ticked = false;

  double get blinkPhase => (now + blinkBase) % 4.2;

  /// Whether a frame is needed outside the film.
  bool get settling =>
      dragging ||
      v.abs() > 1e-5 ||
      (target - off).abs() > 1e-5 ||
      now - jawT < .7 ||
      blinkPhase < .14;

  void step(double wall, {required bool auto, required bool reduced}) {
    wall = math.min(.5, math.max(0.0, wall));
    final dt = math.min(wall, .05);
    now += wall;
    ticked = false;
    var j = 0.0;
    if (auto &&
        !reduced &&
        !dragging &&
        now - lastTouch > 3.5 &&
        (scripted || (off - 2).abs() < .002)) {
      if (!scripted) {
        scripted = true;
        loopT = .2;
      }
      final previous = off;
      loopT = (loopT + wall) % MonsterAgePickerMotion.loop;
      off = MonsterAgePickerMotion.scriptOff(loopT);
      v = (off - previous) / math.max(dt, .001);
      target = off.roundToDouble();
      j = MonsterAgePickerMotion.scriptJaw(loopT);
    } else {
      scripted = false;
      if (!dragging) {
        final k = reduced ? 600.0 : 220.0;
        final c = 2 * .9 * math.sqrt(k);
        v += (k * (target - off) - c * v) * dt;
        off += v * dt;
      }
      j = reduced
          ? (now - jawT < .25 ? 1 : 0)
          : MonsterAgePickerMotion.chomp(now - jawT);
    }
    final tick = off.round();
    if (tick != lastTick) {
      lastTick = tick;
      if (!scripted) ticked = true;
      age = tick.clamp(0, 11) + 3;
      chosen = -1;
    }
    if (j > .5 && jaw <= .5) chosen = off.round();
    jaw = j;
    look = reduced ? 0 : (v / 6).clamp(-1.0, 1.0);
    final bp = blinkPhase;
    blink = bp < .14 ? math.sin(bp / .14 * math.pi) : 0;
  }

  void panStart() {
    dragging = true;
    scripted = false;
    _off0 = off;
  }

  /// [translation] and [velocity] in points and points per second along the row.
  void panUpdate(double translation, double velocity) {
    var value = _off0 - translation / 60;
    if (value < 0) value = -(1 - math.exp(value)) * .5;
    if (value > 11) value = 11 + (1 - math.exp(-(value - 11))) * .5;
    v = -velocity / 60;
    off = value;
    lastTouch = now;
  }

  void panEnd(double velocity) {
    if (!dragging) return;
    dragging = false;
    target = (off - velocity / 60 * .18).round().clamp(0, 11).toDouble();
    v = -velocity / 60;
    lastTouch = now;
  }

  /// A tap [dx] points from the middle of the mouth.
  void tap(double dx) {
    target = (off + dx / 60).round().clamp(0, 11).toDouble();
    scripted = false;
    lastTouch = now;
  }

  void stepAge(int delta) {
    target = (target + delta).clamp(0, 11).toDouble();
    scripted = false;
    lastTouch = now;
  }

  void chomp() {
    jawT = now;
    scripted = false;
    lastTouch = now;
  }
}
