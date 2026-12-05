import 'dart:math' as math;
import 'dart:typed_data';

final _rpgFloat = Float32List(1);
double rpgFloat32(double value) {
  _rpgFloat[0] = value;
  return _rpgFloat[0];
}

/// Source std::mt19937 / uniform_real_distribution<float>, with an explicit QA seed.
class RpgMt19937 {
  RpgMt19937([int seed = 5489]) {
    reset(seed);
  }
  void reset(int seed) {
    index = 624;
    words[0] = seed;
    for (var i = 1; i < 624; i++) {
      final p = words[i - 1];
      words[i] = (1812433253 * (p ^ (p >>> 30)) + i) & 0xffffffff;
    }
  }

  final words = Uint32List(624);
  final _float = Float32List(1);
  int index = 624;
  int word() {
    if (index >= 624) {
      for (var i = 0; i < 624; i++) {
        final y = (words[i] & 0x80000000) | (words[(i + 1) % 624] & 0x7fffffff);
        words[i] =
            words[(i + 397) % 624] ^ (y >>> 1) ^ (y.isOdd ? 0x9908b0df : 0);
      }
      index = 0;
    }
    var y = words[index++];
    y ^= y >>> 11;
    y ^= (y << 7) & 0x9d2c5680;
    y ^= (y << 15) & 0xefc60000;
    y ^= y >>> 18;
    return y & 0xffffffff;
  }

  double unit() {
    _float[0] = word() / 4294967296;
    return math.min(.9999999403953552, _float[0]);
  }
}

class RpgBubble {
  RpgBubble() : data = Float32List(6);
  final Float32List data;
  bool active = false;
  double get x => data[0];
  double get y => data[1];
  set y(double v) => data[1] = v;
  double get speed => data[2];
  set speed(double v) => data[2] = v;
  double get radius => data[3];
  double get phase => data[4];
  double get age => data[5];
  set age(double v) => data[5] = v;
  void reset(
    double x,
    double y,
    double speed,
    double radius,
    double phase,
    double age,
  ) {
    data[0] = x;
    data[1] = y;
    data[2] = speed;
    data[3] = radius;
    data[4] = phase;
    data[5] = age;
    active = true;
  }
}

class RpgLiquidGlint {
  RpgLiquidGlint() : data = Float32List(3);
  final Float32List data;
  bool active = false;
  double get x => data[0];
  double get y => data[1];
  double get t => data[2];
  set t(double v) => data[2] = v;
  void reset(double x, double y, double t) {
    data[0] = x;
    data[1] = y;
    data[2] = t;
    active = true;
  }
}

class RpgLiquidPop {
  RpgLiquidPop() : data = Float32List(4);
  final Float32List data;
  bool active = false;
  double get x => data[0];
  double get y => data[1];
  double get t => data[2];
  set t(double v) => data[2] = v;
  double get radius => data[3];
  void reset(double x, double y, double t, double radius) {
    data[0] = x;
    data[1] = y;
    data[2] = t;
    data[3] = radius;
    active = true;
  }
}

