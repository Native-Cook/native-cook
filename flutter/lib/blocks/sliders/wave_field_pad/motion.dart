import 'dart:math' as math;
import 'dart:typed_data';

/// Design numbers (Swift's `WaveFieldPadMetrics`, points on a 402 pt wide page).
abstract final class WaveFieldPadMetrics {
  static const double width = 402, padX = 24, padY = 356, side = 354;
  static const double puckRadius = 44, range = 266;
  static const double loop = 9;

  /// Design-point limit along each wall normal.
  static const double maximumOvershoot = 14;

  static double band(double raw) {
    if (raw > 1) {
      return 1 +
          maximumOvershoot *
              _tanh((raw - 1) * range / maximumOvershoot) /
              range;
    }
    if (raw < 0) {
      return -maximumOvershoot * _tanh(-raw * range / maximumOvershoot) / range;
    }
    return raw;
  }

  static double unband(double shown) {
    final over = shown > 1
        ? (shown - 1) * range
        : shown < 0
        ? -shown * range
        : 0.0;
    if (over <= 0) return shown;
    final q = math.min(over / maximumOvershoot, 1 - 1e-12);
    final rawOver = maximumOvershoot * .5 * (_log1p(q) - _log1p(-q)) / range;
    return shown > 1 ? 1 + rawOver : -rawOver;
  }

  /// The raw pad position (u, v) of a point in pad-local design points.
  static (double, double) rawUV(double x, double y) =>
      ((x - puckRadius) / range, 1 - (y - puckRadius) / range);
}

typedef _K = WaveFieldPadMetrics;

double _tanh(double x) {
  final e = math.exp(-2 * x.abs());
  final t = (1 - e) / (1 + e);
  return x < 0 ? -t : t;
}

double _log1p(double x) => math.log(1 + x);

double _clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

double _segment(double t, double a, double b) => _clamp01((t - a) / (b - a));

/// Swift's `WaveFieldPadFrame.bezier`: a CSS cubic bezier solved by six Newton steps.
double wfpBezier(double x1, double y1, double x2, double y2, double k) {
  if (k <= 0) return 0;
  if (k >= 1) return 1;
  var t = k;
  for (var i = 0; i < 6; i++) {
    final x =
        3 * (1 - t) * (1 - t) * t * x1 +
        3 * (1 - t) * t * t * x2 +
        t * t * t -
        k;
    final dx =
        3 * (1 - t) * (1 - t) * x1 +
        6 * (1 - t) * t * (x2 - x1) +
        3 * t * t * (1 - x2);
    if (dx.abs() < .000001) break;
    t = _clamp01(t - x / dx);
  }
  return 3 * (1 - t) * (1 - t) * t * y1 + 3 * (1 - t) * t * t * y2 + t * t * t;
}

double _easeOut(double x) => wfpBezier(.2, .8, .2, 1, x);

double _spring(
  double t,
  double from,
  double to,
  double damping,
  double stiffness,
) {
  if (t <= 0) return from;
  final w = math.sqrt(stiffness), z = damping / (2 * w);
  final wd = w * math.sqrt(math.max(.001, 1 - z * z)), x = from - to;
  return to +
      math.exp(-z * w * t) *
          (x * math.cos(wd * t) + (z * w * x) / wd * math.sin(wd * t));
}

/// One ring ripple: origin in pad points, age in seconds, amplitude (0 = none).
class WaveFieldPadRipple {
  WaveFieldPadRipple(this.x, this.y, this.age, this.amplitude, this.slot);
  double x, y, age, amplitude;
  int slot;
}

/// Everything one picture needs (Swift's `WaveFieldPadFrame`). Reused, never reallocated per frame.
class WaveFieldPadFrame {
  double u = .5, v = .5, dentU = .5, dentV = .5;
  double press = 0, settle = 0, ring = 0, lock = 0, beat = 0;
  double time = 0, velX = 0, velY = 0;
  bool reduced = false;
  double puckScale = 1, halo = .38, flash = 0;

