import 'dart:math' as math;
import 'dart:typed_data';

// A fractal tree grown from a seed, its wind, its foliage through the seasons and what falls from
// it. A port, step for step, of Swift's `FractalTreeBloomSim.swift`.
//
// The tree is built once from a seed: every branch splits into two (now and then three) shorter,
// thinner ones, all leaning a little towards the light. Branches are stored parents first, so one
// pass lays them out. Growth runs depth by depth; the wind reaches the trunk first and each level
// after a lag, and every branch also sways on its own breeze. The season runs 0 spring, 1 summer,
// 2 autumn, 3 winter and back to 4; each site reads it a little late. Leaves fall and petals drift
// down as particles, snow falls in winter; everything is seeded and runs on a fixed tick.

abstract final class FractalTreeBloomSimTuning {
  static const maxDepth = 7;
  // The trunk, pt, and how much shorter and thinner each level is.
  static const trunkLength = 120.0;
  static const trunkWidth = 15.0;
  static const leaderRatio = 0.82;
  static const sideRatio = 0.7;
  static const widthRatio = 0.68;
  // Spread of the side shoots, rad, and the pull of every branch back towards upright.
  static const spreadMin = 0.32;
  static const spreadMax = 0.54;
  static const lightPull = 0.16;
  // Foliage on the last levels.
  static const leafLevels = 3;
  static const maxParticles = 480;
  // How far ahead of the season the earliest site runs (the latest runs exactly on it).
  static const siteLead = 0.35;
  // Wind: how fast the trunk takes it up and each level after it (1/s), and how far it bends.
  static const windTrunkRate = 5.0;
  static const windLevelRate = 3.6;
  static const bend = 0.32;
  // The breeze every branch sways in: amplitude at the tips, rad, and its pace.
  static const breeze = 0.05;
  static const breezeSpeed = 1.3;

  // Particle kinds.
  static const petal = 0;
  static const leaf = 1;
  static const snow = 2;
}

typedef _T = FractalTreeBloomSimTuning;

/// xorshift32 in [0, 1) on a seed held by the caller (the state is one element of [s]).
double fractalTreeBloomRandom(Uint32List s) {
  var x = s[0];
  x = (x ^ (x << 13)) & 0xFFFFFFFF;
  x ^= x >> 17;
  x = (x ^ (x << 5)) & 0xFFFFFFFF;
  s[0] = x;
  return x / 4294967296;
}

abstract final class FractalTreeBloomEase {
  /// Ease out (cubic).
  static double out(double t) {
    final k = math.min(1.0, math.max(0.0, t));
    return 1 - (1 - k) * (1 - k) * (1 - k);
  }

  /// Ease in and out (cubic).
  static double inOut(double t) {
    final k = math.min(1.0, math.max(0.0, t));
    if (k < 0.5) return 4 * k * k * k;
    final u = -2 * k + 2;
    return 1 - u * u * u / 2;
  }

  /// Ease out with a little overshoot.
  static double outBack(double t) {
    final k = math.min(1.0, math.max(0.0, t));
    final u = k - 1;
    return 1 + 2.4 * u * u * u + 1.4 * u * u;
  }
}

/// The mound the tree stands on: a low hump on a flat ground line.
class FractalTreeBloomGround {
  const FractalTreeBloomGround(this.base, this.cx, this.bump, this.spread);
  final double base, cx, bump, spread;

  /// Height of the ground at x.
  double y(double x) {
    final u = (x - cx) / spread;
    return base - bump * math.exp(-u * u);
  }
}

