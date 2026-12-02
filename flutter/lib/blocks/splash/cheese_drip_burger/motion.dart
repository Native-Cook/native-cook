import 'dart:math' as math;
import 'dart:typed_data';

/// Timing and the cheese model of Cheese Drip Burger (Swift's `CheeseDripBurgerMotion`). Every
/// value is a pure function of the loop time `t` (0 ..< loop) and, for touch, of the clock;
/// nothing accumulates per frame.
abstract final class CheeseDripMotion {
  static const loop = 8.0;

  // MARK: helpers

  static double clamp(double v, [double a = 0, double b = 1]) =>
      math.min(math.max(v, a), b);
  static double mod(double a, double b) => a % b;
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInCubic(double x) => x * x * x;
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;
  static double lerp(double a, double b, double f) => a + (b - a) * f;
  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  // MARK: cheese layout (burger space: points inside the 372 pt image square)

  static const imageSize = 372.0;

  /// Index 0: the lower slice (between the patties); 1: the upper slice (under the lettuce).
  static const layers = [
    CheeseLayer(173, 132, 261, .06, 1.5, 9, [
      CheeseDrip(-.98, 20, 16, 44),
      CheeseDrip(-.66, 30, 22, 80),
      CheeseDrip(-.36, 22, 10, 24),
      CheeseDrip(-.06, 34, 26, 70),
      CheeseDrip(.26, 24, 14, 56),
      CheeseDrip(.52, 30, 20, 80),
      CheeseDrip(.76, 20, 10, 24),
      CheeseDrip(.98, 20, 15, 50),
    ]),
    CheeseLayer(196, 114, 218, -.026, 1.5, 8, [
      CheeseDrip(-.97, 18, 12, 40),
      CheeseDrip(-.60, 28, 18, 56),
      CheeseDrip(-.25, 20, 9, 34),
      CheeseDrip(.08, 30, 20, 58),
      CheeseDrip(.42, 22, 11, 40),
      CheeseDrip(.72, 26, 16, 54),
      CheeseDrip(.98, 18, 12, 38),
    ]),
  ];

  /// The puddle at the base of the bun.
  static const puddleY = 358.0;
  static const puddleCX = 187.0;

  // MARK: loop timeline

  /// Melt of one drip (0 rest … 1 peak): builds 1.6 → 4.3 s, holds, sets back 5.0 → 7.0 s.
  static double meltLoop(double t, double delay) {
    final up = easeInOutCubic(seg(t, 1.6 + delay, 4.3 + delay * .5));
    final down = easeInOutCubic(seg(t, 5.0 + delay * .6, 7.0));
    return up * (1 - down);
  }

  /// Per-drip delay, seeded.
  static double delay(int layer, int drip) =>
      hash((layer * 17 + drip).toDouble() + 3) * .35;

  static const rows = 3;

  /// How lit row i of the giant word stack is (0 faint … 1 yellow).
  static double rowLit(double t, int i) {
    final up = easeOutCubic(seg(t, 1.2 + .09 * i, 1.75 + .09 * i));
    final down = easeInOutCubic(seg(t, 3.5 + .07 * i, 4.3 + .07 * i));
    return up * (1 - down);
  }

  /// How far row i still slides in (pt).
  static double rowSlide(double t, int i) {
    final up = easeOutCubic(seg(t, 1.2 + .09 * i, 1.75 + .09 * i));
    return (1 - up) * 70 * (i.isEven ? -1 : 1);
  }

  static const loopEvents = [CheeseEvent(0, 2, 4.15), CheeseEvent(0, 6, 4.6)];

  static const pinchLead = .6;
  static const eventTail = 1.4;
  static const gravity = 1100.0;

  // MARK: drop-in (tap)

  static const fallTime = .42;
  static const fallFrom = -560.0;

  /// Burger offset (pt) and scale (x, y) at τ s after a tap; (0, 1, 1) at rest.
  static (double, double, double) dropIn(double tau) {
    if (tau < 0 || tau > 2.5) return (0, 1, 1);
    if (tau < fallTime) {
      final f = tau / fallTime;
      return (fallFrom * (1 - f * f), 1 - .04 * f, 1 + .05 * f);
    }
    final s =
        math.exp(-6.9 * (tau - fallTime)) * math.cos(10.5 * (tau - fallTime));
    return (0, 1 + .09 * s, 1 - .12 * s);
  }

