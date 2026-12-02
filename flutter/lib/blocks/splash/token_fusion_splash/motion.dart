import 'dart:math' as math;

/// One token in 402 x 874 reference points.
class TokenFusionCoin {
  double x = 0, y = 0, r = 0, reach = 0, dye = 0, lean = 0, heat = 0;

  void copy(TokenFusionCoin o) {
    x = o.x;
    y = o.y;
    r = o.r;
    reach = o.reach;
    dye = o.dye;
    lean = o.lean;
    heat = o.heat;
  }
}

/// Everything one frame draws, in 402 x 874 reference points (Swift's TokenFusionSplashScene).
class TokenFusionScene {
  double x = 201, y = 400, r = 0, sphere = 1, stretch = 1, axis = 0;
  double ringScale = 1, mark = 0, markSize = 60, cut = 0, word = 0;
  double wordY = 470, flood = 0;
  final coins = List.generate(
    TokenFusionMotion.count,
    (_) => TokenFusionCoin(),
  );

  void copy(TokenFusionScene o) {
    x = o.x;
    y = o.y;
    r = o.r;
    sphere = o.sphere;
    stretch = o.stretch;
    axis = o.axis;
    ringScale = o.ringScale;
    mark = o.mark;
    markSize = o.markSize;
    cut = o.cut;
    word = o.word;
    wordY = o.wordY;
    flood = o.flood;
    for (var i = 0; i < coins.length; i++) {
      coins[i].copy(o.coins[i]);
    }
  }
}

/// Swift's TokenFusionSplashMotion: the exact analytic timeline (tfs-motion.ts).
abstract final class TokenFusionMotion {
  static const loop = 7.5;
  static const count = 4;
  static const captures = [2.0, 2.55, 2.95, 3.28];
  static const speeds = [6.0, 9, 13, 19, 19, 19, 19];
  static final firstRingPeak =
      math.atan(2 * math.pi * 3.2 * 0.26) / (2 * math.pi * 3.2);
  static const slots = [-125.0, -35, 65, 155];

  static const label = 'Token Fusion Splash';
  static const hint =
      'Drag a token into the core, or hold the core to collect them.';
  static const ids = ['ember', 'prism', 'tide', 'arc'];
  static const labels = [
    'Ember token',
    'Prism token',
    'Tide token',
    'Arc token',
  ];

  /// Token colours, then base, shade, hot, page, ring and ink.
  static const coinColors = [0xD67C16, 0x3B97E3, 0x26A17B, 0x1B2A8F];
  static const base = 0x9B7BEF, shade = 0x6A5CE6, hot = 0xEDE4FF;
  static const page = 0x232325, ringColor = 0x2C2C2F, ink = 0xFDFBFF;

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.min(hi, math.max(lo, x));
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double smooth(double x) {
    final t = clamp(x);
    return t * t * (3 - 2 * t);
  }

  static double seg(double t, double a, double b) =>
      smooth((t - a) / math.max(b - a, 0.0001));

  static double spring(
    double t,
    double damping,
    double stiffness, [
    double mass = 1,
  ]) {
    if (t <= 0) return 0;
    final w = math.sqrt(stiffness / mass),
        z = damping / (2 * math.sqrt(stiffness * mass));
    final wd = w * math.sqrt(math.max(0.0001, 1 - z * z));
    return 1 -
        math.exp(-z * w * t) *
            (math.cos(wd * t) + z * w / wd * math.sin(wd * t));
  }

  static double ring(double t, [double speed = 0]) {
    if (t < 0) return 0;
    return (0.09 + 0.09 * clamp(speed / 1500)) *
        math.sin(2 * math.pi * 3.2 * t) *
        math.exp(-t / 0.26);
  }

  static double sign(double x) => x == 0 ? 0 : (x < 0 ? -1 : 1);

  static double ox = 0, oy = 0;

  /// The slot of token [i] on the tilted orbit, into [ox], [oy].
  static void orbit(int i, int n, double angle, double gather, double mass) {
    final a =
        ((n == 4 ? slots[i] : -125 + i * 360 / n) + angle) * math.pi / 180;
    const tilt = -18.0 * math.pi / 180;
    final gain = math.pow(0.93, mass).toDouble();
    final x = mix(176, 150, gather) * gain * math.cos(a),
        y = mix(150, 118, gather) * gain * math.sin(a);
    ox = 201 + x * math.cos(tilt) - y * math.sin(tilt);
    oy = 400 + x * math.sin(tilt) + y * math.cos(tilt);
  }

