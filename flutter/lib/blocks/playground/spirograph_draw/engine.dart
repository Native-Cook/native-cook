import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui';

import 'motion.dart';

typedef _M = SpirographDrawMetrics;
typedef _G = SpirographDrawModel;

/// One stroke chunk: built once, kept until it is flattened or the sheet is torn off.
class SpirographDrawChunk {
  SpirographDrawChunk(this.path, this.ink);
  final Path path;
  final int ink;
}

/// The ink on the sheet: a flattened image of everything old, the chunks since, and the live stroke.
class SpirographDrawInk {
  SpirographDrawInk(this.gear, this.ink);

  ui.Image? flat;
  final chunks = <SpirographDrawChunk>[];

  /// The stroke being drawn, not yet built into a chunk.
  final live = <Offset>[];
  int gear, ink;
  bool down = false;

  /// Device pixels per model unit of the flattened image.
  double scale = 3;

  bool get isEmpty => flat == null && chunks.isEmpty && live.length <= 1;

  static Path polyline(List<Offset> points, [Path? into]) {
    final path = (into ?? Path())..reset();
    if (points.isEmpty) return path;
    path.moveTo(points[0].dx, points[0].dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }

  void commitLive() {
    if (live.length >= 2) {
      chunks.add(SpirographDrawChunk(polyline(live), ink));
      if (chunks.length >= _M.flattenAt) _flatten();
    }
    final last = live.isEmpty ? null : live.last;
    live.clear();
    if (last != null) live.add(last);
  }

  void addPoint(Offset p) {
    live.add(p);
    if (live.length >= _M.chunk) commitLive();
  }

  void liftPen() {
    commitLive();
    live.clear();
    down = false;
  }

  void wipe() {
    flat?.dispose();
    flat = null;
    chunks.clear();
    live.clear();
    down = false;
  }

  void dispose() => wipe();

  static final strokePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = _M.inkWidth;

  /// Draws the old image and every chunk's stroke into a new image of the ink's bounds.
  void _flatten() {
    final side = (2 * _G.bounds * scale).ceil();
    if (side <= 0) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final old = flat;
    final dst = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());
    if (old != null) {
      canvas.drawImageRect(
        old,
        Rect.fromLTWH(0, 0, old.width.toDouble(), old.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.none,
      );
    }
    canvas
      ..scale(side / (2 * _G.bounds))
      ..translate(_G.bounds, _G.bounds);
    for (final c in chunks) {
      strokePaint.color = Color(0xFF000000 | _G.inkColor[c.ink]);
      canvas.drawPath(c.path, strokePaint);
    }
    final picture = recorder.endRecording();
    flat = picture.toImageSync(side, side);
    picture.dispose();
    old?.dispose();
    chunks.clear();
  }
}

/// One frame to draw.
class SpirographDrawFrame {
  double phi = 0,
      spin = 0,
      hole = 0,
      swap = 1,
      tear = -1,
      ghost = 1,
      coach = 1,
      coachPhase = 0;
  int gear = 0, gearFrom = 0, ink = 0;
}

/// The gear's rolling, the pen, the script and every transition, stepped at a fixed 1/60 s like the
/// Swift engine, and the gestures and buttons that drive them.
class SpirographDrawEngine {
  SpirographDrawEngine({required bool autoPlay, required this.reducedMotion}) {
    setAuto(autoPlay);
  }

  bool reducedMotion;
  final ink = SpirographDrawInk(_G.startGear, _G.startInk);
  double _acc = 0;

