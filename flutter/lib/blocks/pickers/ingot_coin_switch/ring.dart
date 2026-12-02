import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = IngotCoinSwitchMotion;

const _k = _M.k;

/// One flat face (an ingot's top or base, a coin's face) of a piece, ready to paint.
class IngotCap {
  /// The outline ring (index into the piece's projected rings).
  int ring = 0;

  /// Colours across the face at `capStops` (r, g, b per stop).
  final colors = Float64List(27);
  double fromX = 0, fromY = 0, toX = 0, toY = 0;
  double topX = 0, topY = 0, bottomX = 0, bottomY = 0;

  /// Maps the mark (centred on 0, y down, in the face's units) onto the screen: a, b, c, d, tx, ty.
  final transform = Float64List(6);
  double ingotAlpha = 0, coinAlpha = 0;
}

/// One piece of the ring, projected and shaded (the Swift `IngotCoinSwitchPiece`).
class IngotPiece {
  int index = 0;
  double depth = 0, opacity = 1;

  /// Four rings of K points: 3D (x, y, z) and projected (x, y).
  final p3 = Float64List(4 * _k * 3);
  final p2 = Float64List(4 * _k * 2);

  /// The convex outline (indices into [p2] points), filled first.
  final hull = Int32List(4 * _k + 1);
  int hullN = 0;
  double silR = 0, silG = 0, silB = 0;

  /// Runs of side quads of one colour: ring r, from j0 to j1, colour.
  final runR = Int32List(3 * _k),
      runJ0 = Int32List(3 * _k),
      runJ1 = Int32List(3 * _k);
  final runCol = Float64List(3 * _k * 3);
  int runs = 0;

  final caps = [IngotCap(), IngotCap()];
  int capN = 0;
}

/// Builds the ten pieces of a frame: each a convex body of four rings of 48 outline points,
/// turned, leaned and placed on the ring, projected with perspective and shaded face by face.
/// No allocation per frame: everything lands in the pieces' buffers.
class IngotRing {
  IngotRing() {
    for (var j = 0; j < _k; j++) {
      final a = 2 * math.pi * j / _k;
      final c = math.cos(a), s = math.sin(a);
      const e = 2 / 6;
      _o0x[j] = _M.ingotA * (c < 0 ? -1 : 1) * math.pow(c.abs(), e);
      _o0y[j] = _M.ingotB * (s < 0 ? -1 : 1) * math.pow(s.abs(), e);
      _o1x[j] = _M.coinR * c;
      _o1y[j] = _M.coinR * s;
    }
  }

  final pieces = List.generate(_M.count, (_) => IngotPiece());

  /// [pieces] indices sorted far to near.
  final order = List<int>.generate(_M.count, (i) => i);

  final _o0x = Float64List(_k), _o0y = Float64List(_k);
  final _o1x = Float64List(_k), _o1y = Float64List(_k);
  final _ringZ = Float64List(4),
      _ringSx = Float64List(4),
      _ringSy = Float64List(4);
  final _sortIdx = List<int>.filled(4 * _k, 0);
  final _stack = Int32List(8 * _k + 2);
  late final int Function(int, int) _byXY = _compareXY;
  late final int Function(int, int) _byDepth = _compareDepth;

  int _compareDepth(int a, int b) => pieces[a].depth.compareTo(pieces[b].depth);
  Float64List _cmpP2 = Float64List(0);

  // The current piece's transform.
  double _pop = 1,
      _cy = 1,
      _sy = 0,
      _cl = 1,
      _sl = 0,
      _ct = 1,
      _st = 0,
      _half = 0;
  double _cx0 = 0, _cy0 = 0;

  // Outputs of [_world], [_project] and [_shade].
  double wx = 0, wy = 0, wz = 0, px = 0, py = 0, sr = 0, sg = 0, sb = 0;

