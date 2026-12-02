import 'dart:math' as math;
import 'dart:typed_data';

/// The harp's physics, ported step for step from Swift's `PluckStringHarpSim.swift`. One plain
/// object is stepped once a frame and the painter draws what it finds.
///
/// Each string is three standing waves (harmonics 1, 2, 3), each a damped oscillator. A finger
/// that crosses a string catches it and drags it sideways into a triangle; past [slip] the string
/// slips free and the triangle is handed to the harmonics, which ring and die away. Neighbours are
/// driven by each other's fundamental, so a plucked string sets the strings beside it shimmering.
abstract final class PluckStringHarpPhysics {
  static const strings = 8;
  static const modes = 3;
  static const noteNames = ['C', 'D', 'E', 'F', 'G', 'A', 'B', 'C'];
  // Semitones above the lowest string: a C major scale.
  static const semitones = <double>[0, 2, 4, 5, 7, 9, 11, 12];

  // Visible fundamental of the lowest string (Hz).
  static const baseHz = 5.2;
  // Decay rate of the fundamental (1/s); higher harmonics die faster by `harmonicDamp` per step.
  static const decay = 1.3;
  static const harmonicDamp = 0.9;
  // How hard a string's fundamental drives its neighbours (one and two strings away).
  static const sympathy = 0.022;
  static const sympathyFar = 0.4;

  // Catching: a finger crossing a string drags it up to `slip` pt sideways before it slips free.
  static const slip = 18.0;
  // A touch that lands this close to a string catches it straight away.
  static const touchCatch = 11.0;
  // Letting go of a string held less than this far still plucks it this hard.
  static const tapPull = 9.0;
  // The catch point stays this far from either end of the string (share of its length).
  static const endGuard = 0.07;

  // Glow: brightens with amplitude, then fades over `heatTau` seconds after the string quiets.
  static const heatTau = 0.55;
  static const heatGain = 1.25;

  // Note names that float up from each pluck.
  static const notePool = 12;
  static const noteLife = 1.7;
  // The finger's light trail: positions kept for `trailLife` seconds.
  static const trail = 18;
  static const trailLife = 0.26;

  // Clock: one capped step drives both the physics and the autoPlay script.
  static const dtCap = 1.0 / 30;
  static const substeps = 8;

  // autoPlay: an arpeggio up and back, a strum down, a strum up, one low note, then rest.
  static const loop = 9.5;
  // After a touch the loop waits this long, then starts over.
  static const userHold = 3.0;

  // Scripted strokes: [start (s), duration (s), from index, to index, from along, to along].
  static const script = <List<double>>[
    // Arpeggio: C, E, G, C, G, E, each a short pluck to the right.
    [0.5, 0.22, -0.4, 0.75, 0.52, 0.55],
    [0.95, 0.22, 1.6, 2.75, 0.5, 0.53],
    [1.4, 0.22, 3.6, 4.75, 0.5, 0.53],
    [1.85, 0.24, 6.6, 7.8, 0.48, 0.52],
    [2.4, 0.22, 3.6, 4.75, 0.55, 0.58],
    [2.85, 0.22, 1.6, 2.75, 0.56, 0.59],
    // A strum down across all eight, then back up.
    [3.7, 0.42, -0.6, 7.7, 0.42, 0.56],
    [4.75, 0.46, 7.7, -0.6, 0.6, 0.46],
    // One low C to ring out the loop.
    [5.9, 0.26, -0.45, 0.8, 0.62, 0.64],
  ];

  static final _omega = Float64List.fromList([
    for (final s in semitones)
      2 * math.pi * baseHz * math.pow(2, s / 12).toDouble(),
  ]);

  /// Angular frequency of a string's fundamental.
  static double omega(int string) => _omega[string];

  static double clamp(double v, double lo, double hi) =>
      v < lo ? lo : (v > hi ? hi : v);

  static double easeInOut(double t) {
    if (t < 0.5) return 2 * t * t;
    final u = -2 * t + 2;
    return 1 - u * u / 2;
  }
}