  /// The two ripple slots as the shader takes them: (x, y, age, amplitude), (0, 0, 9, 0) when empty.
  final rip0 = Float64List.fromList(const [0, 0, 9, 0]);
  final rip1 = Float64List.fromList(const [0, 0, 9, 0]);

  double get hz =>
      (1 + 6.9 * ((_clamp01(u) + _clamp01(v)) / 2 - .5)).clamp(.5, 4.2);

  double get localX => 44 + u * 266;
  double get localY => 44 + (1 - v) * 266;
  double get wallX => (math.max(0.0, u - 1) - math.max(0.0, -u)) * 266 * .8;
  double get wallY => (math.max(0.0, -v) - math.max(0.0, v - 1)) * 266 * .8;

  void clearRipples() {
    rip0.setAll(0, const [0, 0, 9, 0]);
    rip1.setAll(0, const [0, 0, 9, 0]);
  }

  void setRipple(int slot, double x, double y, double age, double amplitude) {
    final r = slot == 0 ? rip0 : rip1;
    r[0] = x;
    r[1] = y;
    r[2] = age;
    r[3] = amplitude;
  }

  /// The puck's path through the loop, banded (Swift's unsampled frame).
  static (double, double) puckAt(double raw) {
    final t = _wrap(raw);
    double pu, pv;
    if (t < .42) {
      pu = .5;
      pv = .5;
    } else if (t < 1.9) {
      (pu, pv) = _curve(.5, .5, .58, .8, .8, .78, _segment(t, .42, 1.9));
    } else if (t < 3.3) {
      pu = .8;
      pv = .78;
    } else if (t < 4.6) {
      (pu, pv) = _curve(.8, .78, .6, .36, .22, .24, _segment(t, 3.3, 4.6));
    } else if (t < 5.4) {
      pu = .22;
      pv = .24;
    } else if (t < 5.75) {
      final k = 1 - math.pow(1 - _segment(t, 5.4, 5.75), 3).toDouble();
      pu = .22 + .84 * k;
      pv = .24 + .31 * k;
    } else if (t < 6.8) {
      pu = _spring(t - 5.75, 1.06, .9, 15.1, 93.4);
      pv = _spring(t - 5.75, .55, .56, 15.1, 93.4);
    } else if (t <= 8.2) {
      pu = _spring(t - 6.8, _spring(1.05, 1.06, .9, 15.1, 93.4), .5, 19, 195);
      pv = _spring(t - 6.8, _spring(1.05, .55, .56, 15.1, 93.4), .5, 19, 195);
    } else {
      pu = .5;
      pv = .5;
    }
    return (_K.band(pu), _K.band(pv));
  }

  static double hzOf(double u, double v) =>
      (1 + 6.9 * ((_clamp01(u) + _clamp01(v)) / 2 - .5)).clamp(.5, 4.2);