  void _world(double x0, double y0, double z0) {
    var x = x0 * _pop, y = y0 * _pop, z = z0 * _pop;
    final x1 = x * _cy + z * _sy;
    z = -x * _sy + z * _cy;
    x = x1;
    final yy = y + _half;
    y = -_half + yy * _cl - z * _sl;
    z = yy * _sl + z * _cl;
    final x2 = x * _ct + z * _st;
    z = -x * _st + z * _ct;
    wx = x2 + _M.ringR * _st;
    wy = y;
    wz = z + _M.ringR * _ct;
  }

  void _project(double x, double y, double z) {
    final s = _M.viewScale * _M.focal / (_M.camD - z);
    px = _cx0 + x * s;
    py = _cy0 - y * s;
  }

  void _worldProject(double x0, double y0, double z0) {
    _world(x0, y0, z0);
    _project(wx, wy, wz);
  }

  // Lights.
  static final _keyL = _norm(-.45, .6, .66);
  static final _rimL = _norm(.85, .15, .5);
  static final _keyH = _norm(_keyL.$1, _keyL.$2, _keyL.$3 + 1);
  static final _rimH = _norm(_rimL.$1, _rimL.$2, _rimL.$3 + 1);

  static (double, double, double) _norm(double x, double y, double z) {
    final l = math.sqrt(x * x + y * y + z * z);
    return (x / l, y / l, z / l);
  }

  /// Metal (or frosted coin metal, [frost] 1) under a key light and a rim light, into sr/sg/sb.
  void _shade(
    double r,
    double g,
    double b,
    double nx,
    double ny,
    double nz,
    double frost,
  ) {
    final nv = math.max(0.0, nz);
    final k = _M.smooth(0, .95, nv);
    var cr = r * r * .62 + (r - r * r * .62) * k;
    var cg = g * g * .62 + (g - g * g * .62) * k;
    var cb = b * b * .62 + (b - b * b * .62) * k;
    final key =
        .6 + .42 * math.max(0.0, nx * _keyL.$1 + ny * _keyL.$2 + nz * _keyL.$3);
    cr *= key;
    cg *= key;
    cb *= key;
    final spec =
        .95 *
            math
                .pow(
                  math.max(0.0, nx * _keyH.$1 + ny * _keyH.$2 + nz * _keyH.$3),
                  _M.lerp(36, 22, frost),
                )
                .toDouble() +
        .4 *
            math
                .pow(
                  math.max(0.0, nx * _rimH.$1 + ny * _rimH.$2 + nz * _rimH.$3),
                  10,
                )
                .toDouble();
    final hm = _M.lerp(.62, .5, frost), sk = spec * _M.lerp(1, .75, frost);
    sr = (cr + (r + (1 - r) * hm) * sk).clamp(0.0, 1.0);
    sg = (cg + (g + (1 - g) * hm) * sk).clamp(0.0, 1.0);
    sb = (cb + (b + (1 - b) * hm) * sk).clamp(0.0, 1.0);
  }

  static double _hexC(int hex, int shift) => ((hex >> shift) & 255) / 255;

  void build(IngotFrame f, double cx, double cy) {
    _cx0 = cx;
    _cy0 = cy;
    for (var i = 0; i < _M.count; i++) {
      _piece(i, f, pieces[i]);
    }
    order.sort(_byDepth);
  }

  int _compareXY(int a, int b) {
    final p = _cmpP2;
    final ax = p[a * 2], bx = p[b * 2];
    if (ax != bx) return ax.compareTo(bx);
    return p[a * 2 + 1].compareTo(p[b * 2 + 1]);
  }

  static double _cross(Float64List p, int o, int a, int b) =>
      (p[a * 2] - p[o * 2]) * (p[b * 2 + 1] - p[o * 2 + 1]) -
      (p[a * 2 + 1] - p[o * 2 + 1]) * (p[b * 2] - p[o * 2]);

