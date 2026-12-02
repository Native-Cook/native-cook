import 'dart:math' as math;
import 'dart:typed_data';

/// Slinky Stairs — the motion. The slinky is 40 rings. Each frame places every ring (centre and
/// the direction of its long axis) from a pure function of the loop time: a ring is in the stack
/// it is leaving, in the arch, or in the stack it is building. The arch is a cubic Bézier between
/// the two stacks' tops whose end controls follow the end rings' axes, so the flipping end turns
/// over smoothly.
///
/// autoPlay (loop = 9 s):
///   0.0 – 1.2   rest on the top step.
///   1.2 – 6.4   three steps, 1.733 s each: tip over (30 %), pour (52 %), flip (18 %).
///   6.4 – 7.0   settle on the bottom step (a damped squash, 5.5 Hz).
///   7.0 – 8.4   lifted back to the top along an arc by an unseen hand holding the top ring.
///   8.4 – 9.0   rest. 9.0 is the same frame as 0.0.
abstract final class SlinkyStairsMotion {
  static const loop = 9.0;
  static const n = 40;
  static const steps = 3;
  static const walkFrom = 1.2;
  static const stepFor = (6.4 - 1.2) / 3;
  static const liftFrom = 7.0;
  static const liftFor = 1.4;

  /// Coils that live in the arch while it pours.
  static const arch = 12.0;
  static const tip = 0.3;
  static const pour = 0.82;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));

  static double easeInOutCubic(double x) {
    final k = clamp01(x);
    if (k < .5) return 4 * k * k * k;
    final m = -2 * k + 2;
    return 1 - m * m * m / 2;
  }

  static final _b = Float64List(4);

  /// Point and unit tangent of a cubic Bézier at w, written into a shared scratch list.
  static Float64List bez(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
    double dx,
    double dy,
    double w,
  ) {
    final u = 1 - w;
    final x =
        u * u * u * ax +
        3 * u * u * w * bx +
        3 * u * w * w * cx +
        w * w * w * dx;
    final y =
        u * u * u * ay +
        3 * u * u * w * by +
        3 * u * w * w * cy +
        w * w * w * dy;
    var tx =
        3 * u * u * (bx - ax) + 6 * u * w * (cx - bx) + 3 * w * w * (dx - cx);
    var ty =
        3 * u * u * (by - ay) + 6 * u * w * (cy - by) + 3 * w * w * (dy - cy);
    final l = math.sqrt(tx * tx + ty * ty);
    if (l < 1e-4) {
      tx = 0;
      ty = -1;
    } else {
      tx /= l;
      ty /= l;
    }
    _b[0] = x;
    _b[1] = y;
    _b[2] = tx;
    _b[3] = ty;
    return _b;
  }

  static void stackRings(
    SlinkyStairsPose out,
    double x,
    double y,
    int count,
    double pitch,
  ) {
    for (var i = 0; i < count; i++) {
      out.ring(x, y - i * pitch, 0, -1);
    }
  }

  /// The general walking slinky: `n1` coils stacked at A (first end at the bottom), `n2` coils
  /// stacked at B (last end at the bottom), and the rest in an arch between the given ends.
  static void walkRings(
    SlinkyStairsGeo g,
    double ax,
    double ay,
    double bx,
    double by,
    double n1,
    double n2,
    double startX,
    double startY,
    double startDir,
    double endX,
    double endY,
    double endDir,
    SlinkyStairsPose out,
  ) {
    final p = g.pitch;
    const nn = n * 1.0;
    final archCount = nn - n1 - n2;
    final span = math.sqrt(
      (endX - startX) * (endX - startX) + (endY - startY) * (endY - startY),
    );
    // Controls grow with the arch, so a short arch never loops back on itself.
    final h = math.max(1.0, math.min(170.0, span * .55 + archCount * 1.5));
    final sdx = math.cos(startDir), sdy = math.sin(startDir);
    final edx = math.cos(endDir), edy = math.sin(endDir);
    for (var i = 0; i < n; i++) {
      final di = i.toDouble();
      if (di < n1 - .5) {
        out.ring(ax, ay - di * p, 0, -1);
      } else if (di > nn - 1 - n2 + .5) {
        out.ring(bx, by - (nn - 1 - di) * p, 0, -1);
      } else {
        final lo = math.max(0.0, n1 - .5);
        final hi = math.min(nn - 1, nn - 1 - n2 + .5);
        final w = hi - lo < 1e-3 ? .5 : clamp01((di - lo) / (hi - lo));
        final b = bez(
          startX,
          startY,
          startX + sdx * h,
          startY + sdy * h,
          endX - edx * h,
          endY - edy * h,
          endX,
          endY,
          w,
        );
        out.ring(b[0], b[1], b[2], b[3]);
      }
    }
  }

  /// One step from step k to k + 1, u in 0..1.
  static void stepRings(
    SlinkyStairsGeo g,
    int k,
    double u,
    SlinkyStairsPose out,
  ) {
    final p = g.pitch;
    const nn = n * 1.0;
    final ax = g.baseX[k], ay = g.baseY[k];
    final bx = g.baseX[k + 1], by = g.baseY[k + 1];
    final hh = (nn - 1) * p;
    const up = -math.pi / 2;
    if (u < tip) {
      // The top end tips over and lands on the next step.
      final v = easeInOutCubic(u / tip);
      final nA = arch * math.min(1.0, v * 1.4);
      final n1 = nn - nA;
      final x0 = ax;
      final y0 = ay - hh;
      final ex =
          x0 +
          (bx - x0) * (3 * (1 - v) * v * v * .95 + v * v * v) +
          (1 - v) * (1 - v) * v * 3 * g.tread * .25;
      final q = 1 - v;
      final ey =
          q * q * q * y0 +
          3 * q * q * v * (y0 - g.riser * .9) +
          3 * q * v * v * (by - g.riser * 1.25) +
          v * v * v * by;
      walkRings(
        g,
        ax,
        ay,
        bx,
        by,
        n1,
        0,
        ax,
        ay - (n1 - 1) * p,
        up,
        ex,
        ey,
        up + math.pi * v,
        out,
      );
      return;
    }
    if (u < pour) {
      // Coils pour through the arch.
      final v = easeInOutCubic((u - tip) / (pour - tip));
      final n1 = (nn - arch) * (1 - v);
      final n2 = (nn - arch) * v;
      walkRings(
        g,
        ax,
        ay,
        bx,
        by,
        n1,
        n2,
        ax,
        ay - math.max(0.0, n1 - 1) * p,
        up,
        bx,
        by - math.max(0.0, n2 - 1) * p,
        math.pi / 2,
        out,
      );
      return;
    }
    // The first end leaves the old step and flips over onto the new stack.
    final v = easeInOutCubic((u - pour) / (1 - pour));
    final n2 = nn - arch * (1 - v);
    final topB = by - (nn - 1) * p;
    final q = 1 - v;
    final fx =
        q * q * q * ax +
        3 * q * q * v * (ax + g.tread * .12) +
        3 * q * v * v * (bx - g.tread * .35) +
        v * v * v * bx;
    final fy =
        q * q * q * ay +
        3 * q * q * v * (ay - g.riser * .55) +
        3 * q * v * v * (topB - 34) +
        v * v * v * topB;
    walkRings(
      g,
      ax,
      ay,
      bx,
      by,
      0,
      n2,
      fx,
      fy,
      up + math.pi * v,
      bx,
      by - math.max(0.0, n2 - 1) * p,
      math.pi / 2,
      out,
    );
  }

  /// A stack squashing after a landing: e seconds since.
  static double squash(double e) {
    if (e < 0 || e > .8) return 1;
    return 1 - .2 * math.exp(-e / .14) * math.cos(2 * math.pi * 5.5 * e);
  }

  /// Lifted along an arc from step k to step 0 (v in 0..1): the coils hang from the top ring.
  static void liftRings(
    SlinkyStairsGeo g,
    int k,
    double v,
    SlinkyStairsPose out,
  ) {
    final e = easeInOutCubic(v);
    const nn = n * 1.0;
    final hh = (nn - 1) * g.pitch;
    final x0 = g.baseX[k], y0 = g.baseY[k] - hh;
    final x1 = g.baseX[0], y1 = g.baseY[0] - hh;
    final apexY = math.min(y0, y1) - g.riser * 1.3;
    final topX = x0 + (x1 - x0) * e;
    final topY = (1 - e) * (1 - e) * y0 + 2 * (1 - e) * e * apexY + e * e * y1;
    // Velocity of the hand (for the swing) from the curve's derivative.
    final de = 6 * v * (1 - v);
    final vx = (x1 - x0) * de;
    final stretch = 1 + .9 * math.sin(math.pi * e);
    for (var i = 0; i < n; i++) {
      final d = (nn - 1 - i) / (nn - 1);
      final lag = -vx * .09 * d * d;
      out.ring(
        topX + lag,
        topY + (nn - 1 - i) * g.pitch * stretch,
        lag * .004,
        -1,
      );
    }
  }

  /// The finger holding the top ring at (px, py): the slinky stretches from its stack at step k.
  static void stretchRings(
    SlinkyStairsGeo g,
    int k,
    double px,
    double py,
    SlinkyStairsPose out,
  ) {
    final bx = g.baseX[k], by = g.baseY[k];
    final l = math.sqrt((px - bx) * (px - bx) + (py - by) * (py - by));
    const nn = n * 1.0;
    final hh = (nn - 1) * g.pitch;
    if (l <= hh) {
      // Squashed (or only leaning): a straight, tilted stack.
      final tx = l > 1e-3 ? (px - bx) / l : 0.0;
      final ty = l > 1e-3 ? (py - by) / l : -1.0;
      for (var i = 0; i < n; i++) {
        final f = i / (nn - 1);
        out.ring(bx + (px - bx) * f, by + (py - by) * f, tx, ty);
      }
      return;
    }
    final h = l * .32;
    for (var i = 0; i < n; i++) {
      final w = math.pow(i / (nn - 1), 1.5).toDouble();
      final b = bez(bx, by, bx, by - h, px, py + h, px, py, w);
      out.ring(b[0], b[1], b[2], b[3]);
    }
  }

  /// Step label value for the loop.
  static double loopLabel(double t) {
    var v = 0.0;
    for (var s = 0; s < steps; s++) {
      final a = walkFrom + s * stepFor;
      v += easeInOutCubic(seg(t, a, a + .3));
    }
    v += easeInOutCubic(seg(t, 6.4, 6.7));
    v += easeInOutCubic(seg(t, liftFrom, liftFrom + .3));
    return v;
  }

  static void loopPose(double t, SlinkyStairsGeo g, SlinkyStairsPose p) {
    p.clear();
    if (t < walkFrom) {
      stackRings(
        p,
        g.baseX[0],
        g.baseY[0],
        n,
        g.pitch * squash(t + loop - 8.4),
      );
      p.shadow(g.baseX[0], g.baseY[0], g.r, 1);
    } else if (t < 6.4) {
      final s = math.min(steps - 1, ((t - walkFrom) / stepFor).floor());
      final u = (t - walkFrom - s * stepFor) / stepFor;
      stepRings(g, s, u, p);
      final leave = u < pour
          ? 1 - seg(u, tip, pour) * .6
          : .4 * (1 - seg(u, pour, pour + .08));
      final arrive = u < tip
          ? seg(u, tip * .8, tip) * .5
          : .5 + .5 * seg(u, tip, 1);
      p.shadow(g.baseX[s], g.baseY[s], g.r, leave);
      p.shadow(g.baseX[s + 1], g.baseY[s + 1], g.r, arrive);
    } else if (t < liftFrom) {
      stackRings(
        p,
        g.baseX[steps],
        g.baseY[steps],
        n,
        g.pitch * squash(t - 6.4),
      );
      p.shadow(g.baseX[steps], g.baseY[steps], g.r, 1);
    } else if (t < liftFrom + liftFor) {
      final v = (t - liftFrom) / liftFor;
      liftRings(g, steps, v, p);
      final e = easeInOutCubic(v);
      p.shadow(g.baseX[steps], g.baseY[steps], g.r, 1 - seg(v, 0, .25));
      p.shadow(g.baseX[0], g.baseY[0], g.r * (1.4 - .4 * e), seg(v, .7, 1));
    } else {
      stackRings(p, g.baseX[0], g.baseY[0], n, g.pitch * squash(t - 8.4));
      p.shadow(g.baseX[0], g.baseY[0], g.r, 1);
    }
    p.label = loopLabel(t);
  }
}

