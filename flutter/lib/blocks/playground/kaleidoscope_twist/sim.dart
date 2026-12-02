import 'dart:math' as math;
import 'dart:typed_data';

/// The object cell's constants (KaleidoscopeTwistConst).
abstract final class KtConst {
  static const tick = 1.0 / 60;
  static const maxTicks = 3;
  static const substeps = 4;
  static const passes = 2;
  static const cellR = 120.0;
  static const gravity = 820.0;
  static const air = .7;
  static const bounce = .28;
  static const wallBounce = .22;
  static const friction = .3;
  static const wallGrip = .3;
  static const rollRate = 14.0;
  static const startPieces = 52;
  static const maxPieces = 64;
  static const growTime = .35;
  static const bead = 0, shard = 1, seed = 2;
  static const tones = 8;
  static const spinDrag = 1.6;
  static const turnStiffness = 26.0;
  static const turnDamping = 10.2;
  static const segStiffness = 90.0;
  static const segDamping = 15.0;
  static const segMin = 6.0;
  static const segMax = 12.0;
  static const irisRate = 3.2;
  static const loop = 14.0;
  static const irisOpen = .9;
  static const irisCloseFrom = 12.9;
  static const irisCloseTo = 13.5;
  static const resetAt = 13.7;
  static const resumeAt = 1.0;
  static const turnKeys = <(double, double)>[
    (0, 0),
    (1.0, 0),
    (4.2, 200),
    (6.2, 200),
    (9.6, 420),
    (14, 420),
  ];
  static const shakes = [4.6, 10.3];
  static const shakeSpeed = 300.0;
  static const segKeys = <(double, double)>[(5.2, 12), (8.4, 6), (11.2, 8)];
  static const segStart = 8.0;
}

typedef _K = KtConst;

/// Glass beads and shards loose in a round chamber, stepped at 60 Hz (KaleidoscopeTwistSim, step
/// for step): gravity turning with the chamber, air drag, pairwise contacts and the round wall, the
/// self-playing script (turn, two shakes, mirror counts, the iris over the loop's seam).
class KtSim {
  KtSim._();

  /// A fresh chamber: the pieces scattered and left to settle for three seconds (cached per seed).
  factory KtSim(int seed, {required bool looping, required bool reduced}) {
    final settled = _settled[seed] ??= KtSim._settle(seed);
    return KtSim._()
      .._copyFrom(settled)
      ..looping = looping
      ..reduced = reduced;
  }

  static final _settled = <int, KtSim>{};

  KtSim._settle(int seed) {
    final s = seed & 0xFFFFFFFF;
    this.seed = s == 0 ? 1 : s;
    for (var i = 0; i < _K.startPieces; i++) {
      final k = i % 4 == 3
          ? _K.shard
          : i % 5 == 1
          ? _K.seed
          : i % 7 == 2
          ? _K.shard
          : _K.bead;
      final a = random() * math.pi * 2;
      final d = math.sqrt(random()) * (_K.cellR - 22);
      _pushPiece(math.cos(a) * d, math.sin(a) * d, k);
    }
    for (var i = 0; i < 180; i++) {
      _physics();
    }
    for (var i = 0; i < count; i++) {
      vx[i] = vy[i] = spin[i] = 0;
    }
    restCount = count;
    nextSlot = count;
    for (var i = 0; i < count; i++) {
      _rx[i] = x[i];
      _ry[i] = y[i];
      _rr[i] = r[i];
      _rang[i] = ang[i];
      _rkind[i] = kind[i];
      _rtone[i] = tone[i];
      _rshape[i] = shape[i];
    }
  }

  static const _n = _K.maxPieces;
  int count = 0;
  final x = Float64List(_n),
      y = Float64List(_n),
      vx = Float64List(_n),
      vy = Float64List(_n);
  final r = Float64List(_n),
      ang = Float64List(_n),
      spin = Float64List(_n),
      born = Float64List(_n);
  final kind = Int32List(_n), tone = Int32List(_n), shape = Int32List(_n);
  final _rx = Float64List(_n),
      _ry = Float64List(_n),
      _rr = Float64List(_n),
      _rang = Float64List(_n);
  final _rkind = Int32List(_n), _rtone = Int32List(_n), _rshape = Int32List(_n);
  int restCount = 0;
  int seed = 1;
  double time = 0, clock = 0, hold = 0;
  bool looping = false, reduced = false;
  double angle = 0, angVel = 0, turnBase = 0;
  bool dragging = false;
  double seg = _K.segStart, segVel = 0, segTarget = _K.segStart;
  bool pinching = false;
  double iris = 0;
  int nextSlot = 0;

  void _copyFrom(KtSim o) {
    count = o.count;
    for (final (a, b) in [
      (x, o.x),
      (y, o.y),
      (vx, o.vx),
      (vy, o.vy),
      (r, o.r),
      (ang, o.ang),
      (spin, o.spin),
      (born, o.born),
    ]) {
      a.setAll(0, b);
    }
    for (final (a, b) in [(kind, o.kind), (tone, o.tone), (shape, o.shape)]) {
      a.setAll(0, b);
    }
    _rx.setAll(0, o._rx);
    _ry.setAll(0, o._ry);
    _rr.setAll(0, o._rr);
    _rang.setAll(0, o._rang);
    _rkind.setAll(0, o._rkind);
    _rtone.setAll(0, o._rtone);
    _rshape.setAll(0, o._rshape);
    restCount = o.restCount;
    seed = o.seed;
    nextSlot = o.nextSlot;
    born.fillRange(0, _n, -10);
  }