/// Exact PotionCanvasView pendulum,36 coupled springs and native bubble collisions.
/// All arrays/particle records persist; the renderer advances it at the source60Hz.
class RpgLiquidState {
  RpgLiquidState({
    int seed = 5489,
    double level = .6,
    double glow = .6,
    double aura = 0,
  }) : random = RpgMt19937(seed),
       targetLevel = level,
       targetGlow = glow,
       targetAura = aura {
    levelNow = level;
    glowNow = glow;
    auraNow = aura;
    glintClock = .4;
  }
  final RpgMt19937 random;
  final heights = Float32List(36),
      speeds = Float32List(36),
      _next = Float32List(36);
  final _scalars = Float32List(10);
  double get tilt => _scalars[0];
  set tilt(double v) => _scalars[0] = v;
  double get tiltSpeed => _scalars[1];
  set tiltSpeed(double v) => _scalars[1] = v;
  double get lastVelocity => _scalars[2];
  set lastVelocity(double v) => _scalars[2] = v;
  double get time => _scalars[3];
  set time(double v) => _scalars[3] = v;
  double get bubbleClock => _scalars[4];
  set bubbleClock(double v) => _scalars[4] = v;
  double get glintClock => _scalars[5];
  set glintClock(double v) => _scalars[5] = v;
  double get levelNow => _scalars[6];
  set levelNow(double v) => _scalars[6] = v;
  double get glowNow => _scalars[7];
  set glowNow(double v) => _scalars[7] = v;
  double get auraNow => _scalars[8];
  set auraNow(double v) => _scalars[8] = v;
  double get energy => _scalars[9];
  set energy(double v) => _scalars[9] = v;
  double velocity = 0, targetLevel, targetGlow, targetAura;
  double metaLeft = .1629,
      metaRight = .8371,
      metaFull = .5409,
      metaEmpty = .9087;
  bool animating = false;
  final bubbles = <RpgBubble>[],
      glints = <RpgLiquidGlint>[],
      pops = <RpgLiquidPop>[];
  final _bubblePool = List<RpgBubble>.generate(14, (_) => RpgBubble());
  final _glintPool = List<RpgLiquidGlint>.generate(8, (_) => RpgLiquidGlint());
  final _popPool = List<RpgLiquidPop>.generate(32, (_) => RpgLiquidPop());
  void slosh(double force) {
    force = rpgFloat32(force);
    tiltSpeed += force;
    final phase = rpgFloat32((random.unit() * 2 - 1) * rpgFloat32(math.pi));
    for (var i = 0; i < 36; i++) {
      final u = rpgFloat32(i / 35);
      speeds[i] +=
          force *
          46 *
          (math.sin(u * math.pi * 2 + phase) * .7 +
              math.sin(u * math.pi * 3 - phase) * .3);
    }
    energy = tilt.abs() + tiltSpeed.abs() * .2;
  }

  void settle() {
    tilt = tiltSpeed = velocity = lastVelocity = energy = 0;
    heights.fillRange(0, 36, 0);
    speeds.fillRange(0, 36, 0);
    for (final b in bubbles) {
      b.active = false;
    }
    for (final g in glints) {
      g.active = false;
    }
    for (final p in pops) {
      p.active = false;
    }
    bubbles.clear();
    glints.clear();
    pops.clear();
    levelNow = targetLevel;
    glowNow = targetGlow;
    auraNow = targetAura;
  }

  void reset(int seed, double level, double glow, double aura) {
    random.reset(seed);
    targetLevel = level;
    targetGlow = glow;
    targetAura = aura;
    settle();
    time = 0;
    bubbleClock = 0;
    glintClock = .4;
  }

  bool get moving =>
      animating ||
      velocity != lastVelocity ||
      energy > .02 ||
      bubbles.isNotEmpty ||
      glints.isNotEmpty ||
      pops.isNotEmpty ||
      (levelNow - targetLevel).abs() > .001 ||
      (glowNow - targetGlow).abs() > .002 ||
      (auraNow - targetAura).abs() > .002;
  void step(double dt) {
    if (dt <= 0) return;
    dt = rpgFloat32(dt);
    time += dt;
    levelNow = targetLevel + (levelNow - targetLevel) * math.exp(-3.2 * dt);
    glowNow = targetGlow + (glowNow - targetGlow) * math.exp(-5 * dt);
    auraNow = targetAura + (auraNow - targetAura) * math.exp(-4 * dt);
    final acceleration = ((velocity - lastVelocity) / dt).clamp(
      -40000.0,
      40000.0,
    );
    lastVelocity = velocity;
    final omega = 2 * math.pi * 1.45;
    tiltSpeed +=
        (-omega * omega * tilt -
            2 * .11 * omega * tiltSpeed +
            acceleration * .0021) *
        dt;
    tilt = (tilt + tiltSpeed * dt).clamp(-.62, .62);
    final edgeKick = tiltSpeed * 18 * dt;
    speeds[0] -= edgeKick * 30;
    speeds[35] += edgeKick * 30;
    var totalEnergy = tilt.abs() + tiltSpeed.abs() * .2;
    final steps = math.max(1, (dt / rpgFloat32(1 / 240)).ceil()),
        h = dt / math.max(1, (dt / rpgFloat32(1 / 240)).ceil());
    for (var step = 0; step < steps; step++) {
      for (var i = 0; i < 36; i++) {
        final l = heights[math.max(i - 1, 0)], r = heights[math.min(i + 1, 35)];
        final force =
            900 * (l + r - 2 * heights[i]) - 26 * heights[i] - 3.2 * speeds[i];
        speeds[i] += force * h;
        _next[i] = (heights[i] + speeds[i] * h).clamp(-60.0, 60.0);
      }
      heights.setAll(0, _next);
    }
    for (var i = 0; i < 36; i++) {
      totalEnergy += heights[i].abs() * .05 + speeds[i].abs() * .01;
    }
    energy = totalEnergy;
    if (animating) {
      bubbleClock -= dt;
      if (bubbleClock <= 0 && bubbles.length < 14) {
        bubbleClock = .22 + random.unit() * .5;
        final x = random.unit() * 2 - 1,
            speed = 50 + random.unit() * 70,
            radius = 4 + random.unit() * 9,
            phase = random.unit() * 6.28;
        for (final b in _bubblePool) {
          if (!b.active) {
            b.reset(x, 0, speed, radius, phase, 0);
            bubbles.add(b);
            break;
          }
        }
      }
      glintClock -= dt;
      if (glintClock <= 0) {
        glintClock = 2.2 + random.unit() * 3;
        final x = .22 + random.unit() * .3, y = .2 + random.unit() * .4;
        for (final g in _glintPool) {
          if (!g.active) {
            g.reset(x, y, 0);
            glints.add(g);
            break;
          }
        }
      }
    }
    for (final b in bubbles) {
      b.y += b.speed * dt;
      b.speed += 30 * dt;
      b.age += dt;
    }
    for (final p in pops) {
      p.t += dt / .28;
    }
    pops.removeWhere((p) {
      if (p.t >= 1) {
        p.active = false;
        return true;
      }
      return false;
    });
    for (final g in glints) {
      g.t += dt;
    }
    glints.removeWhere((g) {
      if (g.t > .9) {
        g.active = false;
        return true;
      }
      return false;
    });
  }

