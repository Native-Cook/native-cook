import 'dart:math' as math;
import 'dart:typed_data';

/// ReededGlassRevealLayout.swift: the approved 402 x 874 layout, anchored to the bottom safe area
/// (the photo too). [width] and [height] are the whole screen, [bottom] its bottom inset.
class RgrLayout {
  RgrLayout(this.width, this.height, this.bottom) : scale = width / 402;
  final double width, height, bottom, scale;

  double x(double v) => v * scale;
  double y(double v) => height - math.max(bottom, 0) - (874 - 34 - v) * scale;

  late final double imageTop = y(472) - 472 * scale;
  late final double imageHeight = 874 * scale;
  late final double capX = x(16), capY = y(472), capW = x(370), capH = x(99);
  late final double groundTop = capY + capH * .3;
  late final double groundSolid = capY + capH - 2 * scale;

  /// Rib boundaries across [width]: 23 values from 0 to width.
  late final Float64List edges = ribEdges(width);

  static int _next(List<int> a) {
    a[0] = (a[0] + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = a[0];
    t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF;
    t =
        (t ^ ((t + (((t ^ (t >> 7)) * (t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF)) &
        0xFFFFFFFF;
    return t ^ (t >> 14);
  }

  static final List<double> widths = () {
    final a = [462604];
    final raw = [
      for (var i = 0; i < 22; i++) .87 + .25 * _next(a) / 4294967296,
    ];
    final sum = raw.fold(0.0, (s, v) => s + v);
    return [for (final v in raw) v / sum];
  }();

  static final List<double> seeds = () {
    final a = [2644];
    return [for (var i = 0; i < 22; i++) .04 + .92 * _next(a) / 4294967296];
  }();

  static Float64List ribEdges(double width) {
    final e = Float64List(23);
    var acc = 0.0;
    for (var i = 0; i < 22; i++) {
      acc += widths[i];
      e[i + 1] = i == 21 ? width : acc * width;
    }
    return e;
  }
}

/// ReededGlassRevealMotion.swift (rgr-motion.ts): the analytic 8 s demo and the live 240 Hz solver.
abstract final class RgrMotion {
  static const loop = 8.0;
  static const ribs = 22;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double smooth(double a, double b, double x) {
    final s = clamp((x - a) / (b - a));
    return s * s * (3 - 2 * s);
  }

  static double wrap(double t) {
    final r = t % loop;
    return r < 0 ? r + loop : r;
  }

  static double bezier(double x1, double y1, double x2, double y2, double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    var s = x;
    for (var i = 0; i < 8; i++) {
      final cx =
          3 * x1 * s * (1 - s) * (1 - s) +
          3 * x2 * s * s * (1 - s) +
          s * s * s -
          x;
      final dx =
          3 * x1 * (1 - s) * (1 - 3 * s) + 3 * x2 * s * (2 - 3 * s) + 3 * s * s;
      if (cx.abs() < 1e-6 || dx == 0) break;
      s = clamp(s - cx / dx);
    }
    return 3 * y1 * s * (1 - s) * (1 - s) +
        3 * y2 * s * s * (1 - s) +
        s * s * s;
  }

  static double sweepEase(double x) => bezier(.35, .15, .65, .85, x);
  static double easeOut(double x) => bezier(.2, .8, .2, 1, x);
  static double parkEase(double x) => bezier(.3, .1, .25, 1, x);
  static double throughEase(double x) => bezier(.45, 0, .4, 1, x);

  static double springAt(double t, [double response = .45, double zeta = .68]) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / response;
    if (zeta >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - zeta * zeta);
    return 1 -
        math.exp(-zeta * w * t) *
            (math.cos(wd * t) + zeta * w / wd * math.sin(wd * t));
  }

  static double frontAt(double t) {
    if (t < .8) return 0;
    if (t < 1.6) return .5 * parkEase((t - .8) / .8);
    if (t < 2.6) return .5;
    if (t < 3.4) return .5 + .5 * throughEase((t - 2.6) / .8);
    if (t < 4.84) return 1;
    if (t < 4.84 + 1.6) return 1 - sweepEase((t - 4.84) / 1.6);
    return 0;
  }

  static double _pressOne(double t, double start) {
    final a = t - start;
    if (a <= 0 || a >= .16) return 1;
    if (a < .06) return 1 - .06 * easeOut(a / .06);
    return .94 + .06 * easeOut((a - .06) / .1);
  }

  static double pressAt(double t) => _pressOne(t, .7) * _pressOne(t, 4.76);

  static double glyphAt(double t) {
    const h = 1.0 / 120, from = .8 - .05;
    final steps = ((math.min(t, 7.2) - from) / h).floor();
    var g = 0.0, v = 0.0;
    for (var i = 0; i < steps; i++) {
      final target = 180 * frontAt(from + i * h);
      v += (195 * (target - g) - 19 * v) * h;
      g += v * h;
    }
    return g;
  }

  static int ribAt(Float64List edges, double x) {
    var idx = 0;
    for (var k = 1; k < ribs; k++) {
      if (x >= edges[k]) idx = k;
    }
    return idx;
  }

  static double depthAt(Float64List depths, double x, Float64List edges) =>
      depths[ribAt(edges, x)];

  static double _inverse(double Function(double) ease, double y) {
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 40; i++) {
      final mid = (lo + hi) / 2;
      if (ease(mid) < y) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  /// The demo at loop time [input], written into [out] (no allocation).
  static void timeline(double input, RgrGeo g, RgrLook out) {
    final t = wrap(input);
    final r = ((t - 7 + loop) % loop) / 1.4;
    out.run = r < 1 ? r : -1;
    out.light = .5 * math.sin(2 * math.pi * t / loop);
    out.breath = .2 * math.sin(8 * math.pi * t / loop);
    out.peek = 0;
    final moving = t > 0 && t < 7.2;
    final park = smooth(1.6, 1.9, t) * (1 - smooth(2.3, 2.6, t));
    final wob = .35 * park * math.sin(2 * math.pi * .8 * (t - 1.6));
    var sum = 0.0;
    for (var i = 0; i < ribs; i++) {
      var d = 1.0;
      if (moving) {
        final ta = t - g.tA[i], tb = t - g.tB[i];
        final swell =
            1 + .25 * smooth(-.12, 0, ta) * math.exp(-math.max(ta, 0) / .12);
        d = (1 - springAt(ta)) * swell + springAt(tb);
        if (park > 0) {
          final q = (g.centres[i] - g.xPark - .3 * g.ribW) / (.8 * g.ribW);
          d += wob * math.exp(-q * q);
        }
      }
      out.depths[i] = d;
      sum += d;
    }
    out.glyph = moving ? glyphAt(t) : 0;
    out.press = moving ? pressAt(t) : 1;
    out.front = moving
        ? g.front0 + (g.front1 - g.front0) * frontAt(t)
        : g.front0;
    out.mean = sum / ribs;
    out.lag = moving
        ? g.front0 + (g.front1 - g.front0) * frontAt(t - .06)
        : g.front0;
  }

  static final _a = RgrLook(), _b = RgrLook();

  static void fromTimeline(double tIn, RgrGeo g, RgrLive m) {
    final t = wrap(tIn);
    timeline(t, g, _a);
    timeline(t + 1 / 120, g, _b);
    m.reset(g);
    final p = (_a.front - g.front0) / (g.front1 - g.front0);
    m.fx = _a.front;
    m.fv = (_b.front - _a.front) * 120;
    m.target = p >= .5 ? g.front1 : g.front0;
    m.sweepFrom = _a.front;
    m.sweepTo = _a.front;
    for (var i = 0; i < ribs; i++) {
      m.depth[i] = _a.depths[i];
      m.vel[i] = (_b.depths[i] - _a.depths[i]) * 120;
    }
    m.glyph = _a.glyph;
    m.glyphV = (_b.glyph - _a.glyph) * 120;
    m.glyphTarget = 180 * clamp(p);
    m.revealed = t >= 3.46 && t < 6.5;
    m.press = _a.press;
    m.fl = _a.lag;
    m.light = _a.light;
  }

  static void startSweep(RgrLive m, RgrGeo g, double to) {
    m.mode = RgrMode.sweep;
    m.sweepFrom = m.fx;
    m.sweepTo = to;
    m.sweepT = 0;
    m.sweepDur = math.max(.35, 1.6 * (to - m.fx).abs() / (g.front1 - g.front0));
    m.target = to;
  }

  static void drag(
    RgrLive m,
    RgrGeo g,
    double frontStart,
    double translation,
    double velocity,
  ) {
    final sign = m.flip ? -1.0 : 1.0, raw = frontStart + sign * translation;
    final over = raw < g.front0
        ? raw - g.front0
        : raw > g.front1
        ? raw - g.front1
        : 0.0;
    final front = over == 0
        ? raw
        : (raw < g.front0 ? g.front0 : g.front1) +
              over / (1 + over.abs() / 120);
    m.mode = RgrMode.drag;
    m.fx = front;
    m.target = front;
    m.fv = sign * velocity;
  }

  static void finish(
    RgrLive m,
    RgrGeo g,
    bool dragged,
    double velocity,
    bool reduce,
    bool success,
  ) {
    m.touching = false;
    if (m.peek > .05) {
      m.peekRel = 0;
      m.mode = RgrMode.spring;
      return;
    }
    if (reduce && success) {
      m.target = m.target >= g.front1 - 1 ? g.front0 : g.front1;
    } else if (!reduce && (m.mode == RgrMode.drag || dragged)) {
      final v = m.flip ? -velocity : velocity;
      final p = (m.fx + v * .12 - g.front0) / (g.front1 - g.front0);
      m.target = p >= .5 ? g.front1 : g.front0;
      m.fv = v;
    }
    m.mode = RgrMode.spring;
  }

  /// One live step; returns the events as bits ([evTick], [evEdge], [evRevealed], [evMasked]).
  static int step(RgrLive m, double dt, RgrGeo g, bool reduce, double now) {
    var ev = 0;
    final steps = math.max(1, (dt / (1 / 240)).ceil()), h = dt / steps;
    if (reduce) {
      final want = m.target >= g.front1 - 1 ? 0.0 : 1.0;
      final dir = want < m.fade ? -1.0 : 1.0;
      m.fade = clamp(m.fade + dir * dt / .3);
      if ((dir < 0 && m.fade < want) || (dir > 0 && m.fade > want)) {
        m.fade = want;
      }
      m.fx = m.target;
      m.fv = 0;
      m.mode = RgrMode.spring;
      for (var i = 0; i < ribs; i++) {
        m.depth[i] = m.fade;
        m.vel[i] = 0;
      }
    } else {
      if (m.touching && !m.dragged && m.mode == RgrMode.hold) {
        m.holdT += dt;
        if (m.holdT >= .18) m.peek = clamp(m.peek + dt / .12);
      } else if (m.touching && m.peek > 0) {
        m.peek = clamp(m.peek + dt / .12);
      } else if (m.peekRel >= 0) {
        m.peekRel += dt;
        if (m.peekRel > .03 * ribs + .1) {
          m.peekRel = -1;
          m.peek = 0;
        }
      } else if (!m.touching) {
        m.peek = 0;
      }
      if (!m.touching) m.holdT = 0;
      m.speedK = math.max(
        m.speedK * math.exp(-dt / .35),
        clamp(m.fv.abs() / 1800),
      );
      final damping = 19 + (11 - 19) * m.speedK, soft = 1.2 * g.ribW;
      final mirror = g.front0 + g.front1, iTouch = ribAt(g.edges, m.touchX);
      for (var s = 0; s < steps; s++) {
        if (m.mode == RgrMode.sweep) {
          m.sweepT += h;
          final p = clamp(m.sweepT / m.sweepDur);
          final nx = m.sweepFrom + (m.sweepTo - m.sweepFrom) * sweepEase(p);
          m.fv = h > 0 ? (nx - m.fx) / h : 0;
          m.fx = nx;
          if (p >= 1) {
            m.mode = RgrMode.spring;
            m.fv = 0;
          }
        } else if (m.mode == RgrMode.spring) {
          final a = 157.9 * (m.target - m.fx) - 22.1 * m.fv;
          m.fv += a * h;
          m.fx += m.fv * h;
        }
        for (var i = 0; i < ribs; i++) {
          final c = m.flip ? mirror - g.centres[i] : g.centres[i];
          var target = 1 - smooth(c - soft, c + soft, m.fx);
          if (m.mode != RgrMode.hold || m.dragged) {
            final lead = (c - m.fx - .9 * g.ribW) / (.7 * g.ribW);
            if (c > m.fx && target > .5) {
              target += .25 * math.exp(-lead * lead) * clamp(m.fv.abs() / 120);
            }
          }
          if (m.touching) {
            final q = (g.centres[i] - m.touchX) / (1.2 * g.ribW);
            target *= 1 - .2 * math.exp(-q * q);
          }
          var open = 0.0;
          if (m.touching) {
            open = m.peek;
          } else if (m.peekRel >= 0 && m.peekRel < .03 * (i - iTouch).abs()) {
            open = 1;
          }
          if (open > 0) {
            final q = (g.centres[i] - m.touchX) / (1.4 * g.ribW);
            target = math.min(target, 1 - .88 * open * math.exp(-q * q));
          }
          final a = 195 * (target - m.depth[i]) - damping * m.vel[i];
          m.vel[i] += a * h;
          m.depth[i] += m.vel[i] * h;
        }
      }
    }
    m.press += (1 - m.press) * math.min(1, dt / .08);
    m.glyphTarget = 180 * clamp((m.fx - g.front0) / (g.front1 - g.front0));
    final a = 195 * (m.glyphTarget - m.glyph) - 19 * m.glyphV;
    m.glyphV += a * dt;
    m.glyph += m.glyphV * dt;
    if (reduce) {
      m.glyph = 0;
      m.glyphV = 0;
    }
    m.fl += (m.fx - m.fl) * (1 - math.exp(-dt / .06));
    final wantLight = m.touching && m.touchX > -1e8
        ? math.max(-1.0, math.min(1.0, (m.touchX / g.width - .5) * 1.6))
        : 0.0;
    m.light += (wantLight - m.light) * (1 - math.exp(-dt / .25));
    if (m.mode == RgrMode.drag) {
      final rib = ribAt(g.edges, m.fx);
      if (m.lastRib >= 0 && rib != m.lastRib && now - m.lastTick >= .0625) {
        ev |= evTick;
        if (rib == 0 || rib == ribs - 1) ev |= evEdge;
        m.lastTick = now;
      }
      m.lastRib = rib;
    } else {
      m.lastRib = -1;
    }
    if (m.mode != RgrMode.drag &&
        m.mode != RgrMode.sweep &&
        !m.touching &&
        m.peek < .02) {
      final atEnd = (m.fx - m.target).abs() < 1 && m.fv.abs() < 8;
      var clear = true, masked = true;
      for (var i = 0; i < ribs; i++) {
        if (m.depth[i] > .02) clear = false;
        if (m.depth[i] < .98) masked = false;
      }
      if (atEnd && clear && m.target >= g.front1 - 1 && !m.revealed) {
        m.revealed = true;
        ev |= evRevealed;
      } else if (atEnd && masked && m.target <= g.front0 + 1 && m.revealed) {
        m.revealed = false;
        m.flip = false;
        ev |= evMasked;
      } else if (atEnd && masked && m.target <= g.front0 + 1) {
        m.flip = false;
      }
    }
    return ev;
  }

  static const evTick = 1, evEdge = 2, evRevealed = 4, evMasked = 8;

  static void liveLook(RgrLive m, RgrLook out) {
    var sum = 0.0;
    for (var i = 0; i < ribs; i++) {
      out.depths[i] = m.depth[i];
      sum += m.depth[i];
    }
    out
      ..glyph = m.glyph
      ..press = m.press
      ..front = m.fx
      ..mean = sum / ribs
      ..lag = m.fl
      ..run = -1
      ..light = m.light
      ..breath = 0
      ..peek = m.peek;
  }

  static bool atRest(RgrLive m, RgrGeo g) {
    if ((m.fx - g.front0).abs() > 1 ||
        m.fv.abs() > 8 ||
        m.glyph.abs() > .5 ||
        m.glyphV.abs() > 2) {
      return false;
    }
    if (m.peek > .01 || m.peekRel >= 0 || m.light.abs() > .02) return false;
    for (var i = 0; i < ribs; i++) {
      if ((m.depth[i] - 1).abs() > .004 * 5 || m.vel[i].abs() > .05) {
        return false;
      }
    }
    return true;
  }
}

/// The demo's geometry for one screen width (Motion.Geo).
class RgrGeo {
  RgrGeo(this.width) : ribW = width / 22, edges = RgrLayout.ribEdges(width) {
    front0 = -1.2 * ribW;
    front1 = width + 1.2 * ribW;
    xPark = front0 + .5 * (front1 - front0);
    for (var i = 0; i < 22; i++) {
      final centre = (edges[i] + edges[i + 1]) / 2;
      centres[i] = centre;
      final p = (centre - front0) / (front1 - front0);
      tA[i] = p <= .5
          ? .8 + .8 * RgrMotion._inverse(RgrMotion.parkEase, p / .5)
          : 2.6 + .8 * RgrMotion._inverse(RgrMotion.throughEase, (p - .5) / .5);
      tB[i] = 4.84 + 1.6 * RgrMotion._inverse(RgrMotion.sweepEase, 1 - p);
    }
  }
  final double width, ribW;
  late final double front0, front1, xPark;
  final Float64List edges;
  final centres = Float64List(22), tA = Float64List(22), tB = Float64List(22);
}

/// One frame of the glass (Motion.Look).
class RgrLook {
  final depths = Float64List(22)..fillRange(0, 22, 1);
  double glyph = 0, press = 1, front = 0, mean = 1, lag = 0;
  double run = -1, light = 0, breath = 0, peek = 0;
}

enum RgrMode { drag, spring, sweep, hold }

/// The live model (Motion.Live).
class RgrLive {
  RgrLive(RgrGeo g) {
    reset(g);
  }
  double fx = 0, fv = 0, target = 0;
  RgrMode mode = RgrMode.spring;
  double sweepFrom = 0, sweepTo = 0, sweepT = 0, sweepDur = 0;
  final depth = Float64List(22), vel = Float64List(22);
  double glyph = 0, glyphV = 0, glyphTarget = 0;
  bool touching = false, revealed = false, flip = false, dragged = false;
  double touchX = 0, lastTick = -1, holdT = 0;
  int lastRib = -1;
  double fade = 1, press = 1;
  double peek = 0, peekRel = -1, speedK = 0, fl = 0, light = 0;

  void reset(RgrGeo g) {
    fx = g.front0;
    fv = 0;
    mode = RgrMode.spring;
    target = g.front0;
    sweepFrom = g.front0;
    sweepTo = g.front0;
    sweepT = 0;
    sweepDur = 0;
    depth.fillRange(0, 22, 1);
    vel.fillRange(0, 22, 0);
    glyph = glyphV = glyphTarget = 0;
    touching = revealed = flip = dragged = false;
    touchX = 0;
    lastRib = -1;
    lastTick = -1;
    fade = 1;
    press = 1;
    holdT = 0;
    peek = 0;
    peekRel = -1;
    speedK = 0;
    fl = g.front0;
    light = 0;
  }
}