class FractalTreeBloomTree {
  /// Builds the tree for a seed (the same seed always grows the same tree).
  factory FractalTreeBloomTree(int seed) {
    final state = Uint32List(1)..[0] = (seed | 1) & 0xFFFFFFFF;
    double rnd() => fractalTreeBloomRandom(state);
    const maxBranches = 1200;
    final parent = Int32List(maxBranches);
    final depth = Int32List(maxBranches);
    final length = Float64List(maxBranches);
    final angle = Float64List(maxBranches);
    final width = Float64List(maxBranches);
    final phase = Float64List(maxBranches);
    // The trunk, slightly off upright.
    parent[0] = -1;
    depth[0] = 0;
    length[0] = _T.trunkLength;
    angle[0] = (rnd() - 0.5) * 0.08;
    width[0] = _T.trunkWidth;
    phase[0] = 0;
    var count = 1;
    // Breadth first: parents always come before their children.
    final absAngle = Float64List(maxBranches)..[0] = angle[0];
    for (var i = 0; i < count && count < maxBranches - 3; i++) {
      final d = depth[i];
      if (d >= _T.maxDepth) continue;
      final three = d == 0 ? rnd() < 0.6 : rnd() < 0.06;
      final n = three ? 3 : 2;
      final spread = _T.spreadMin + (_T.spreadMax - _T.spreadMin) * rnd();
      // The leader goes to one side a little, the others further the other way.
      final lean = rnd() < 0.5 ? -1.0 : 1.0;
      for (var k = 0; k < n; k++) {
        final leader = k == 0;
        double a;
        if (leader) {
          a = lean * spread * (0.18 + 0.2 * rnd());
        } else if (n == 2) {
          a = -lean * spread * (0.85 + 0.3 * rnd());
        } else {
          a = (k == 1 ? -lean : lean) * spread * (0.9 + 0.35 * rnd());
        }
        // Lean back towards the light.
        final absolute = absAngle[i] + a;
        a -= absolute * _T.lightPull;
        final ratio =
            (leader ? _T.leaderRatio : _T.sideRatio) * (0.9 + 0.2 * rnd());
        parent[count] = i;
        depth[count] = d + 1;
        length[count] = length[i] * ratio;
        angle[count] = a;
        width[count] = width[i] * _T.widthRatio * (leader ? 1 : 0.86);
        phase[count] = rnd() * math.pi * 2;
        absAngle[count] = absAngle[i] + a;
        count += 1;
      }
    }
    // Foliage sites along the last levels.
    const maxSites = 900;
    final siteBranch = <int>[], siteKind = <int>[];
    final siteAt = <double>[], siteSide = <double>[], siteSize = <double>[];
    final siteSpin = <double>[], siteLag = <double>[], siteFall = <double>[];
    final siteHue = <double>[];
    var sites = 0;
    for (var i = 0; i < count && sites < maxSites; i++) {
      if (depth[i] < _T.maxDepth - _T.leafLevels + 1) continue;
      // A twig bears one at its tip; the boughs below it one now and then.
      if (depth[i] < _T.maxDepth && rnd() > 0.6) continue;
      final n = depth[i] == _T.maxDepth ? 2 : 1;
      for (var k = 0; k < n && sites < maxSites; k++) {
        siteBranch.add(i);
        siteAt.add(
          depth[i] == _T.maxDepth && k == 0
              ? 0.85 + 0.15 * rnd()
              : 0.4 + 0.4 * rnd(),
        );
        siteSide.add((rnd() - 0.5) * 7);
        siteSize.add(0.75 + 0.5 * rnd());
        siteSpin.add(rnd() * math.pi * 2);
        siteLag.add(rnd() * 0.35);
        // A few leaves let go during autumn, the rest as winter comes.
        if (rnd() < 0.4) {
          siteFall.add(1.85 + rnd() * 0.45);
        } else {
          siteFall.add(2.3 + rnd() * 0.4);
        }
        siteHue.add(rnd());
        siteKind.add(rnd() < 0.62 ? 0 : 1);
        sites += 1;
      }
    }
    return FractalTreeBloomTree._(
      count,
      Int32List.sublistView(parent, 0, count),
      Int32List.sublistView(depth, 0, count),
      Float64List.sublistView(length, 0, count),
      Float64List.sublistView(angle, 0, count),
      Float64List.sublistView(width, 0, count),
      Float64List.sublistView(phase, 0, count),
      sites,
      Int32List.fromList(siteBranch),
      Float64List.fromList(siteAt),
      Float64List.fromList(siteSide),
      Float64List.fromList(siteSize),
      Float64List.fromList(siteSpin),
      Float64List.fromList(siteLag),
      Float64List.fromList(siteFall),
      Float64List.fromList(siteHue),
      Int32List.fromList(siteKind),
    );
  }

  FractalTreeBloomTree._(
    this.count,
    this.parent,
    this.depth,
    this.length,
    this.angle,
    this.width,
    this.phase,
    this.sites,
    this.siteBranch,
    this.siteAt,
    this.siteSide,
    this.siteSize,
    this.siteSpin,
    this.siteLag,
    this.siteFall,
    this.siteHue,
    this.siteKind,
  ) : bx = Float64List(count),
      by = Float64List(count),
      tx = Float64List(count),
      ty = Float64List(count),
      abs = Float64List(count),
      w0 = Float64List(count),
      w1 = Float64List(count),
      shown = Float64List(count),
      siteSeen = Float64List(sites)..fillRange(0, sites, -1);

  final int count;
  final Int32List parent, depth;
  final Float64List length, angle, width, phase;

  /// Laid out each tick: base, tip, absolute angle and drawn width at base and tip.
  final Float64List bx, by, tx, ty, abs, w0, w1, shown;