  /// Extra drip length (pt) after the impact: the cheese jiggles.
  static double jiggle(double tau) {
    final d = tau - fallTime;
    if (d < 0 || d > 2.0) return 0;
    return 16 * math.exp(-4.5 * d) * math.sin(13 * d);
  }

  /// Drip length at melt m with its ambient wobble.
  static double dripLength(
    CheeseDrip d,
    double m,
    double ambient,
    double seed,
  ) {
    final k = 1 + (hash(seed) * 3).floorToDouble();
    final wob =
        1.2 *
        math.sin(2 * math.pi * k * ambient / loop + seed * 6.1) *
        (.4 + m);
    return d.rest + (d.peak - d.rest) * m + wob;
  }

  /// The whole cheese at one moment, written into [f]. `melts[layer][drip]` comes from the loop
  /// and touch; [events] are the active drops with the seconds since their t0.
  static void frame(
    CheeseFrame f,
    List<Float64List> melts,
    ActiveEvents events,
    double ambient,
    double jig,
  ) {
    var sum = 0.0, n = 0.0;
    for (var li = 0; li < layers.length; li++) {
      final layer = layers[li];
      for (var di = 0; di < layer.drips.length; di++) {
        final d = layer.drips[di];
        final m = melts[li][di];
        sum += m;
        n += 1;
        final seed = (li * 31 + di).toDouble();
        final x = layer.cx + d.u * layer.half;
        var length =
            dripLength(d, m, ambient, seed) + jig * (.5 + hash(seed + 9));
        var r = d.w * .5 * (.8 + .12 * m);
        var neck = .35 * m;
        for (var i = 0; i < events.count; i++) {
          if (events.layer[i] != li || events.drip[i] != di) continue;
          final dt = events.dt[i];
          if (dt < 0) {
            final q = easeInCubic(clamp((dt + pinchLead) / pinchLead));
            length += 18 * q;
            r *= 1 + .25 * q;
            neck = lerp(neck, .92, q);
          } else {
            // The bulb has gone: the drip snaps back and regrows.
            final back = .5 * math.exp(-4.5 * dt) * math.cos(8 * dt);
            length *= 1 - math.max(0, back);
            neck = lerp(neck, .5, math.exp(-6 * dt));
          }
        }
        f.drips[li][di]
          ..x = x
          ..y0 = layer.edge(x)
          ..w = d.w
          ..length = math.max(length, 3)
          ..r = r
          ..neck = neck;
      }
    }
    f.melt = n > 0 ? sum / n : 0;

    // Falling drops and their landing bumps.
    f.dropCount = 0;
    f.bumpCount = 0;
    for (var i = 0; i < events.count; i++) {
      final dt = events.dt[i];
      if (dt < 0) continue;
      final el = events.layer[i], ed = events.drip[i];
      final layer = layers[el];
      final d = layer.drips[ed];
      final m = melts[el][ed];
      final seed = (el * 31 + ed).toDouble();
      final x = layer.cx + d.u * layer.half;
      final r0 = d.w * .5 * (.8 + .12 * m) * 1.18;
      final start = layer.edge(x) + dripLength(d, m, ambient, seed) + 18;
      final double target;
      final int targetLayer;
      if (el == 1) {
        final below = layers[0];
        target = below.edge(x) + below.band + 4;
        targetLayer = 0;
      } else {
        target = puddleY + 2;
        targetLayer = 2;
      }
      // y = start + v0·dt + g·dt²/2 reaches target − r0 at dtLand.
      const v0 = 20.0;
      final dist = math.max(0.0, target - r0 - start);
      final dtLand = (-v0 + math.sqrt(v0 * v0 + 2 * gravity * dist)) / gravity;
      if (dt < dtLand) {
        final y = start + v0 * dt + .5 * gravity * dt * dt;
        final v = v0 + gravity * dt;
        final st = math.min(v / 1100, .45);
        f.addDrop(x, y, r0 / math.sqrt(1 + st), r0 * (1 + st));
      } else {
        final dl = dt - dtLand;
        final sink = easeOutCubic(clamp(dl / .2));
        if (sink < 1) {
          final rr = r0 * (1 - sink);
          f.addDrop(x, target - r0 + sink * r0 * .6, rr * (1 + .6 * sink), rr);
        }
        final env = dl < .08 ? dl / .08 : math.exp(-(dl - .08) * 3.2);
        f.addBump(targetLayer, x, 6 * env * (el == 0 ? 1.3 : 1));
      }
    }
  }
}