  static double reach(
    double x,
    double y,
    double r,
    double cx,
    double cy,
    double cr,
  ) => 1 - seg(_hypot(x - cx, y - cy) - r - cr, 30, 96);

  static double _hypot(double x, double y) => math.sqrt(x * x + y * y);
  static double hypot(double x, double y) => _hypot(x, y);

  static double _cap(int i, int n) =>
      n == 4 ? captures[i] : 2 + i * (1.28 / math.max(1, n - 1));

  /// The loop at [time] (taken `% loop`), written into [s].
  static TokenFusionScene sceneAt(double time, TokenFusionScene s) {
    final t = time % loop;
    const n = count;
    final returning = t > 5.7, back = seg(t, 5.7, 7);
    final gather = returning ? 1 - back : clamp(spring(t - 0.4, 14, 120));
    var area = 0.0, mass = 0.0, ringing = 0.0;
    double angle = 6 * math.min(t, 5.7);
    for (var i = 0; i < n; i++) {
      final cap = _cap(i, n);
      final p = returning
          ? 1 - seg(t, 5.84 + i * 0.07, 6.85 + i * 0.04)
          : seg(t, cap, cap + 0.32);
      area += 22 * 22 * p;
      mass +=
          clamp(spring(t - cap - 0.18 - firstRingPeak - 0.12, 18, 90)) *
          (1 - back);
      if (t > cap + 0.2) {
        angle +=
            math.max(0.0, t - cap - 0.32) *
            (speeds[math.min(i + 1, 6)] - speeds[math.min(i, 6)]);
      }
      ringing += ring(t - cap - 0.18) * (1 - back);
    }
    angle *= 1 - back;
    final baseR = math.sqrt(mix(120 * 120, 55 * 55, gather) + area);
    final flood = seg(t, 3.75, 4.6) * (1 - back), r = mix(baseR, 980, flood);
    for (var i = 0; i < n; i++) {
      final cap = _cap(i, n);
      orbit(i, n, angle, gather, mass);
      final sx = ox, sy = oy;
      final approach = i == 0 ? seg(t, 1, 1.7) : seg(t, cap - 0.7, cap - 0.08);
      final swallowed = seg(t, cap, cap + 0.32),
          release = seg(t, 5.84 + i * 0.07, 6.85 + i * 0.04);
      final travel = returning ? 1 - release : approach,
          progress = returning ? 1 - release : swallowed;
      final dx = sx - 201, dy = sy - 400, len = math.max(1.0, _hypot(dx, dy));
      final rr = 22 * math.sqrt(math.max(0, 1 - progress));
      const destination = 55.0 + 44 + 22;
      final radial = mix(len, mix(destination, 20, swallowed), travel);
      final x = 201 + dx / len * radial, y = 400 + dy / len * radial;
      final c = s.coins[i];
      c
        ..x = x
        ..y = y
        ..r = rr
        ..reach = reach(x, y, rr, 201, 400, baseR) * travel
        ..dye =
            math.max(approach * (1 - swallowed), 1 - seg(t, cap, cap + 2.4)) *
            (approach > 0 ? 1 : 0) *
            (1 - back)
        ..lean = sign(201 - x) * math.min(1, mass) * 6 * math.pi / 180
        ..heat = approach * (1 - progress) * (1 - back);
    }
    final mark = returning ? back : 1 - seg(t, 1.12, 1.35) + seg(t, 4.18, 4.92);
    s
      ..x = 201
      ..y = 400
      ..r = r
      ..sphere = 1 - gather * 0.6
      ..stretch = 1 + ringing
      ..axis = -2.1
      ..ringScale = 1 - gather * 0.6 * 0.54
      ..mark = clamp(mark)
      ..markSize = returning
          ? 60
          : mix(mix(60, 40, gather), 60, seg(t, 4.18, 4.92))
      ..cut = seg(t, 4.18, 4.42) * (1 - seg(t, 4.42, 4.92)) * (1 - back)
      ..word = seg(t, 4.96, 5.2) * (1 - seg(t, 5.7, 5.94))
      ..wordY = 470 + 8 * clamp(1 - seg(t, 4.96, 5.2) + back)
      ..flood = flood;
    return s;
  }

