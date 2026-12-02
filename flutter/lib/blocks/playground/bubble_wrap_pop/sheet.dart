import 'dart:math' as math;

// The sheet of bubble wrap as plain state, stepped once per frame: each bubble's pressure and pop,
// the fingers, the tug of the sheet, the shake, and the swap to a fresh sheet. Units are points
// and seconds. Ported line for line from the Swift block's BubbleWrapPopSheet.swift.

abstract final class BubbleWrapPopPhysics {
  // Bubbles: radius as a share of the column pitch; the rows sit on a hex grid.
  static const bubbleShare = .4;
  static const columns = 6;
  // The film runs this far past the outer bubbles.
  static const filmMargin = 18.0;

  // A press builds pressure from 0 to 1 over `pressTime` s and the bubble pops at 1. Let go
  // early, the dome springs back (1/s², 1/s). A sliding finger pops what it crosses: a bubble it
  // reaches within `slideReach` of its radius is committed and pops `slideTime` s later.
  static const pressTime = .46;
  static const relaxK = 420.0;
  static const relaxC = 16.0;
  static const slideReach = .85;
  static const slideTime = .045;
  static const commit = .72;
  static const moveSlop = 8.0;
  // The air rings and the collapse play out over this long after a pop.
  static const popLife = .7;

  // The sheet tugs with the finger, rubber-banded to `tugMax` pt, and springs home on release.
  static const tugMax = 46.0;
  static const tugK = 210.0;
  static const tugC = 19.0;
  // Each pop knocks the camera with `shakeKick` pt/s (half as much on a slide), on a stiff spring.
  static const shakeKick = 230.0;
  static const shakeK = 1100.0;
  static const shakeC = 24.0;
  static const shakeMax = 5.0;
  // Once every bubble is gone the sheet waits `swapDelay` s, then slides out as a fresh one
  // slides in over `swapTime` s.
  static const swapDelay = .55;
  static const swapTime = 1.05;
  // The counter rolls toward the count on a spring.
  static const countK = 260.0;
  static const countC = 30.0;
  // Pops closer together than this give one haptic.
  static const hapticGap = .05;

  static const eventPop = 1;
  static const eventSwap = 2;
}

typedef _P = BubbleWrapPopPhysics;

class BubbleWrapPopFinger {
  int id = -1;
  bool down = false;
  bool scripted = false;
  double x = 0, y = 0, x0 = 0, y0 = 0, lastX = 0, lastY = 0;

  /// 0 pressing a bubble, 1 sliding, 2 tugging the sheet.
  int mode = 0;
  int bubble = -1;
  bool moved = false;
  double tugFromX = 0, tugFromY = 0, vx = 0, vy = 0, lastT = 0;
}

double _sign(double v) => v > 0 ? 1 : (v < 0 ? -1 : 0);

double _rubber(double d, double max) =>
    _sign(d) * max * (1 - math.exp(-d.abs() / max));

double _hypot(double x, double y) => math.sqrt(x * x + y * y);