/// One slice of cheese: its front edge is the line y(x) = y + slope·(x − cx) (measured on the
/// photo), with a slight bow of [sag].
class CheeseLayer {
  const CheeseLayer(
    this.cx,
    this.half,
    this.y,
    this.slope,
    this.sag,
    this.band,
    this.drips,
  );
  final double cx, half, y, slope, sag;

  /// Drape thickness at rest (pt).
  final double band;
  final List<CheeseDrip> drips;

  double edge(double x) {
    final u = (x - cx) / half;
    return y + slope * (x - cx) + sag * (1 - u * u);
  }
}

/// A drip hanging from the slice edge at u (−1 … 1): its width, rest and peak length.
class CheeseDrip {
  const CheeseDrip(this.u, this.w, this.rest, this.peak);
  final double u, w, rest, peak;
}

/// A drop: the drip at [drip] of [layer] necks down and lets go of its bulb at [t0].
class CheeseEvent {
  const CheeseEvent(this.layer, this.drip, this.t0);
  final int layer, drip;
  final double t0;
}

/// The active drops of one frame (event and seconds since its t0), in fixed storage.
class ActiveEvents {
  static const capacity = 32;
  final layer = Int32List(capacity), drip = Int32List(capacity);
  final dt = Float64List(capacity);
  int count = 0;

  void add(CheeseEvent e, double since) {
    if (count == capacity) return;
    layer[count] = e.layer;
    drip[count] = e.drip;
    dt[count] = since;
    count++;
  }
}

class DripShape {
  double x = 0, y0 = 0, w = 0, length = 0, r = 0, neck = 0;
}

class DropShape {
  double x = 0, y = 0, rx = 0, ry = 0;
}

/// A landing bump; layer 2 is the puddle.
class Bump {
  int layer = 0;
  double x = 0, amp = 0;
}

/// The cheese geometry of one frame, reused from frame to frame.
class CheeseFrame {
  static const capacity = 32;
  final drips = [
    for (final l in CheeseDripMotion.layers)
      [for (final _ in l.drips) DripShape()],
  ];
  final drops = [for (var i = 0; i < capacity; i++) DropShape()];
  final bumps = [for (var i = 0; i < capacity; i++) Bump()];
  int dropCount = 0, bumpCount = 0;

  /// The mean melt, for the band and the puddle.
  double melt = 0;

  void addDrop(double x, double y, double rx, double ry) {
    if (dropCount == capacity) return;
    drops[dropCount++]
      ..x = x
      ..y = y
      ..rx = rx
      ..ry = ry;
  }

  void addBump(int layer, double x, double amp) {
    if (bumpCount == capacity) return;
    bumps[bumpCount++]
      ..layer = layer
      ..x = x
      ..amp = amp;
  }
}

/// Touch state (Swift's `CheeseDripBurgerTouch`): a plain class read by the painter.
class CheeseDripTouch {
  static const heatMax = 1.35;
  static const idle = 2.0;

  /// The long drips that take turns letting go while the finger holds.
  static const holdOrder = [
    (0, 2), (0, 5), (0, 6), (0, 1), (0, 4), (0, 0), (0, 7), (0, 3), //
  ];

  bool touching = false;
  bool _running = true; // the loop runs (autoPlay and no touch in the last 2 s)
  double _base = 0; // clock at loop time 0
  double _pressClock = -100, _releaseClock = -100;
  final _carry = _zeros(), _released = _zeros();
  final _rowCarry = Float64List(CheeseDripMotion.rows);
  final events = <CheeseEvent>[]; // clock-based drops
  double _nextDrop = 0;
  int _dropCursor = 0;
  double dropInClock = -100;

  static List<Float64List> _zeros() => [
    for (final l in CheeseDripMotion.layers) Float64List(l.drips.length),
  ];