  /// Swift's blend: lean and heat come from [b] at once, as in RN.
  static void blend(
    TokenFusionScene a,
    TokenFusionScene b,
    double p,
    TokenFusionScene s,
  ) {
    s
      ..x = mix(a.x, b.x, p)
      ..y = mix(a.y, b.y, p)
      ..r = mix(a.r, b.r, p)
      ..sphere = mix(a.sphere, b.sphere, p)
      ..stretch = mix(a.stretch, b.stretch, p)
      ..axis = mix(a.axis, b.axis, p)
      ..ringScale = mix(a.ringScale, b.ringScale, p)
      ..mark = mix(a.mark, b.mark, p)
      ..markSize = mix(a.markSize, b.markSize, p)
      ..cut = mix(a.cut, b.cut, p)
      ..word = mix(a.word, b.word, p)
      ..wordY = mix(a.wordY, b.wordY, p)
      ..flood = mix(a.flood, b.flood, p);
    for (var i = 0; i < s.coins.length; i++) {
      final ca = a.coins[i], cb = b.coins[i], c = s.coins[i];
      c
        ..x = mix(ca.x, cb.x, p)
        ..y = mix(ca.y, cb.y, p)
        ..r = mix(ca.r, cb.r, p)
        ..reach = mix(ca.reach, cb.reach, p)
        ..dye = mix(ca.dye, cb.dye, p)
        ..lean = cb.lean
        ..heat = cb.heat;
    }
  }
}

/// One token of the live model (Swift's TokenFusionSplashLiveCoin).
class TokenFusionLiveCoin {
  TokenFusionLiveCoin(
    TokenFusionCoin c,
    TokenFusionCoin? next,
    double cx,
    double cy,
  ) : x = c.x,
      y = c.y,
      r = c.r,
      reach = c.reach,
      dye = c.dye,
      lean = c.lean,
      heat = c.heat,
      lastX = c.x,
      lastY = c.y {
    final fused = c.r < 1,
        shrinking = !fused && c.r < 21.9 && (next == null || next.r < c.r);
    var low = 0.0, high = 1.0;
    final progress = M.clamp(1 - c.r * c.r / (22 * 22));
    for (var k = 0; k < 12; k++) {
      final mid = (low + high) / 2;
      if (M.smooth(mid) < progress) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final resolvedAge = shrinking ? (low + high) / 2 * 0.32 : 0.0;
    age = resolvedAge;
    state = fused ? 4 : (shrinking ? 3 : 0);
    vx = next == null ? 0 : (next.x - c.x) * 120;
    vy = next == null ? 0 : (next.y - c.y) * 120;
    final left = math.max(0.001, 1 - M.clamp(M.spring(resolvedAge, 16, 200)));
    fromX = cx + (c.x - cx) / left;
    fromY = cy + (c.y - cy) / left;
  }

  double x, y, r, reach, dye, lean, heat;
  int state = 0;
  double vx = 0, vy = 0, age = 0, speed = 0, fromX = 0, fromY = 0;
  int pointer = -1;
  double ox = 0, oy = 0, lastX, lastY, lastT = 0;
  bool snapped = false, neckFormed = false;
}

typedef M = TokenFusionMotion;

/// Swift's TokenFusionSplashLive: the finger's state machine, stepped at 120 Hz.
class TokenFusionLive {
  TokenFusionLive(TokenFusionScene scene, [TokenFusionScene? next])
    : coins = List.generate(
        scene.coins.length,
        (i) => TokenFusionLiveCoin(
          scene.coins[i],
          next?.coins[i],
          scene.x,
          scene.y,
        ),
      ),
      gather = M.clamp((1 - scene.sphere) / 0.6),
      x = scene.x,
      y = scene.y,
      vx = next == null ? 0 : (next.x - scene.x) * 120,
      vy = next == null ? 0 : (next.y - scene.y) * 120,
      mark = scene.mark,
      flood = scene.flood,
      ringAxis = scene.axis,
      stretch = scene.stretch,
      carryStretch = scene.stretch - 1,
      carryStretchV = next == null ? 0 : (next.stretch - scene.stretch) * 120,
      markSize = scene.markSize,
      cut = scene.cut,
      word = scene.word,
      wordY = scene.wordY {
    for (var i = 0; i < coins.length; i++) {
      if (coins[i].r < 1) mergedMask |= 1 << i;
    }
  }