  /// Fills this frame with the loop at [raw] seconds (Swift's `frame(at:)`), plus [beatOffset].
  void setLoop(double raw, {double beatOffset = 0}) {
    final t = _wrap(raw);
    final (pu, pv) = puckAt(t);
    u = pu;
    v = pv;
    final tb = _tables;
    dentU = _sample(tb.$1, t);
    dentV = _sample(tb.$2, t);
    beat = _sample(tb.$3, t) + beatOffset;
    if (t < 1.9) {
      settle = 0;
    } else if (t < 2.8) {
      settle = wfpBezier(.3, .35, .25, 1, _segment(t, 1.9, 2.8));
    } else if (t < 3.3) {
      settle = 1;
    } else if (t < 3.6) {
      settle = 1 - wfpBezier(.32, 0, .67, 0, _segment(t, 3.3, 3.6));
    } else if (t < 4.6) {
      settle = 0;
    } else if (t < 5.3) {
      settle = wfpBezier(.3, .35, .25, 1, _segment(t, 4.6, 5.3));
    } else if (t < 5.55) {
      settle = 1 - wfpBezier(.32, 0, .67, 0, _segment(t, 5.4, 5.55));
    } else if (t < 7.7) {
      settle = 0;
    } else if (t < 8.4) {
      settle = wfpBezier(.3, .35, .25, 1, _segment(t, 7.7, 8.4));
    } else if (t < 8.7) {
      settle = 1 - wfpBezier(.32, 0, .67, 0, _segment(t, 8.4, 8.7));
    } else {
      settle = 0;
    }
    if (t < .3) {
      press = 0;
    } else if (t < .42) {
      press = _easeOut(_segment(t, .3, .42));
    } else if (t < 1.9) {
      press = 1;
    } else if (t < 2.2) {
      press = 1 - _easeOut(_segment(t, 1.9, 2.2));
    } else if (t < 3.18) {
      press = 0;
    } else if (t < 3.3) {
      press = _easeOut(_segment(t, 3.18, 3.3));
    } else if (t < 4.6) {
      press = 1;
    } else if (t < 4.9) {
      press = 1 - _easeOut(_segment(t, 4.6, 4.9));
    } else if (t < 5.28) {
      press = 0;
    } else if (t < 5.4) {
      press = _easeOut(_segment(t, 5.28, 5.4));
    } else if (t < 5.52) {
      press = 1 - _easeOut(_segment(t, 5.4, 5.52));
    } else {
      press = 0;
    }
    ring = t > 2.8 && t < 3.3 ? _segment(t, 2.8, 3.3) : 0;
    if (t >= 2.8 && t < 3.6) {
      lock =
          _easeOut(_segment(t, 2.8, 2.88)) *
          (1 - wfpBezier(.32, 0, .67, 0, _segment(t, 3.3, 3.45)));
    } else if (t >= 5.2 && t < 5.6) {
      lock =
          _easeOut(_segment(t, 5.2, 5.3)) *
          (1 - wfpBezier(.32, 0, .67, 0, _segment(t, 5.4, 5.5)));
    } else if (t >= 8.2 && t < 8.7) {
      lock =
          _easeOut(_segment(t, 8.2, 8.3)) *
          (1 - wfpBezier(.32, 0, .67, 0, _segment(t, 8.4, 8.55)));
    } else {
      lock = 0;
    }
    time = t;
    reduced = false;
    final humWindow = math.max(
      t > 1.9 && t < 3.3 ? math.sin(math.pi * _segment(t, 1.9, 3.3)) : 0.0,
      math.max(
        t > 4.6 && t < 5.4 ? math.sin(math.pi * _segment(t, 4.6, 5.4)) : 0.0,
        t > 7.7 && t < 8.6 ? math.sin(math.pi * _segment(t, 7.7, 8.6)) : 0.0,
      ),
    );
    final blip = t >= 6.8 && t < 7.16
        ? .08 * math.sin(math.pi * _segment(t, 6.8, 7.16))
        : 0.0;
    final hum = .012 * humWindow * math.sin(2 * math.pi * 3 * t);
    puckScale = 1 - .06 * press + blip + hum;
    halo =
        .38 +
        .17 * press +
        .06 * (1 - math.cos(2 * math.pi * 6 * t / 9)) * (1 - press) +
        .07 * humWindow;
    flash = ring > 0 ? math.sin(math.pi * ring) : 0;
    final (qu, qv) = puckAt(t - 1 / 60);
    velX = (u - qu) * 266 * 60;
    velY = -(v - qv) * 266 * 60;
    clearRipples();
    final wallTime = 5.4 + .35 * (1 - math.pow(1 - (1 - .22) / .84, 1 / 3));
    final wallV = .24 + .31 * ((1 - .22) / .84);
    _loopRipple(t, 0, wallTime, 354, 44 + (1 - wallV) * 266, 10);
    _loopRipple(t, 1, 6.8, 44 + .9 * 266, 44 + .44 * 266, 8);
    _loopRipple(t, 1, 8.4, 177, 177, 8);
  }