  double phi = 0, spin = 0, _lastPhi = 0, omega = 0;
  bool dragging = false;
  double _fingerLast = 0;
  int gear = _G.startGear, gearFrom = _G.startGear;
  double swap = 1;
  double hole = _G.startHole.toDouble();
  int holeTarget = _G.startHole;
  double _holeSpeed = 0;
  int inkIndex = _G.startInk;
  double _spanLo = 0, _spanHi = 0;
  bool _spanSet = false, complete = false;
  double ghost = 1;
  double tear = -1;
  double coach = 1, _coachClock = 0;
  int _pendingGear = -1, _pendingHole = -1, _pendingInk = -1;
  bool _pendingClear = false;
  double clock = 0, hold = 0;
  bool looping = false;
  bool? _autoPlay;
  double _rollFrom = 0, _rollBy = 0, _rollAt = 0, rollTime = 0;

  /// Set when the pattern was completed by hand (a success haptic); the widget clears it.
  bool completedByHand = false;

  void setAuto(bool autoPlay) {
    if (_autoPlay == autoPlay) return;
    _autoPlay = autoPlay;
    looping = autoPlay;
    clock = 0;
    hold = 0;
  }

  /// Advances by a frame of [dt] seconds: whole ticks of 1/60 s, at most three.
  void frame(double dt, double scale) {
    ink.scale = math.max(1, scale);
    var pending = _acc + math.max(0, math.min(dt, _M.maxTicks * _M.tick));
    var ticks = 0;
    while (pending >= _M.tick - 1e-9 && ticks < _M.maxTicks) {
      step();
      pending -= _M.tick;
      ticks++;
    }
    _acc = math.max(0, math.min(pending, _M.tick));
  }

  void fill(SpirographDrawFrame f) {
    f
      ..phi = phi
      ..spin = spin
      ..hole = hole
      ..gear = gear
      ..gearFrom = gearFrom
      ..swap = swap
      ..ink = inkIndex
      ..tear = tear
      ..ghost = ghost
      ..coach = coach
      ..coachPhase = reducedMotion
          ? 1.3
          : (looping && hold <= 0 ? clock % _M.coachPeriod : _coachClock);
  }

  /// Whether another tick would change the picture.
  bool get moving {
    if (looping) return true;
    if (dragging ||
        omega != 0 ||
        rollTime > 0 ||
        swap < 1 ||
        hole != holeTarget ||
        tear >= 0)
      return true;
    if (_pendingGear >= 0 ||
        _pendingHole >= 0 ||
        _pendingInk >= 0 ||
        _pendingClear)
      return true;
    if ((coach - _coachGoal).abs() > 1e-3 ||
        (ghost - (complete ? 0 : 1)).abs() > 1e-3)
      return true;
    // The coach arrow sweeps while it shows (held still under Reduce Motion).
    return !reducedMotion && coach > .01;
  }

  double get _coachGoal =>
      !dragging && omega == 0 && rollTime <= 0 && tear < 0 && ink.isEmpty
      ? 1.0
      : 0.0;

  void _resetSpan() {
    _spanSet = false;
    complete = false;
  }

  void _changeGear(int index) {
    if (index < 0 || index >= _G.gearTeeth.length) return;
    if (index == gear && swap >= 1) return;
    gearFrom = gear;
    gear = index;
    swap = reducedMotion ? 1 : 0;
    _resetSpan();
  }

  void _changeHole(int index) {
    if (index < 0 || index >= _G.holes.length || index == holeTarget) return;
    holeTarget = index;
    if (reducedMotion) hole = index.toDouble();
    _resetSpan();
  }

  void _changeInk(int index) {
    if (index < 0 || index >= _G.inkColor.length || index == inkIndex) return;
    inkIndex = index;
  }

  void _startTear() {
    if (tear >= 0) return;
    tear = 0;
  }

  void _script(double before, double t) {
    for (final cue in _G.script) {
      if (!_M.crossed(before, t, cue.at)) continue;
      if (cue.ink != null) _changeInk(cue.ink!);
      if (cue.gear != null) _changeGear(cue.gear!);
      if (cue.hole != null) _changeHole(cue.hole!);
      if (cue.clear) _startTear();
      if (cue.roll != null) {
        _rollFrom = phi;
        _rollBy = cue.roll! * 2 * math.pi;
        _rollAt = cue.at;
        rollTime = cue.time ?? 1;
        omega = 0;
      }
    }
  }

