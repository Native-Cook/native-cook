import 'dart:math' as math;

import 'sim.dart';

/// The numbers of the block, as in Swift's `DominoChainTuning`.
abstract final class DominoChainTuning {
  static const double pitch = 52 * math.pi / 180;
  static const double distance = 820;
  static const double focal = 960;
  static const double aimZ = 30;
  static const double aimAt = .56;
  static const double railAt = 150;
  static const double railHeight = 12;
  static const double railDepth = 18;

  static const double spiralX = 0;
  static const double spiralZ = -5;
  static const double spiralOuter = 146;
  static const double spiralInner = 32;
  static const double spiralTurns = 2.05;
  static const double spiralStart = math.pi * .62;

  static const double hit = 30;
  static const double flickSpeed = 260;
  static const double sweepDistance = 90;
  static const double pathStep = 3;
  static const double pathSmooth = .55;
  static const int maxPath = 1024;
  static const double popGap = .03;
  static const int clickEvery = 3;

  static const double tick = 1 / 120;
  static const int maxTicks = 4;

  static const double loop = 12;
  static const double drawFrom = .4;
  static const double drawTo = 2.6;
  static const double tapAt = 3.2;
  static const double sweepFrom = 8;
  static const double sweepTo = 8.5;
  static const double clearAt = 10.8;
  static const double userHold = 4;

  static const int eventClick = 1;
  static const int eventTipped = 2;
  static const int eventRaised = 4;
  static const int eventFallen = 8;

  static final double sinP = math.sin(pitch);
  static final double cosP = math.cos(pitch);
  static final double camY = distance * sinP;
  static final double camZ = aimZ - distance * cosP;

  static bool crossed(double before, double t, double at) =>
      (before < at && t >= at) || (t < before && (at > before || at <= t));
}

typedef _T = DominoChainTuning;
typedef _S = DominoChainSize;

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

/// Where the table sits on the screen. `project` writes into [px], [py], [depth]; `unproject`
/// into [ux], [uz] (returns false above the horizon), so the frame loop allocates nothing.
class DominoChainLayout {
  DominoChainLayout(this.width, this.height, this.railY);
  final double width, height, railY;

  double get cx => width / 2;
  double get cy => height * _T.aimAt;

  double px = 0, py = 0, depth = 0, ux = 0, uz = 0;

  double get farZ {
    if (width == 0) return 400;
    final ys = -(railY - cy) / _T.focal;
    final dy = ys * _T.cosP - _T.sinP;
    final dz = ys * _T.sinP + _T.cosP;
    if (dy >= -1e-4) return 400;
    return _T.camZ + dz * (-_T.camY / dy);
  }

  void project(double x, double y, double z) {
    final ry = y - _T.camY;
    final rz = z - _T.camZ;
    final yc = ry * _T.cosP + rz * _T.sinP;
    final zc = -ry * _T.sinP + rz * _T.cosP;
    px = cx + (_T.focal * x) / zc;
    py = cy - (_T.focal * yc) / zc;
    depth = zc;
  }

  bool unproject(double sx, double sy) {
    final xs = (sx - cx) / _T.focal;
    final ys = -(sy - cy) / _T.focal;
    final dy = ys * _T.cosP - _T.sinP;
    final dz = ys * _T.sinP + _T.cosP;
    if (dy >= -1e-4) return false;
    final t = -_T.camY / dy;
    ux = xs * t;
    uz = _T.camZ + dz * t;
    return true;
  }

  bool same(DominoChainLayout? o) =>
      o != null && o.width == width && o.height == height && o.railY == railY;
}

/// Swift's `DominoChainEngine`: two runs, the path being drawn, the finger and the autoPlay clock on
/// one fixed 120 Hz tick.
class DominoChainEngine {
  DominoChainEngine({required bool auto, required this.reduced})
    : _looping = auto;

  final bool reduced;
  DominoChainLayout layout = DominoChainLayout(0, 0, 0);
  bool started = false;