typedef _P = PluckStringHarpPhysics;

/// Where the strings are on screen. Strings are vertical: `x`, and their two ends.
class PluckStringHarpGeometry {
  PluckStringHarpGeometry(this.x, this.top, this.bottom);
  final Float64List x, top, bottom;
}

/// The harp's state: the same fields as Swift's `PluckStringHarpSim`, mutated in place per frame.
class PluckStringHarpSim {
  PluckStringHarpSim({required this.looping, required this.still});

  double time = 0, clock = 0, hold = 0;
  bool looping, still;
  // The finger (real or scripted) and where it was last frame.
  bool down = false, scripted = false, justDown = false;
  double fx = 0, fy = 0, px = 0, py = 0;
  // Harmonic displacement (pt) and speed per string: index string * modes + mode.
  final q = Float64List(_P.strings * _P.modes);
  final qv = Float64List(_P.strings * _P.modes);
  final heat = Float64List(_P.strings);
  // A caught string: side it is pulled to (+1 right, -1 left, 0 free), where, and how far.
  final held = Float64List(_P.strings);
  final heldAt = Float64List(_P.strings)..fillRange(0, _P.strings, 0.5);
  final pull = Float64List(_P.strings);
  // Floating note names.
  final noteString = Int32List(_P.notePool);
  final noteX = Float64List(_P.notePool);
  final noteY = Float64List(_P.notePool);
  final noteAge = Float64List(_P.notePool)..fillRange(0, _P.notePool, -1);
  int nextNote = 0;
  // Finger trail, a ring of positions and when they were seen.
  final trailX = Float64List(_P.trail);
  final trailY = Float64List(_P.trail);
  final trailT = Float64List(_P.trail)..fillRange(0, _P.trail, -10);
  int trailHead = 0;
  // Counts plucks made by a real finger; the widget sends a haptic when it grows.
  int userPlucks = 0;
  final _b = Float64List(_P.modes);

  /// Displacement of string `i` at `s` (0 at the top, 1 at the bottom), in pt.
  double displacement(int i, double s) {
    if (held[i] != 0) {
      final at = heldAt[i];
      return s <= at ? (pull[i] * s) / at : (pull[i] * (1 - s)) / (1 - at);
    }
    var d = 0.0;
    for (var k = 0; k < _P.modes; k++) {
      d += q[i * _P.modes + k] * math.sin((k + 1) * math.pi * s);
    }
    return still ? 0 : d;
  }

  /// How far string `i` swings at most at `s`: the outline of its vibration, in pt.
  double envelope(int i, double s) {
    if (held[i] != 0 || still) return 0;
    final w = _P.omega(i);
    var e = 0.0;
    for (var k = 0; k < _P.modes; k++) {
      final j = i * _P.modes + k;
      final wk = w * (k + 1);
      final v = qv[j] / wk;
      final a = math.sqrt(q[j] * q[j] + v * v);
      e += a * math.sin((k + 1) * math.pi * s).abs();
    }
    return e;
  }

  /// Whether anything can still change on screen (the widget's clock sleeps when not).
  bool get active {
    if (down || hold > 0 || looping) return true;
    for (var i = 0; i < _P.strings; i++) {
      if (held[i] != 0 || heat[i] > 1e-3) return true;
      if (!still && envelope(i, 0.5) > 0.02) return true;
    }
    for (var n = 0; n < _P.notePool; n++) {
      if (noteAge[n] >= 0) return true;
    }
    for (var k = 0; k < _P.trail; k++) {
      if (time - trailT[k] <= _P.trailLife) return true;
    }
    return false;
  }

