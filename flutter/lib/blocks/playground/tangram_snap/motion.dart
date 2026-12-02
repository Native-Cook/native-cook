import 'dart:math' as math;

// The tangram: the seven classic pieces cut from one square, four silhouettes made of them, and the
// springs that move the pieces. A step-for-step port of the Swift `TangramSnapModel.swift`.
//
// Lengths are in units of the small triangle's leg (u). A pose is a centre (the mean of the
// corners), a turn in steps of 45° and a mirror flag (mirrored across the local y axis before
// turning). Screen y points down, so a positive turn is clockwise.

enum TangramSnapKind { large, medium, small, square, parallelogram }

/// `Math.round`: the nearest integer, halves towards +∞.
double tangramSnapRound(double v) {
  final r = v.floorToDouble();
  return v - r >= .5 ? r + 1 : r;
}

class TangramSnapSlot {
  const TangramSnapSlot(this.x, this.y, this.turns, this.flips);

  /// Centre in units, relative to the silhouette's centre.
  final double x, y;

  /// Every (turn step 0…7, flip) that lays the piece exactly on this slot.
  final List<int> turns, flips;
}

class TangramSnapSilhouette {
  const TangramSnapSilhouette(
    this.name,
    this.color,
    this.slots,
    this.halfW,
    this.halfH,
  );
  final String name;

  /// The solid colour it fills with when solved (rgb 0…255).
  final List<double> color;
  final List<TangramSnapSlot> slots;

  /// Half its width and height (units), for layout.
  final double halfW, halfH;
}

abstract final class TangramSnapModel {
  static final double _s2 = math.sqrt(2);
  static final double _h2 = _s2 / 2;

  /// The pieces in a fixed order; slots of every silhouette follow the same order.
  static const pieces = [
    TangramSnapKind.large,
    TangramSnapKind.large,
    TangramSnapKind.medium,
    TangramSnapKind.square,
    TangramSnapKind.parallelogram,
    TangramSnapKind.small,
    TangramSnapKind.small,
  ];

  static List<double> _raw(TangramSnapKind kind) => switch (kind) {
    TangramSnapKind.large => [0, 0, 2, 0, 0, -2],
    TangramSnapKind.medium => [0, 0, 2, 0, 1, -1],
    TangramSnapKind.small => [0, 0, 1, 0, 0, -1],
    TangramSnapKind.square => [0, 0, 1, 0, 1, -1, 0, -1],
    TangramSnapKind.parallelogram => [0, 0, 1, 0, 2, -1, 1, -1],
  };

  static (double, double) _centre(List<double> points) {
    var x = 0.0, y = 0.0;
    final n = points.length ~/ 2;
    for (var i = 0; i < n; i++) {
      x += points[i * 2];
      y += points[i * 2 + 1];
    }
    return (x / n, y / n);
  }

  static List<double> _centred(List<double> points) {
    final c = _centre(points);
    return [
      for (var i = 0; i < points.length; i++)
        i.isEven ? points[i] - c.$1 : points[i] - c.$2,
    ];
  }

  /// Each piece's corners, centred on their mean.
  static final List<List<double>> shapes = [
    for (final k in pieces) _centred(_raw(k)),
  ];

  /// A shape's corners at a pose (turn in radians, flip 0/1), around (x, y), scaled by `unit`.
  static List<double> placed(
    List<double> shape,
    double x,
    double y,
    double angle,
    double flip,
    double unit,
  ) {
    final c = math.cos(angle), s = math.sin(angle);
    final out = <double>[];
    for (var i = 0; i < shape.length; i += 2) {
      final lx = (flip > .5 ? -shape[i] : shape[i]) * unit;
      final ly = shape[i + 1] * unit;
      out
        ..add(x + lx * c - ly * s)
        ..add(y + lx * s + ly * c);
    }
    return out;
  }