  /// The convex hull of all projected points (monotone chain) into [out.hull].
  void _hullOf(IngotPiece out) {
    final p = out.p2;
    const n = 4 * _k;
    for (var i = 0; i < n; i++) {
      _sortIdx[i] = i;
    }
    _cmpP2 = p;
    _sortIdx.sort(_byXY);
    var h = 0;
    for (var i = 0; i < n; i++) {
      final q = _sortIdx[i];
      while (h >= 2 && _cross(p, _stack[h - 2], _stack[h - 1], q) <= 0) {
        h--;
      }
      _stack[h++] = q;
    }
    final lower = h;
    for (var i = n - 1; i >= 0; i--) {
      final q = _sortIdx[i];
      while (h >= lower + 2 &&
          _cross(p, _stack[h - 2], _stack[h - 1], q) <= 0) {
        h--;
      }
      _stack[h++] = q;
    }
    // Drop the last point of each chain (it starts the other).
    var m = 0;
    for (var i = 0; i < lower - 1; i++) {
      out.hull[m++] = _stack[i];
    }
    for (var i = lower; i < h - 1; i++) {
      out.hull[m++] = _stack[i];
    }
    out.hullN = m;
  }

  void _piece(int i, IngotFrame f, IngotPiece out) {
    final m = f.m[i];
    final th = _M.theta(i, f.phi);
    final style = i % _M.styles;
    final yaw = math.pi / 2 * m;
    final lean = .2 * (1 - .75 * m);
    final bump = f.reduced ? 0.0 : math.sin(math.pi * m);
    _pop = 1 + .05 * bump;
    _half = _M.lerp(_M.ingotB, _M.coinR, m);
    _cy = math.cos(yaw);
    _sy = math.sin(yaw);
    _cl = math.cos(lean);
    _sl = math.sin(lean);
    _ct = math.cos(th);
    _st = math.sin(th);
    out.index = i;

    for (var r = 0; r < 4; r++) {
      final a = _M.ingotRings[r], b = _M.coinRings[r];
      _ringZ[r] = _M.lerp(a.$1, b.$1, m);
      _ringSx[r] = _M.lerp(a.$2, b.$2, m);
      _ringSy[r] = _M.lerp(a.$3, b.$3, m);
    }
    final p3 = out.p3, p2 = out.p2;
    for (var r = 0; r < 4; r++) {
      for (var j = 0; j < _k; j++) {
        final ox = _M.lerp(_o0x[j], _o1x[j], m),
            oy = _M.lerp(_o0y[j], _o1y[j], m);
        _world(ox * _ringSx[r], oy * _ringSy[r], _ringZ[r]);
        final q = r * _k + j;
        p3[q * 3] = wx;
        p3[q * 3 + 1] = wy;
        p3[q * 3 + 2] = wz;
        _project(wx, wy, wz);
        p2[q * 2] = px;
        p2[q * 2 + 1] = py;
      }
    }

    _world(0, 0, 0);
    final ccx = wx, ccy = wy, ccz = wz;
    final mixK = _M.smooth(.25, .75, m);
    final ih = _M.ingotHex[style], ch = _M.coinHex[style];
    final br = _M.lerp(_hexC(ih, 16), _hexC(ch, 16), mixK);
    final bg = _M.lerp(_hexC(ih, 8), _hexC(ch, 8), mixK);
    final bb = _M.lerp(_hexC(ih, 0), _hexC(ch, 0), mixK);
    final frost = mixK;
    // A coin's edge is brighter, plain metal, whatever its face's tint.
    final rr = _M.lerp(br, 0xD9 / 255, .4 * frost);
    final rg = _M.lerp(bg, 0xD8 / 255, .4 * frost);
    final rb = _M.lerp(bb, 0xDC / 255, .4 * frost);
    // Pieces at the back of the ring sit in the ring's shade.
    final shadeK = _M.lerp(.72, 1, _M.smooth(-_M.ringR, _M.ringR * .4, ccz));

    // Side quads facing the camera; neighbours of (almost) the same colour merge into one strip.
    var sumR = 0.0, sumG = 0.0, sumB = 0.0, seen = 0.0;
    out.runs = 0;
    for (var r = 0; r < 3; r++) {
      var runStart = -1, runEnd = -1;
      var colR = 0.0, colG = 0.0, colB = 0.0;
      void flush() {
        if (runStart < 0) return;
        final n = out.runs++;
        out.runR[n] = r;
        out.runJ0[n] = runStart;
        out.runJ1[n] = runEnd;
        out.runCol[n * 3] = colR;
        out.runCol[n * 3 + 1] = colG;
        out.runCol[n * 3 + 2] = colB;
        runStart = runEnd = -1;
      }

      for (var j = 0; j < _k; j++) {
        final jn = (j + 1) % _k;
        final a = (r * _k + j) * 3, b = (r * _k + jn) * 3;
        final c = ((r + 1) * _k + jn) * 3, d = ((r + 1) * _k + j) * 3;
        // n = (b - a) x (d - a)
        var ux = p3[b] - p3[a],
            uy = p3[b + 1] - p3[a + 1],
            uz = p3[b + 2] - p3[a + 2];
        var vx = p3[d] - p3[a],
            vy = p3[d + 1] - p3[a + 1],
            vz = p3[d + 2] - p3[a + 2];
        var nx = uy * vz - uz * vy,
            ny = uz * vx - ux * vz,
            nz = ux * vy - uy * vx;
        var nl = math.sqrt(nx * nx + ny * ny + nz * nz);
        if (nl < 1e-6) {
          ux = p3[c] - p3[b];
          uy = p3[c + 1] - p3[b + 1];
          uz = p3[c + 2] - p3[b + 2];
          vx = p3[d] - p3[b];
          vy = p3[d + 1] - p3[b + 1];
          vz = p3[d + 2] - p3[b + 2];
          nx = uy * vz - uz * vy;
          ny = uz * vx - ux * vz;
          nz = ux * vy - uy * vx;
          nl = math.sqrt(nx * nx + ny * ny + nz * nz);
        }
        final mx = (p3[a] + p3[b] + p3[c] + p3[d]) * .25;
        final my = (p3[a + 1] + p3[b + 1] + p3[c + 1] + p3[d + 1]) * .25;
        final mz = (p3[a + 2] + p3[b + 2] + p3[c + 2] + p3[d + 2]) * .25;
        if (nl < 1e-6) {
          flush();
          continue;
        }
        if (nx * (mx - ccx) + ny * (my - ccy) + nz * (mz - ccz) < 0) {
          nx = -nx;
          ny = -ny;
          nz = -nz;
        }
        nx /= nl;
        ny /= nl;
        nz /= nl;
        if (nx * -mx + ny * -my + nz * (_M.camD - mz) <= 0) {
          flush();
          continue;
        }
        _shade(rr, rg, rb, nx, ny, nz, frost);
        final qr = sr * shadeK, qg = sg * shadeK, qb = sb * shadeK;
        sumR += qr;
        sumG += qg;
        sumB += qb;
        seen += 1;
        if (runStart >= 0) {
          final dc = math.max(
            (qr - colR).abs(),
            math.max((qg - colG).abs(), (qb - colB).abs()),
          );
          if (dc > .012) flush();
        }
        if (runStart < 0) {
          colR = qr;
          colG = qg;
          colB = qb;
          runStart = j;
        }
        runEnd = j;
      }
      flush();
    }

    // The silhouette, filled first so no background shows through the seams between faces.
    _hullOf(out);
    if (seen > 0) {
      out
        ..silR = sumR / seen
        ..silG = sumG / seen
        ..silB = sumB / seen;
    } else {
      out
        ..silR = br * shadeK
        ..silG = bg * shadeK
        ..silB = bb * shadeK;
    }

    // The faces.
    out.capN = 0;
    _world(0, 0, 1);
    var ax = wx - ccx, ay = wy - ccy, az = wz - ccz;
    final al = math.sqrt(ax * ax + ay * ay + az * az);
    ax /= al;
    ay /= al;
    az /= al;
    for (var c = 0; c < 2; c++) {
      final r = c == 0 ? 0 : 3;
      final sign = c == 0 ? 1.0 : -1.0;
      final zc = _ringZ[r];
      _world(0, 0, zc);
      final ox = wx, oy = wy, oz = wz;
      final nx = ax * sign, ny = ay * sign, nz = az * sign;
      var tx = -ox, ty = -oy, tz = _M.camD - oz;
      final tl = math.sqrt(tx * tx + ty * ty + tz * tz);
      tx /= tl;
      ty /= tl;
      tz /= tl;
      final facing = nx * tx + ny * ty + nz * tz;
      if (facing <= 0) continue;
      final cap = out.caps[out.capN++]..ring = r;
      final hw = _M.lerp(_M.ingotA, _M.coinR, m) * _ringSx[r];
      final hh = _half * _ringSy[r];
      _worldProject(-hw * sign, 0, zc);
      cap
        ..fromX = px
        ..fromY = py;
      _worldProject(hw * sign, 0, zc);
      cap
        ..toX = px
        ..toY = py;
      final viewYaw = math.atan2(nx, nz);
      final p = .5 - .85 * math.sin(viewYaw);
      _project(ox, oy, oz);
      final o2x = px, o2y = py;
      _worldProject(40 * sign * _ringSx[r], 0, zc);
      final ux = (px - o2x) / 40, uy = (py - o2y) / 40;
      _worldProject(0, 40 * _ringSy[r], zc);
      final vx = (px - o2x) / 40, vy = (py - o2y) / 40;
      final show = _M.smooth(.08, .4, facing);
      _capColors(br, bg, bb, nx, ny, nz, p, frost, shadeK, cap.colors);
      _worldProject(0, hh, zc);
      cap
        ..topX = px
        ..topY = py;
      _worldProject(0, -hh, zc);
      cap
        ..bottomX = px
        ..bottomY = py
        ..ingotAlpha = r == 0 ? show * _M.smooth(.5, .2, m) : 0
        ..coinAlpha = show * _M.smooth(.5, .8, m);
      cap.transform
        ..[0] = ux
        ..[1] = uy
        ..[2] = -vx
        ..[3] = -vy
        ..[4] = o2x
        ..[5] = o2y;
    }

    out
      ..depth = ccz
      ..opacity = f.reduced ? 1 : 1 - .45 * bump;
  }