  /// Hands a triangle of height `pull` peaking at `at` to the harmonics (three terms of the
  /// plucked-string series, scaled so the curve still passes through the finger).
  void _release(
    PluckStringHarpGeometry g,
    int i,
    double pull, {
    required bool sounded,
    required bool user,
  }) {
    final at = heldAt[i];
    held[i] = 0;
    this.pull[i] = 0;
    var sum = 0.0;
    for (var k = 0; k < _P.modes; k++) {
      final n = k + 1.0;
      _b[k] =
          (2 * math.sin(n * math.pi * at)) /
          (n * n * math.pi * math.pi * at * (1 - at));
      sum += _b[k] * math.sin(n * math.pi * at);
    }
    final scale = sum.abs() > 1e-4 ? pull / sum : 0.0;
    for (var k = 0; k < _P.modes; k++) {
      q[i * _P.modes + k] = _b[k] * scale;
      qv[i * _P.modes + k] = 0;
    }
    if (!sounded) return;
    heat[i] = math.max(
      heat[i],
      math.min(1, (pull.abs() / _P.slip) * _P.heatGain),
    );
    // A note name rises from where the string was plucked.
    final n = nextNote;
    nextNote = (n + 1) % _P.notePool;
    noteString[n] = i;
    noteX[n] = g.x[i];
    noteY[n] = g.top[i] + (g.bottom[i] - g.top[i]) * at;
    noteAge[n] = 0;
    if (user) userPlucks += 1;
  }

  /// Where the finger is along string `i`, as a share of its length, kept off the ends.
  double _catchAt(PluckStringHarpGeometry g, int i) {
    final length = g.bottom[i] - g.top[i];
    if (length <= 1) return 0.5;
    final at = (fy - g.top[i]) / length;
    return at.isFinite ? _P.clamp(at, _P.endGuard, 1 - _P.endGuard) : 0.5;
  }

  /// Catches string `i` at the finger, pulled to `side`.
  void _grab(PluckStringHarpGeometry g, int i, double side) {
    held[i] = side;
    heldAt[i] = _catchAt(g, i);
    pull[i] = fx - g.x[i];
    for (var k = 0; k < _P.modes; k++) {
      q[i * _P.modes + k] = 0;
      qv[i * _P.modes + k] = 0;
    }
  }

  /// Catches, drags and releases strings as the finger moves across them.
  void _touchStrings(PluckStringHarpGeometry g) {
    final user = !scripted;
    for (var i = 0; i < _P.strings; i++) {
      final x = g.x[i];
      if (held[i] != 0) {
        final side = held[i];
        if (!down) {
          // Let go: a string barely touched still sounds.
          final p = pull[i].abs() < _P.tapPull ? side * _P.tapPull : pull[i];
          _release(g, i, p, sounded: true, user: user);
          continue;
        }
        final p = fx - x;
        if (p * side < -2) {
          // The finger went back across the string: it is let go without a sound.
          _release(g, i, 0, sounded: false, user: user);
        } else if (p.abs() >= _P.slip) {
          _release(g, i, side * _P.slip, sounded: true, user: user);
        } else {
          pull[i] = p;
          heldAt[i] = _catchAt(g, i);
        }
        continue;
      }
      if (!down) continue;
      // Is the finger on this string's length?
      final within = fy > g.top[i] + 6 && fy < g.bottom[i] - 6;
      if (!within) continue;
      if (justDown) {
        if ((fx - x).abs() < _P.touchCatch) _grab(g, i, fx >= x ? 1 : -1);
        continue;
      }
      final before = px - x;
      final now = fx - x;
      if ((before < 0 && now >= 0) || (before > 0 && now <= 0)) {
        _grab(g, i, now >= before ? 1 : -1);
        // A fast finger has already passed the slip point.
        if (pull[i].abs() >= _P.slip) {
          _release(g, i, held[i] * _P.slip, sounded: true, user: user);
        }
      }
    }
    justDown = false;
  }