  static bool _sameCorners(List<double> a, List<double> b, double eps) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i += 2) {
      var found = false;
      for (var j = 0; j < b.length; j += 2) {
        if ((a[i] - b[j]).abs() < eps && (a[i + 1] - b[j + 1]).abs() < eps) {
          found = true;
          break;
        }
      }
      if (!found) return false;
    }
    return true;
  }

  /// Solves the slots of a silhouette given as corners (y up, as drawn on squared paper).
  static TangramSnapSilhouette _solve(
    String name,
    List<double> color,
    List<List<double>> corners,
  ) {
    final down = [
      for (final p in corners)
        [for (var i = 0; i < p.length; i++) i.isOdd ? -p[i] : p[i]],
    ];
    var minX = double.infinity, maxX = -double.infinity;
    var minY = double.infinity, maxY = -double.infinity;
    for (final p in down) {
      for (var i = 0; i < p.length; i += 2) {
        minX = math.min(minX, p[i]);
        maxX = math.max(maxX, p[i]);
        minY = math.min(minY, p[i + 1]);
        maxY = math.max(maxY, p[i + 1]);
      }
    }
    final mx = (minX + maxX) / 2, my = (minY + maxY) / 2;
    final slots = <TangramSnapSlot>[];
    for (var k = 0; k < down.length; k++) {
      final c = down[k];
      final ctr = _centre(c);
      final turns = <int>[], flips = <int>[];
      for (var flip = 0; flip < 2; flip++) {
        for (var turn = 0; turn < 8; turn++) {
          final at = placed(
            shapes[k],
            ctr.$1,
            ctr.$2,
            turn * math.pi / 4,
            flip.toDouble(),
            1,
          );
          if (_sameCorners(at, c, 1e-6)) {
            turns.add(turn);
            flips.add(flip);
          }
        }
      }
      assert(turns.isNotEmpty, 'Tangram $name: piece $k is not a ${pieces[k]}');
      slots.add(TangramSnapSlot(ctr.$1 - mx, ctr.$2 - my, turns, flips));
    }
    return TangramSnapSilhouette(
      name,
      color,
      slots,
      (maxX - minX) / 2,
      (maxY - minY) / 2,
    );
  }

  static final List<TangramSnapSilhouette> silhouettes = _silhouettes();

  static List<TangramSnapSilhouette> _silhouettes() {
    final s2 = _s2, h2 = _h2;
    return [
      _solve(
        'The Cat',
        const [0xE2, 0x60, 0x3A],
        [
          [0, 0, 0, 2 * s2, s2, s2],
          [0, 0, 2 * s2, 0, s2, s2],
          [0, 0, -s2, 0, 0, s2],
          [
            .5, 2 * s2 - .5, .5 + h2, 2 * s2 - .5 + h2, //
            .5, 2 * s2 - .5 + s2, .5 - h2, 2 * s2 - .5 + h2,
          ],
          [2 * s2, 0, 2 * s2 + 1, 0, 2 * s2 + 2, 1, 2 * s2 + 1, 1],
          [
            .5 - h2, 2 * s2 - .5 + h2, .5, 2 * s2 - .5 + s2, //
            .5 - h2, 2 * s2 - .5 + h2 + s2,
          ],
          [
            .5 + h2, 2 * s2 - .5 + h2, .5, 2 * s2 - .5 + s2, //
            .5 + h2, 2 * s2 - .5 + h2 + s2,
          ],
        ],
      ),
      _solve(
        'The Boat',
        const [0x2F, 0x6D, 0xB5],
        [
          [1, 1, 1, 3, 3, 1],
          [1, 1, 1, 1 + 2 * s2, 1 - s2, 1 + s2],
          [1, 1 + 2 * s2, 1 + s2, 1 + 2 * s2, 1, 1 + 3 * s2],
          [1, 0, 2, 0, 2, 1, 1, 1],
          [1, 0, 2, 0, 3, -1, 2, -1],
          [0, 1, 1, 1, 1, 0],
          [2, 0, 2, 1, 3, 1],
        ],
      ),
      _solve(
        'The Runner',
        const [0xE3, 0xA5, 0x2C],
        [
          [0, 4, 2 * s2, 4, s2, 4 - s2],
          [s2, 4 - s2, -s2, 4 - s2, 0, 4 - 2 * s2],
          [s2, 4 - s2, 2 * s2, 4 - 2 * s2, 2 * s2, 4 - s2],
          [
            s2 + .5,
            4,
            s2 + .5 + h2,
            4 + h2,
            s2 + .5,
            4 + s2,
            s2 + .5 - h2,
            4 + h2,
          ],
          [2 * s2, 4, 2 * s2 + 1, 4, 2 * s2 + 2, 5, 2 * s2 + 1, 5],
          [2 * s2, 4 - 2 * s2, 2 * s2, 3 - 2 * s2, 2 * s2 + 1, 3 - 2 * s2],
          [0, 4, -1, 4, 0, 3],
        ],
      ),
      _solve(
        'The Swan',
        const [0xEF, 0xE6, 0xD6],
        [
          [0, 0, 2 * s2, 0, s2, s2],
          [2 * s2, s2, 2 * s2, s2 + 2, 2 * s2 - 2, s2],
          [2 * s2, 0, 2 * s2, s2, s2, s2],
          [0, 2 * s2, h2, 2 * s2 + h2, 0, 3 * s2, -h2, 2 * s2 + h2],
          [0, s2, h2, s2 + h2, h2, 2 * s2 + h2, 0, 2 * s2],
          [0, 0, 0, s2, h2, h2],
          [0, s2, s2, s2, h2, h2],
        ],
      ),
    ];
  }

  /// The widest and tallest any silhouette gets (units), for sizing the board.
  static final double maxHalfW = silhouettes
      .map((s) => s.halfW)
      .reduce(math.max);
  static final double maxHalfH = silhouettes
      .map((s) => s.halfH)
      .reduce(math.max);

  /// Where each piece rests off the board: centre (units), turn (steps of 45°) and flip.
  static const looseHalfW = 3.7;
  static const looseHalfH = 2.2;
  static const loose = <List<double>>[
    [-2.3, -.45, 3, 0],
    [2.2, .6, 7, 0],
    [0, -1.05, 4, 0],
    [-.45, 1.35, 1, 0],
    [1.45, -1.2, 2, 1],
    [-2, 1.6, 6, 0],
    [2.85, -1.5, 5, 0],
  ];

  // Springs (1/s², 1/s): free, held, snap (a little overshoot: the magnet), turn, flip, lift.
  static const springFree = (210.0, 26.0);
  static const springHeld = (900.0, 52.0);
  static const springSnap = (420.0, 24.0);
  static const springTurn = (260.0, 28.0);
  static const springFlip = (180.0, 26.8);
  static const springLift = (380.0, 36.0);

  // autoPlay (s): pieces are set one after another, the figure fills, turns into the swan with
  // its pieces, holds, and comes apart back to the cat's empty outline.
  static const loop = 13.0;
  static const placeFrom = .8;
  static const placeEvery = .74;
  static const placeTime = .58;
  static const morphAt = 7.9;
  static const resetAt = 10.3;
  static const morphTime = 1.2;

  /// The silhouette the loop morphs into once the cat is done.
  static const autoSecond = 3;

  /// `a` moved by whole turns to the nearest of `b`.
  static double nearestTurn(double a, double b) {
    const full = math.pi * 2;
    return a + full * tangramSnapRound((b - a) / full);
  }

  /// The pose that lays a piece on `slot` with the least turning from `angle`, keeping its flip
  /// unless `anyFlip`. Null when the slot needs the other face up.
  static (double, int)? slotPose(
    TangramSnapSlot slot,
    double angle,
    int flip,
    bool anyFlip,
  ) {
    var best = -1;
    var bestTurn = 0.0, bestCost = double.infinity;
    for (var k = 0; k < slot.turns.length; k++) {
      if (!anyFlip && slot.flips[k] != flip) continue;
      final turn = nearestTurn(slot.turns[k] * math.pi / 4, angle);
      final cost = (turn - angle).abs() + (slot.flips[k] != flip ? 1.2 : 0);
      if (cost < bestCost) {
        bestCost = cost;
        best = k;
        bestTurn = turn;
      }
    }
    if (best < 0) return null;
    return (bestTurn, slot.flips[best]);
  }

  /// Whether a piece turned to `angle` matches the slot's turn within `slack` rad.
  static bool turnMatches(
    TangramSnapSlot slot,
    double angle,
    int flip,
    double slack,
  ) {
    for (var k = 0; k < slot.turns.length; k++) {
      if (slot.flips[k] != flip) continue;
      final turn = nearestTurn(slot.turns[k] * math.pi / 4, angle);
      if ((turn - angle).abs() <= slack) return true;
    }
    return false;
  }

  /// A point is inside a convex polygon given as corners (either winding).
  static bool insideConvex(
    List<double> points,
    double x,
    double y, [
    int? count,
  ]) {
    var sign = 0;
    final n = (count ?? points.length) ~/ 2;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final cross =
          (points[j * 2] - points[i * 2]) * (y - points[i * 2 + 1]) -
          (points[j * 2 + 1] - points[i * 2 + 1]) * (x - points[i * 2]);
      if (cross != 0) {
        final s = cross > 0 ? 1 : -1;
        if (sign == 0) {
          sign = s;
        } else if (s != sign) {
          return false;
        }
      }
    }
    return true;
  }

  /// A convex polygon pulled in by `d` along every edge, written into [out].
  static void inset(
    List<double> points,
    double d,
    List<double> out, [
    int? count,
  ]) {
    final n = (count ?? points.length) ~/ 2;
    var area = 0.0;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      area +=
          points[i * 2] * points[j * 2 + 1] - points[j * 2] * points[i * 2 + 1];
    }
    final side = area > 0 ? 1.0 : -1.0;
    for (var i = 0; i < n; i++) {
      final h = (i + n - 1) % n, j = (i + 1) % n;
      var ax = points[i * 2] - points[h * 2];
      var ay = points[i * 2 + 1] - points[h * 2 + 1];
      var la = math.sqrt(ax * ax + ay * ay);
      var bx = points[j * 2] - points[i * 2];
      var by = points[j * 2 + 1] - points[i * 2 + 1];
      final lb = math.sqrt(bx * bx + by * by);
      if (!(la > 1e-6) || !(lb > 1e-6)) {
        out[i * 2] = points[i * 2];
        out[i * 2 + 1] = points[i * 2 + 1];
        continue;
      }
      ax /= la;
      ay /= la;
      bx /= lb;
      by /= lb;
      final nax = -ay * side, nay = ax * side;
      final nbx = -by * side, nby = bx * side;
      final mx = nax + nbx, my = nay + nby;
      la = mx * nax + my * nay;
      if (!(la > 1e-3)) {
        out[i * 2] = points[i * 2];
        out[i * 2 + 1] = points[i * 2 + 1];
        continue;
      }
      out[i * 2] = points[i * 2] + mx * d / la;
      out[i * 2 + 1] = points[i * 2 + 1] + my * d / la;
    }
  }
}

