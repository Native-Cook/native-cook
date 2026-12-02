import 'dart:math' as math;

/// One drawn frame: the honey amount (1...5, fractional while it eases), the flow phase, the
/// number's pop and the number shown.
class HoneyFrame {
  double amount = 2, flow = 0, pop = 1;
  int number = 2;
  bool still = false;

  void set(double amount, double flow, double pop, int number, bool still) {
    this.amount = amount;
    this.flow = flow;
    this.pop = pop;
    this.number = number;
    this.still = still;
  }
}

/// Swift's `HoneyDrizzleStepperMotion`, line by line: autoplay is analytic in loop time;
/// interaction carries the current flow phase through the return to the loop.
class HoneyDrizzleStepperMotion {
  static const loop = 6.0;

  final out = HoneyFrame();
  int mode = 0;
  double last = -1, start = -1, flowFrom = 0, carry = 1000;
  double amount = 2, flow = 0, popAge = 1000, dragFrom = 2;
  double e0 = 2, e1 = 2, age = -1, idle = 0;
  bool dragging = false, homing = false;
  int touches = 0, shown = 2, ticks = 0;

  static double _io(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;

  static double amountAt(double t) {
    if (t < .6) return 2;
    if (t < 2.4) return 2 + 3 * _io((t - .6) / 1.8);
    if (t < 3.4) return 5;
    if (t < 5) return 5 - 3 * _io((t - 3.4) / 1.6);
    return 2;
  }

  static double inverse(double y) =>
      y < .5 ? math.sqrt(y / 2) : 1 - math.sqrt((1 - y) / 2);

  static const _thresholds = [1 / 6, .5, 5 / 6];
  static final changes = [
    for (final y in _thresholds) .6 + 1.8 * inverse(y),
    for (final y in _thresholds) 3.4 + 1.6 * inverse(y),
  ];

  static double changedAgo(double t) {
    var best = 1000.0;
    for (final c in changes) {
      if (c <= t && t - c < best) best = t - c;
    }
    return best;
  }

  static double pop(double age) {
    if (age >= .25) return 1;
    final k = 1 - age / .25;
    return 1 + .12 * k * k * k;
  }

  static void loopFrame(
    HoneyFrame f,
    double time, [
    double offset = 0,
    double carried = 1000,
  ]) {
    final t = time.remainder(loop), a = amountAt(t);
    f.set(
      a,
      (t + offset).remainder(loop),
      pop(math.min(changedAgo(t), carried)),
      a.round(),
      false,
    );
  }

  void takeOver() {
    if (mode != 0) return;
    final since = start < 0 ? 0.0 : last - start, t = since.remainder(loop);
    mode = 1;
    amount = amountAt(t);
    flow = (t + flowFrom).remainder(loop);
    popAge = math.min(changedAgo(t), carry + since);
    shown = amount.round();
    age = -1;
  }

  void easeTo(double to) {
    e0 = amount;
    e1 = to;
    age = 0;
  }

  void touchDown() {
    takeOver();
    touches += 1;
    idle = 0;
    homing = false;
  }

  void touchUp() {
    touches = math.max(0, touches - 1);
    idle = 0;
  }

  void dragStart() {
    takeOver();
    dragging = true;
    homing = false;
    age = -1;
    dragFrom = amount;
  }

  void dragTo(double dy) {
    if (dragging) amount = (dragFrom - dy / 60).clamp(1.0, 5.0);
  }

  void dragEnd() {
    if (!dragging) return;
    dragging = false;
    idle = 0;
    easeTo(amount.roundToDouble());
  }

  void stepBy(int dir) {
    takeOver();
    idle = 0;
    homing = false;
    final to = ((age >= 0 ? e1 : amount.roundToDouble()) + dir).clamp(1.0, 5.0);
    if (to != amount) easeTo(to);
  }

  /// The value a semantic or button step lands on.
  int get target => age >= 0 ? e1.round() : out.number;

  void setStill(bool still) {
    if (still && mode != 2) {
      amount = mode == 0 ? 2 : amount.roundToDouble();
      mode = 2;
      age = -1;
      dragging = false;
      shown = amount.round();
      out.set(amount, 0, 1, shown, true);
    } else if (!still && mode == 2) {
      mode = 0;
      start = -1;
      flowFrom = 0;
      carry = 1000;
      amount = 2;
      age = -1;
    }
  }

  void step(double now, {required bool autoPlay}) {
    final dt = last < 0 ? 0.0 : (now - last).clamp(0.0, .05);
    if (mode == 0) {
      if (autoPlay) {
        last = now;
        if (start < 0) start = now;
        final since = now - start;
        loopFrame(out, since, flowFrom, carry + since);
        return;
      }
      // Pause from the frame on screen before advancing the live clock by dt.
      takeOver();
    }
    last = now;
    if (mode != 2) flow = (flow + dt).remainder(loop);
    if (!dragging && age >= 0) {
      age = math.min(.3, age + dt);
      final k = 1 - age / .3;
      amount = e0 + (e1 - e0) * (1 - k * k * k);
      if (age >= .3) {
        amount = e1;
        age = -1;
      }
    }
    final moving = dragging || age >= 0;
    popAge += dt;
    final n = amount.round();
    if (n != shown) {
      shown = n;
      popAge = 0;
      if (!homing) ticks += 1;
    }
    out.set(
      amount,
      mode == 2 ? 0 : flow,
      mode == 2 ? 1 : pop(popAge),
      n,
      mode == 2,
    );
    if (touches > 0 || moving) {
      if (!homing) idle = 0;
      if (moving) return;
    }
    if (touches > 0) return;
    idle += dt;
    if (!autoPlay || mode == 2 || idle < 2) return;
    if (amount != 2) {
      homing = true;
      easeTo(2);
      return;
    }
    mode = 0;
    homing = false;
    start = now;
    flowFrom = flow.remainder(1.5);
    carry = popAge;
    loopFrame(out, 0, flowFrom, carry);
  }
}
