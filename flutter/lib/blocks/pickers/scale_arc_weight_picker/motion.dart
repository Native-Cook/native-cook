import 'dart:math' as math;

/// The numbers of the Swift `Metrics` enum: the card, the dial, the springs and the loop.
abstract final class ScaleArcWeightMetrics {
  /// The card, and the room for its shadow round it.
  static const width = 340.0, height = 356.0, radius = 32.0, bleed = 44.0;
  static const titleY = 38.0, messageY = 67.0;
  // The kg / lbs switch.
  static const switchY = 110.0, switchW = 96.0, switchH = 28.0;
  // The two boxes with today's weight and the target.
  static const boxY = 162.0, boxW = 54.0, boxH = 48.0, boxGap = 84.0;
  static const triangleY = 198.0;

  /// The dial is the top of a circle of [dialR] whose highest point is at [dialY].
  static const dialY = 214.0, dialR = 380.0, band = 90.0;

  /// Degrees between two units, and the points a finger travels for one unit.
  static const pitch = 2.6, unitArc = 16.6;
  static const longEvery = 5;
  static const pound = 2.2046;

  /// The simulation's step, in seconds, and the longest a frame is counted as.
  static const tick = 1.0 / 240, longestFrame = .25;
  static const settleK = 60.0, settleC = 15.0;

  /// A released dial rests this many seconds of its speed further on.
  static const coast = .25;

  /// A held dial follows the finger this closely, in seconds.
  static const grip = .03;
  static const needleK = 180.0, needleC = 11.0;
  static const lean = 1.2, drag = .06, swing = 36.0;
  static const bobK = 500.0, bobC = 22.0, knock = 60.0;
  static const pulseK = 300.0, pulseC = 20.0, swell = 1.2;
  static const knobK = 320.0, knobC = 26.0;
  static const convertTime = .7;

  // autoPlay (seconds). Each turn: when it starts, the units from the first target, how long it takes.
  static const loop = 8.0, backTime = .8;
  static const scriptAt = [1.0, 2.7, 4.5, 5.9];
  static const scriptOffset = [6, -6, -13, 0];
  static const scriptTime = [.9, 1.1, .6, 1.0];

  /// After a touch the loop waits this long before it starts over.
  static const resumeAfter = 2.0;

  /// Simulation steps in one loop (1920).
  static final loopTicks = (loop / tick).round();

  /// The script's turns as step indices within the loop.
  static final scriptTicks = [for (final at in scriptAt) (at / tick).round()];
}

typedef _M = ScaleArcWeightMetrics;

enum ScaleArcWeightMode { held, gliding, free }

/// Cubic ease-in-out, for the dial's set courses.
double scaleArcWeightInOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

/// Everything that moves, stepped in fixed 1/240 s steps (Swift's `ScaleArcWeightPickerSim`).
class ScaleArcWeightSim {
  // The frame: the weight under the needle and today's weight in the unit shown, the switch's knob
  // (0 kg … 1 lbs), the needle's lean in degrees, the triangle's bob in points, the box's swell.
  double value = 70, current = 60, knob = 0, needle = 0, bob = 0, pulse = 0;
  bool pounds = false;

  /// The dial was last moved by a finger, not by the script.
  bool byHand = false;

  ScaleArcWeightMode mode = ScaleArcWeightMode.free;
  int lowKg = 30, highKg = 200;
  double goal = 70, speed = 0;
  double from = 0, to = 0, currentFrom = 0, currentTo = 0;
  double elapsed = 0, duration = 0, grabbed = 0;
  bool settling = false;
  double heading = 1;
  int whole = 70;
  double knobSpeed = 0, needleSpeed = 0, bobSpeed = 0, pulseSpeed = 0;

  double get low =>
      pounds ? (lowKg * _M.pound).roundToDouble() : lowKg.toDouble();
  double get high =>
      pounds ? (highKg * _M.pound).roundToDouble() : highKg.toDouble();
  double _clampRange(double v) => math.min(math.max(v, low), high);