  final chains = [DominoChainRun(), DominoChainRun()];
  int live = 0;
  final pathX = <double>[];
  final pathZ = <double>[];
  bool drawing = false;
  double _smoothX = 0,
      _smoothZ = 0,
      _placed = 0,
      _pathLength = 0,
      _lastBorn = 0;
  double traceEnd = -10;

  double _acc = 0;
  int _clicks = 0;
  bool wasFallen = false;

  int _mode = 0;
  double fingerX = 0, fingerY = 0;
  int _flickOn = -1;
  bool _swept = false;
  double ghost = 0;
  bool _ghostOn = false;

  double clock = 0;
  double hold = 0;
  bool _looping;
  bool get looping => _looping;

  int events = 0;

  static final _spiral = DominoChainPath.spiral(
    cx: _T.spiralX,
    cz: _T.spiralZ,
    outer: _T.spiralOuter,
    inner: _T.spiralInner,
    turns: _T.spiralTurns,
    start: _T.spiralStart,
  );
  static final double _spiralLength = DominoChainPath.length(
    _spiral.$1,
    _spiral.$2,
  );

  final _p = DominoChainPoint(),
      _a = DominoChainPoint(),
      _b = DominoChainPoint();

  DominoChainRun get liveRun => chains[live];

  /// Whether a frame is still needed (the script, a hold, motion, the ghost or the trace).
  bool get busy =>
      !started ||
      _looping ||
      hold > 0 ||
      drawing ||
      ghost > .001 ||
      chains[0].busy ||
      chains[1].busy ||
      liveRun.time - traceEnd < .6;

  void setAuto(bool auto) {
    _looping = auto;
    clock = 0;
    hold = 0;
  }

  void _laySpiral(DominoChainRun c) {
    final xs = _spiral.$1, zs = _spiral.$2;
    final total = _spiralLength;
    var s = 0.0;
    while (s <= total) {
      DominoChainPath.point(xs, zs, math.max(0, s - 3), _a);
      DominoChainPath.point(xs, zs, s + 3, _b);
      DominoChainPath.point(xs, zs, s, _p);
      final hx = _b.x - _a.x, hz = _b.z - _a.z;
      final l = _orOne(_hypot(hx, hz));
      c.add(_p.x, _p.z, hx / l, hz / l, -1);
      s += _S.spacing;
    }
  }

  static double _orOne(double v) => v == 0 || v.isNaN ? 1 : v;