  final List<TokenFusionLiveCoin> coins;
  double now = 0, angle = 0, gather, mass = 0, massV = 0;
  double x, y, vx, vy;
  int corePointer = -1;
  double coreOX = 0, coreOY = 0, lastTouch = 0, coreLastT = 0, corePull = 0;
  double mark, flood, floodV = 0;
  bool completed = false;
  double recoilX = 0, recoilY = 0, recoilVX = 0, recoilVY = 0;
  double ringTime = 10, ringSpeed = 0, ringAxis;
  int mergedMask = 0, mergeEvents = 0, releaseEvents = 0, cue = 0;
  double stretch, snapTime = 10, carryStretch, carryStretchV;
  double markSize, cut, word, wordY;

  double get radius {
    var area = M.mix(120 * 120, 55 * 55, gather);
    for (final c in coins) {
      area += math.max(0, 22 * 22 - c.r * c.r);
    }
    return math.sqrt(math.max(55 * 55, area));
  }

  bool get held => corePointer >= 0 || coins.any((c) => c.pointer >= 0);

  void capture(int index, [double speed = 0]) {
    final c = coins[index];
    if (c.state == 3 || c.state == 4) return;
    c
      ..state = 3
      ..age = 0
      ..speed = speed
      ..fromX = c.x
      ..fromY = c.y
      ..pointer = -1;
    mergeEvents |= 1 << index;
    mergedMask |= 1 << index;
    ringTime = 0;
    ringSpeed = speed;
    ringAxis = math.atan2(c.y - y, c.x - x);
    recoilVX -= math.cos(ringAxis) * 14 * 25;
    recoilVY -= math.sin(ringAxis) * 14 * 25;
    cue = speed > 1500 ? 4 : 3;
  }

  bool grab(int pointer, double px, double py, {bool touchCore = true}) {
    var best = -1;
    var dist = 36.0;
    for (var i = 0; i < coins.length; i++) {
      final c = coins[i];
      if (c.pointer >= 0 ||
          c.state == 4 ||
          (c.state == 3 && (c.age > 0.16 || c.r < 9))) {
        continue;
      }
      final d = M.hypot(px - c.x, py - c.y);
      if (d < dist) {
        best = i;
        dist = d;
      }
    }
    if (best >= 0) {
      final c = coins[best];
      if (c.state == 3) {
        mergedMask &= ~(1 << best);
        releaseEvents |= 1 << best;
      }
      c.state = 1;
      if (c.r >= 21.9) c.r = 22 * 1.04;
      c
        ..pointer = pointer
        ..ox = px - c.x
        ..oy = py - c.y
        ..lastT = now
        ..snapped = false
        ..neckFormed = c.reach > 0.2
        ..lastX = c.x
        ..lastY = c.y
        ..age = 0;
      cue = 1;
      lastTouch = now;
      return true;
    }
    if (touchCore &&
        corePointer < 0 &&
        M.hypot(px - x, py - y) < math.min(radius, 120)) {
      corePointer = pointer;
      coreOX = px - x;
      coreOY = py - y;
      lastTouch = now;
      coreLastT = now;
      cue = 1;
      return true;
    }
    return false;
  }

  void move(
    int pointer,
    double px,
    double py,
    double minX,
    double maxX,
    double minY,
    double maxY,
  ) {
    if (pointer == corePointer) {
      var dx = px - coreOX - 201, dy = py - coreOY - 400;
      final d = M.hypot(dx, dy);
      corePull = math.max(0, d - 90) / (120 + math.max(0, d - 90));
      ringAxis = math.atan2(dy, dx);
      if (d > 90) {
        dx *= 90 / d;
        dy *= 90 / d;
      }
      final dt = math.max(1 / 120.0, now - coreLastT);
      vx = (201 + dx - x) / dt;
      vy = (400 + dy - y) / dt;
      x = 201 + dx;
      y = 400 + dy;
      coreLastT = now;
    }
    for (var i = 0; i < coins.length; i++) {
      final c = coins[i];
      if (c.pointer != pointer) continue;
      final nx = M.clamp(px - c.ox, minX, maxX),
          ny = M.clamp(py - c.oy, minY, maxY);
      final dt = math.max(1 / 120.0, now - c.lastT);
      c.vx = M.mix(c.vx, (nx - c.x) / dt, 0.7);
      c.vy = M.mix(c.vy, (ny - c.y) / dt, 0.7);
      c
        ..x = nx
        ..y = ny
        ..lastT = now;
      final gap = M.hypot(c.x - x, c.y - y) - radius - c.r;
      if (gap > 110 && c.neckFormed && !c.snapped) {
        c.snapped = true;
        snapTime = 0;
        cue = 2;
      }
      if (gap < 6) capture(i, M.hypot(c.vx, c.vy));
    }
    lastTouch = now;
  }