  void _loopRipple(
    double t,
    int slot,
    double start,
    double x,
    double y,
    double amplitude,
  ) {
    final age = t - start;
    if (age >= 0 && age < .6) {
      setRipple(slot, x, y, age, amplitude * (1 - _easeOut(age / .6)));
    }
  }

  static double _wrap(double t) => ((t % _K.loop) + _K.loop) % _K.loop;

  static (double, double) _curve(
    double ax,
    double ay,
    double cx,
    double cy,
    double bx,
    double by,
    double x,
  ) {
    final q = wfpBezier(.65, 0, .35, 1, x), m = 1 - q;
    return (
      m * m * ax + 2 * m * q * cx + q * q * bx,
      m * m * ay + 2 * m * q * cy + q * q * by,
    );
  }

  static double _sample(Float64List table, double t) {
    final f = _wrap(t) / .005;
    final i = math.min(f.floor(), 1799);
    final k = f - i;
    return table[i] + (table[i + 1] - table[i]) * k;
  }

  /// The dent's lagging follower and the wave's beat through one loop (Swift's `tables`).
  static final (Float64List, Float64List, Float64List) _tables = () {
    final us = Float64List(1801),
        vs = Float64List(1801),
        beats = Float64List(1801);
    var x = .5, y = .5, vx = 0.0, vy = 0.0, acc = 0.0;
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i <= 1800; i++) {
        if (pass == 1) {
          us[i] = x;
          vs[i] = y;
        }
        if (i == 1800) break;
        if (pass == 1) {
          final (pu, pv) = puckAt((i + .5) * .005);
          acc += hzOf(pu, pv) * .005;
          beats[i + 1] = acc;
        }
        for (var j = 0; j < 5; j++) {
          final (pu, pv) = puckAt(i * .005 + j * .001);
          vx += (-110 * (x - pu) - 11 * vx) * .001;
          vy += (-110 * (y - pv) - 11 * vy) * .001;
          x += vx * .001;
          y += vy * .001;
        }
      }
    }
    final whole = 2 * (acc / 2).roundToDouble();
    for (var i = 0; i <= 1800; i++) {
      beats[i] = beats[i] * whole / acc;
    }
    return (us, vs, beats);
  }();
}

enum WaveFieldPadMotion { idle, drag, release, home }

/// The finger's pad (Swift's `WaveFieldPadLive`): the same substepped forces, events counted for haptics.
class WaveFieldPadLive {
  WaveFieldPadLive();

  /// Takes the loop over at the frame it shows ([frame] at t, [previous] at t - 1/60).
  WaveFieldPadLive.from(
    WaveFieldPadFrame frame,
    WaveFieldPadFrame previous, {
    bool reduced = false,
  }) {
    u = _K.unband(frame.u);
    v = _K.unband(frame.v);
    du = frame.dentU;
    dv = frame.dentV;
    dvu = (frame.dentU - previous.dentU) * 60;
    dvv = (frame.dentV - previous.dentV) * 60;
    beat = frame.beat;
    press = frame.press;
    lock = frame.lock;
    settle = inverseSettle(frame.settle);
    still = frame.settle > 0 ? .25 : 0;
    anchorX = frame.u * 266;
    anchorY = frame.v * 266;
    formed = frame.settle > .99;
    ticks = frame.settle > 0 ? 7 : 0;
    ring = frame.ring;
    flash = frame.ring > 0 ? frame.ring * .5 : -1;
    velX = frame.velX;
    velY = frame.velY;
    for (var slot = 0; slot < 2; slot++) {
      final r = slot == 0 ? frame.rip0 : frame.rip1;
      if (r[3] <= 0) continue;
      final decay = 1 - wfpBezier(.2, .8, .2, 1, math.min(r[2] / .6, .999));
      ripples.add(
        WaveFieldPadRipple(
          r[0],
          r[1],
          r[2],
          r[3] / math.max(decay, .000001),
          slot,
        ),
      );
    }
    time = frame.time;
    lastTouch = time;
    setReduced(reduced);
  }