  /// xorshift32 on the state's seed, in [0, 1).
  double random() {
    var v = seed;
    v ^= (v << 13) & 0xFFFFFFFF;
    v ^= v >> 17;
    v ^= (v << 5) & 0xFFFFFFFF;
    seed = v;
    return v / 4294967296;
  }

  /// Every piece back where it settled at the start, still.
  void restore() {
    count = restCount;
    x.setAll(0, _rx);
    y.setAll(0, _ry);
    r.setAll(0, _rr);
    ang.setAll(0, _rang);
    kind.setAll(0, _rkind);
    tone.setAll(0, _rtone);
    shape.setAll(0, _rshape);
    vx.fillRange(0, _n, 0);
    vy.fillRange(0, _n, 0);
    spin.fillRange(0, _n, 0);
    born.fillRange(0, _n, -10);
    angle = angVel = turnBase = 0;
    seg = _K.segStart;
    segVel = 0;
    segTarget = _K.segStart;
    nextSlot = restCount;
  }

  void _pushPiece(double px, double py, int k) {
    final radius = k == _K.bead
        ? 8 + random() * 7
        : k == _K.shard
        ? 10 + random() * 7
        : 3.6 + random() * 1.6;
    final i = count;
    x[i] = px;
    y[i] = py;
    vx[i] = vy[i] = 0;
    r[i] = radius;
    ang[i] = random() * math.pi * 2;
    spin[i] = 0;
    kind[i] = k;
    tone[i] = (random() * _K.tones).floor();
    shape[i] = (random() * 100000).floor();
    born[i] = -10;
    count++;
  }