  void release(int pointer, {bool cancel = false}) {
    if (corePointer == pointer) corePointer = -1;
    for (var i = 0; i < coins.length; i++) {
      final c = coins[i];
      if (c.pointer != pointer) continue;
      c
        ..pointer = -1
        ..age = 0;
      final gap = M.hypot(c.x - x, c.y - y) - radius - c.r;
      if (!cancel && gap < 40) {
        capture(i, M.hypot(c.vx, c.vy));
      } else {
        c
          ..state = cancel ? 5 : 2
          ..fromX = c.x
          ..fromY = c.y;
      }
    }
    lastTouch = now;
  }

  void step(double dt, {bool reduced = false, bool allowAutoFlood = true}) {
    final steps = math.max(1, (dt * 120).ceil()),
        h = math.min(dt, 0.05) / steps;
    for (var k = 0; k < steps; k++) {
      now += h;
      ringTime += h;
      snapTime += h;
      carryStretchV += (-160 * carryStretch - 12 * carryStretchV) * h;
      carryStretch += carryStretchV * h;
      var captured = 0;
      for (final c in coins) {
        if ((c.state == 3 && c.age > 0.32) || c.state == 4) captured++;
      }
      final target = ringTime > 0.18 + M.firstRingPeak + 0.12
          ? captured.toDouble()
          : mass;
      massV += (90 * (target - mass) - 18 * massV) * h;
      mass += massV * h;
      angle += M.speeds[math.min(6, (M.clamp(mass, 0, 6) + 0.5).floor())] * h;
      if (corePointer < 0) {
        corePull *= math.exp(-h * 10);
        vx += (110 * (201 - x) - 16 * vx) / 1.2 * h;
        x += vx * h;
        vy += (110 * (400 - y) - 16 * vy) / 1.2 * h;
        y += vy * h;
      }
      recoilVX += (-160 * recoilX - 12 * recoilVX) * h;
      recoilX += recoilVX * h;
      recoilVY += (-160 * recoilY - 12 * recoilVY) * h;
      recoilY += recoilVY * h;
      final r = radius;
      for (var i = 0; i < coins.length; i++) {
        final c = coins[i];
        c.age += h;
        M.orbit(i, coins.length, angle, gather, mass);
        final sx = M.ox, sy = M.oy;
        final dx = x - c.x, dy = y - c.y, d = math.max(1.0, M.hypot(dx, dy));
        final gap = d - r - c.r;
        if (c.state == 0 || c.state == 5) {
          c.vx += (120 * (sx - c.x) - 14 * c.vx) * h;
          c.vy += (120 * (sy - c.y) - 14 * c.vy) * h;
          c.x += c.vx * h;
          c.y += c.vy * h;
          c.r += (22 - c.r) * math.min(1, h * 18);
          if (c.state == 5 && M.hypot(sx - c.x, sy - c.y) < 1) c.state = 0;
          if (corePointer >= 0 && gap < 6) capture(i, M.hypot(vx, vy));
        } else if (c.state == 2) {
          final pull = gap < 160 ? 9000 / math.max(gap, 20) : 0;
          final decay = math.pow(0.996, h * 1000);
          c.vx = (c.vx + dx / d * pull * h) * decay;
          c.vy = (c.vy + dy / d * pull * h) * decay;
          c.x += c.vx * h;
          c.y += c.vy * h;
          if (gap < 40) {
            capture(i, M.hypot(c.vx, c.vy));
          } else if (c.age > 0.8) {
            c
              ..state = 6
              ..age = 0
              ..fromX = c.x
              ..fromY = c.y;
          }
        } else if (c.state == 6) {
          final p = M.seg(c.age, 0, 0.8),
              startAngle = math.atan2(c.fromY - y, c.fromX - x),
              endAngle = math.atan2(sy - y, sx - x);
          const tau = 2 * math.pi;
          final turn = (endAngle - startAngle) % tau + tau;
          final a = startAngle + turn * p,
              rad = M.mix(
                M.hypot(c.fromX - x, c.fromY - y),
                M.hypot(sx - x, sy - y),
                p,
              );
          final nx = x + math.cos(a) * rad, ny = y + math.sin(a) * rad;
          c
            ..vx = (nx - c.x) / h
            ..vy = (ny - c.y) / h
            ..x = nx
            ..y = ny;
          if (p >= 1) {
            c
              ..state = 5
              ..age = 0;
          }
        } else if (c.state == 3) {
          final p = M.clamp(M.spring(c.age, 16, 200));
          c
            ..x = M.mix(c.fromX, x, p)
            ..y = M.mix(c.fromY, y, p)
            ..r = 22 * math.sqrt(math.max(0, 1 - M.seg(c.age, 0, 0.32)));
          if (c.age > 0.32) {
            c
              ..state = 4
              ..r = 0;
          }
        } else if (c.state == 1) {
          c.r += (22 * 1.12 - c.r) * math.min(1, h * 22);
        }
        c.reach = reduced || ((c.state == 0 || c.state == 5) && corePointer < 0)
            ? 0
            : M.reach(c.x, c.y, c.r, x, y, r);
        if (c.reach > 0.2 && !c.neckFormed) {
          c.neckFormed = true;
          if (c.state == 1 || c.state == 2) cue = 2;
        }
        c
          ..dye = c.state == 3 || c.state == 4
              ? 1 - M.seg(c.age, 0, 2.4)
              : c.reach
          ..heat = c.reach
          ..lean = M.sign(x - c.x) * math.min(1, mass) * 6 * math.pi / 180;
      }
      var anyReach = false, allIn = true;
      for (final c in coins) {
        if (c.reach > 0.2) anyReach = true;
        if (c.state != 4) allIn = false;
      }
      mark +=
          ((flood > 0.65 || !anyReach ? 1 : 0) - mark) * math.min(1, h * 14);
      if ((allIn && allowAutoFlood) || flood > 0) {
        floodV += (48.7 * (1 - flood) - 14 * floodV) * h;
        flood = M.clamp(flood + floodV * h);
      }
      final follow = math.min(1.0, h * 14);
      markSize = M.mix(
        markSize,
        M.mix(M.mix(60, 40, gather), 60, flood),
        follow,
      );
      cut = M.mix(
        cut,
        M.seg(flood, 0.4, 0.65) * (1 - M.seg(flood, 0.65, 0.85)),
        follow,
      );
      word = M.mix(word, M.seg(flood, 0.88, 0.98), follow);
      wordY = M.mix(wordY, 470 + 8 * (1 - M.seg(flood, 0.88, 0.98)), follow);
      stretch = reduced
          ? 1
          : math.min(1.25, 1 + M.hypot(vx, vy) / 6000 + 0.25 * corePull) +
                M.ring(ringTime - 0.18, ringSpeed) +
                carryStretch;
    }
  }

