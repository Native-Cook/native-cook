import 'dart:math' as math;
import 'dart:typed_data';

// A run of dominoes standing on a table, each a rigid tile that tips about its leading bottom edge.
// A port, step for step, of Swift's `DominoChainSim.swift` (itself the React Native `dominoSim.ts`).

abstract final class DominoChainSize {
  static const double t = 7;
  static const double h = 40;
  static const double w = 20;
  static const double spacing = 21;
  static const int maxDominoes = 96;

  static const double gravity = 2600;
  static const double transfer = .82;
  static const double leanPush = .7;
  static const double bounce = .18;
  static const double push = 3.6;

  static const double popTime = .34;
  static const double popDrop = 34;
  static const double riseTime = .42;
  static const double riseStagger = .028;
  static const double sinkTime = .26;
  static const double sinkStagger = .012;

  static final double beta = math.atan(t / h);
  static final double alpha = (3 * gravity) / (2 * math.sqrt(t * t + h * h));
  static const double flat = math.pi / 2;
}

/// Ease out with a little overshoot.
double dominoChainEaseOutBack(double t) {
  final k = math.min(1.0, math.max(0.0, t));
  const c = 1.7;
  final u = k - 1;
  return 1 + (c + 1) * u * u * u + c * u * u;
}

typedef _S = DominoChainSize;

class DominoChainRun {
  static const int standing = 0, falling = 1, leaning = 2, down = 3, rising = 4;

  int count = 0;
  final x = Float64List(_S.maxDominoes);
  final z = Float64List(_S.maxDominoes);
  final hx = Float64List(_S.maxDominoes);
  final hz = Float64List(_S.maxDominoes);
  final gap = Float64List(_S.maxDominoes);
  final tilt = Float64List(_S.maxDominoes);
  final spin = Float64List(_S.maxDominoes);
  final state = Uint8List(_S.maxDominoes);
  final born = Float64List(_S.maxDominoes);
  final sink = Float64List(_S.maxDominoes)
    ..fillRange(0, _S.maxDominoes, double.infinity);
  final riseFrom = Float64List(_S.maxDominoes);
  final riseAt = Float64List(_S.maxDominoes);
  final pipsA = Int32List(_S.maxDominoes);
  final pipsB = Int32List(_S.maxDominoes);
  double time = 0;
  int hits = 0;
  bool gentle = false;
  int seed = 0x2d0e1f;

  /// xorshift32 on the run's seed.
  double _random() {
    var s = seed;
    s = (s ^ (s << 13)) & 0xFFFFFFFF;
    s ^= s >> 17;
    s = (s ^ (s << 5)) & 0xFFFFFFFF;
    seed = s;
    return s / 4294967296;
  }

  double sinkAll() {
    var end = time;
    for (var i = 0; i < count; i++) {
      final at = time + i * _S.sinkStagger;
      if (sink[i] > at) sink[i] = at;
      end = math.max(end, sink[i] + _S.sinkTime);
    }
    return end;
  }

  bool add(double x, double z, double hx, double hz, double delay) {
    if (count >= _S.maxDominoes) return false;
    final i = count;
    this.x[i] = x;
    this.z[i] = z;
    this.hx[i] = hx;
    this.hz[i] = hz;
    tilt[i] = 0;
    spin[i] = 0;
    state[i] = 0;
    born[i] = time + delay;
    sink[i] = double.infinity;
    gap[i] = double.infinity;
    pipsA[i] = (_random() * 7).floor();
    pipsB[i] = (_random() * 7).floor();
    if (i > 0) gap[i - 1] = _hypot(x - this.x[i - 1], z - this.z[i - 1]);
    count = i + 1;
    return true;
  }

  void aim(int i, double hx, double hz) {
    this.hx[i] = hx;
    this.hz[i] = hz;
  }

  bool push(int i, double w) {
    if (i < 0 || i >= count || state[i] != 0) return false;
    state[i] = 1;
    spin[i] = w;
    return true;
  }

  bool get anyFallen {
    for (var i = 0; i < count; i++) {
      if (state[i] != 0) return true;
    }
    return false;
  }

  bool get busy {
    for (var i = 0; i < count; i++) {
      final s = state[i];
      if (s == 1 || s == 4) return true;
      if (time < born[i] + _S.popTime) return true;
      if (sink[i] != double.infinity) return true;
    }
    return false;
  }

  void raise({required bool gentle}) {
    var k = 0;
    this.gentle = gentle;
    for (var i = count - 1; i >= 0; i--) {
      if (state[i] != 0) {
        state[i] = 4;
        riseFrom[i] = tilt[i];
        riseAt[i] = time + (gentle ? 0 : k * _S.riseStagger);
        spin[i] = 0;
        k += 1;
      }
    }
  }

  double _leanOn(int i, double next) {
    final s = (gap[i] * math.cos(next) - _S.t) / _S.h;
    if (s >= 1) return _S.flat + 1;
    return next + math.asin(math.max(-1.0, s));
  }