  /// One tick: requests, the script, rolling, the pen's hole and the gear swap, then the pen.
  void step() {
    final state = ink;
    if (_pendingGear >= 0) {
      _changeGear(_pendingGear);
      _pendingGear = -1;
    }
    if (_pendingHole >= 0) {
      _changeHole(_pendingHole);
      _pendingHole = -1;
    }
    if (_pendingInk >= 0) {
      _changeInk(_pendingInk);
      _pendingInk = -1;
    }
    if (_pendingClear) {
      _startTear();
      _pendingClear = false;
    }

    if (!dragging) {
      if (hold > 0) {
        hold -= _M.tick;
        if (hold <= 0) clock = 0;
      } else if (looping) {
        final before = clock;
        var t = before + _M.tick;
        if (t >= _G.loop) {
          t -= _G.loop;
          final turnsPhi = _M.round(phi / (2 * math.pi)) * 2 * math.pi;
          phi -= turnsPhi;
          _lastPhi -= turnsPhi;
          spin -= _M.round(spin / (2 * math.pi)) * 2 * math.pi;
          _resetSpan();
        }
        clock = t;
        _script(t < before ? 0 : before, t);
        if (rollTime > 0) {
          final k = math.min(1.0, (t - _rollAt) / rollTime);
          phi = _rollFrom + _rollBy * _M.easeInOut(math.max(0.0, k));
          if (k >= 1) rollTime = 0;
        }
      }
      if (rollTime <= 0 && omega.abs() > 0) {
        phi += omega * _M.tick;
        omega *= math.exp(-_M.friction * _M.tick);
        if (omega.abs() < _M.minSpin) omega = 0;
      }
    }

    final h = hole;
    final hv =
        _holeSpeed +
        (_M.holeStiffness * (holeTarget - h) - _M.holeDamping * _holeSpeed) *
            _M.tick;
    _holeSpeed = hv;
    hole = h + hv * _M.tick;
    if ((holeTarget - hole).abs() < .002 && hv.abs() < .01) {
      hole = holeTarget.toDouble();
      _holeSpeed = 0;
    }
    if (swap < 1) swap = math.min(1, swap + _M.tick / _M.swapTime);
    if (tear >= 0) {
      final w = tear + _M.tick / (reducedMotion ? .35 : _M.sheetTime);
      if (w >= 1) {
        state.wipe();
        tear = -1;
        _resetSpan();
      } else {
        tear = w;
      }
    }

    final g = gear;
    final sw = _M.easeInOut(swap);
    final radius =
        _G.gearRadius(_G.gearTeeth[gearFrom]) * (1 - sw) +
        _G.gearRadius(_G.gearTeeth[g]) * sw;
    final from = _lastPhi;
    final to = phi;
    final delta = to - from;
    final rate = _G.spinRate(radius);
    final spinFrom = spin;
    spin = spinFrom + delta * rate;
    _lastPhi = to;

    final goal = _coachGoal;
    coach = reducedMotion
        ? goal
        : coach + (goal - coach) * (1 - math.exp(-_M.tick * _M.coachRate));
    if ((coach - goal).abs() < 1e-3) coach = goal;
    _coachClock = (_coachClock + _M.tick) % _M.coachPeriod;
    final ghostGoal = complete ? 0.0 : 1.0;
    ghost += (ghostGoal - ghost) * (1 - math.exp(-_M.tick * _M.ghostRate));
    if ((ghost - ghostGoal).abs() < 1e-3) ghost = ghostGoal;

    final settled = swap >= 1 && hole == holeTarget && tear < 0;
    if (!settled) {
      if (state.down) state.liftPen();
      return;
    }
    final d = _G.holeD(hole, radius);
    final psi = _G.holePsi(hole);
    if (!state.down || state.gear != g || state.ink != inkIndex) {
      if (state.down) state.liftPen();
      state
        ..gear = g
        ..ink = inkIndex
        ..down = true;
      state.live
        ..clear()
        ..add(
          Offset(
            _G.penX(to, spin, radius, d, psi),
            _G.penY(to, spin, radius, d, psi),
          ),
        );
      return;
    }
    if (delta == 0) return;
    final n = math.min(400, (delta.abs() / _M.penStep).ceil());
    for (var k = 1; k <= n; k++) {
      final f = k / n;
      final a = from + delta * f;
      final s = spinFrom + delta * rate * f;
      state.addPoint(
        Offset(_G.penX(a, s, radius, d, psi), _G.penY(a, s, radius, d, psi)),
      );
    }
    if (!_spanSet) {
      _spanLo = from;
      _spanHi = from;
      _spanSet = true;
    }
    _spanLo = math.min(_spanLo, to);
    _spanHi = math.max(_spanHi, to);
    final full = _G.turns(_G.gearTeeth[g]) * 2 * math.pi;
    if (!complete && _spanHi - _spanLo >= full - .02) {
      complete = true;
      if (!looping || hold > 0) completedByHand = true;
    }
  }