  void copyFrom(ScaleArcWeightSim o) {
    value = o.value;
    current = o.current;
    knob = o.knob;
    needle = o.needle;
    bob = o.bob;
    pulse = o.pulse;
    pounds = o.pounds;
    byHand = o.byHand;
    mode = o.mode;
    lowKg = o.lowKg;
    highKg = o.highKg;
    goal = o.goal;
    speed = o.speed;
    from = o.from;
    to = o.to;
    currentFrom = o.currentFrom;
    currentTo = o.currentTo;
    elapsed = o.elapsed;
    duration = o.duration;
    grabbed = o.grabbed;
    settling = o.settling;
    heading = o.heading;
    whole = o.whole;
    knobSpeed = o.knobSpeed;
    needleSpeed = o.needleSpeed;
    bobSpeed = o.bobSpeed;
    pulseSpeed = o.pulseSpeed;
  }

  void reset(int current, int target, {int low = 30, int high = 200}) {
    lowKg = low;
    highKg = high;
    value = target.toDouble();
    this.current = current.toDouble();
    pounds = false;
    knob = needle = bob = pulse = 0;
    goal = value;
    whole = target;
    mode = ScaleArcWeightMode.free;
    byHand = false;
    heading = 1;
    settle();
  }

  void grab() {
    mode = ScaleArcWeightMode.held;
    byHand = true;
    grabbed = value;
  }

  /// The finger has moved [points] to the right since it came down: the ticks go with it.
  void drag(double points) {
    if (mode != ScaleArcWeightMode.held) return;
    goal = _clampRange(grabbed - points / _M.unitArc);
  }

  /// The finger lifted at [points] a second: the dial coasts on and rests on a whole unit.
  void release(double points) {
    if (mode != ScaleArcWeightMode.held) return;
    mode = ScaleArcWeightMode.free;
    speed = -points / _M.unitArc;
    goal = _clampRange((value + speed * _M.coast).roundToDouble());
    settling = true;
  }

  /// One unit up or down, for the accessibility action.
  void nudge(double units) {
    mode = ScaleArcWeightMode.free;
    byHand = true;
    goal = _clampRange(goal.roundToDouble() + units);
    settling = true;
  }

  /// Sends the dial to [target] by itself, easing in and out.
  void glide(double target, double seconds) {
    byHand = false;
    _course(_clampRange(target), current, seconds);
  }

  /// Shows the same weights in the other unit: the dial spins to the new numbers.
  void convert(bool toPounds) {
    if (toPounds == pounds) return;
    byHand = false;
    final factor = toPounds ? _M.pound : 1 / _M.pound;
    pounds = toPounds;
    _course(
      _clampRange((goal.roundToDouble() * factor).roundToDouble()),
      (current.roundToDouble() * factor).roundToDouble(),
      _M.convertTime,
    );
  }

  void _course(double value, double current, double seconds) {
    mode = ScaleArcWeightMode.gliding;
    from = this.value;
    to = value;
    currentFrom = this.current;
    currentTo = current;
    goal = value;
    elapsed = 0;
    duration = seconds;
    settling = true;
  }