  /// Integrates every free string's harmonics over `dt`, with fixed substeps.
  void _ring(double dt) {
    final h = dt / _P.substeps;
    for (var step = 0; step < _P.substeps; step++) {
      for (var i = 0; i < _P.strings; i++) {
        if (held[i] != 0) continue;
        final w = _P.omega(i);
        // Sympathy: the neighbours' fundamentals pull on this one's.
        var drive = 0.0;
        for (var d = -2; d <= 2; d++) {
          final j = i + d;
          if (d == 0 || j < 0 || j >= _P.strings) continue;
          drive += q[j * _P.modes] * (d.abs() == 1 ? 1 : _P.sympathyFar);
        }
        for (var k = 0; k < _P.modes; k++) {
          final n = i * _P.modes + k;
          final wk = w * (k + 1);
          final gamma = _P.decay * (1 + _P.harmonicDamp * k);
          final target = k == 0 ? _P.sympathy * drive : 0.0;
          final accel = -wk * wk * (q[n] - target) - 2 * gamma * qv[n];
          // Semi-implicit Euler: stable for these frequencies at this step.
          qv[n] += accel * h;
          q[n] += qv[n] * h;
        }
      }
    }
  }

  /// Puts the scripted finger where the script says at `clock`, or lifts it.
  void _playScript(PluckStringHarpGeometry g) {
    for (final stroke in _P.script) {
      final t = (clock - stroke[0]) / stroke[1];
      if (t < 0 || t > 1) continue;
      final e = _P.easeInOut(t);
      final index = stroke[2] + (stroke[3] - stroke[2]) * e;
      final along = stroke[4] + (stroke[5] - stroke[4]) * e;
      // A point on the scripted finger's path: x in string spacings from the first string, y as
      // a share of the string's length.
      final spacing = (g.x[_P.strings - 1] - g.x[0]) / (_P.strings - 1);
      final k = _P.clamp(index.floorToDouble(), 0, _P.strings - 2.0).toInt();
      final f = _P.clamp(index - k, 0, 1);
      final top = g.top[k] + (g.top[k + 1] - g.top[k]) * f;
      final bottom = g.bottom[k] + (g.bottom[k + 1] - g.bottom[k]) * f;
      final x = g.x[0] + index * spacing;
      final y = top + (bottom - top) * along;
      if (!down) {
        down = true;
        justDown = true;
        scripted = true;
        px = x;
        py = y;
      }
      fx = x;
      fy = y;
      return;
    }
    if (down && scripted) down = false;
  }

  /// A real finger touched down, moved or lifted.
  void fingerDown(double x, double y) {
    down = true;
    justDown = true;
    scripted = false;
    fx = px = x;
    fy = py = y;
    hold = _P.userHold;
  }

  void fingerMove(double x, double y) {
    if (!down || scripted) return;
    fx = x;
    fy = y;
    hold = _P.userHold;
  }

  void fingerUp() {
    if (scripted) return;
    down = false;
    hold = _P.userHold;
  }

  /// One frame: the script, the strings under the finger, the waves, the glows, the notes.
  void step(PluckStringHarpGeometry g, double frameDt) {
    final dt = math.min(math.max(frameDt, 0.0), _P.dtCap);
    if (dt <= 0) return;
    time += dt;

    if (hold > 0) {
      // A real touch pauses the loop; it starts over once the hand has been away a while.
      if (!down) hold -= dt;
      if (hold <= 0) clock = 0;
    } else if (looping) {
      clock += dt;
      if (clock >= _P.loop) clock -= _P.loop;
      _playScript(g);
    }

    _touchStrings(g);
    _ring(dt);

    for (var i = 0; i < _P.strings; i++) {
      final level = held[i] != 0
          ? pull[i].abs() / _P.slip
          : envelope(i, 0.5) / _P.slip;
      final fade = heat[i] * math.exp(-dt / _P.heatTau);
      heat[i] = math.max(fade, math.min(1, level * _P.heatGain));
    }

    for (var n = 0; n < _P.notePool; n++) {
      if (noteAge[n] < 0) continue;
      noteAge[n] += dt;
      if (noteAge[n] > _P.noteLife) noteAge[n] = -1;
    }

    if (down) {
      final h = (trailHead + 1) % _P.trail;
      trailHead = h;
      trailX[h] = fx;
      trailY[h] = fy;
      trailT[h] = time;
    }
    px = fx;
    py = fy;
  }
}
