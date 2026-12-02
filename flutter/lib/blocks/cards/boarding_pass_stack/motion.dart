import 'dart:math' as math;

/// The numbers of the block (Swift's `Metrics`).
abstract final class BpsMetrics {
  static const width = 340.0, height = 600.0, radius = 32.0, glowRadius = 190.0;

  // Header.
  static const cityBox = 54.0, rowY = 112.0, rowHeight = 44.0;
  static const column = 100.0, timeBox = 28.0;

  // Passes.
  static const passX = 20.0, passWidth = 300.0, passHeight = 330.0;
  static const passRadius = 12.0, strip = 52.0, tear = 230.0, notch = 7.0;
  static const frontY = 246.0, stackY = 170.0;
  static const slotA = (top: -34.0, scale: .94, shade: .16);
  static const slotB = (top: -68.0, scale: .88, shade: .3);
  static const sink = 190.0, lift = 130.0;
  static const tilt = 14.0, perspective = 900.0, flight = 56.0;

  // Timing.
  static const shuffle = 1.3, shuffleReduced = .35, swap = .45;
  static const stiffness = 170.0, damping = 16.0, mass = 1.0;
  static const loop = 7.2, first = .8, step = loop / 3;
  static const userHold = 2.5, swipe = 36.0, tapSlop = 8.0;

  static const ink = 0x1B2233;
}

typedef _M = BpsMetrics;

/// Where a pass is drawn: its top edge measured from where the front pass rests, and more.
class BpsPose {
  double top = 0, scale = 1, tilt = 0, shade = 0, alpha = 1, flight = 1, z = 0;

  void reset() {
    top = 0;
    scale = 1;
    tilt = 0;
    shade = 0;
    alpha = 1;
    flight = 1;
    z = 0;
  }
}

/// Per-frame state of the stack. [pos] counts the shuffles so far; its fraction is how far the
/// running one has come (Swift's `Deck`, stepped the same way).
class BpsDeck {
  double pos = 0, target = 0;
  bool looping = false, live = false;
  double requests = 0, base = 0, clock = 0, hold = 0;

  void sync(bool auto) {
    looping = auto;
    hold = 0;
    clock = 0;
    base = pos.roundToDouble();
  }

  bool get moving => looping || pos < target || hold > 0 || requests > 0;

  void advance(double raw, int count, double duration) {
    final dt = math.min(raw, .064);
    if (dt <= 0) return;
    if (looping && hold <= 0) {
      final loop = _M.step * count;
      clock += dt;
      if (clock >= loop) clock -= loop;
      pos = base + bpsScript(clock, count);
      target = pos;
      live = true;
    } else {
      if (live) {
        // A touch took over: the shuffle the loop was in the middle of finishes first.
        target = (pos - .000001).ceilToDouble();
        live = false;
      }
      if (requests > 0) {
        target = math.min(target + requests, pos.floorToDouble() + 2);
        requests = 0;
      }
      if (pos < target) {
        pos = math.min(target, pos + dt / duration);
      } else if (hold > 0) {
        hold -= dt;
        if (hold <= 0) {
          base = bpsWrap(pos.round(), count).toDouble();
          pos = base;
          target = base;
          clock = 0;
        }
      }
    }
  }
}

int bpsWrap(int index, int count) => ((index % count) + count) % count;

double bpsSegment(double t, double from, double to) =>
    math.min(1, math.max(0, (t - from) / (to - from)));

double _easeOut(double t) => 1 - math.pow(1 - t, 3).toDouble();

double bpsEaseInOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(2 - 2 * t, 3).toDouble() / 2;

double bpsSmooth(double t) => t * t * (3 - 2 * t);

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Step response of the landing spring [seconds] after it is released: 0 → 1, one overshoot.
double bpsSpring(double seconds) {
  if (seconds <= 0) return 0;
  final omega = math.sqrt(_M.stiffness / _M.mass);
  final zeta = _M.damping / (2 * math.sqrt(_M.stiffness * _M.mass));
  final damped = omega * math.sqrt(1 - zeta * zeta);
  return 1 -
      math.exp(-zeta * omega * seconds) *
          (math.cos(damped * seconds) +
              zeta * omega / damped * math.sin(damped * seconds));
}

/// Shuffles done [clock] seconds into the autoplay loop.
double bpsScript(double clock, int count) {
  var done = 0.0;
  for (var i = 0; i < count; i++) {
    final start = _M.first + _M.step * i;
    done += bpsSegment(clock, start, start + _M.shuffle);
  }
  return done;
}