  WaveFieldPadMotion motion = WaveFieldPadMotion.idle;
  double u = .5, v = .5, vu = 0, vv = 0;
  double du = .5, dv = .5, dvu = 0, dvv = 0;
  double fingerX = .5, fingerY = .5, offX = 0, offY = 0;
  double press = 0, settle = 0, still = 0, beat = 0, lock = 0;
  double ring = 0, flash = -1, blip = -1;
  double time = 0, lastTouch = 0;
  double velX = 0, velY = 0;
  final ripples = <WaveFieldPadRipple>[];
  int nextSlot = 0;
  double anchorX = 133, anchorY = 133;
  bool returning = false, formed = false, insideWall = true, reduced = false;
  int ticks = 0;
  int selectionEvents = 0, lightEvents = 0, softEvents = 0, wallEvents = 0;

  /// Under Reduce Motion the picture rests once the sand has formed and nothing is held.
  bool get resting =>
      reduced &&
      motion == WaveFieldPadMotion.idle &&
      settle >= 1 &&
      lock >= 1 &&
      blip < 0;

  static final List<double> tickThresholds = () {
    var sum = 0.0;
    return [for (var i = 0; i < 7; i++) (sum += .09 - .05 * i / 6) / .9];
  }();

  static double easing(double x) => wfpBezier(.3, .35, .25, 1, x);

