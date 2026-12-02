import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// The clay's soft body: a closed ring of mass points around a pressure volume, stepped in fixed
/// substeps once a frame. Units are points and seconds. Ported line for line from Swift's
/// ClayPressBlobPhysics.swift.
abstract final class ClayPhysics {
  static const points = 48;
  static const double substep = 1 / 240, maxFrame = 1 / 30;
  static const double edgeK = 2600, edgeDamp = 6;
  static const double shapeK = 130, pinchK = 420;
  static const double pressureK = 26000;
  static const double bendK = 900;
  static const double innerDamp = 3.4, airDamp = .6;
  static const double homeK = 11, homeDamp = 4.6;
  static const double wallK = 2200,
      wallDamp = 40,
      wallGrip = 4,
      wallGive = 12,
      wallCushion = 28,
      wallRail = 80;
  static const double yield = 3,
      yieldRate = 5.5,
      recoverRate = .95,
      smoothRate = 2.2;
  static const double spread = 7;
  static const double fingerR = 24, contactK = 2600, contactDamp = 30;
  static const double notch = 11, notchK = 260;
  static const double moveSlop = 9, tapTime = .26;
  static const double grabReach = 46, grabSigma = 2.4;
  static const grabSpan = 6;
  static const double grabK = 950, grabDamp = 38, pullMax = 130;
  static const double wallRoom = 26;
  static const double flickSpeed = 700,
      flickShare = .45,
      flickMax = 850,
      throwKeep = .1;
  static const double pinchMin = .6, pinchMax = 1.5, pinchSet = .3;
  static const double dentRadius = 30;
  static const dents = 6;
  static const double dentGrow = 6.5,
      dentHold = .9,
      dentRecover = 2.6,
      ridgeFade = 1.5;
  static const double thudSpeed = 260, recolourTime = .75;

  static const eventPress = 1,
      eventRecolour = 2,
      eventThud = 4,
      eventRelease = 8;
}

typedef _P = ClayPhysics;

class ClayDent {
  bool live = false;
  double x = 0, y = 0, depth = 0, ridge = 0;
  bool growing = false;
  double since = 0, seed = 0;

  /// The fingerprint's loops at unit radius, built when the seed changes.
  Path? loops;
  double loopsSeed = -1;
}

class ClayFinger {
  int id = -1;
  bool down = false, scripted = false;
  int tapColour = -1;
  double x = 0,
      y = 0,
      startX = 0,
      startY = 0,
      startT = 0,
      lastX = 0,
      lastY = 0,
      lastT = 0,
      vx = 0,
      vy = 0;
  bool moved = false;
  int dent = -1;
}