  /// This is the source drawLiquid collision pass, after native step, including wavekick.
  void collide() {
    final left = rpgFloat32(metaLeft * 640),
        right = rpgFloat32(metaRight * 640),
        span = rpgFloat32(right - left),
        center = rpgFloat32((left + right) / 2);
    final floor = rpgFloat32(metaEmpty * 768),
        base = rpgFloat32(
          (metaEmpty + (metaFull - metaEmpty) * levelNow) * 768,
        );
    final x0 = math.max(left - span * .25, 1.0),
        width = math.min(right + span * .25, 639.0) - x0,
        depth = math.max(floor - base, 40.0);
    for (final b in bubbles) {
      final rise = (b.y / depth).clamp(0.0, 1.0),
          r = b.radius * math.min(1.0, b.age / .2) * (.8 + .35 * rise);
      final bx =
              center +
              b.x * span * .3 +
              math.sin(time * 2.6 + b.phase) * (2 + 7 * rise),
          by = floor - b.y;
      final surface = base + (bx - center) * math.tan(tilt);
      if (by < surface + r) {
        b.speed = -1;
        for (final p in _popPool) {
          if (!p.active) {
            p.reset(bx, surface + 2, 0, math.max(r, 3));
            pops.add(p);
            break;
          }
        }
        final column = ((bx - x0) / width * 35).round();
        if (column >= 0 && column < 36) speeds[column] -= 10 + r * 2.2;
      }
    }
    bubbles.removeWhere((b) {
      if (b.speed < 0) {
        b.active = false;
        return true;
      }
      return false;
    });
  }
}

class RpgMagicOptions {
  const RpgMagicOptions({
    required this.width,
    required this.height,
    this.originX = .5,
    this.originY = .3,
    this.reach = 180,
    this.intensity = 0,
    this.dust = 0,
    this.sparkle = 1,
    this.color = const [.2862745098, .7686274510, 1],
    this.calm = false,
  });
  final double width, height, originX, originY, reach, intensity, dust, sparkle;
  final List<double> color;
  final bool calm;
}

class RpgMagicBurst {
  const RpgMagicBurst(this.x, this.y, this.power);
  final double x, y, power;
}

class RpgMagicSpark {
  RpgMagicSpark(
    double x,
    double y,
    double vx,
    double vy,
    double life,
    double age,
    double size,
    double spin,
    int kind,
  ) : data = Float32List.fromList([
        x,
        y,
        vx,
        vy,
        life,
        age,
        size,
        spin,
        kind.toDouble(),
      ]);
  final Float32List data;
  bool active = false;
  void reset(
    double x,
    double y,
    double vx,
    double vy,
    double life,
    double age,
    double size,
    double spin,
    int kind,
  ) {
    data[0] = x;
    data[1] = y;
    data[2] = vx;
    data[3] = vy;
    data[4] = life;
    data[5] = age;
    data[6] = size;
    data[7] = spin;
    data[8] = kind.toDouble();
    active = true;
  }