  int _dominoAt(double sx, double sy) {
    final c = chains[live];
    var best = -1;
    var bestD = _T.hit;
    for (var i = 0; i < c.count; i++) {
      if (c.sink[i] != double.infinity) continue;
      layout.project(c.x[i], _S.h * .6, c.z[i]);
      final d = _hypot(layout.px - sx, layout.py - sy);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  bool _beginDraw(double sx, double sy) {
    if (!layout.unproject(sx, sy) || layout.uz > layout.farZ - _S.h)
      return false;
    final ax = layout.ux, az = layout.uz;
    chains[live].sinkAll();
    live = 1 - live;
    final c = chains[live];
    c.count = 0;
    c.hits = 0;
    pathX
      ..clear()
      ..add(ax);
    pathZ
      ..clear()
      ..add(az);
    _smoothX = ax;
    _smoothZ = az;
    _placed = 0;
    _pathLength = 0;
    _lastBorn = c.time - 1;
    drawing = true;
    traceEnd = double.infinity;
    _clicks = 0;
    return true;
  }

  void _extendDraw(double sx, double sy) {
    if (!drawing) return;
    if (!layout.unproject(sx, sy)) return;
    final z = math.min(layout.uz, layout.farZ - _S.h);
    _smoothX += (layout.ux - _smoothX) * _T.pathSmooth;
    _smoothZ += (z - _smoothZ) * _T.pathSmooth;
    final n = math.min(pathX.length, pathZ.length);
    if (n == 0) return;
    final c = chains[live];
    if (c.count >= _S.maxDominoes || n >= _T.maxPath) return;
    final step = _hypot(_smoothX - pathX[n - 1], _smoothZ - pathZ[n - 1]);
    if (!(step >= _T.pathStep)) return;
    pathX.add(_smoothX);
    pathZ.add(_smoothZ);
    _pathLength += step;
    final total = _pathLength;
    while (_placed + 4 <= total) {
      DominoChainPath.point(pathX, pathZ, _placed, _p);
      DominoChainPath.point(pathX, pathZ, math.max(0, _placed - 4), _a);
      DominoChainPath.point(pathX, pathZ, _placed + 4, _b);
      final hx = _b.x - _a.x, hz = _b.z - _a.z;
      final l = _orOne(_hypot(hx, hz));
      final delay = math.max(0.0, _lastBorn + _T.popGap - c.time);
      if (!c.add(_p.x, _p.z, hx / l, hz / l, delay)) break;
      _lastBorn = c.time + delay;
      if (c.count > 1) {
        final k = c.count - 2;
        final dx = c.x[k + 1] - c.x[k];
        final dz = c.z[k + 1] - c.z[k];
        final dl = _orOne(_hypot(dx, dz));
        final mx = (c.hx[k] + dx / dl) / 2;
        final mz = (c.hz[k] + dz / dl) / 2;
        final hl = _hypot(mx, mz);
        if (hl > 1e-6) {
          c.aim(k, mx / hl, mz / hl);
        } else {
          c.aim(k, dx / dl, dz / dl);
        }
      }
      _placed += _S.spacing;
    }
  }

  void _endDraw() {
    if (!drawing) return;
    drawing = false;
    traceEnd = chains[live].time;
    if (chains[live].count < 2) chains[live].sinkAll();
  }

  void _push(int i, double spin) {
    if (chains[live].push(i, spin)) events |= _T.eventTipped;
  }

  void _sweep() {
    final c = chains[live];
    if (!c.anyFallen) return;
    c.raise(gentle: reduced);
    c.hits = 0;
    _clicks = 0;
    events |= _T.eventRaised;
  }

  void _script(double before, double t) {
    if (t >= _T.drawFrom && t <= _T.drawTo) {
      final xs = _spiral.$1, zs = _spiral.$2;
      final k = (t - _T.drawFrom) / (_T.drawTo - _T.drawFrom);
      final e = k < .5 ? 2 * k * k : 1 - 2 * (1 - k) * (1 - k);
      DominoChainPath.point(xs, zs, e * (_spiralLength + 6), _p);
      layout.project(_p.x, 0, _p.z);
      final sx = layout.px, sy = layout.py;
      fingerX = sx;
      fingerY = sy;
      _ghostOn = true;
      if (_T.crossed(before, t, _T.drawFrom) || !drawing) {
        _beginDraw(sx, sy);
        _smoothX = _p.x;
        _smoothZ = _p.z;
        pathX
          ..clear()
          ..add(_p.x);
        pathZ
          ..clear()
          ..add(_p.z);
        _pathLength = 0;
      } else {
        _extendDraw(sx, sy);
      }
    } else if (drawing && t > _T.drawTo) {
      DominoChainPath.point(_spiral.$1, _spiral.$2, _spiralLength + 6, _p);
      layout.project(_p.x, 0, _p.z);
      _extendDraw(layout.px, layout.py);
      _endDraw();
      _ghostOn = false;
    }
    final c = chains[live];
    if (t >= _T.tapAt - .35 && t < _T.tapAt + .2 && c.count > 0) {
      layout.project(c.x[0], _S.h * .6, c.z[0]);
      fingerX = layout.px;
      fingerY = layout.py;
      _ghostOn = t < _T.tapAt;
    }
    if (_T.crossed(before, t, _T.tapAt)) _push(0, _S.push);
    if (t >= _T.sweepFrom && t <= _T.sweepTo) {
      final k = (t - _T.sweepFrom) / (_T.sweepTo - _T.sweepFrom);
      fingerX = layout.width * (.12 + .76 * k);
      fingerY = layout.height * .78 - 30 * math.sin(k * math.pi);
      _ghostOn = true;
      if (k > .45 && c.anyFallen && !c.busy) _sweep();
    } else if (t > _T.sweepTo && t < _T.sweepTo + .1) {
      _ghostOn = false;
    }
    if (_T.crossed(before, t, _T.clearAt)) c.sinkAll();
  }

  /// One frame [frameDt] s after the last one.
  void frame(double frameDt) {
    if (layout.width == 0) return;
    if (!started) {
      started = true;
      if (!_looping) _laySpiral(chains[0]);
    }
    final dt = math.min(frameDt, _T.maxTicks * _T.tick);
    var pending = _acc + dt;
    var ticks = 0;
    while (pending >= _T.tick && ticks < _T.maxTicks) {
      pending -= _T.tick;
      ticks += 1;
      if (hold > 0) {
        if (_mode == 0) hold -= _T.tick;
        if (hold <= 0) clock = 0;
      } else if (_looping) {
        final before = clock;
        final t = (before + _T.tick).remainder(_T.loop);
        clock = t;
        _script(before, t);
      }
      chains[0].step(_T.tick);
      chains[1].step(_T.tick);
    }
    _acc = math.min(pending, _T.tick);
    ghost += ((_ghostOn ? 1 : 0) - ghost) * math.min(1, dt * 16);

    final c = chains[live];
    final due = c.hits ~/ _T.clickEvery;
    if (due > _clicks) {
      _clicks = due;
      events |= _T.eventClick;
    }
    final down = c.anyFallen;
    if (down != wasFallen) {
      wasFallen = down;
      events |= _T.eventFallen;
    }
  }

  // Gestures.

  void _touched() {
    hold = _T.userHold;
    _ghostOn = false;
    if (drawing && _mode == 0) _endDraw();
  }

  void panStart(double x0, double y0, double x, double y) {
    if (!started) return;
    _touched();
    final c = chains[live];
    final falling = c.busy;
    if (c.anyFallen) {
      _mode = falling ? 0 : 3;
      _swept = false;
      return;
    }
    final hit = _dominoAt(x0, y0);
    if (hit >= 0) {
      _mode = 2;
      _flickOn = hit;
      return;
    }
    if (_beginDraw(x0, y0)) {
      _mode = 1;
      _extendDraw(x, y);
    } else {
      _mode = 0;
    }
  }

  void panMove(double x, double y, double translationX, double translationY) {
    if (!started) return;
    if (_mode == 1) {
      _extendDraw(x, y);
    } else if (_mode == 3 &&
        !_swept &&
        _hypot(translationX, translationY) > _T.sweepDistance) {
      _swept = true;
      _sweep();
    }
  }

  void panEnd(double velocityX, double velocityY, {bool cancelled = false}) {
    if (!started) return;
    if (_mode == 2 && !cancelled) {
      final c = chains[live];
      final i = _flickOn;
      if (i < 0 || i >= c.count) {
        _mode = 0;
        return;
      }
      layout.project(c.x[i], 0, c.z[i]);
      final ax = layout.px, ay = layout.py;
      layout.project(c.x[i] + c.hx[i] * 10, 0, c.z[i] + c.hz[i] * 10);
      final dx = layout.px - ax, dy = layout.py - ay;
      final l = _orOne(_hypot(dx, dy));
      final along = (velocityX * dx + velocityY * dy) / l;
      if (along > _T.flickSpeed)
        _push(i, _S.push * math.min(1.8, math.max(1, along / 700)));
    }
    if (_mode == 1) _endDraw();
    _mode = 0;
  }

  void tap(double x, double y) {
    if (!started) return;
    _touched();
    final i = _dominoAt(x, y);
    if (i >= 0) _push(i, _S.push);
  }

  /// The accessibility action: tips the live run's first domino, as a tap on it does.
  void tipFirst() {
    if (!started) return;
    _touched();
    _push(0, _S.push);
  }
}