  void step(double dt) {
    time += dt;
    for (var i = count - 1; i >= 0; i--) {
      final st = state[i];
      if (st == 1) {
        var torque = math.sin(tilt[i] - _S.beta);
        if (i > 0 && state[i - 1] == 2)
          torque +=
              _S.leanPush * math.max(0.0, math.sin(tilt[i - 1] - _S.beta));
        var w = spin[i] + _S.alpha * torque * dt;
        var a = tilt[i] + w * dt;
        if (a <= 0) {
          a = 0;
          w = 0;
          state[i] = 0;
        }
        final hasNext = i + 1 < count && sink[i + 1] == double.infinity;
        final contact = hasNext ? _leanOn(i, tilt[i + 1]) : _S.flat + 1;
        if (hasNext && contact <= _S.flat && a >= contact) {
          a = contact;
          state[i] = 2;
          hits += 1;
          if (state[i + 1] == 0) {
            state[i + 1] = 1;
            spin[i + 1] = math.max(w * _S.transfer, 1);
          }
          w = 0;
        } else if (a >= _S.flat) {
          a = _S.flat;
          w = -w * _S.bounce;
          if (w.abs() < .3) {
            w = 0;
            state[i] = 3;
          }
          hits += 1;
        }
        tilt[i] = a;
        spin[i] = w;
      } else if (st == 2) {
        if (i + 1 < count) {
          tilt[i] = math.min(_S.flat, _leanOn(i, tilt[i + 1]));
        } else {
          state[i] = 1;
        }
      } else if (st == 4) {
        final p = (time - riseAt[i]) / _S.riseTime;
        if (p >= 1) {
          tilt[i] = 0;
          state[i] = 0;
        } else if (p > 0) {
          tilt[i] =
              riseFrom[i] *
              (1 - (gentle ? p * (2 - p) : dominoChainEaseOutBack(p)));
        }
      }
    }
    if (count > 0 &&
        sink[0] != double.infinity &&
        time >= sink[count - 1] + _S.sinkTime)
      count = 0;
  }

  // The last `pop` result, kept in fields so the frame loop allocates nothing.
  double popLift = 0, popScale = 1, popAlpha = 1;

  /// Height a domino is drawn at (popping in from above), its scale and opacity, into pop*.
  void pop(int i) {
    final p = (time - born[i]) / _S.popTime;
    var lift = 0.0, scale = 1.0, alpha = 1.0;
    if (p < 1) {
      final k = math.max(0.0, p);
      final e = dominoChainEaseOutBack(k);
      lift = _S.popDrop * (1 - k) * (1 - k);
      scale = .7 + .3 * e;
      alpha = math.min(1, k * 3);
    }
    final q = (time - sink[i]) / _S.sinkTime;
    if (q > 0) {
      final k = math.min(1.0, q);
      scale *= 1 - .3 * k;
      alpha *= 1 - k;
      lift -= 6 * k;
    }
    popLift = lift;
    popScale = scale;
    popAlpha = alpha;
  }
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

/// A point along a polyline: position and heading.
class DominoChainPoint {
  double x = 0, z = 0, hx = 1, hz = 0;
}

abstract final class DominoChainPath {
  static (List<double>, List<double>) spiral({
    required double cx,
    required double cz,
    required double outer,
    required double inner,
    required double turns,
    required double start,
  }) {
    final xs = <double>[], zs = <double>[];
    const steps = 360;
    for (var k = 0; k <= steps; k++) {
      final t = k / steps;
      final r = outer + (inner - outer) * t;
      final a = start + t * turns * math.pi * 2;
      xs.add(cx + math.cos(a) * r);
      zs.add(cz + math.sin(a) * r);
    }
    return (xs, zs);
  }

  /// Where along a polyline arc length [s] falls, written into [out].
  static DominoChainPoint point(
    List<double> xs,
    List<double> zs,
    double s,
    DominoChainPoint out,
  ) {
    final n = math.min(xs.length, zs.length);
    if (n == 0) {
      out
        ..x = 0
        ..z = 0
        ..hx = 1
        ..hz = 0;
      return out;
    }
    var left = s;
    for (var k = 1; k < n; k++) {
      final dx = xs[k] - xs[k - 1];
      final dz = zs[k] - zs[k - 1];
      final len = _hypot(dx, dz);
      if (left <= len || k == n - 1) {
        final u = len > 0 ? math.min(1.0, left / len) : 0.0;
        out
          ..x = xs[k - 1] + dx * u
          ..z = zs[k - 1] + dz * u
          ..hx = len > 0 ? dx / len : 1
          ..hz = len > 0 ? dz / len : 0;
        return out;
      }
      left -= len;
    }
    out
      ..x = xs[0]
      ..z = zs[0]
      ..hx = 1
      ..hz = 0;
    return out;
  }

  static double length(List<double> xs, List<double> zs) {
    var total = 0.0;
    final n = math.min(xs.length, zs.length);
    for (var k = 1; k < n; k++) {
      total += _hypot(xs[k] - xs[k - 1], zs[k] - zs[k - 1]);
    }
    return total;
  }
}
