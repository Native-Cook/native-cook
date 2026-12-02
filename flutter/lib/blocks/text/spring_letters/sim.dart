import 'dart:math' as math;
import 'dart:typed_data';

/// The letters' physics, ported step for step from the Swift `SpringLettersSim` (itself the React
/// Native `SpringLettersSim.ts`). It knows nothing of the font: each letter is just a box. The
/// widget calls [SpringLettersSim.step] once a frame and draws what it finds.
abstract final class SpringLettersPhysics {
  static const maxLetters = 8;
  static const words = ['BOUNCE', 'SPRING', 'WOBBLE', 'JIGGLE'];

  static const gravity = 2600.0;
  static const homeX = 60.0;
  static const homeXDamping = 4.6;
  static const homeY = 10.0;
  static const air = 0.5;
  static const upright = 150.0;
  static const uprightDamping = 8.0;
  static const link = 75.0;
  static const linkDamping = 5.0;
  static const grab = 330.0;
  static const grabReach = 26.0;
  static const grabDamping = 20.0;
  static const throwShare = 0.65;
  static const maxSpeed = 2800.0;
  static const bounce = 0.42;
  static const bounceBelow = 140.0;
  static const friction = 0.5;
  static const rounding = 0.6;
  static const flickMin = 450.0;
  static const flickWave = 1300.0;
  static const flickPower = 0.7;
  static const flickMax = 1750.0;
  static const leaveTime = 0.45;
  static const leaveStagger = 0.035;
  static const dropDelay = 0.12;
  static const dropStagger = 0.075;
  static const dropFrom = 140.0;

  static const dtCap = 1.0 / 30;
  static const substeps = 6;

  /// autoPlay: drag the O up and fling it, flick the floor, change word, drag the G and throw it,
  /// change back, rest.
  static const loop = 12.0;

  /// [start, end, letter, release vx, release vy, then (dx, dy) pairs the finger passes through]
  static const drags = <List<double>>[
    [0.6, 1.75, 1, 1100, -900, 0, 0, 30, -90, 70, -190, 90, -230],
    [6.2, 7.35, 5, -1000, -700, 0, 0, -30, -80, -90, -170, -130, -210],
  ];
  static const flickAt = 3.2;
  static const swaps = <(double, int)>[(4.7, 1), (8.5, 0)];

  /// After a touch the loop waits this long, then starts over.
  static const userHold = 3.5;

  static double easeInOut(double t) =>
      t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;

  /// Did the loop clock pass `at` going from `before` to `now` (wrapping at [loop])?
  static bool crossed(double before, double now, double at) =>
      now >= before ? before < at && now >= at : before < at || now >= at;
}

typedef _P = SpringLettersPhysics;

/// The letters' state, mutated in place once a frame.
class SpringLettersSim {
  SpringLettersSim({required this.looping, required this.still});

  double time = 0;
  double clock = 0;
  double hold = 0;
  bool looping;
  bool still;
  int seed = 7;
  double floor = 0, left = 0, right = 0, ceiling = 0;
  int word = 0;
  int count = 0;
  final x = Float64List(_P.maxLetters);
  final y = Float64List(_P.maxLetters);
  final a = Float64List(_P.maxLetters);
  final vx = Float64List(_P.maxLetters);
  final vy = Float64List(_P.maxLetters);
  final va = Float64List(_P.maxLetters);
  final restX = Float64List(_P.maxLetters);
  final restY = Float64List(_P.maxLetters);
  final halfW = Float64List(_P.maxLetters);
  final halfH = Float64List(_P.maxLetters);

  /// Seconds before each new letter drops in (hidden until then); 0 once it has.
  final wait = Float64List(_P.maxLetters);

  /// Seconds since the word was placed; with reduced motion the new word fades in over this.
  double arrive = 0;
  final kick = Float64List(_P.maxLetters);
  final kickIn = Float64List(_P.maxLetters)..fillRange(0, _P.maxLetters, -1);
  int leftWord = -1;
  int leftCount = 0;
  final lx = Float64List(_P.maxLetters);
  final ly = Float64List(_P.maxLetters);
  final la = Float64List(_P.maxLetters);
  double leaveAge = -1;
  bool down = false;
  bool scripted = false;
  double fx = 0, fy = 0, fvx = 0, fvy = 0;
  int held = -1;
  double gx = 0, gy = 0;
  double dragX = 0, dragY = 0;
  int userGrabs = 0, userFlicks = 0, userSwaps = 0;
  double tapAge = -1, tapX = 0, tapY = 0;