class BubbleWrapPopSheet {
  /// A full sheet laid out in the given rectangle.
  BubbleWrapPopSheet({
    required this.width,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.calm,
  }) : radius = _pitch(left, right) * _P.bubbleShare,
       count = _rows(left, right, top, bottom) * _P.columns {
    final pitch = _pitch(left, right);
    final rowPitch = pitch * .866;
    final rows = _rows(left, right, top, bottom);
    // Centre the rows in the height they leave.
    final used = (rows - 1) * rowPitch + pitch;
    final offY = (bottom - top - used) / 2 + pitch / 2;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < _P.columns; c++) {
        bx.add(_P.filmMargin + pitch / 2 + c * pitch + (r % 2) * (pitch / 2));
        by.add(offY + r * rowPitch);
        rowOf.add(r);
      }
    }
    pressure = List.filled(count, 0.0);
    pressureV = List.filled(count, 0.0);
    committed = List.filled(count, false);
    popped = List.filled(count, false);
    popAge = List.filled(count, -1.0);
    leanX = List.filled(count, 0.0);
    leanY = List.filled(count, 0.0);
  }

  static double _pitch(double left, double right) =>
      (right - left - _P.filmMargin * 2) / (_P.columns + .5);

  static int _rows(double left, double right, double top, double bottom) {
    final pitch = _pitch(left, right);
    return math.max(
      1,
      ((bottom - top - _P.filmMargin * 2 - pitch) / (pitch * .866)).floor() + 1,
    );
  }

  double time = 0;
  final double width;

  /// The sheet's rectangle at rest.
  final double left, top, right, bottom;
  final double radius;
  final int count;
  final bool calm;

  /// Bubble centres, relative to the sheet's top left.
  final bx = <double>[], by = <double>[];
  final rowOf = <int>[];
  late final List<double> pressure, pressureV;
  late final List<bool> committed, popped;

  /// Seconds since each bubble popped, or -1.
  late final List<double> popAge;

  /// Which side the finger was on when it popped, for the bulge.
  late final List<double> leanX, leanY;
  int pops = 0;
  double shown = 0, shownV = 0;
  double tugX = 0, tugY = 0, tugVX = 0, tugVY = 0;
  double shakeX = 0, shakeY = 0, shakeVX = 0, shakeVY = 0;

  /// Seconds since every bubble went, -1 while some remain.
  double emptyFor = -1;

  /// 0 … 1 while a fresh sheet slides in.
  double swap = 0;
  final fingers = [BubbleWrapPopFinger(), BubbleWrapPopFinger()];
  int events = 0;
  bool eventsByUser = false;
  double lastHaptic = -1;

  /// The intact bubble under (x, y) on screen, or -1.
  int bubbleAt(double x, double y, double reach) {
    final lx = x - left - tugX;
    final ly = y - top - tugY;
    var best = -1;
    var bestD = radius * reach;
    for (var i = 0; i < count; i++) {
      if (popped[i]) continue;
      final d = _hypot(bx[i] - lx, by[i] - ly);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  BubbleWrapPopFinger? _finger(int id) {
    for (final f in fingers) {
      if (f.down && f.id == id) return f;
    }
    return null;
  }

  void down(int id, double x, double y, {required bool scripted}) {
    if (swap > 0) return;
    BubbleWrapPopFinger? f;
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
      ..x = x
      ..y = y
      ..x0 = x
      ..y0 = y
      ..lastX = x
      ..lastY = y
      ..lastT = time
      ..vx = 0
      ..vy = 0
      ..moved = false;
    // Among the bubbles it presses (or, on a popped one, waits to slide); on the film's edge or
    // off the sheet it tugs the film.
    final b = bubbleAt(x, y, 1);
    final lx = x - left - tugX;
    final ly = y - top - tugY;
    final amongBubbles =
        lx > _P.filmMargin &&
        lx < right - left - _P.filmMargin &&
        ly > _P.filmMargin &&
        ly < bottom - top - _P.filmMargin;
    f
      ..bubble = b
      ..mode = b >= 0 || amongBubbles ? 0 : 2
      ..tugFromX = tugX
      ..tugFromY = tugY;
    if (b >= 0) {
      leanX[b] = (x - left - tugX - bx[b]) / radius;
      leanY[b] = (y - top - tugY - by[b]) / radius;
    }
  }

  void move(int id, double x, double y) {
    final f = _finger(id);
    if (f == null) return;
    final px = f.x, py = f.y;
    f
      ..x = x
      ..y = y;
    final dt = time - f.lastT;
    if (dt > .004) {
      f
        ..vx = f.vx * .35 + (x - f.lastX) / dt * .65
        ..vy = f.vy * .35 + (y - f.lastY) / dt * .65
        ..lastX = x
        ..lastY = y
        ..lastT = time;
    }
    if (!f.moved && _hypot(x - f.x0, y - f.y0) > _P.moveSlop) {
      f.moved = true;
      if (f.mode == 0) f.mode = 1;
    }
    if (f.mode == 2) {
      tugX = _rubber(f.tugFromX + x - f.x0, _P.tugMax);
      tugY = _rubber(f.tugFromY + y - f.y0, _P.tugMax);
      tugVX = 0;
      tugVY = 0;
      return;
    }
    if (f.mode == 1) {
      // Every bubble the finger passes over on its way from the last point, a few pt apart.
      final steps = math.max(1, (_hypot(x - px, y - py) / 6).ceil());
      for (var k = 1; k <= steps; k++) {
        final b = bubbleAt(
          px + (x - px) * k / steps,
          py + (y - py) * k / steps,
          _P.slideReach,
        );
        if (b >= 0 && !committed[b]) {
          committed[b] = true;
          pressure[b] = math.max(pressure[b], _P.commit);
          leanX[b] = _sign(x - px) * .6;
          leanY[b] = _sign(y - py) * .6;
        }
      }
      f.bubble = -1;
    }
  }

  void up(int id) {
    final f = _finger(id);
    if (f == null) return;
    f.down = false;
    if (f.mode == 2) {
      final still = time - f.lastT > .08;
      tugVX = still ? 0 : f.vx;
      tugVY = still ? 0 : f.vy;
    }
    f.bubble = -1;
  }

  int userFingers() {
    var n = 0;
    for (final f in fingers) {
      if (f.down && !f.scripted) n++;
    }
    return n;
  }

  void cancelScripted() {
    for (final f in fingers) {
      if (f.down && f.scripted) up(f.id);
    }
  }

  void _pop(int b, {required bool sliding, required bool byUser}) {
    popped[b] = true;
    popAge[b] = 0;
    pressure[b] = 1;
    pops += 1;
    if (!calm) {
      // A knock in a direction set by which bubble it was, so the shake is the same every time.
      final a = (b * 2.399963) % (math.pi * 2);
      final kick = _P.shakeKick * (sliding ? .5 : 1);
      shakeVX += math.cos(a) * kick;
      shakeVY += math.sin(a) * kick;
    }
    events |= _P.eventPop;
    if (byUser && time - lastHaptic > _P.hapticGap) {
      eventsByUser = true;
      lastHaptic = time;
    }
  }

  /// Whether nothing on the sheet moves any more (no finger, pressure, pop, tug, shake or roll).
  bool get still {
    if (swap > 0 || emptyFor >= 0 || pops >= count) return false;
    for (final f in fingers) {
      if (f.down) return false;
    }
    for (var i = 0; i < count; i++) {
      if (pressure[i] != 0 && !popped[i] || committed[i] && !popped[i])
        return false;
      if (popped[i] && popAge[i] >= 0 && popAge[i] < _P.popLife) return false;
    }
    // The springs snap to rest in [step], so still means exactly there.
    return tugX == 0 &&
        tugY == 0 &&
        tugVX == 0 &&
        tugVY == 0 &&
        shakeX == 0 &&
        shakeY == 0 &&
        shakeVX == 0 &&
        shakeVY == 0 &&
        shown == pops &&
        shownV == 0;
  }

  /// Advances everything by one frame.
  void step(double frameDt) {
    final dt = math.min(frameDt, 1.0 / 30);
    time += dt;
    // Pressure: a held bubble builds toward its pop; a committed one runs out fast; the rest relax.
    var pressedByUser = false;
    for (final f in fingers) {
      if (f.down &&
          f.mode == 0 &&
          f.bubble >= 0 &&
          !popped[f.bubble] &&
          !f.scripted) {
        pressedByUser = true;
      }
    }
    var anyByUser = pressedByUser;
    for (final f in fingers) {
      if (f.down && !f.scripted) anyByUser = true;
    }
    for (var i = 0; i < count; i++) {
      if (popped[i]) {
        if (popAge[i] >= 0) popAge[i] += dt;
        continue;
      }
      if (committed[i]) {
        pressure[i] += dt / _P.slideTime * (1 - _P.commit);
        if (pressure[i] >= 1) _pop(i, sliding: true, byUser: anyByUser);
        continue;
      }
      if (_pressing(i)) {
        pressure[i] += dt / _P.pressTime;
        pressureV[i] = 0;
        if (pressure[i] >= 1) _pop(i, sliding: false, byUser: pressedByUser);
        continue;
      }
      if (pressure[i] != 0 || pressureV[i] != 0) {
        pressureV[i] +=
            (-pressure[i] * _P.relaxK - pressureV[i] * _P.relaxC) * dt;
        pressure[i] += pressureV[i] * dt;
        if (pressure[i].abs() < .001 && pressureV[i].abs() < .01) {
          pressure[i] = 0;
          pressureV[i] = 0;
        }
      }
    }
    // The tug springs home once no finger holds it.
    var tugging = false;
    for (final f in fingers) {
      if (f.down && f.mode == 2) tugging = true;
    }
    if (!tugging) {
      tugVX += (-tugX * _P.tugK - tugVX * _P.tugC) * dt;
      tugVY += (-tugY * _P.tugK - tugVY * _P.tugC) * dt;
      tugX += tugVX * dt;
      tugY += tugVY * dt;
      if (tugX.abs() + tugY.abs() + tugVX.abs() + tugVY.abs() < 1e-4)
        tugX = tugY = tugVX = tugVY = 0;
    }
    // Shake, in four substeps: it is stiff.
    for (var k = 0; k < 4; k++) {
      final h = dt / 4;
      shakeVX += (-shakeX * _P.shakeK - shakeVX * _P.shakeC) * h;
      shakeVY += (-shakeY * _P.shakeK - shakeVY * _P.shakeC) * h;
      shakeX = (shakeX + shakeVX * h).clamp(-_P.shakeMax, _P.shakeMax);
      shakeY = (shakeY + shakeVY * h).clamp(-_P.shakeMax, _P.shakeMax);
    }
    if (shakeX.abs() + shakeY.abs() + shakeVX.abs() + shakeVY.abs() < 1e-4) {
      shakeX = shakeY = shakeVX = shakeVY = 0;
    }
    // The counter.
    shownV += ((pops - shown) * _P.countK - shownV * _P.countC) * dt;
    shown += shownV * dt;
    if ((shown - pops).abs() + shownV.abs() < 1e-5) {
      shown = pops.toDouble();
      shownV = 0;
    }
    // An empty sheet gives way to a fresh one.
    if (swap > 0) {
      swap += dt / _P.swapTime;
      if (swap >= 1) {
        swap = 0;
        for (var i = 0; i < count; i++) {
          popped[i] = false;
          committed[i] = false;
          pressure[i] = 0;
          pressureV[i] = 0;
          popAge[i] = -1;
        }
        emptyFor = -1;
      }
    } else if (pops >= count) {
      emptyFor = emptyFor < 0 ? 0 : emptyFor + dt;
      if (emptyFor >= _P.swapDelay) {
        swap = .0001;
        pops = 0;
        events |= _P.eventSwap;
        for (final f in fingers) {
          f.down = false;
        }
      }
    }
  }

  bool _pressing(int i) {
    for (final f in fingers) {
      if (f.down && f.mode == 0 && f.bubble == i) return true;
    }
    return false;
  }
}