  /// Foliage sites: branch, place along it (0…1), offset across it, size and look; how late the
  /// site reads the season (0…0.35), when its leaf falls, its autumn colour and its blossom kind.
  final int sites;
  final Int32List siteBranch, siteKind;
  final Float64List siteAt, siteSide, siteSize, siteSpin, siteLag, siteFall;
  final Float64List siteHue;

  /// Its season last tick (for leaves falling and petals dropping as it passes).
  final Float64List siteSeen;

  /// How far a branch at `depth` has grown (0…1) at `growth` (0 … maxDepth + 1).
  static double grownAt(double growth, int depth) =>
      FractalTreeBloomEase.out(growth - depth);

  /// Lays the tree out from its root at (x, y), bent by each level's wind and its own breeze.
  void layout(
    FractalTreeBloomWeather weather,
    double x,
    double y,
    double growth,
    double sway,
  ) {
    final t = weather.time;
    const maxD = _T.maxDepth * 1.0;
    for (var i = 0; i < count; i++) {
      final d = depth[i];
      final p = parent[i];
      final dd = d.toDouble();
      final grown = grownAt(growth, d);
      // Thin branches give more: the bend grows towards the tips.
      final flex = (dd + 1) / (maxD + 1);
      final lean =
          flex *
          flex *
          (_T.bend * weather.levels[d] +
              _T.breeze *
                  math.sin(
                    t * _T.breezeSpeed * (1 + dd * 0.06) + phase[i] - dd * 0.5,
                  )) *
          sway;
      final a = (p < 0 ? 0 : abs[p]) + angle[i] + lean * (d == 0 ? 0.25 : 1);
      abs[i] = a;
      final x0 = p < 0 ? x : tx[p];
      final y0 = p < 0 ? y : ty[p];
      final len = length[i] * grown;
      bx[i] = x0;
      by[i] = y0;
      tx[i] = x0 + math.sin(a) * len;
      ty[i] = y0 - math.cos(a) * len;
      shown[i] = grown;
      final w = width[i] * (0.35 + 0.65 * grown);
      w0[i] = p < 0 ? w : math.min(w, w1[p]);
      w1[i] = w * _T.widthRatio * 1.05;
    }
  }

  /// Whether a site's leaf drops as a falling leaf (most do); the rest wither on the twig.
  bool leafFalls(int i) => siteSpin[i] < math.pi * 1.4;

  /// The season (0…4) as a site reads it, wrapped into 0…4.
  static double localSeason(double season, double lag) {
    final s = season + _T.siteLead - lag;
    return s - 4 * (s / 4).floorToDouble();
  }
}

class FractalTreeBloomWeather {
  FractalTreeBloomWeather(int seed) : seed = seed & 0xFFFFFFFF;

  /// The wind the finger (or the script) asks for, the wind now, its speed, and each level's share.
  double target = 0, wind = 0, windSpeed = 0;
  final levels = Float64List(_T.maxDepth + 1);
  double time = 0;
  int seed;
  double snowDue = 0;

  /// One tick of the wind: it springs towards the target; each level follows the one below, late.
  void step(double dt) {
    time += dt;
    // A soft, slightly underdamped spring, so a released bough swings back past rest once.
    final accel = 26 * (target - wind) - 6.5 * windSpeed;
    windSpeed += accel * dt;
    wind += windSpeed * dt;
    levels[0] += (wind - levels[0]) * math.min(1, _T.windTrunkRate * dt);
    for (var d = 1; d <= _T.maxDepth; d++) {
      levels[d] +=
          (levels[d - 1] - levels[d]) * math.min(1, _T.windLevelRate * dt);
    }
  }
}

/// A fixed pool of falling petals, leaves and snowflakes.
class FractalTreeBloomParticles {
  static const n = _T.maxParticles;

  int count = 0;
  final kind = Uint8List(n);
  final x = Float64List(n), y = Float64List(n);
  final vx = Float64List(n), vy = Float64List(n);
  final rot = Float64List(n), spin = Float64List(n);
  final size = Float64List(n), hue = Float64List(n), phase = Float64List(n);

  /// Seconds since it came to rest on the ground (−1 while falling).
  final rest = Float64List(n);

  /// Next slot to reuse when the pool is full.
  int cursor = 0;
  final _state = Uint32List(1);

  /// Adds a particle; when the pool is full the oldest one makes room.
  void _spawn(int k, double px, double py, double s, double h) {
    var i = count;
    if (i >= n) {
      i = cursor % n;
      cursor = i + 1;
    } else {
      count += 1;
    }
    kind[i] = k;
    x[i] = px;
    y[i] = py;
    vx[i] = (fractalTreeBloomRandom(_state) - 0.5) * 20;
    vy[i] = k == _T.snow ? 20 : -6 - fractalTreeBloomRandom(_state) * 10;
    rot[i] = fractalTreeBloomRandom(_state) * math.pi * 2;
    spin[i] = (fractalTreeBloomRandom(_state) - 0.5) * 5;
    size[i] = s;
    hue[i] = h;
    phase[i] = fractalTreeBloomRandom(_state) * math.pi * 2;
    rest[i] = -1;
  }