/// The layout: the staircase, the slinky's size and the bottom panel.
class SlinkyStairsGeo {
  SlinkyStairsGeo._(
    this.w,
    this.h,
    this.top,
    this.bottom,
    this.baseX,
    this.baseY,
    this.r,
    this.pitch,
    this.tread,
    this.riser,
    this.stepY,
    this.left,
    this.panelY,
    this.panelH,
    this.deskEdge,
  );

  factory SlinkyStairsGeo(double w, double h, double top, double bottom) {
    const left = 12.0;
    final tread = (w - left * 2) / 4;
    const panelH = 120.0;
    final panelY = h - math.max(bottom, 12.0) - panelH;
    final r = math.min(36.0, tread * .4);
    const pitch = 1.7;
    const hh = (SlinkyStairsMotion.n - 1) * pitch;
    var y0 = top + 120 + hh + 56;
    var y3 = panelY - 96;
    final riser = math.max(60.0, math.min(92.0, (y3 - y0) / 3));
    // Centre the stairs in the room left between the header and the desk's front edge.
    y0 = math.max(y0, (y0 + y3) / 2 - riser * 1.5);
    y3 = y0 + riser * 3;
    final stepY = [y0, y0 + riser, y0 + riser * 2, y3];
    final deskEdge = math.min(panelY - 24, y3 + 64);
    final baseX = [for (var k = 0; k < 4; k++) left + tread * (k + .5)];
    final baseY = [for (final y in stepY) y - 8];
    return SlinkyStairsGeo._(
      w,
      h,
      top,
      bottom,
      baseX,
      baseY,
      r,
      pitch,
      tread,
      riser,
      stepY,
      left,
      panelY,
      panelH,
      deskEdge,
    );
  }