  /// A seeded random number in [0, 1) (mulberry32 with 32-bit integer maths).
  double random() {
    seed = (seed + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = seed;
    t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF;
    t =
        (t ^ ((t + (((t ^ (t >> 7)) * (t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF)) &
        0xFFFFFFFF;
    return (t ^ (t >> 14)) / 4294967296;
  }

  /// Lays a word out on the floor. `boxes[word]` holds each letter's width and height, flat.
  void placeWord(
    int word,
    List<List<double>> boxes,
    double gap, {
    required bool drop,
  }) {
    if (word < 0 || word >= boxes.length) return;
    final sizes = boxes[word];
    final n = math.min(_P.maxLetters, sizes.length ~/ 2);
    var total = gap * (n - 1);
    for (var i = 0; i < n; i++) {
      total += math.max(2.0, sizes[i * 2]);
    }
    var px = (left + right) / 2 - total / 2;
    this.word = word;
    count = n;
    arrive = drop ? 0 : 1;
    for (var i = 0; i < n; i++) {
      final hw = math.max(1.0, sizes[i * 2] / 2);
      final hh = math.max(1.0, sizes[i * 2 + 1] / 2);
      halfW[i] = hw;
      halfH[i] = hh;
      restX[i] = px + hw;
      restY[i] = floor - hh;
      px += hw * 2 + gap;
      kickIn[i] = -1;
      if (drop && !still) {
        wait[i] = _P.dropDelay + i * _P.dropStagger;
        x[i] = restX[i] + (random() - 0.5) * 30;
        y[i] = ceiling - _P.dropFrom - hh;
        a[i] = (random() - 0.5) * 0.9;
        vx[i] = 0;
        vy[i] = 0;
        va[i] = (random() - 0.5) * 6;
      } else {
        wait[i] = 0;
        x[i] = restX[i];
        y[i] = restY[i];
        a[i] = 0;
        vx[i] = 0;
        vy[i] = 0;
        va[i] = 0;
      }
    }
  }

  /// Swaps to word [next]: the letters on the floor leave, the new ones drop in.
  void swapWord(
    int next,
    List<List<double>> boxes,
    double gap, {
    required bool user,
  }) {
    leftWord = word;
    leftCount = count;
    for (var i = 0; i < count; i++) {
      lx[i] = x[i];
      ly[i] = y[i];
      la[i] = a[i];
    }
    leaveAge = 0;
    held = -1;
    placeWord(next, boxes, gap, drop: true);
    if (user) {
      userSwaps += 1;
      hold = _P.userHold;
    }
  }

  /// The letter under a point, topmost first, or -1.
  int letterAt(double px, double py) {
    for (var i = count - 1; i >= 0; i--) {
      if (wait[i] > 0) continue;
      final dx = px - x[i];
      final dy = py - y[i];
      final c = math.cos(-a[i]);
      final s = math.sin(-a[i]);
      final lx = dx * c - dy * s;
      final ly = dx * s + dy * c;
      if (lx.abs() < halfW[i] + 12 && ly.abs() < halfH[i] + 12) return i;
    }
    var best = -1;
    var bestDistance = double.infinity;
    for (var i = 0; i < count; i++) {
      if (wait[i] > 0) continue;
      final d = _hypot(px - x[i], py - y[i]);
      if (d < math.max(halfW[i], halfH[i]) + _P.grabReach && d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  void _grab(int i) {
    final dx = fx - x[i];
    final dy = fy - y[i];
    final c = math.cos(-a[i]);
    final s = math.sin(-a[i]);
    held = i;
    gx = dx * c - dy * s;
    gy = dx * s + dy * c;
  }

  void _letGo() {
    final i = held;
    if (i < 0) return;
    held = -1;
    if (still) return;
    var tx = vx[i] * (1 - _P.throwShare) + fvx * _P.throwShare;
    var ty = vy[i] * (1 - _P.throwShare) + fvy * _P.throwShare;
    final speed = _hypot(tx, ty);
    if (speed > _P.maxSpeed) {
      tx *= _P.maxSpeed / speed;
      ty *= _P.maxSpeed / speed;
    }
    vx[i] = tx;
    vy[i] = ty;
  }

  void _flick(double at, double speed, {required bool user}) {
    if (still) return;
    final power = math.min(_P.flickMax, 380 + speed.abs() * _P.flickPower);
    final width = math.max(1.0, right - left);
    for (var i = 0; i < count; i++) {
      final far = (x[i] - at).abs();
      kick[i] = power * (1 - (0.3 * far) / width);
      kickIn[i] = far / _P.flickWave;
    }
    if (user) userFlicks += 1;
  }

  void fingerDown(double px, double py) {
    down = true;
    scripted = false;
    fx = px;
    fy = py;
    fvx = 0;
    fvy = 0;
    hold = _P.userHold;
    final i = letterAt(px, py);
    if (i >= 0) {
      _grab(i);
      userGrabs += 1;
    } else {
      held = -1;
    }
  }

  void fingerMove(double px, double py, double svx, double svy) {
    if (!down || scripted) return;
    fx = px;
    fy = py;
    fvx = svx;
    fvy = svy;
    hold = _P.userHold;
  }

  /// The finger lifts: a held letter is thrown; a flick up from empty floor makes every letter jump.
  void fingerUp(double svx, double svy) {
    if (!down || scripted) return;
    down = false;
    fvx = svx;
    fvy = svy;
    hold = _P.userHold;
    if (held >= 0) {
      _letGo();
    } else if (svy < -_P.flickMin) {
      _flick(fx, svy, user: true);
    }
  }

  /// A double tap at a point: the next word.
  void doubleTap(double px, double py, List<List<double>> boxes, double gap) {
    if (boxes.isEmpty) return;
    tapAge = 0;
    tapX = px;
    tapY = py;
    swapWord((word + 1) % boxes.length, boxes, gap, user: true);
  }

  void _playScript(
    double before,
    double now,
    List<List<double>> boxes,
    double gap,
  ) {
    for (final d in _P.drags) {
      final start = d[0];
      final end = d[1];
      final letter = d[2].toInt();
      if (_P.crossed(before, now, start) && letter < count) {
        down = true;
        scripted = true;
        fx = x[letter];
        fy = y[letter] - halfH[letter] * 0.25;
        fvx = 0;
        fvy = 0;
        _grab(letter);
        gx = 0;
        gy = -halfH[letter] * 0.25;
        dragX = fx;
        dragY = fy;
      }
      if (scripted && down && held == letter && now > start && now < end) {
        final keys = (d.length - 5) ~/ 2;
        final t = _P.easeInOut((now - start) / (end - start)) * (keys - 1);
        final k = math.min(keys - 2, t.floor());
        final f = t - k;
        fx = dragX + d[5 + k * 2] + (d[7 + k * 2] - d[5 + k * 2]) * f;
        fy = dragY + d[6 + k * 2] + (d[8 + k * 2] - d[6 + k * 2]) * f;
      }
      if (_P.crossed(before, now, end) && scripted && down) {
        fvx = d[3];
        fvy = d[4];
        down = false;
        _letGo();
      }
    }
    if (_P.crossed(before, now, _P.flickAt))
      _flick((left + right) / 2, -1500, user: false);
    for (final (at, next) in _P.swaps) {
      if (!_P.crossed(before, now, at)) continue;
      tapAge = 0;
      tapX = (left + right) / 2;
      tapY = floor - 70;
      swapWord(next, boxes, gap, user: false);
    }
  }

  void _push(int i, double fx, double fy, double px, double py, double h) {
    final inertia = (4 * (halfW[i] * halfW[i] + halfH[i] * halfH[i])) / 12;
    final rx = px - x[i];
    final ry = py - y[i];
    vx[i] += fx * h;
    vy[i] += fy * h;
    va[i] += ((rx * fy - ry * fx) / inertia) * h;
  }

  double _worldX(int i, double lx, double ly) =>
      x[i] + lx * math.cos(a[i]) - ly * math.sin(a[i]);
  double _worldY(int i, double lx, double ly) =>
      y[i] + lx * math.sin(a[i]) + ly * math.cos(a[i]);

  static double _sign(double v) => v > 0 ? 1 : (v < 0 ? -1 : 0);
  static double _hypot(double a, double b) => math.sqrt(a * a + b * b);

  void _collide(int i) {
    final inertia = (4 * (halfW[i] * halfW[i] + halfH[i] * halfH[i])) / 12;
    final round = math.min(halfW[i], halfH[i]) * _P.rounding;
    final c = math.cos(a[i]);
    final sn = math.sin(a[i]);
    final dx = sn;
    final dy = c;
    final lx = (halfW[i] - round) * _sign(dx) + round * dx;
    final ly = (halfH[i] - round) * _sign(dy) + round * dy;
    final cx = lx * c - ly * sn;
    final cy = lx * sn + ly * c;
    final deepest = y[i] + cy - floor;
    if (deepest > 0) {
      y[i] -= deepest;
      final vcx = vx[i] - va[i] * cy;
      final vcy = vy[i] + va[i] * cx;
      if (vcy > 0) {
        final e = vcy > _P.bounceBelow ? _P.bounce : 0.0;
        final j = ((1 + e) * vcy) / (1 + (cx * cx) / inertia);
        vy[i] -= j;
        va[i] -= (cx * j) / inertia;
        final jt0 = -vcx / (1 + (cy * cy) / inertia);
        final jt = math.max(-_P.friction * j, math.min(_P.friction * j, jt0));
        vx[i] += jt;
        va[i] -= (cy * jt) / inertia;
      }
    }
    final reach = _hypot(halfW[i], halfH[i]) * 0.8;
    if (x[i] - reach < left) {
      x[i] = left + reach;
      if (vx[i] < 0) vx[i] *= -0.5;
    }
    if (x[i] + reach > right) {
      x[i] = right - reach;
      if (vx[i] > 0) vx[i] *= -0.5;
    }
    if (y[i] - reach < ceiling && vy[i] < 0 && held != i) {
      y[i] = ceiling + reach;
      if (vy[i] < 0) vy[i] *= -0.5;
    }
  }

  void _forces(double h) {
    for (var i = 0; i < count; i++) {
      if (wait[i] > 0) continue;
      vx[i] += (_P.homeX * (restX[i] - x[i]) - _P.homeXDamping * vx[i]) * h;
      vy[i] += (_P.gravity + _P.homeY * (restY[i] - y[i]) - _P.air * vy[i]) * h;
      va[i] += (-_P.upright * a[i] - _P.uprightDamping * va[i]) * h;
    }
    if (count >= 2) {
      for (var i = 0; i < count - 1; i++) {
        final j = i + 1;
        if (wait[i] > 0 || wait[j] > 0) continue;
        final ax = _worldX(i, halfW[i], 0);
        final ay = _worldY(i, halfW[i], 0);
        final bx = _worldX(j, -halfW[j], 0);
        final by = _worldY(j, -halfW[j], 0);
        final rest = restX[j] - halfW[j] - (restX[i] + halfW[i]);
        final dx = bx - ax;
        final dy = by - ay;
        final hl = _hypot(dx, dy);
        final length = hl == 0 ? 1e-3 : hl;
        final ux = dx / length;
        final uy = dy / length;
        final vax = vx[i] - va[i] * (ay - y[i]);
        final vay = vy[i] + va[i] * (ax - x[i]);
        final vbx = vx[j] - va[j] * (by - y[j]);
        final vby = vy[j] + va[j] * (bx - x[j]);
        final stretch = (vbx - vax) * ux + (vby - vay) * uy;
        final f = _P.link * (length - rest) + _P.linkDamping * stretch;
        _push(i, f * ux, f * uy, ax, ay, h);
        _push(j, -f * ux, -f * uy, bx, by, h);
      }
    }
    final g = held;
    if (g >= 0 && wait[g] <= 0) {
      final px = _worldX(g, gx, gy);
      final py = _worldY(g, gx, gy);
      final vpx = vx[g] - va[g] * (py - y[g]);
      final vpy = vy[g] + va[g] * (px - x[g]);
      final pullX = _P.grab * (fx - px) - _P.grabDamping * vpx;
      final pullY = _P.grab * (fy - py) - _P.grabDamping * vpy;
      _push(g, pullX, pullY, px, py, h);
    }
  }

  /// One frame: the script, the drops and kicks, the physics, the leaving word.
  void step(double frameDt, List<List<double>> boxes, double gap) {
    if (!frameDt.isFinite) return;
    final dt = math.min(math.max(frameDt, 0.0), _P.dtCap);
    if (dt <= 0) return;
    time += dt;
    arrive += dt;

    if (hold > 0) {
      if (!down) hold -= dt;
      if (hold <= 0 && looping) {
        clock = 0;
        if (word != 0) swapWord(0, boxes, gap, user: false);
      }
    } else if (looping) {
      final before = clock;
      clock = (clock + dt) % _P.loop;
      _playScript(before, clock, boxes, gap);
    }

    for (var i = 0; i < count; i++) {
      if (wait[i] > 0) wait[i] = math.max(0, wait[i] - dt);
      if (kickIn[i] >= 0) {
        kickIn[i] -= dt;
        if (kickIn[i] < 0 && wait[i] <= 0) {
          vy[i] = -kick[i];
          vx[i] += (random() - 0.5) * 160;
          va[i] += (random() - 0.5) * 9;
        }
      }
    }

    final h = dt / _P.substeps;
    for (var s = 0; s < _P.substeps; s++) {
      _forces(h);
      for (var i = 0; i < count; i++) {
        if (wait[i] > 0) continue;
        x[i] += vx[i] * h;
        y[i] += vy[i] * h;
        a[i] += va[i] * h;
        _collide(i);
      }
    }

    if (leaveAge >= 0) {
      leaveAge += dt;
      if (leaveAge > _P.leaveTime + _P.leaveStagger * _P.maxLetters)
        leaveAge = -1;
    }
    if (tapAge >= 0) {
      tapAge += dt;
      if (tapAge > 0.6) tapAge = -1;
    }
  }

  /// How far letter [i] of the leaving word is through leaving, 0 ... 1.
  double leaving(int i) {
    if (leaveAge < 0) return 1;
    return math.min(
      1.0,
      math.max(0.0, (leaveAge - i * _P.leaveStagger) / _P.leaveTime),
    );
  }
}