  static double inverseSettle(double x) {
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (easing(mid) < x) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  void setReduced(bool enabled) {
    if (enabled != reduced) {
      settle = enabled ? easing(settle) : inverseSettle(settle);
    }
    reduced = enabled;
    if (enabled) {
      ripples.clear();
      ring = 0;
      flash = -1;
      blip = -1;
      press = 0;
      if (motion != WaveFieldPadMotion.drag) {
        if (motion == WaveFieldPadMotion.home) {
          u = .5;
          v = .5;
        }
        motion = WaveFieldPadMotion.idle;
      }
      u = _clamp01(u);
      v = _clamp01(v);
      vu = 0;
      vv = 0;
      du = u;
      dv = v;
      dvu = 0;
      dvv = 0;
      velX = 0;
      velY = 0;
    }
  }

  void addRipple(double x, double y, double amplitude) {
    if (reduced || amplitude < .3) return;
    ripples
      ..removeWhere((r) => r.slot == nextSlot)
      ..add(WaveFieldPadRipple(x, y, 0, amplitude, nextSlot));
    nextSlot = 1 - nextSlot;
  }

  double get _shownU => _K.band(u);
  double get _shownV => _K.band(v);

  void down(double x, double y) {
    offX = x - u;
    offY = y - v;
    fingerX = x;
    fingerY = y;
    motion = WaveFieldPadMotion.drag;
    returning = false;
    lastTouch = time;
    softEvents++;
    addRipple(44 + x * 266, 44 + (1 - y) * 266, 8);
  }

  void move(double x, double y) {
    fingerX = x;
    fingerY = y;
    lastTouch = time;
  }

  void release(double velocityU, double velocityV) {
    vu = reduced ? 0 : velocityU;
    vv = reduced ? 0 : velocityV;
    motion = reduced ? WaveFieldPadMotion.idle : WaveFieldPadMotion.release;
    lastTouch = time;
    addRipple(
      44 + _shownU * 266,
      44 + (1 - _shownV) * 266,
      math.min(6, math.sqrt(vu * vu + vv * vv) * 266 / 250),
    );
  }

  void home() {
    motion = reduced ? WaveFieldPadMotion.idle : WaveFieldPadMotion.home;
    returning = false;
    lastTouch = time;
    blip = reduced ? -1 : 0;
    addRipple(44 + _shownU * 266, 44 + (1 - _shownV) * 266, 8);
    if (reduced) {
      u = .5;
      v = .5;
      du = u;
      dv = v;
      vu = 0;
      vv = 0;
    }
  }

  void adjust(double mix, double intensity) {
    u = _clamp01(u + mix);
    v = _clamp01(v + intensity);
    vu = 0;
    vv = 0;
    motion = WaveFieldPadMotion.idle;
    lastTouch = time;
    returning = false;
    selectionEvents++;
  }

  static (double, double) _throwAxis(double x, double velocity, double h) {
    final a = x > 1
        ? -93.4 * (x - 1) - 15.1 * velocity
        : x < 0
        ? -93.4 * x - 15.1 * velocity
        : 0.0;
    var speed = velocity + a * h;
    if (x >= 0 && x <= 1) speed *= math.pow(.994, h * 1000);
    return (x + speed * h, speed);
  }

  /// Four force substeps per display tick, as Swift; [elapsed] is the frame's time.
  void step(double elapsed, {required bool autoplayAllowed}) {
    final dt = elapsed.clamp(0.0, .05);
    if (dt <= 0) return;
    final oldU = _shownU, oldV = _shownV;
    final oldHz = WaveFieldPadFrame.hzOf(oldU, oldV);
    time += dt;
    if (autoplayAllowed &&
        motion != WaveFieldPadMotion.drag &&
        time - lastTouch > 2 &&
        !returning) {
      motion = WaveFieldPadMotion.home;
      returning = true;
    }
    if (reduced) {
      if (motion == WaveFieldPadMotion.drag) {
        u = fingerX;
        v = fingerY;
      }
      u = _clamp01(u);
      v = _clamp01(v);
      vu = 0;
      vv = 0;
    } else if (motion == WaveFieldPadMotion.drag) {
      final k = math.exp(-dt / .045);
      offX *= k;
      offY *= k;
      final nu = fingerX - offX, nv = fingerY - offY;
      vu = (vu + (nu - u) / dt) * .5;
      vv = (vv + (nv - v) / dt) * .5;
      u = nu;
      v = nv;
    } else if (motion == WaveFieldPadMotion.release ||
        motion == WaveFieldPadMotion.home) {
      for (var i = 0; i < 4; i++) {
        final h = dt / 4;
        if (motion == WaveFieldPadMotion.home) {
          vu += (-195 * (u - .5) - 19 * vu) * h;
          vv += (-195 * (v - .5) - 19 * vv) * h;
          u += vu * h;
          v += vv * h;
        } else {
          final x = _throwAxis(u, vu, h), y = _throwAxis(v, vv, h);
          u = x.$1;
          vu = x.$2;
          v = y.$1;
          vv = y.$2;
        }
      }
      if (motion == WaveFieldPadMotion.home &&
          (u - .5).abs() < .0015 &&
          (v - .5).abs() < .0015 &&
          vu.abs() < .01 &&
          vv.abs() < .01) {
        u = .5;
        v = .5;
        vu = 0;
        vv = 0;
        motion = WaveFieldPadMotion.idle;
      } else if (motion == WaveFieldPadMotion.release &&
          u >= 0 &&
          u <= 1 &&
          v >= 0 &&
          v <= 1 &&
          vu.abs() * 266 < 8 &&
          vv.abs() * 266 < 8) {
        motion = WaveFieldPadMotion.idle;
      }
    }
    final outside = u < 0 || u > 1 || v < 0 || v > 1;
    if (outside && insideWall && motion != WaveFieldPadMotion.drag) {
      var px = 44 + _shownU * 266, py = 44 + (1 - _shownV) * 266;
      if (u > 1) px = 354;
      if (u < 0) px = 0;
      if (v > 1) py = 0;
      if (v < 0) py = 354;
      addRipple(
        px,
        py,
        math.min(10, 3 + math.sqrt(vu * vu + vv * vv) * 266 / 200),
      );
      wallEvents++;
    }
    insideWall = !outside;
    final su = _shownU, sv = _shownV;
    for (var i = 0; i < 4; i++) {
      final h = dt / 4;
      dvu += (-110 * (du - su) - 11 * dvu) * h;
      dvv += (-110 * (dv - sv) - 11 * dvv) * h;
      du += dvu * h;
      dv += dvv * h;
    }
    if (reduced) {
      du = su;
      dv = sv;
      dvu = 0;
      dvv = 0;
    }
    press +=
        ((motion == WaveFieldPadMotion.drag && !reduced ? 1.0 : 0.0) - press) *
        (1 - math.exp(-dt / .03));
    final hz = WaveFieldPadFrame.hzOf(su, sv);
    if (motion == WaveFieldPadMotion.drag ||
        motion == WaveFieldPadMotion.release) {
      if ((oldU - .5) * (su - .5) < 0 || (oldV - .5) * (sv - .5) < 0) {
        selectionEvents++;
      }
      if ((oldHz - 1.5) * (hz - 1.5) < 0) lightEvents++;
    }
    final vx = (su - oldU) * 266 / dt, vy = -(sv - oldV) * 266 / dt;
    velX += (vx - velX) * .35;
    velY += (vy - velY) * .35;
    if (reduced) {
      velX = 0;
      velY = 0;
    }
    still = math.sqrt(vx * vx + vy * vy) < 12 ? still + dt : 0;
    final s0 = settle, px = su * 266, py = sv * 266;
    if (!returning && still >= .25) {
      anchorX = px;
      anchorY = py;
      settle = math.min(1, settle + dt / (reduced ? .2 : .9));
    } else if (returning ||
        math.sqrt(
              (px - anchorX) * (px - anchorX) + (py - anchorY) * (py - anchorY),
            ) >
            6) {
      settle = math.max(0, settle - dt / (reduced ? .2 : .3));
      if (!returning && ticks > 0 && s0 > 0 && settle < s0) {
        ticks = 0;
        lightEvents++;
      }
    }
    if (settle > s0 && ticks < 7 && settle >= tickThresholds[ticks]) {
      ticks++;
      selectionEvents++;
    }
    if (settle >= 1 && !formed) {
      formed = true;
      softEvents++;
      if (!reduced) {
        ring = .0001;
        flash = 0;
      }
    } else if (settle < .5) {
      formed = false;
    }
    if (ring > 0) {
      ring += dt / .5;
      if (ring >= 1) ring = 0;
    }
    if (flash >= 0) {
      flash += dt;
      if (flash > .5) flash = -1;
    }
    lock = formed ? math.min(1, lock + dt / .08) : math.max(0, lock - dt / .15);
    // Reduce Motion: the wave holds still (Swift keeps it running), so the picture can rest.
    if (!reduced) beat += hz * dt;
    for (final r in ripples) {
      r.age += dt;
    }
    ripples.removeWhere((r) => r.age >= .6);
    if (blip >= 0) {
      blip += dt;
      if (blip > .36) blip = -1;
    }
  }

  /// Writes the live picture into [f].
  void frameInto(WaveFieldPadFrame f) {
    f
      ..u = _shownU
      ..v = _shownV
      ..dentU = du
      ..dentV = dv
      ..press = reduced ? 0 : press
      ..settle = reduced ? settle : easing(settle)
      ..ring = reduced ? 0 : ring
      ..lock = lock
      ..beat = beat
      ..time = time
      ..velX = velX
      ..velY = velY
      ..reduced = reduced;
    f.clearRipples();
    if (!reduced) {
      for (final r in ripples) {
        f.setRipple(
          r.slot,
          r.x,
          r.y,
          r.age,
          r.amplitude * (1 - wfpBezier(.2, .8, .2, 1, math.min(r.age / .6, 1))),
        );
      }
    }
    final hum = .012 * f.settle * math.sin(2 * math.pi * 3 * time);
    final pop = blip >= 0 ? .08 * math.sin(math.pi * blip / .36) : 0.0;
    final breath = reduced
        ? 0.0
        : .06 * (1 - math.cos(2 * math.pi * 6 * time / 9)) * (1 - press);
    f
      ..puckScale = reduced ? 1 : (1 - .06 * press + pop + hum)
      ..halo = .38 + .17 * press + .07 * f.settle + breath
      ..flash = flash >= 0 && !reduced ? math.sin(math.pi * flash / .5) : 0;
  }
}