  /// One step of [h] seconds.
  void move(double h) {
    final before = value;
    switch (mode) {
      case ScaleArcWeightMode.held:
        value += (goal - value) * (1 - math.exp(-h / _M.grip));
        speed = (value - before) / h;
      case ScaleArcWeightMode.gliding:
        elapsed += h;
        final t = math.min(1.0, elapsed / math.max(duration, .001));
        final eased = scaleArcWeightInOut(t);
        value = from + (to - from) * eased;
        current = currentFrom + (currentTo - currentFrom) * eased;
        speed = (value - before) / h;
        if (t >= 1) {
          mode = ScaleArcWeightMode.free;
          speed = 0;
        }
      case ScaleArcWeightMode.free:
        speed += (_M.settleK * (goal - value) - _M.settleC * speed) * h;
        value += speed * h;
    }

    if (speed.abs() > .5) heading = speed > 0 ? 1 : -1;
    // Each unit that passes under the needle knocks the triangle.
    final unit = value.round();
    if (unit != whole) {
      whole = unit;
      bobSpeed -= _M.knock;
    }
    // At rest: the needle gets a push the way the dial was going, and the box swells.
    if (settling &&
        mode == ScaleArcWeightMode.free &&
        (goal - value).abs() < .02 &&
        speed.abs() < .4) {
      settling = false;
      needleSpeed -= heading * _M.swing;
      pulseSpeed += _M.swell;
    }

    // The needle is dragged along by the dial while it turns.
    final lean = math.min(math.max(-speed * _M.drag, -_M.lean), _M.lean);
    needleSpeed +=
        (_M.needleK * (lean - needle) - _M.needleC * needleSpeed) * h;
    needle += needleSpeed * h;
    bobSpeed += (-_M.bobK * bob - _M.bobC * bobSpeed) * h;
    bob = math.min(math.max(bob + bobSpeed * h, -3), 3);
    pulseSpeed += (-_M.pulseK * pulse - _M.pulseC * pulseSpeed) * h;
    pulse += pulseSpeed * h;
    knobSpeed +=
        (_M.knobK * ((pounds ? 1 : 0) - knob) - _M.knobC * knobSpeed) * h;
    knob += knobSpeed * h;
  }

  /// Under Reduce Motion every change is a jump.
  void settle() {
    if (mode == ScaleArcWeightMode.gliding) {
      current = currentTo;
      mode = ScaleArcWeightMode.free;
    }
    if (mode == ScaleArcWeightMode.free) value = goal.roundToDouble();
    speed = 0;
    settling = false;
    whole = value.round();
    knob = pounds ? 1 : 0;
    knobSpeed = needle = needleSpeed = bob = bobSpeed = pulse = pulseSpeed = 0;
  }

  /// Whether anything still moves visibly (the clock may sleep when false).
  bool get active =>
      mode != ScaleArcWeightMode.free ||
      settling ||
      (goal - value).abs() > 1e-4 ||
      speed.abs() > 1e-3 ||
      needle.abs() + needleSpeed.abs() > 1e-4 ||
      bob.abs() + bobSpeed.abs() > 1e-4 ||
      pulse.abs() + pulseSpeed.abs() > 1e-5 ||
      ((pounds ? 1 : 0) - knob).abs() + knobSpeed.abs() > 1e-4;
}

/// The autoplay film: a simulation stepped in fixed steps, with the script's turns fired on their
/// step. It starts from the state one silent loop leaves, so every loop starts the same way.
class ScaleArcWeightFilm {
  ScaleArcWeightFilm(this.currentKg, this.targetKg) {
    sim.reset(currentKg, targetKg);
    for (var i = 0; i < _M.loopTicks; i++) {
      step();
    }
    start.copyFrom(sim);
    index = 0;
  }

  final int currentKg, targetKg;
  final sim = ScaleArcWeightSim();
  final start = ScaleArcWeightSim();

  /// The step within the loop, 0 ..< loopTicks.
  int index = 0;

  void restart() {
    sim.copyFrom(start);
    index = 0;
  }

  void step() {
    for (var k = 0; k < _M.scriptTicks.length; k++) {
      if (_M.scriptTicks[k] == index) {
        sim.glide((targetKg + _M.scriptOffset[k]).toDouble(), _M.scriptTime[k]);
      }
    }
    sim.move(_M.tick);
    index++;
    if (index >= _M.loopTicks) index = 0;
  }

  /// The film at loop time [t] (a fresh replay from the loop's start).
  void seek(double t) {
    restart();
    final steps = ((t % _M.loop) / _M.tick).round() % _M.loopTicks;
    for (var i = 0; i < steps; i++) {
      step();
    }
  }
}