double _tanh(double x) {
  if (x > 20) return 1;
  if (x < -20) return -1;
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

class ClaySim {
  ClaySim({
    required double width,
    required double height,
    required this.top,
    required this.bottom,
    required this.paletteSize,
    required this.calm,
  }) : left = 20,
       right = width - 20,
       r0 = math.min(math.min(width * .3, (bottom - top) * .3), 132),
       homeX = width / 2,
       homeY = (top + bottom) / 2 {
    const n = _P.points;
    for (var i = 0; i < n; i++) {
      final a = i / n * math.pi * 2;
      _cosA[i] = math.cos(a);
      _sinA[i] = math.sin(a);
      x[i] = homeX + _cosA[i] * r0;
      y[i] = homeY + _sinA[i] * r0;
      rest[i] = r0;
    }
    cx = homeX;
    cy = homeY;
    baseArea = .5 * n * r0 * r0 * math.sin(2 * math.pi / n);
    edge0 = 2 * r0 * math.sin(math.pi / n);
    recolourX = homeX;
    recolourY = homeY;
  }

  double time = 0, acc = 0;
  final double r0, homeX, homeY, left, top, right, bottom;
  late final double baseArea, edge0;
  double spreadArea = 0;
  final x = Float64List(_P.points), y = Float64List(_P.points);
  final vx = Float64List(_P.points), vy = Float64List(_P.points);
  final rest = Float64List(_P.points);
  final _ax = Float64List(_P.points), _ay = Float64List(_P.points);
  double cx = 0, cy = 0, cvx = 0, cvy = 0;
  final fingers = [ClayFinger(), ClayFinger()];

  /// 0 none, 1 press, 2 drag, 3 pinch.
  int mode = 0;
  int grab = -1;
  final _grabFromX = Float64List(_P.points),
      _grabFromY = Float64List(_P.points);
  final _tx = Float64List(_P.points), _ty = Float64List(_P.points);
  double pinchFrom = 1, pinchScale = 1, pinchUx = 1, pinchUy = 0, pressSide = 0;
  bool flying = false, throwByUser = false;
  double thudAt = -10;
  final bool calm;
  final dents = [for (var i = 0; i < _P.dents; i++) ClayDent()];
  int colourFrom = 0, colourTo = 0;
  double recolour = 1, recolourX = 0, recolourY = 0;
  final int paletteSize;
  int events = 0;
  bool eventsByUser = false;
  final _cosA = Float64List(_P.points), _sinA = Float64List(_P.points);

  static double _clamp(double v, double lo, double hi) =>
      math.min(hi, math.max(lo, v));
  static int _wrap(int i, int n) => ((i % n) + n) % n;
  static double _sign(double v) => v > 0 ? 1 : (v < 0 ? -1 : 0);

  /// Is (px, py) inside the ring? An even-odd ray cast over the points.
  bool contains(double px, double py) {
    const n = _P.points;
    var inside = false;
    var j = n - 1;
    for (var i = 0; i < n; i++) {
      final yi = y[i], yj = y[j];
      if ((yi > py) != (yj > py) &&
          px < (x[j] - x[i]) * (py - yi) / (yj - yi) + x[i])
        inside = !inside;
      j = i;
    }
    return inside;
  }

  void centroid() {
    var sx = 0.0, sy = 0.0, svx = 0.0, svy = 0.0;
    for (var i = 0; i < _P.points; i++) {
      sx += x[i];
      sy += y[i];
      svx += vx[i];
      svy += vy[i];
    }
    const n = _P.points;
    cx = sx / n;
    cy = sy / n;
    cvx = svx / n;
    cvy = svy / n;
  }

  double _signedArea() {
    var a = 0.0;
    for (var i = 0; i < _P.points; i++) {
      final j = (i + 1) % _P.points;
      a += x[i] * y[j] - x[j] * y[i];
    }
    return a / 2;
  }

  static double _rubber(double d, double max) => max * (1 - math.exp(-d / max));
  static double _wallHold(double d) => math.min(1, d / _P.wallCushion);
  static double _wallStiffness(double d) {
    final past = math.max(0, d - _P.wallCushion) / _P.wallGive;
    return _P.wallK * _wallHold(d) * (1 + past * past);
  }

  static double _softLimit(double v, double lo, double hi, double ease) {
    if (v > hi - ease)
      return hi - ease + ease * _tanh((v - (hi - ease)) / ease);
    if (v < lo + ease) return lo + ease - ease * _tanh((lo + ease - v) / ease);
    return v;
  }

  int _startDent(double px, double py) {
    var slot = 0;
    var shallowest = double.infinity;
    for (var i = 0; i < _P.dents; i++) {
      final d = dents[i];
      if (!d.live) {
        slot = i;
        shallowest = -1;
        break;
      }
      if (d.depth < shallowest) {
        shallowest = d.depth;
        slot = i;
      }
    }
    final d = dents[slot]
      ..live = true
      ..x = px - cx
      ..y = py - cy
      ..depth = 0
      ..ridge = 0
      ..growing = true
      ..since = 0;
    d.seed = (math.sin(px * 12.9898 + py * 78.233) * 43758.5453).abs() % 1;
    return slot;
  }

  void _stopDent(int slot) {
    if (slot < 0) return;
    final d = dents[slot]
      ..growing = false
      ..since = 0;
    if (d.depth < .06) d.live = false;
  }

  ClayFinger? _finger(int id) {
    for (final f in fingers) {
      if (f.down && f.id == id) return f;
    }
    return null;
  }

  int _downCount() => (fingers[0].down ? 1 : 0) + (fingers[1].down ? 1 : 0);

  void _beginPinch() {
    final a = fingers[0], b = fingers[1];
    if (mode == 1 || mode == 2) {
      for (final f in fingers) {
        _stopDent(f.dent);
      }
    }
    mode = 3;
    grab = -1;
    pinchFrom = math.max(20, _hypot(b.x - a.x, b.y - a.y));
    pinchScale = 1;
  }

  /// A finger lands. `scripted` marks autoPlay's own fingers.
  void touchDown(
    int id,
    double px,
    double py, {
    required bool scripted,
    required int tapColour,
  }) {
    ClayFinger? f;
    for (final g in fingers) {
      if (!g.down) {
        f = g;
        break;
      }
    }
    if (f == null) return;
    f
      ..id = id
      ..down = true
      ..scripted = scripted
      ..tapColour = tapColour
      ..x = px
      ..y = py
      ..startX = px
      ..startY = py
      ..startT = time
      ..lastX = px
      ..lastY = py
      ..lastT = time
      ..vx = 0
      ..vy = 0
      ..moved = false
      ..dent = -1;
    flying = false;
    if (_downCount() == 2) {
      _beginPinch();
      return;
    }
    mode = 1;
    grab = -1;
    if (contains(px, py)) {
      f.dent = _startDent(px, py);
      pressSide = math.atan2(py - cy, px - cx);
      events |= _P.eventPress;
      eventsByUser = !scripted;
    }
  }

  int _pickGrab(ClayFinger f) {
    var nearest = 0;
    var bestD = double.infinity;
    for (var i = 0; i < _P.points; i++) {
      final d =
          (x[i] - f.startX) * (x[i] - f.startX) +
          (y[i] - f.startY) * (y[i] - f.startY);
      if (d < bestD) {
        bestD = d;
        nearest = i;
      }
    }
    if (math.sqrt(bestD) < _P.grabReach) return nearest;
    if (!contains(f.startX, f.startY)) return -1;
    final dx = f.x - f.startX, dy = f.y - f.startY;
    final h = _hypot(dx, dy);
    final len = h == 0 ? 1.0 : h;
    var best = -1;
    var bestDot = double.negativeInfinity;
    for (var i = 0; i < _P.points; i++) {
      final ox = x[i] - cx, oy = y[i] - cy;
      final ol = _hypot(ox, oy);
      final dot = (ox * dx + oy * dy) / ((ol == 0 ? 1 : ol) * len);
      if (dot > bestDot) {
        bestDot = dot;
        best = i;
      }
    }
    return best;
  }

  void touchMove(int id, double px, double py) {
    final f = _finger(id);
    if (f == null) return;
    f
      ..x = px
      ..y = py;
    final dt = time - f.lastT;
    if (dt > .004) {
      f.vx = f.vx * .35 + (px - f.lastX) / dt * .65;
      f.vy = f.vy * .35 + (py - f.lastY) / dt * .65;
      f.lastX = px;
      f.lastY = py;
      f.lastT = time;
    }
    if (!f.moved && _hypot(px - f.startX, py - f.startY) > _P.moveSlop) {
      f.moved = true;
      if (mode == 1) {
        _stopDent(f.dent);
        mode = 2;
        grab = _pickGrab(f);
        _grabFromX.setAll(0, x);
        _grabFromY.setAll(0, y);
      }
    }
  }

  void recolourTo(int to, double px, double py) {
    if (to == colourTo && recolour >= 1) return;
    colourFrom = recolour < .5 ? colourFrom : colourTo;
    colourTo = to;
    recolour = 0;
    recolourX = px - cx;
    recolourY = py - cy;
  }

  void _setPinch() {
    final sa = pinchScale, sb = 1 / math.sqrt(sa);
    final ux = pinchUx, uy = pinchUy;
    for (var i = 0; i < _P.points; i++) {
      final ox = _cosA[i], oy = _sinA[i];
      final along = (ox * ux + oy * uy) * sa;
      final across = (-ox * uy + oy * ux) * sb;
      final squeezed = rest[i] * _hypot(along, across);
      rest[i] += (squeezed - rest[i]) * _P.pinchSet;
    }
  }

  /// A finger lifts. Ends a press, a tap, a drag (maybe a throw) or a pinch.
  void touchUp(int id, {required bool cancelled}) {
    final f = _finger(id);
    if (f == null) return;
    f.down = false;
    _stopDent(f.dent);
    f.dent = -1;
    final still = time - f.lastT > .08;
    final fvx = still ? 0.0 : f.vx, fvy = still ? 0.0 : f.vy;
    if (mode == 3) {
      if (_downCount() == 0) {
        _setPinch();
        mode = 0;
        events |= _P.eventRelease;
        eventsByUser = !f.scripted;
      }
      return;
    }
    if (cancelled) {
      mode = 0;
      grab = -1;
      return;
    }
    if (mode == 1 && !f.moved && time - f.startT < _P.tapTime) {
      final next = f.tapColour >= 0
          ? f.tapColour
          : (colourTo + 1) % paletteSize;
      recolourTo(next, f.x, f.y);
      events |= _P.eventRecolour;
      eventsByUser = !f.scripted;
    }
    if (mode == 2) {
      final speed = _hypot(fvx, fvy);
      if (grab >= 0 && speed > _P.flickSpeed && !calm) {
        final k = math.min(_P.flickMax, speed * _P.flickShare) / speed;
        centroid();
        for (var i = 0; i < _P.points; i++) {
          vx[i] = cvx + (vx[i] - cvx) * _P.throwKeep + fvx * k;
          vy[i] = cvy + (vy[i] - cvy) * _P.throwKeep + fvy * k;
        }
        flying = true;
        throwByUser = !f.scripted;
      }
      if (grab >= 0) {
        events |= _P.eventRelease;
        eventsByUser = !f.scripted;
      }
    }
    mode = 0;
    grab = -1;
  }

  int userFingers() =>
      (fingers[0].down && !fingers[0].scripted ? 1 : 0) +
      (fingers[1].down && !fingers[1].scripted ? 1 : 0);

  /// Lifts every scripted finger without a throw or a tap, when a real touch takes over.
  void cancelScripted() {
    for (final f in fingers) {
      if (f.down && f.scripted) touchUp(f.id, cancelled: true);
    }
  }

  void _substep(double h) {
    const n = _P.points;
    final x = this.x,
        y = this.y,
        vx = this.vx,
        vy = this.vy,
        ax = _ax,
        ay = _ay,
        rest = this.rest;
    centroid();
    final area = _signedArea();
    final restArea = baseArea + spreadArea;
    final pressure =
        _P.pressureK * (restArea / math.max(area, restArea * .2) - 1);
    final stiff = mode == 3 ? _P.pinchK : _P.shapeK;

    var sa = 1.0, sb = 1.0, ux = 1.0, uy = 0.0;
    if (mode == 3) {
      final a = fingers[0], b = fingers[1];
      final span = _hypot(b.x - a.x, b.y - a.y);
      final raw = span / pinchFrom;
      sa = raw < _P.pinchMin
          ? _P.pinchMin - (_P.pinchMin - raw) * .25
          : (raw > _P.pinchMax ? _P.pinchMax + (raw - _P.pinchMax) * .25 : raw);
      sb = 1 / math.sqrt(sa);
      final s = span == 0 ? 1.0 : span;
      ux = (b.x - a.x) / s;
      uy = (b.y - a.y) / s;
      pinchScale = sa;
      pinchUx = ux;
      pinchUy = uy;
    }

    final inner = calm ? _P.innerDamp * 3 : _P.innerDamp;
    for (var i = 0; i < n; i++) {
      var ox = _cosA[i] * rest[i], oy = _sinA[i] * rest[i];
      if (mode == 3) {
        final along = ox * ux + oy * uy, across = -ox * uy + oy * ux;
        ox = ux * along * sa - uy * across * sb;
        oy = uy * along * sa + ux * across * sb;
      }
      _tx[i] = cx + ox;
      _ty[i] = cy + oy;
      var fx = (cx + ox - x[i]) * stiff;
      var fy = (cy + oy - y[i]) * stiff;
      final p = (i + 1) % n, m = (i + n - 1) % n;
      fx += pressure * (y[p] - y[m]) / (2 * edge0);
      fy += pressure * -(x[p] - x[m]) / (2 * edge0);
      fx +=
          -(vx[i] - cvx) * inner -
          vx[i] * _P.airDamp +
          (homeX - cx) * _P.homeK -
          cvx * _P.homeDamp;
      fy +=
          -(vy[i] - cvy) * inner -
          vy[i] * _P.airDamp +
          (homeY - cy) * _P.homeK -
          cvy * _P.homeDamp;
      ax[i] = fx;
      ay[i] = fy;
    }
    for (var i = 0; i < n; i++) {
      final p = (i + 1) % n, m = (i + n - 1) % n;
      ax[i] +=
          ((x[p] + x[m] - 2 * x[i]) - (_tx[p] + _tx[m] - 2 * _tx[i])) *
          _P.bendK;
      ay[i] +=
          ((y[p] + y[m] - 2 * y[i]) - (_ty[p] + _ty[m] - 2 * _ty[i])) *
          _P.bendK;
    }
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final dx = x[j] - x[i], dy = y[j] - y[i];
      final h0 = _hypot(dx, dy);
      final len = h0 == 0 ? .0001 : h0;
      final restLen = edge0 * (rest[i] + rest[j]) / (2 * r0);
      final ex = dx / len, ey = dy / len;
      final relV = (vx[j] - vx[i]) * ex + (vy[j] - vy[i]) * ey;
      final f = (len - restLen) * _P.edgeK + relV * _P.edgeDamp;
      ax[i] += ex * f;
      ay[i] += ey * f;
      ax[j] -= ex * f;
      ay[j] -= ey * f;
    }
    if (mode == 2 && grab >= 0) {
      var f = fingers[0].down ? fingers[0] : fingers[1];
      if (!f.down) f = fingers[0];
      final dx = f.x - f.startX, dy = f.y - f.startY;
      final len = _hypot(dx, dy);
      final k = len > 0 ? _rubber(len, _P.pullMax) / len : 0.0;
      for (var o = -_P.grabSpan; o <= _P.grabSpan; o++) {
        final i = _wrap(grab + o, n);
        final w = math.exp(-(o * o) / (2 * _P.grabSigma * _P.grabSigma));
        final gx = _softLimit(
          _grabFromX[i] + dx * k,
          left + _P.wallRoom,
          right - _P.wallRoom,
          _P.wallRoom,
        );
        final gy = _softLimit(
          _grabFromY[i] + dy * k,
          top + _P.wallRoom,
          bottom - _P.wallRoom,
          _P.wallRoom,
        );
        ax[i] += w * ((gx - x[i]) * _P.grabK - vx[i] * _P.grabDamp);
        ay[i] += w * ((gy - y[i]) * _P.grabK - vy[i] * _P.grabDamp);
      }
    }
    var hit = 0.0;
    const near = _P.wallCushion;
    for (var i = 0; i < n; i++) {
      final px = x[i] < left + near
          ? left + near - x[i]
          : (x[i] > right - near ? right - near - x[i] : 0.0);
      final py = y[i] < top + near
          ? top + near - y[i]
          : (y[i] > bottom - near ? bottom - near - y[i] : 0.0);
      if (px != 0) {
        hit = math.max(hit, -_sign(px) * vx[i]);
        final grip = _wallHold(px.abs());
        ax[i] +=
            px * _wallStiffness(px.abs()) -
            (_sign(px) * vx[i] < 0 ? vx[i] * _P.wallDamp * grip : 0);
        ay[i] -= vy[i] * _P.wallGrip * grip;
      }
      if (py != 0) {
        hit = math.max(hit, -_sign(py) * vy[i]);
        final grip = _wallHold(py.abs());
        ay[i] +=
            py * _wallStiffness(py.abs()) -
            (_sign(py) * vy[i] < 0 ? vy[i] * _P.wallDamp * grip : 0);
        ax[i] -= vx[i] * _P.wallGrip * grip;
      }
    }
    if (mode == 1) {
      for (final f in fingers) {
        if (!f.down || f.dent >= 0) continue;
        for (var i = 0; i < n; i++) {
          final dx = x[i] - f.x, dy = y[i] - f.y;
          final d = _hypot(dx, dy);
          if (d < _P.fingerR && d > .0001) {
            final vn = (vx[i] * dx + vy[i] * dy) / d;
            final push =
                (_P.fingerR - d) * _P.contactK -
                (vn < 0 ? vn * _P.contactDamp : 0);
            ax[i] += push * dx / d;
            ay[i] += push * dy / d;
          }
        }
      }
    }
    for (final dent in dents) {
      if (!dent.live || dent.depth < .02) continue;
      final reach = _hypot(dent.x, dent.y);
      final facing = math.atan2(dent.y, dent.x);
      final d = dent.depth * dent.depth * (3 - 2 * dent.depth);
      for (var i = 0; i < n; i++) {
        final ang = i / n * math.pi * 2;
        var da = ang - facing;
        da -= (da / (math.pi * 2)).round() * math.pi * 2;
        final along = da * rest[i] / _P.dentRadius;
        if (along > 2.6 || along < -2.6) continue;
        final over = _clamp(
          (reach + _P.dentRadius * .9 - rest[i]) / (_P.dentRadius * .9),
          0,
          1,
        );
        if (over <= 0) continue;
        final pull = _P.notch * d * over * math.exp(-along * along) * _P.notchK;
        ax[i] -= _cosA[i] * pull;
        ay[i] -= _sinA[i] * pull;
      }
    }
    for (var i = 0; i < n; i++) {
      vx[i] += ax[i] * h;
      vy[i] += ay[i] * h;
      x[i] += vx[i] * h;
      y[i] += vy[i] * h;
    }
    for (var i = 0; i < n; i++) {
      x[i] = _clamp(x[i], left - _P.wallRail, right + _P.wallRail);
      y[i] = _clamp(y[i], top - _P.wallRail, bottom + _P.wallRail);
    }
    if (flying && hit > _P.thudSpeed && time - thudAt > .4) {
      thudAt = time;
      flying = false;
      events |= _P.eventThud;
      eventsByUser = throwByUser;
    }

    for (var i = 0; i < n; i++) {
      final d = (x[i] - cx) * _cosA[i] + (y[i] - cy) * _sinA[i];
      final e = d - rest[i];
      var r = rest[i];
      if (mode == 3) {
        ax[i] = r;
        continue;
      }
      if (e > _P.yield) {
        r += (e - _P.yield) * _P.yieldRate * h;
      } else if (e < -_P.yield) {
        r += (e + _P.yield) * _P.yieldRate * h;
      }
      r += (r0 - r) * _P.recoverRate * h;
      r +=
          (rest[(i + 1) % n] + rest[(i + n - 1) % n] - 2 * rest[i]) *
          _P.smoothRate *
          h;
      ax[i] = r;
    }
    spreadArea -= spreadArea * _P.recoverRate * h;
    final wedge = math.sin(2 * math.pi / n);
    if (mode == 1) {
      for (final f in fingers) {
        if (!f.down || f.dent < 0) continue;
        final dent = dents[f.dent];
        if (!dent.growing) continue;
        final rate = (1 - dent.depth) * _P.dentGrow * h;
        final off = _hypot(dent.x, dent.y) / r0;
        for (var i = 0; i < n; i++) {
          final ang = i / n * math.pi * 2;
          final facing = math.max(0.0, math.cos(ang - pressSide));
          final grow = _P.spread * rate * (.35 + .65 * facing * facing * off);
          ax[i] += grow;
          spreadArea += rest[i] * grow * wedge;
        }
      }
    }
    for (var i = 0; i < n; i++) {
      rest[i] = _clamp(ax[i], r0 * .55, r0 * 1.7);
    }
  }

  /// Advances dents, the colour change and the body by one frame of `frameDt` seconds.
  void step(double frameDt) {
    final dt = math.min(frameDt, _P.maxFrame);
    time += dt;
    for (final d in dents) {
      if (!d.live) continue;
      if (d.growing) {
        d.depth += (1 - d.depth) * math.min(1, _P.dentGrow * dt);
        d.ridge = d.depth;
      } else {
        d.since += dt;
        d.ridge = math.max(0, d.ridge - dt / _P.ridgeFade);
        if (d.since > _P.dentHold)
          d.depth = math.max(0, d.depth - dt / _P.dentRecover);
        if (d.depth <= 0) d.live = false;
      }
    }
    if (recolour < 1) {
      recolour = math.min(1, recolour + dt / _P.recolourTime);
      if (recolour >= 1) colourFrom = colourTo;
    }
    acc += dt;
    var steps = 0;
    while (acc >= _P.substep && steps < 10) {
      _substep(_P.substep);
      acc -= _P.substep;
      steps++;
    }
    centroid();
    if (!cx.isFinite || !cy.isFinite || !cvx.isFinite || !cvy.isFinite) _heal();
  }

  /// Whether the body still moves or changes: the clock may sleep once this is false.
  bool get restless {
    if (mode != 0 ||
        fingers[0].down ||
        fingers[1].down ||
        recolour < 1 ||
        spreadArea.abs() > .01)
      return true;
    for (final d in dents) {
      if (d.live) return true;
    }
    for (var i = 0; i < _P.points; i++) {
      if (vx[i].abs() + vy[i].abs() > .05 || (rest[i] - r0).abs() > .02)
        return true;
    }
    return (cx - homeX).abs() + (cy - homeY).abs() > .02;
  }

  void _heal() {
    for (var i = 0; i < _P.points; i++) {
      x[i] = homeX + _cosA[i] * r0;
      y[i] = homeY + _sinA[i] * r0;
      vx[i] = 0;
      vy[i] = 0;
      rest[i] = r0;
    }
    spreadArea = 0;
    acc = 0;
    mode = 0;
    grab = -1;
    flying = false;
    for (final f in fingers) {
      f.down = false;
    }
    for (final d in dents) {
      d.live = false;
    }
    centroid();
  }
}