  double get x => data[0];
  set x(double v) => data[0] = v;
  double get y => data[1];
  set y(double v) => data[1] = v;
  double get vx => data[2];
  set vx(double v) => data[2] = v;
  double get vy => data[3];
  set vy(double v) => data[3] = v;
  double get life => data[4];
  double get age => data[5];
  set age(double v) => data[5] = v;
  double get size => data[6];
  double get spin => data[7];
  int get kind => data[8].toInt();
}

class RpgMagicRing {
  RpgMagicRing(double x, double y, double age, double life, double radius)
    : data = Float32List.fromList([x, y, age, life, radius]);
  final Float32List data;
  bool active = false;
  void reset(double x, double y, double age, double life, double radius) {
    data[0] = x;
    data[1] = y;
    data[2] = age;
    data[3] = life;
    data[4] = radius;
    active = true;
  }

  double get x => data[0];
  double get y => data[1];
  double get age => data[2];
  set age(double v) => data[2] = v;
  double get life => data[3];
  double get radius => data[4];
}

/// Literal MagicCanvasView births, timers, drag, gravity and delayed ring pair.
class RpgMagicState {
  RpgMagicState({
    int seed = 5489,
    List<double> color = const [.2862745098, .7686274510, 1],
  }) : random = RpgMt19937(seed),
       color = Float32List.fromList(color.take(3).toList());
  final RpgMt19937 random;
  final Float32List color;
  final _clocks = Float32List(5);
  double get time => _clocks[0];
  set time(double v) => _clocks[0] = v;
  double get intensity => _clocks[1];
  set intensity(double v) => _clocks[1] = v;
  double get sparkClock => _clocks[2];
  set sparkClock(double v) => _clocks[2] = v;
  double get moteClock => _clocks[3];
  set moteClock(double v) => _clocks[3] = v;
  double get dustClock => _clocks[4];
  set dustClock(double v) => _clocks[4] = v;
  bool seeded = false;
  final sparks = <RpgMagicSpark>[], rings = <RpgMagicRing>[];
  final _sparkPool = List<RpgMagicSpark>.generate(
    512,
    (_) => RpgMagicSpark(0, 0, 0, 0, 0, 0, 0, 0, 0),
  );
  final _ringPool = List<RpgMagicRing>.generate(
    32,
    (_) => RpgMagicRing(0, 0, 0, 0, 0),
  );
  int _sparkCursor = 0, _ringCursor = 0;
  void quiet() {
    for (final p in sparks) {
      p.active = false;
    }
    for (final p in rings) {
      p.active = false;
    }
    sparks.clear();
    rings.clear();
  }

  void reset(int seed, List<double> tint) {
    random.reset(seed);
    _clocks.fillRange(0, 5, 0);
    for (var i = 0; i < 3; i++) {
      color[i] = tint[i];
    }
    seeded = false;
    for (final p in sparks) {
      p.active = false;
    }
    for (final p in rings) {
      p.active = false;
    }
    sparks.clear();
    rings.clear();
    _sparkCursor = _ringCursor = 0;
  }

  void _spark(
    double x,
    double y,
    double vx,
    double vy,
    double life,
    double age,
    double size,
    double spin,
    int kind,
  ) {
    for (var n = 0; n < _sparkPool.length; n++) {
      final p = _sparkPool[_sparkCursor];
      _sparkCursor = (_sparkCursor + 1) % _sparkPool.length;
      if (p.active) continue;
      p.reset(x, y, vx, vy, life, age, size, spin, kind);
      sparks.add(p);
      return;
    }
  }

  void _ring(double x, double y, double age, double life, double radius) {
    for (var n = 0; n < _ringPool.length; n++) {
      final p = _ringPool[_ringCursor];
      _ringCursor = (_ringCursor + 1) % _ringPool.length;
      if (p.active) continue;
      p.reset(x, y, age, life, radius);
      rings.add(p);
      return;
    }
  }

  void burst(RpgMagicBurst burst) {
    final p = burst.power;
    for (var i = 0; i < (46 * p).truncate(); i++) {
      final a = random.unit() * 6.2832,
          v = (90 + random.unit() * 260) * (.6 + .4 * p);
      _spark(
        burst.x,
        burst.y,
        math.cos(a) * v,
        math.sin(a) * v,
        .7 + random.unit() * .6,
        0,
        2.5 + random.unit() * 5,
        random.unit() * 3,
        random.unit() < .55 ? 1 : 0,
      );
    }
    _ring(burst.x, burst.y, 0, .62, 70 * (.5 + .5 * p));
    _ring(burst.x, burst.y, -.09, .7, 110 * (.5 + .5 * p));
  }