  /// Leaves fall and petals drop as each site passes its moment in the season; snow falls in
  /// winter; every particle drifts down on the wind and rests on the ground a while, fading.
  void step(
    FractalTreeBloomTree tree,
    FractalTreeBloomWeather weather,
    double season,
    double dt,
    double width,
    FractalTreeBloomGround ground,
    bool falling,
  ) {
    _state[0] = weather.seed;
    for (var i = 0; i < tree.sites; i++) {
      final s = FractalTreeBloomTree.localSeason(season, tree.siteLag[i]);
      final before = tree.siteSeen[i];
      tree.siteSeen[i] = s;
      if (before < 0 || s < before || !falling) continue;
      final b = tree.siteBranch[i];
      if (tree.shown[b] < 0.99) continue;
      final px = tree.bx[b] + (tree.tx[b] - tree.bx[b]) * tree.siteAt[i];
      final py = tree.by[b] + (tree.ty[b] - tree.by[b]) * tree.siteAt[i];
      // A leaf lets go at its own moment in autumn.
      if (tree.leafFalls(i) &&
          before < tree.siteFall[i] &&
          s >= tree.siteFall[i]) {
        _spawn(_T.leaf, px, py, tree.siteSize[i], tree.siteHue[i]);
      }
      // About half the blossoms shed a petal as the leaves come.
      final shed = 0.5 + tree.siteHue[i] * 0.4;
      if (tree.siteKind[i] == 0 &&
          tree.siteHue[i] < 0.55 &&
          before < shed &&
          s >= shed) {
        _spawn(_T.petal, px, py, tree.siteSize[i], tree.siteHue[i]);
      }
    }
    // Snow from above the screen while it is winter.
    final s = season - 4 * (season / 4).floorToDouble();
    final snowing = falling && s > 2.85 && s < 3.85;
    if (snowing) {
      weather.snowDue += dt * 24;
      while (weather.snowDue >= 1) {
        weather.snowDue -= 1;
        final sx = fractalTreeBloomRandom(_state) * (width + 120) - 60;
        final size = 0.5 + fractalTreeBloomRandom(_state) * 0.7;
        final h = fractalTreeBloomRandom(_state);
        _spawn(_T.snow, sx, -10, size, h);
      }
    } else {
      weather.snowDue = 0;
    }
    weather.seed = _state[0];

    final wind = weather.wind;
    for (var i = 0; i < count; i++) {
      if (rest[i] >= 0) {
        rest[i] += dt;
        continue;
      }
      final k = kind[i];
      // Each kind drifts down at its own pace, swept by the wind and fluttering side to side.
      final fall = k == _T.snow
          ? 60 + size[i] * 30
          : (k == _T.leaf ? 105.0 : 66.0);
      final flutter = k == _T.snow ? 10.0 : 26.0;
      final drift =
          wind * (k == _T.snow ? 70 : 95) +
          math.sin(weather.time * 2.1 + phase[i]) * flutter;
      vx[i] += (drift - vx[i]) * math.min(1, dt * 2.4);
      vy[i] += (fall - vy[i]) * math.min(1, dt * 1.8);
      x[i] += vx[i] * dt;
      y[i] += vy[i] * dt;
      rot[i] +=
          spin[i] * dt * (k == _T.snow ? 0.3 : 1) +
          math.sin(weather.time * 3 + phase[i]) * dt;
      final floor = ground.y(x[i]) - (k == _T.snow ? 1 : 2);
      if (y[i] >= floor) {
        y[i] = floor;
        rest[i] = 0;
      }
    }
    // Drop what has rested long enough, keeping the pool packed.
    var m = 0;
    for (var i = 0; i < count; i++) {
      final keep =
          rest[i] < (kind[i] == _T.snow ? 1.2 : 2) &&
          x[i] > -80 &&
          x[i] < width + 80;
      if (!keep) continue;
      if (m != i) {
        kind[m] = kind[i];
        x[m] = x[i];
        y[m] = y[i];
        vx[m] = vx[i];
        vy[m] = vy[i];
        rot[m] = rot[i];
        spin[m] = spin[i];
        size[m] = size[i];
        hue[m] = hue[i];
        phase[m] = phase[i];
        rest[m] = rest[i];
      }
      m += 1;
    }
    count = m;
  }
}