  void _physics() {
    const h = _K.tick / _K.substeps;
    final gx = _K.gravity * math.sin(angle);
    final gy = _K.gravity * math.cos(angle);
    const drag = 1 - _K.air * h;
    final n = count;
    for (var sub = 0; sub < _K.substeps; sub++) {
      for (var i = 0; i < n; i++) {
        vx[i] = (vx[i] + gx * h) * drag;
        vy[i] = (vy[i] + gy * h) * drag;
        x[i] += vx[i] * h;
        y[i] += vy[i] * h;
      }
      for (var pass = 0; pass < _K.passes; pass++) {
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final dx = x[j] - x[i];
            final dy = y[j] - y[i];
            final rr = r[i] + r[j];
            final d2 = dx * dx + dy * dy;
            if (d2 >= rr * rr || d2 < 1e-6) continue;
            final d = math.sqrt(d2);
            final nx = dx / d, ny = dy / d;
            final mi = r[i] * r[i], mj = r[j] * r[j];
            final wi = mj / (mi + mj), wj = mi / (mi + mj);
            final overlap = rr - d;
            x[i] -= nx * overlap * wi;
            y[i] -= ny * overlap * wi;
            x[j] += nx * overlap * wj;
            y[j] += ny * overlap * wj;
            if (pass > 0) continue;
            final rvx = vx[j] - vx[i], rvy = vy[j] - vy[i];
            final vn = rvx * nx + rvy * ny;
            if (vn >= 0) continue;
            final imp = -(1 + _K.bounce) * vn;
            vx[i] -= nx * imp * wi;
            vy[i] -= ny * imp * wi;
            vx[j] += nx * imp * wj;
            vy[j] += ny * imp * wj;
            final tx = -ny, ty = nx;
            final vt = rvx * tx + rvy * ty;
            final f = math.max(
              -_K.friction * imp,
              math.min(_K.friction * imp, vt * .5),
            );
            vx[i] += tx * f * wi;
            vy[i] += ty * f * wi;
            vx[j] -= tx * f * wj;
            vy[j] -= ty * f * wj;
          }
        }
        for (var i = 0; i < n; i++) {
          final d = math.sqrt(x[i] * x[i] + y[i] * y[i]);
          final lim = _K.cellR - r[i];
          if (d <= lim || d < 1e-6) continue;
          final nx = x[i] / d, ny = y[i] / d;
          x[i] = nx * lim;
          y[i] = ny * lim;
          final vn = vx[i] * nx + vy[i] * ny;
          if (vn > 0) {
            vx[i] -= (1 + _K.wallBounce) * vn * nx;
            vy[i] -= (1 + _K.wallBounce) * vn * ny;
          }
          final vt = -vx[i] * ny + vy[i] * nx;
          vx[i] -= -ny * vt * _K.wallGrip;
          vy[i] -= nx * vt * _K.wallGrip;
          spin[i] += (vt / r[i] - spin[i]) * math.min(1.0, _K.rollRate * h);
        }
      }
      for (var i = 0; i < n; i++) {
        ang[i] += spin[i] * h;
      }
    }
  }

  /// Drops a new piece at (px, py) in the chamber's frame; once full it replaces the oldest added.
  void addPiece(double px, double py) {
    final d = math.sqrt(px * px + py * py);
    const lim = _K.cellR - 20;
    final qx = d > lim ? px / d * lim : px;
    final qy = d > lim ? py / d * lim : py;
    final k = random() > .6 ? _K.shard : _K.bead;
    if (count < _K.maxPieces) {
      _pushPiece(qx, qy, k);
      born[count - 1] = time;
      return;
    }
    final i = nextSlot;
    nextSlot = i + 1 >= _K.maxPieces ? restCount : i + 1;
    x[i] = qx;
    y[i] = qy;
    vx[i] = vy[i] = 0;
    kind[i] = k;
    r[i] = k == _K.bead ? 8 + random() * 7 : 10 + random() * 7;
    tone[i] = (random() * _K.tones).floor();
    shape[i] = (random() * 100000).floor();
    born[i] = time;
  }

  void shake(double speed) {
    final gx = math.sin(angle), gy = math.cos(angle);
    for (var i = 0; i < count; i++) {
      final a = random() * math.pi * 2;
      final s = speed * (.4 + .6 * random());
      vx[i] += math.cos(a) * s * .6 - gx * s;
      vy[i] += math.sin(a) * s * .6 - gy * s;
      spin[i] += (random() - .5) * 18;
    }
  }

  /// Size of piece [i] now: added pieces grow in with a small overshoot.
  double grownRadius(int i) {
    final age = (time - born[i]) / _K.growTime;
    if (age >= 1) return r[i];
    final t = math.max(0.0, age) - 1;
    final s = 1 + 2.2 * t * t * t + 1.2 * t * t;
    return r[i] * (.55 + .45 * s);
  }

  static double _smooth(double t) {
    final u = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return u * u * (3 - 2 * u);
  }

  static double scriptAngle(double t) {
    if (t >= _K.resetAt) return 0;
    const keys = _K.turnKeys;
    for (var k = 1; k < keys.length; k++) {
      final (t1, a1) = keys[k];
      if (t <= t1) {
        final (t0, a0) = keys[k - 1];
        return (a0 + (a1 - a0) * _smooth((t - t0) / (t1 - t0))) * math.pi / 180;
      }
    }
    return keys.last.$2 * math.pi / 180;
  }

  static double scriptIris(double t) {
    if (t < _K.irisOpen) {
      final u = 1 - t / _K.irisOpen;
      return 1 - u * u * u;
    }
    if (t < _K.irisCloseFrom) return 1;
    return 1 -
        _smooth((t - _K.irisCloseFrom) / (_K.irisCloseTo - _K.irisCloseFrom));
  }

  static bool _crossed(double before, double after, double at) =>
      before < at && after >= at;

  /// JavaScript's `Math.round` (halves up).
  static double jsRound(double v) => (v + .5).floorToDouble();

  void setSegments(double value) {
    segTarget = math.max(
      _K.segMin,
      math.min(_K.segMax, jsRound(value / 2) * 2),
    );
  }

  /// One tick: the script, the turn, the segment spring, the iris, then the pieces.
  void step() {
    time += _K.tick;
    var scripted = false;
    if (hold > 0) {
      if (!dragging && !pinching) hold -= _K.tick;
      if (hold <= 0) {
        clock = _K.resumeAt;
        turnBase = angle - scriptAngle(_K.resumeAt);
      }
    } else if (looping) {
      scripted = true;
      final before = clock;
      var after = before + _K.tick;
      if (after >= _K.loop) after -= _K.loop;
      for (final at in _K.shakes) {
        if (_crossed(before, after, at) && !reduced) shake(_K.shakeSpeed);
      }
      for (final (at, n) in _K.segKeys) {
        if (_crossed(before, after, at)) setSegments(n);
      }
      if (_crossed(before, after, _K.resetAt)) restore();
      clock = after;
    }

    if (!dragging) {
      if (scripted) {
        final goal = turnBase + scriptAngle(clock);
        final acc = _K.turnStiffness * (goal - angle) - _K.turnDamping * angVel;
        angVel += acc * _K.tick;
      } else {
        angVel *= math.exp(-_K.spinDrag * _K.tick);
      }
      angle += angVel * _K.tick;
    }

    if (!pinching) {
      if (reduced) {
        seg = segTarget;
        segVel = 0;
      } else {
        final acc =
            _K.segStiffness * (segTarget - seg) - _K.segDamping * segVel;
        segVel += acc * _K.tick;
        seg += segVel * _K.tick;
      }
    }

    iris = scripted
        ? scriptIris(clock)
        : iris + (1 - iris) * (1 - math.exp(-_K.irisRate * _K.tick));
    _physics();
  }

  /// The count the readout shows: where the mirrors are heading.
  int get facets {
    final v = pinching
        ? math.max(_K.segMin, math.min(_K.segMax, jsRound(seg / 2) * 2))
        : segTarget;
    return v.isFinite ? v.toInt() : _K.segStart.toInt();
  }
}