  void step(
    RpgMagicOptions o,
    double elapsed, {
    List<RpgMagicBurst> bursts = const [],
  }) {
    final dt = rpgFloat32(elapsed.clamp(1 / 240, 1 / 24));
    time += dt;
    final k = 1 - math.exp(-5 * dt);
    for (var i = 0; i < 3; i++) {
      color[i] += (o.color[i] - color[i]) * k;
    }
    intensity =
        o.intensity +
        (intensity - o.intensity) *
            math.exp(-(o.intensity > intensity ? 3.6 : 5) * dt);
    if (!o.calm) {
      for (final b in bursts) {
        burst(b);
      }
    }
    final ox = o.width * o.originX, oy = o.height * o.originY, reach = o.reach;
    if (!o.calm && intensity > .02 && o.sparkle > .01) {
      sparkClock -= dt * intensity * o.sparkle;
      while (sparkClock <= 0) {
        sparkClock += .07;
        final a = random.unit() * 6.2832,
            d = (.7 + .3 * math.sqrt(random.unit())) * reach * .85;
        _spark(
          ox + math.cos(a) * d,
          oy + math.sin(a) * d * .7,
          0,
          -6,
          .6 + random.unit() * .9,
          0,
          2 + random.unit() * 4.5,
          random.unit() * 3,
          1,
        );
      }
      moteClock -= dt * intensity * o.sparkle;
      while (moteClock <= 0) {
        moteClock += .12;
        _spark(
          ox + (random.unit() * 2 - 1) * reach,
          oy + reach * (.2 + random.unit() * .6),
          (random.unit() * 2 - 1) * 6,
          -(18 + random.unit() * 26),
          1.8 + random.unit() * 1.4,
          0,
          1 + random.unit() * 1.6,
          0,
          0,
        );
      }
    }
    if (!o.calm && o.dust > .01 && o.width > 1 && o.height > 1) {
      if (!seeded) {
        seeded = true;
        final n = (o.width * o.height / 9000 * o.dust).truncate();
        for (var i = 0; i < n; i++) {
          _spark(
            random.unit() * o.width,
            random.unit() * o.height,
            (random.unit() * 2 - 1) * 5,
            -(3 + random.unit() * 9),
            4 + random.unit() * 5,
            random.unit() * 3,
            .4 + random.unit() * .85,
            random.unit() * 6.28,
            2,
          );
        }
      }
      dustClock -= dt * o.dust * o.width * o.height / 400000;
      while (dustClock <= 0) {
        dustClock += .1;
        _spark(
          random.unit() * o.width,
          random.unit() * o.height,
          (random.unit() * 2 - 1) * 5,
          -(3 + random.unit() * 9),
          4 + random.unit() * 5,
          0,
          .4 + random.unit() * .85,
          random.unit() * 6.28,
          2,
        );
      }
    }
    for (final s in sparks) {
      s.age += dt;
      s.x += s.vx * dt;
      s.y += s.vy * dt;
      if (s.kind == 1 && (s.vx.abs() > 20 || s.vy.abs() > 20)) {
        final drag = math.exp(-3.2 * dt);
        s.vx *= drag;
        s.vy = s.vy * drag + 40 * dt;
      }
    }
    sparks.removeWhere((s) {
      if (s.age >= s.life) {
        s.active = false;
        return true;
      }
      return false;
    });
    for (final r in rings) {
      r.age += dt;
    }
    rings.removeWhere((r) {
      if (r.age >= r.life) {
        r.active = false;
        return true;
      }
      return false;
    });
  }
}

class RpgLiquidCommand {
  const RpgLiquidCommand(
    this.scope,
    this.generation,
    this.item,
    this.at, {
    this.force = 0,
    this.velocity,
  });
  final String scope;
  final int generation, item;
  final double at, force;
  final double? velocity;
}

class RpgMagicCommand {
  const RpgMagicCommand(
    this.field,
    this.at,
    this.x,
    this.y,
    this.power,
    this.color,
  );
  final String field;
  final double at, x, y, power;
  final List<double> color;
}

class RpgTimedIndex {
  const RpgTimedIndex(this.at, this.index);
  final double at;
  final int index;
}