  /// The frame to draw, written into [s].
  TokenFusionScene scene(TokenFusionScene s, {bool reduced = false}) {
    final r = radius;
    s
      ..x = x + (reduced ? 0 : recoilX)
      ..y = y + (reduced ? 0 : recoilY)
      ..r = M.mix(r, 980, flood)
      ..sphere = 1 - gather * 0.6
      ..stretch = reduced ? 1 : stretch + 0.05 * M.ring(snapTime) / 0.09
      ..axis = corePointer >= 0 && M.hypot(vx, vy) > 1
          ? math.atan2(vy, vx)
          : ringAxis
      ..ringScale = 1 - gather * 0.324
      ..mark = reduced && flood > 0 ? 1 : mark
      ..markSize = reduced && flood > 0 ? 60 : markSize
      ..cut = reduced ? 0 : cut
      ..word = reduced ? (flood > 0 ? 1 : 0) : word
      ..wordY = reduced ? 470 : wordY
      ..flood = flood;
    for (var i = 0; i < coins.length; i++) {
      final c = coins[i];
      s.coins[i]
        ..x = c.x
        ..y = c.y
        ..r =
            c.r *
            (1 + (c.snapped && !reduced ? 0.03 * M.ring(snapTime) / 0.09 : 0))
        ..reach = c.reach
        ..dye = c.dye
        ..lean = c.lean
        ..heat = c.heat;
    }
    return s;
  }
}