  final double w, h, top, bottom;

  /// Stack-bottom centre on each step (0 = top step).
  final List<double> baseX, baseY;

  /// Ring radius (pt) and stacked pitch (pt).
  final double r, pitch;

  /// The camera's tilt (minor / major).
  final double tilt = .3;
  final double tread, riser;
  final List<double> stepY;
  final double left, panelY, panelH, deskEdge;

  bool same(double w, double h, double top, double bottom) =>
      w == this.w && h == this.h && top == this.top && bottom == this.bottom;

  /// Where the top coil rests on step k.
  double restTopY(int k) => baseY[k] - (SlinkyStairsMotion.n - 1) * pitch;
}

/// One frame of the slinky: rings (x, y, long axis nx, ny), up to two contact shadows (x, y,
/// half width, alpha) and the step label's roll (0 Ready, 1 – 3 Step k, 4 Landed, 5 Ready).
class SlinkyStairsPose {
  final rings = Float64List(SlinkyStairsMotion.n * 4);
  int ringCount = 0;
  final shadows = Float64List(8);
  int shadowCount = 0;
  double label = 0;

  void clear() {
    ringCount = 0;
    shadowCount = 0;
    label = 0;
  }

  /// One ring whose axis (from the slinky's first end to its last) is (tx, ty): the long axis is
  /// perpendicular to it.
  void ring(double x, double y, double tx, double ty) {
    final i = ringCount * 4;
    rings[i] = x;
    rings[i + 1] = y;
    rings[i + 2] = -ty;
    rings[i + 3] = tx;
    ringCount++;
  }

  void shadow(double x, double y, double r, double alpha) {
    final i = shadowCount * 4;
    shadows[i] = x;
    shadows[i + 1] = y;
    shadows[i + 2] = r;
    shadows[i + 3] = alpha;
    shadowCount++;
  }
}