  /// The colours across a face: its flat shade with a highlight band at [p] (0...1 across).
  void _capColors(
    double r,
    double g,
    double b,
    double nx,
    double ny,
    double nz,
    double p,
    double frost,
    double shadeK,
    Float64List out,
  ) {
    _shade(r, g, b, nx, ny, nz, frost);
    final fr = sr, fg = sg, fb = sb;
    final hk = _M.lerp(.6, .4, frost);
    final hr = fr + (1 - fr) * hk,
        hg = fg + (1 - fg) * hk,
        hb = fb + (1 - fb) * hk;
    for (var s = 0; s < 9; s++) {
      final x = _M.capStops[s];
      final w = 2 * x - 1;
      final edge = .86 + .14 * (1 - w * w) - .06 * x;
      final q = (x - p) / .17;
      final band = math.exp(-q * q);
      // Polished metal also mirrors the dark room: a darker band on each side of the highlight.
      final d1 = (x - p - .42) / .16, d2 = (x - p + .42) / .16;
      final dark = math.exp(-d1 * d1) + math.exp(-d2 * d2);
      final k = edge * (1 - .3 * dark), t = band * .9;
      out[s * 3] = ((fr * k + (hr - fr * k) * t).clamp(0.0, 1.0)) * shadeK;
      out[s * 3 + 1] = ((fg * k + (hg - fg * k) * t).clamp(0.0, 1.0)) * shadeK;
      out[s * 3 + 2] = ((fb * k + (hb - fb * k) * t).clamp(0.0, 1.0)) * shadeK;
    }
  }
}