/// The seven pieces' poses, speeds, targets, spring modes, slots and drawing order.
class TangramSnapPieces {
  final x = List<double>.filled(7, 0), y = List<double>.filled(7, 0);
  final angle = List<double>.filled(7, 0);

  /// 0…1: 0 face up, 1 mirrored; drawn as a horizontal squeeze through zero.
  final flip = List<double>.filled(7, 0), lift = List<double>.filled(7, 0);
  final vx = List<double>.filled(7, 0), vy = List<double>.filled(7, 0);
  final va = List<double>.filled(7, 0), vf = List<double>.filled(7, 0);
  final vl = List<double>.filled(7, 0);
  final tx = List<double>.filled(7, 0), ty = List<double>.filled(7, 0);
  final ta = List<double>.filled(7, 0), tf = List<double>.filled(7, 0);
  final tl = List<double>.filled(7, 0);

  /// Which spring moves the piece: 0 free, 1 held, 2 snapping.
  final mode = List<int>.filled(7, 0);

  /// The slot it sits in, or -1.
  final slot = List<int>.filled(7, -1);

  /// Drawing order, bottom first.
  final order = List<int>.generate(7, (i) => i);

  void copyFrom(TangramSnapPieces f) {
    x.setAll(0, f.x);
    y.setAll(0, f.y);
    angle.setAll(0, f.angle);
    flip.setAll(0, f.flip);
    lift.setAll(0, f.lift);
    vx.setAll(0, f.vx);
    vy.setAll(0, f.vy);
    va.setAll(0, f.va);
    vf.setAll(0, f.vf);
    vl.setAll(0, f.vl);
    tx.setAll(0, f.tx);
    ty.setAll(0, f.ty);
    ta.setAll(0, f.ta);
    tf.setAll(0, f.tf);
    tl.setAll(0, f.tl);
    mode.setAll(0, f.mode);
    slot.setAll(0, f.slot);
    order.setAll(0, f.order);
  }