  /// Fresh storage for [melts].
  static List<Float64List> meltStorage() => _zeros();

  /// Loop time; resumes at 0 two seconds after the last touch. Null outside autoplay.
  double? loopTime(double clock, bool autoPlay) {
    if (!autoPlay) return null;
    if (!_running) {
      if (touching || clock < _releaseClock + idle) return null;
      _running = true;
      _base = _releaseClock + idle;
    }
    return CheeseDripMotion.mod(clock - _base, CheeseDripMotion.loop);
  }

  double _heat(double clock) =>
      touching ? heatMax * (1 - math.exp(-.8 * (clock - _pressClock))) : 0;

  double _setDecay(double clock) =>
      math.exp(-1.1 * math.max(0, clock - _releaseClock));

  /// Melt of every drip at a clock time, written into [out].
  void melts(double clock, double? t, List<Float64List> out) {
    final h = _heat(clock);
    final decay = _setDecay(clock);
    for (var li = 0; li < out.length; li++) {
      for (var di = 0; di < out[li].length; di++) {
        final loopM = t == null
            ? 0.0
            : CheeseDripMotion.meltLoop(t, CheeseDripMotion.delay(li, di));
        out[li][di] = touching
            ? math.max(_carry[li][di], h)
            : math.max(loopM, _released[li][di] * decay);
      }
    }
  }

  double rowLit(double clock, double? t, int i) {
    final loopL = t == null ? 0.0 : CheeseDripMotion.rowLit(t, i);
    return math.max(
      loopL,
      _rowCarry[i] * math.exp(-2.5 * math.max(0, clock - _pressClock)),
    );
  }

  /// Active drops: loop events from the loop time, touch events from the clock.
  void activeEvents(double clock, double? t, ActiveEvents out) {
    out.count = 0;
    if (t != null) {
      for (final e in CheeseDripMotion.loopEvents) {
        final dt = t - e.t0;
        if (dt > -CheeseDripMotion.pinchLead &&
            dt < CheeseDripMotion.eventTail) {
          out.add(e, dt);
        }
      }
    }
    for (final e in events) {
      final dt = clock - e.t0;
      if (dt > -CheeseDripMotion.pinchLead && dt < CheeseDripMotion.eventTail) {
        out.add(e, dt);
      }
    }
  }

  /// Schedules the next drop while the finger holds; true when one was just scheduled.
  bool update(double clock) {
    events.removeWhere((e) => clock - e.t0 > CheeseDripMotion.eventTail);
    if (!touching ||
        clock - _pressClock <= .9 ||
        clock < _nextDrop - CheeseDripMotion.pinchLead) {
      return false;
    }
    final (l, d) = holdOrder[_dropCursor % holdOrder.length];
    _dropCursor++;
    events.add(CheeseEvent(l, d, _nextDrop));
    _nextDrop += .85;
    return true;
  }

  void begin(double clock, bool autoPlay) {
    if (touching) return;
    final t = loopTime(clock, autoPlay);
    melts(clock, t, _carry);
    for (var i = 0; i < CheeseDripMotion.rows; i++) {
      _rowCarry[i] = rowLit(clock, t, i);
    }
    // Drops already under way keep going on the clock.
    if (t != null) {
      for (final e in CheeseDripMotion.loopEvents) {
        if (t - e.t0 > -CheeseDripMotion.pinchLead &&
            t - e.t0 < CheeseDripMotion.eventTail) {
          events.add(CheeseEvent(e.layer, e.drip, clock + (e.t0 - t)));
        }
      }
    }
    touching = true;
    _running = false;
    _pressClock = clock;
    _nextDrop = clock + 1.5;
  }

  void end(double clock) {
    if (!touching) return;
    melts(clock, null, _released);
    touching = false;
    _releaseClock = clock;
  }

  void dropIn(double clock) => dropInClock = clock;

  /// Clock time after which nothing moves any more (outside autoplay).
  double get restsAfter {
    var last = 0.0;
    for (final e in events) {
      last = math.max(last, e.t0);
    }
    return math.max(
      math.max(_releaseClock + 6, dropInClock + 2.6),
      (events.isEmpty ? 0 : last) + CheeseDripMotion.eventTail,
    );
  }
}