/// Place of pass [index]: 0 in front, 1 and 2 behind, below 0 while it ducks away.
double bpsRelative(int index, double pos, int count) {
  final n = count.toDouble();
  var place = (index - pos).remainder(n);
  if (place <= -1) place += n;
  if (place > n - 1) place -= n;
  return place;
}

/// The same place counted from the nearest side: −0.5 … 0.5 around the front.
double bpsCentered(int index, double pos, int count) {
  final n = count.toDouble();
  var place = (index - pos).remainder(n);
  if (place <= -n / 2) place += n;
  if (place > n / 2) place -= n;
  return place;
}

/// The header moves only during a part of each shuffle.
double bpsHeaderPosition(double pos, double from, double to) {
  final whole = pos.floorToDouble();
  return whole + bpsEaseInOut(bpsSegment(pos - whole, from, to));
}

/// Opacity of a value rolling through its box at [place]: it fades only as it leaves.
double bpsRollFade(double place) =>
    bpsSmooth(math.min(1, math.max(0, (.75 - place.abs()) / .3)));

({double top, double scale, double shade, double alpha}) _slot(int depth) =>
    switch (depth) {
      0 => (top: 0.0, scale: 1.0, shade: 0.0, alpha: 1.0),
      1 => (
        top: _M.slotA.top,
        scale: _M.slotA.scale,
        shade: _M.slotA.shade,
        alpha: 1.0,
      ),
      2 => (
        top: _M.slotB.top,
        scale: _M.slotB.scale,
        shade: _M.slotB.shade,
        alpha: 1.0,
      ),
      _ => (
        top: _M.slotB.top,
        scale: _M.slotB.scale,
        shade: _M.slotB.shade,
        alpha: 0.0,
      ),
    };

/// Fills [pose] for a pass at place [at].
void bpsPose(double at, int count, bool reduced, BpsPose pose) {
  // Reduced motion: every pass jumps to its next place half-way while the stack fades through.
  var place = at;
  var fade = 1.0;
  if (reduced) {
    final nearest = place.roundToDouble();
    fade = 1 - 2 * (place - nearest).abs();
    place = nearest;
  }
  pose.reset();
  if (place <= 0) {
    // The front pass ducks down, and once the next one is over it, comes up again at the back.
    final t = -place;
    final back = _slot(count - 1);
    if (t < _M.swap) {
      final down = bpsEaseInOut(bpsSegment(t, 0, .42));
      pose
        ..top = _M.sink * down
        ..scale = 1 - .03 * down
        ..shade = .1 * down
        ..z = 3;
    } else {
      final up = _easeOut(bpsSegment(t, _M.swap, .95));
      pose
        ..top = _mix(_M.sink, back.top, up)
        ..scale = _mix(.97, back.scale, up)
        ..shade = _mix(.1, back.shade, up)
        ..alpha = _mix(1, back.alpha, up);
    }
  } else if (place <= 1) {
    // The next pass is pulled up out of the stack, tips towards the viewer and drops in front.
    final part = 1 - place;
    final from = _slot(1);
    final rise = bpsEaseInOut(bpsSegment(part, 0, .42));
    if (part < _M.swap) {
      pose
        ..top = from.top - _M.lift * rise
        ..scale = _mix(from.scale, 1.03, rise)
        ..z = 2;
    } else {
      final landed = _mix(
        bpsSpring((part - _M.swap) * _M.shuffle),
        1,
        bpsSmooth(bpsSegment(part, .88, 1)),
      );
      pose
        ..top = _mix(from.top - _M.lift, 0, landed)
        ..scale = _mix(1.03, 1, landed)
        ..z = 4;
    }
    pose
      ..tilt = -_M.tilt * math.sin(math.pi * bpsSegment(part, .08, .85))
      ..shade = from.shade * (1 - rise)
      ..flight = _easeOut(bpsSegment(part, .6, 1));
  } else {
    // The passes further back move up one place.
    final depth = place.ceil();
    final from = _slot(depth), to = _slot(depth - 1);
    final step = bpsEaseInOut(bpsSegment(depth - place, .3, .8));
    pose
      ..top = _mix(from.top, to.top, step)
      ..scale = _mix(from.scale, to.scale, step)
      ..shade = _mix(from.shade, to.shade, step)
      ..alpha = _mix(from.alpha, to.alpha, step)
      ..z = depth == 2 ? 1 : 0;
  }
  pose.alpha *= fade;
}