  /// Moves piece `i` to the top of the drawing order.
  void raise(int i) {
    var at = 0;
    for (var k = 0; k < order.length; k++) {
      if (order[k] == i) at = k;
    }
    for (var k = at; k < order.length - 1; k++) {
      order[k] = order[k + 1];
    }
    order[order.length - 1] = i;
  }

  // Semi-implicit Euler, as Swift: (value, velocity) of list [v] at i.
  static void _spring(
    List<double> value,
    List<double> velocity,
    int i,
    double target,
    double k,
    double c,
    double dt,
  ) {
    final v = velocity[i] + (k * (target - value[i]) - c * velocity[i]) * dt;
    value[i] += v * dt;
    velocity[i] = v;
  }

  /// One tick of every piece's springs.
  void step(double dt, {required bool calm}) {
    const m = TangramSnapModel.springFree;
    for (var i = 0; i < 7; i++) {
      final md = mode[i];
      final pos = md == 1
          ? TangramSnapModel.springHeld
          : md == 2
          ? TangramSnapModel.springSnap
          : m;
      // Reduced motion: the snap settles without overshoot.
      final damp = calm && md == 2 ? 2 * math.sqrt(pos.$1) : pos.$2;
      _spring(x, vx, i, tx[i], pos.$1, damp, dt);
      _spring(y, vy, i, ty[i], pos.$1, damp, dt);
      const t = TangramSnapModel.springTurn;
      _spring(angle, va, i, ta[i], t.$1, t.$2, dt);
      const f = TangramSnapModel.springFlip;
      _spring(flip, vf, i, tf[i], f.$1, f.$2, dt);
      const l = TangramSnapModel.springLift;
      _spring(lift, vl, i, tl[i], l.$1, l.$2, dt);
    }
  }

  /// Every spring at rest on its target (within a hair).
  bool get settled {
    for (var i = 0; i < 7; i++) {
      if ((x[i] - tx[i]).abs() > .01 || (y[i] - ty[i]).abs() > .01)
        return false;
      if ((angle[i] - ta[i]).abs() > 1e-4 || (flip[i] - tf[i]).abs() > 1e-4) {
        return false;
      }
      if ((lift[i] - tl[i]).abs() > 1e-4) return false;
      if (vx[i].abs() + vy[i].abs() > .01 ||
          va[i].abs() + vf[i].abs() + vl[i].abs() > 1e-3) {
        return false;
      }
    }
    return true;
  }
}