  // MARK: gestures and buttons

  double? _touchStart;
  Offset _startPoint = Offset.zero;
  bool _startedOnPaper = false, _panning = false;

  void _touched() {
    hold = _M.userHold;
    rollTime = 0;
  }

  /// A finger at [location] (pt, relative to the ring's centre); [onPaper] says whether it came down
  /// on the sheet; [time] in seconds from the pointer events.
  void touchChanged(Offset location, bool onPaper, double time) {
    if (_touchStart == null) {
      _touchStart = time;
      _startPoint = location;
      _startedOnPaper = onPaper;
      _panning = false;
      omega = 0;
      _touched();
    }
    if (!_panning) {
      if ((location - _startPoint).distance < _M.panSlop) return;
      _panning = true;
      if (_startedOnPaper) {
        dragging = true;
        _fingerLast = math.atan2(location.dy, location.dx);
      }
    }
    if (!dragging) return;
    final a = math.atan2(location.dy, location.dx);
    var d = a - _fingerLast;
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    _fingerLast = a;
    if (location.distance < 18) return;
    phi += d;
  }

  /// Returns true when the touch was a tap that moved the pen to the next hole.
  bool touchEnded(Offset location, Offset velocity, double time) {
    final start = _touchStart;
    final panning = _panning;
    final wasDragging = dragging;
    _touchStart = null;
    _panning = false;
    dragging = false;
    hold = _M.userHold;
    if (panning) {
      if (!wasDragging) return false;
      final rx = location.dx, ry = location.dy;
      final w =
          (rx * velocity.dy - ry * velocity.dx) /
          math.max(rx * rx + ry * ry, 2500);
      omega = reducedMotion || !w.isFinite
          ? 0
          : w.clamp(-_M.maxSpin, _M.maxSpin);
      return false;
    }
    if (start == null || time - start > _M.tapTime || !_startedOnPaper)
      return false;
    _touched();
    _changeHole((holeTarget + 1) % _G.holes.length);
    return true;
  }

  void touchCancel() {
    _touchStart = null;
    _panning = false;
    dragging = false;
    hold = _M.userHold;
  }

  void _userPick() {
    hold = _M.userHold;
    rollTime = 0;
  }

  void pickGear(int index) {
    _userPick();
    _pendingGear = index;
  }

  void pickHole(int index) {
    _userPick();
    _pendingHole = index;
  }

  void pickInk(int index) {
    _userPick();
    _pendingInk = index;
  }

  void clear() {
    _userPick();
    _pendingClear = true;
  }

  /// The semantic activate: the pen moves to the next hole, as a tap on the paper does.
  void nextHole() {
    _touched();
    _changeHole((holeTarget + 1) % _G.holes.length);
  }

  void dispose() => ink.dispose();
}
