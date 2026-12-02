import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show HapticFeedback;

// The moods, the closed-form autoplay and the label strikes (NeonContourMoodTheme / Motion.swift), and the
// live driver with its interruptible springs (NeonContourMoodDriver.swift). Ported value for value.

class NeonContourMoodMood {
  const NeonContourMoodMood(this.word, this.tag, this.shape, this.ramp);
  final String word, tag;

  /// w, h, corner, notchY, notchWidth, notchX, notchXWidth, warmth.
  final List<double> shape;
  final List<int> ramp;
}

abstract final class NeonContourMoodTheme {
  static const moods = [
    NeonContourMoodMood(
      'PANIC',
      'CAPITULATION',
      [132, 116, 45, 76, 39, 0, 39, 0],
      [0xFFE7DE, 0xFF3344, 0xB0125E, 0x51208D],
    ),
    NeonContourMoodMood(
      'FEAR',
      'TENSION',
      [132.134746, 107.983216, 61.268647, 49.46817, 50.063416, 0, 50.063416, 1],
      [0xFF2738, 0xFF2B24, 0xF81872, 0x0D0ACC],
    ),
    NeonContourMoodMood(
      'DOUBT',
      'CAUTION',
      [132, 90, 80, 30, 50, 0, 50, 0],
      [0xFF3484, 0xE33DA9, 0x9F29CB, 0x4822AB],
    ),
    NeonContourMoodMood(
      'CALM',
      'BALANCE',
      [106, 106, 106, 0, 50, 0, 50, 0],
      [0xC4A8FF, 0x9A7BFF, 0x6945DF, 0x3524B0],
    ),
    NeonContourMoodMood(
      'HOPE',
      'APPETITE',
      [89, 127, 89, 0, 50, 0, 50, 0],
      [0x8AD8FF, 0x48CFEA, 0x2485D7, 0x252B91],
    ),
    NeonContourMoodMood(
      'GREED',
      'MOMENTUM',
      [104, 118, 89, -18, 70, 0, 70, 0],
      [0x9AFFD0, 0x3DDBA4, 0x199E9E, 0x214B9F],
    ),
    NeonContourMoodMood(
      'MANIA',
      'EUPHORIA',
      [119, 119, 48, 52, 39, 24, 60, 0],
      [0xEEFF92, 0xB3F94B, 0x52BF74, 0x197D88],
    ),
  ];
  static const offsets = [0.0, 8, 12.864303, 32, 49.385498, 86, 110.118761];
  static final List<double> stops = [
    for (final off in offsets)
      off < offsets[2]
          ? off / offsets[2]
          : off < offsets[4]
          ? 1 + (off - offsets[2]) / (offsets[4] - offsets[2])
          : 2 + (off - offsets[4]) / (offsets[6] - offsets[4]),
  ];

  static double channel(int hex, int c) => (hex >> (16 - 8 * c) & 255) / 255;

  /// The mood ramp at ([mood], [stop]) into [out] at [at] (three channels), sRGB or linear.
  static void ramp(
    double mood,
    double stop,
    Float64List out,
    int at, {
    bool linear = false,
  }) {
    final m = math.min(6.0, math.max(0.0, mood));
    final i = m.floor(), j = math.min(6, i + 1);
    final f = m - i, u = f * f * (3 - 2 * f);
    final k = math.min(3.0, math.max(0.0, stop));
    final a = k.floor(), b = math.min(3, a + 1), v = k - a;
    for (var c = 0; c < 3; c++) {
      final low = _mix(
        channel(moods[i].ramp[a], c),
        channel(moods[i].ramp[b], c),
        v,
      );
      final high = _mix(
        channel(moods[j].ramp[a], c),
        channel(moods[j].ramp[b], c),
        v,
      );
      var s = _mix(low, high, u);
      if (linear)
        s = s <= 0.04045
            ? s / 12.92
            : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
      out[at + c] = s;
    }
  }

  static double _mix(double a, double b, double t) => a + (b - a) * t;
}

class NeonContourMoodLook {
  double mood = 1, wake = 0, press = 0, breath = 0, radiate = 0, time = 0;
  final echoes = Float64List(7)..fillRange(0, 7, 1);

  void copyFrom(NeonContourMoodLook o) {
    mood = o.mood;
    wake = o.wake;
    press = o.press;
    breath = o.breath;
    radiate = o.radiate;
    time = o.time;
    echoes.setAll(0, o.echoes);
  }
}

class NeonContourMoodEvent {
  const NeonContourMoodEvent(this.time, this.from, this.to);
  final double time;
  final int from, to;
}

abstract final class NeonContourMoodMotion {
  static const double loop = 8;
  static const crossings = [
    NeonContourMoodEvent(1.134, 1, 2),
    NeonContourMoodEvent(1.619, 2, 3),
    NeonContourMoodEvent(3.2275, 3, 4),
    NeonContourMoodEvent(3.394, 4, 5),
    NeonContourMoodEvent(3.5895, 5, 6),
    NeonContourMoodEvent(5.291, 6, 5),
    NeonContourMoodEvent(5.5885, 5, 4),
    NeonContourMoodEvent(5.8285, 4, 3),
    NeonContourMoodEvent(6.074, 3, 2),
    NeonContourMoodEvent(6.4125, 2, 1),
  ];

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.min(hi, math.max(lo, x));
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double smooth(double t) {
    final x = clamp(t);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static double wrap(double t) => ((t % loop) + loop) % loop;

  static double spring(
    double t, {
    required double stiffness,
    required double damping,
  }) {
    if (t <= 0) return 0;
    final w = math.sqrt(stiffness), z = damping / (2 * w);
    if (z >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(math.max(1e-9, 1 - z * z));
    return 1 -
        math.exp(-z * w * t) *
            (math.cos(wd * t) + z * w / wd * math.sin(wd * t));
  }

  static double moodAt(double time) {
    final t = wrap(time);
    if (t < 0.6 || t >= 6.9) return 1;
    if (t < 1.85) return mix(1, 2.7, smooth((t - 0.6) / 1.25));
    if (t < 2.85) return 2.7;
    if (t < 3.85) return mix(2.7, 6, smooth(t - 2.85));
    if (t < 4.7) return 6;
    return mix(6, 1, smooth((t - 4.7) / 2.2));
  }

  static double holdProfile(double from, double target, double age) {
    if (age <= 0) return from;
    if (target > from) return mix(from, target, smooth(age / 0.18));
    return clamp(
      mix(from, target, spring(age, stiffness: 157.9, damping: 22.1)),
    );
  }

  static double holdAt(double t) {
    if (t < 1.72) return 0;
    if (t < 2.92) return smooth((t - 1.72) / 0.18);
    return holdProfile(1, 0, t - 2.92);
  }

  static void timeline(double time, NeonContourMoodLook out) {
    final t = wrap(time), core = moodAt(t);
    final lo = math.max(0.0, core - 1.6), hi = math.min(6.0, core + 1.6);
    for (var k = 0; k < 7; k++) {
      final echo = clamp(moodAt(math.max(0, t - k * 0.096)), lo, hi);
      final nested = clamp(core - k * 0.22, 0, 6);
      out.echoes[k] = mix(echo, nested, holdAt(t - k * 0.04));
    }
    final speed = (core - moodAt(math.max(0, t - 1 / 120.0))).abs() * 120;
    final active = smooth((t - 0.6) / 0.12) * (1 - smooth((t - 6.7) / 0.2));
    out
      ..mood = out.echoes[0]
      ..wake = clamp(speed / 10)
      ..press = active
      ..breath = math.sin(4 * math.pi * t / loop) * 1.5 * active
      ..radiate = smooth((t - 3.85) / 0.2) * (1 - smooth((t - 4.5) / 0.2))
      ..time = t;
  }

  /// How many scripted crossings have happened by loop time [t].
  static int crossedBy(double t) {
    var n = 0;
    while (n < crossings.length && crossings[n].time <= t) {
      n++;
    }
    return n;
  }

  static int settle(int index, double mood) {
    var i = index;
    while (mood > i + 0.62 && i < 6) {
      i++;
    }
    while (mood < i - 0.62 && i > 0) {
      i--;
    }
    return i;
  }

  static double rubber(double v) {
    if (v < 0) return -0.35 * -v / (1 - v);
    if (v > 6) return 6 + 0.35 * (v - 6) / (1 + v - 6);
    return v;
  }

  static double projected(double value, double velocity) {
    final nearest = clamp(value, 0, 6).roundToDouble();
    return clamp(
      value + velocity * 0.12,
      math.max(0, nearest - 2),
      math.min(6, nearest + 2),
    ).roundToDouble();
  }

  static double strike(double u) {
    if (u <= 0) return 0;
    if (u < 0.03) return smooth(u / 0.03);
    final d = (u - 0.05) / 0.024;
    if (d <= 0 || d >= 1) return 1;
    final edge = d < 0.25
        ? d / 0.25
        : d > 0.75
        ? (1 - d) / 0.25
        : 1.0;
    return 1 - 0.55 * edge;
  }

  static double incoming(double d, int j) {
    final tube = 0.22 * smooth((d - 0.08) / 0.2);
    return tube + (1 - tube) * strike(d - 0.2 - j * 0.026);
  }

  /// The 70-number label state (LAB in the RN source) of a word at rest.
  static void settled(
    int idx,
    List<double> widths,
    List<int> lengths,
    Float64List lab,
  ) {
    lab.fillRange(0, 70, 0);
    lab[0] = idx.toDouble();
    lab[1] = idx.toDouble();
    lab[2] = 99;
    lab[3] = widths[idx];
    lab[4] = 1;
    lab[8] = 1;
    lab[9] = 1;
    for (var j = 0; j < 10; j++) {
      final o = 10 + 3 * j;
      lab[o] = j < lengths[idx] ? 1 : 0;
      lab[o + 1] = j < lengths[idx] ? 0.35 : 0;
      lab[o + 2] = 6;
      lab[42 + 3 * j] = 6;
    }
  }

  static final _snap = Float64List(10);

  /// The label state at [now] after the first [count] of [events]; writes [lab].
  static void label(
    List<NeonContourMoodEvent> events,
    int count,
    double now,
    int idle,
    List<double> widths,
    List<int> lengths,
    Float64List lab,
  ) {
    if (count == 0) return settled(idle, widths, lengths, lab);
    final first = events[0];
    var width = widths[first.from], tagSnap = 1.0;
    for (var j = 0; j < 10; j++) {
      _snap[j] = j < lengths[first.from] ? 1 : 0;
    }
    for (var e = 0; e < count; e++) {
      final event = events[e], last = e == count - 1;
      final d = (last ? now : events[e + 1].time) - event.time;
      final widthK = spring(d - 0.08, stiffness: 260, damping: 20);
      final tagIn = smooth((d - 0.15) / 0.16);
      if (!last) {
        width = mix(width, widths[event.to], widthK);
        tagSnap = tagIn;
        for (var j = 0; j < 10; j++) {
          _snap[j] = j < lengths[event.to] ? incoming(d, j) : 0;
        }
        continue;
      }
      if (d > 1.2) return settled(event.to, widths, lengths, lab);
      lab.fillRange(0, 70, 0);
      lab[0] = event.from.toDouble();
      lab[1] = event.to.toDouble();
      lab[2] = d;
      lab[3] = mix(width, widths[event.to], widthK);
      final tagOut = smooth((d - 0.02) / 0.09);
      lab[4] = tagIn;
      lab[5] = 2 * (1 - tagIn);
      lab[6] = tagSnap * (1 - tagOut);
      lab[7] = -2 * tagOut;
      final arrive = smooth((d - 0.08) / 0.2), leave = smooth(d / 0.17);
      lab[8] = mix(1.05, 1, arrive);
      lab[9] = mix(1, 0.94, leave);
      for (var j = 0; j < 10; j++) {
        final u = d - 0.2 - j * 0.026,
            grow = smooth(u / 0.16),
            a = 10 + 3 * j,
            b = 40 + 3 * j;
        lab[a] = j < lengths[event.to] ? incoming(d, j) : 0;
        lab[a + 1] = 0.35 * (j < lengths[event.to] ? strike(u) : 0) * grow;
        lab[a + 2] = mix(2.4, 6, grow);
        final was = j < lengths[event.from] ? _snap[j] : 0.0;
        lab[b] = was * (1 - leave) * (1 - leave);
        lab[b + 1] = 0.35 * was * (1 - leave) * (1 + leave);
        lab[b + 2] = mix(6, 14, leave);
      }
      return;
    }
    settled(idle, widths, lengths, lab);
  }

  static double letter(Float64List lab, int word, int j, int field) {
    if (lab[1].toInt() == word) return lab[10 + 3 * (j < 9 ? j : 9) + field];
    if (lab[0].toInt() == word) return lab[40 + 3 * (j < 9 ? j : 9) + field];
    return field == 2 ? 6 : 0;
  }

  static double tag(Float64List lab, int word, int field) {
    if (lab[1].toInt() == word) {
      return field == 0
          ? lab[4]
          : field == 1
          ? lab[5]
          : 1 - 0.06 * (1 - lab[4]);
    }
    if (lab[0].toInt() == word) {
      return field == 0
          ? lab[6]
          : field == 1
          ? lab[7]
          : 1 - 0.06 * (1 - lab[6]);
    }
    return field == 2 ? 1 : 0;
  }

  static double word(Float64List lab, int word) {
    if (lab[1].toInt() == word) return lab[8];
    if (lab[0].toInt() == word) return lab[9];
    return 1;
  }
}

typedef _M = NeonContourMoodMotion;

/// Reanimated's physical spring as the source samples it: stepped from the last sample, at most 64 ms a step,
/// done when its energy falls under 6e-9 of the start.
class NeonContourMoodSpring {
  NeonContourMoodSpring([double value = 0]) : from = value, target = value;
  double from,
      target,
      velocity = 0,
      start = 0,
      stiffness = 220,
      damping = 18,
      initialEnergy = 0;
  double sampledVelocity = 0;

  double sample(double now) {
    final t = math.min(0.064, math.max(0.0, now - start)),
        a = from - target,
        z = damping / 2;
    start = now;
    final w = math.sqrt(math.max(1e-9, stiffness - z * z));
    final b = (velocity + z * a) / w, decay = math.exp(-z * t);
    final c = math.cos(w * t), s = math.sin(w * t);
    final displacement = decay * (a * c + b * s);
    final v = decay * ((b * w - z * a) * c - (a * w + z * b) * s);
    final energy = 0.5 * stiffness * displacement * displacement + 0.5 * v * v;
    if (initialEnergy == 0 || energy / initialEnergy <= 6e-9) {
      from = target;
      velocity = 0;
      sampledVelocity = 0;
      return target;
    }
    from = target + displacement;
    velocity = v;
    sampledVelocity = v;
    return from;
  }

  void move(
    double value,
    double now, {
    required double stiffness,
    required double damping,
    double? velocity,
  }) {
    final current = sample(now);
    from = current;
    target = value;
    this.velocity = sampledVelocity + (velocity ?? 0);
    if ((target > from && this.velocity < 0) ||
        (target < from && this.velocity > 0))
      this.velocity = 0;
    final v0 = velocity ?? 0;
    initialEnergy =
        0.5 * stiffness * (from - target) * (from - target) + 0.5 * v0 * v0;
    start = now;
    this.stiffness = stiffness;
    this.damping = damping;
  }

  void set(double value, double now) {
    from = value;
    target = value;
    velocity = 0;
    start = now;
    initialEnergy = 0;
  }

  bool get settled => initialEnergy == 0 || from == target && velocity == 0;
}

class NeonContourMoodFrame {
  final look = NeonContourMoodLook();
  final lab = Float64List(70);
  double leanX = 0,
      leanY = 0,
      squeeze = 0,
      pulse = -1,
      press = 0,
      buttonPress = 0,
      closePress = 0,
      edge = 0;
  double fade = 1;
}

/// The live engine: gesture filters, hysteresis and springs; plays the closed-form film while nothing touches it.
class NeonContourMoodDriver {
  bool fingerDown = false;
  int index = 1;
  final _look = NeonContourMoodLook();
  List<NeonContourMoodEvent> _events = [];
  final _history = Float64List(7)..fillRange(0, 7, 1);
  final _lab = Float64List(70);
  double? _previous, _epoch;
  bool _playing = false,
      _haveHistory = false,
      _returning = false,
      _heldPrevious = false,
      _heroPanning = false;
  double _lastLoopTime = 0, _touched = -1e6, _direction = 0, _speed = 0;
  double _holdFrom = 0, _holdTarget = 0, _holdAt = 0;
  final _mood = NeonContourMoodSpring(1);
  final _press = NeonContourMoodSpring(),
      _leanX = NeonContourMoodSpring(),
      _leanY = NeonContourMoodSpring();
  final _squeeze = NeonContourMoodSpring(),
      _button = NeonContourMoodSpring(),
      _close = NeonContourMoodSpring();
  double _pulseAt = -1,
      _fadeAt = -1e6,
      _grab = 1,
      _gestureStart = 0,
      _endTarget = -1,
      _lastCue = -1e6;
  bool _initialized = false;

  /// True after the first touch: the film no longer drives the block until it returns to rest.
  bool get playing => _playing;
  bool get returning => _returning;
  double get touched => _touched;
  double get fadeAt => _fadeAt;

  void reset() {
    _epoch = null;
    _previous = null;
    _playing = false;
    _initialized = false;
    fingerDown = false;
    _returning = false;
    _touched = -1e6;
    index = 1;
    _look.copyFrom(NeonContourMoodLook());
    _events = [];
    _haveHistory = false;
    _history.fillRange(0, 7, 1);
    _mood.set(1, 0);
    for (final s in [_press, _leanX, _leanY, _squeeze, _button, _close]) {
      s.set(0, 0);
    }
    _pulseAt = -1;
    _fadeAt = -1e6;
    _endTarget = -1;
  }

  /// Writes the frame at [now] into [f]. [pin] freezes the film at a loop time (`previewTime`).
  void frame(
    double now,
    NeonContourMoodFrame f, {
    required bool auto,
    required bool reduced,
    double? pin,
    required List<double> widths,
    required List<int> lengths,
    required double scale,
  }) {
    final dt = math.min(
      math.max(0.001, now - (_previous ?? (now - 1 / 60.0))),
      0.05,
    );
    _previous = now;
    if (!_initialized) {
      _M.settled(1, widths, lengths, _lab);
      _initialized = true;
      _playing = auto && !reduced;
    }
    if (pin != null || (!reduced && _playing)) {
      _epoch ??= now;
      final tt = pin ?? (now - _epoch!);
      _M.timeline(tt, _look);
      _M.label(
        _M.crossings,
        _M.crossedBy(_look.time),
        _look.time,
        1, // the film rests on FEAR before its first crossing (and after its last)

        widths,
        lengths,
        _lab,
      );
      index = _lab[1].toInt();
      _lastLoopTime = _look.time;
      _haveHistory = false;
      _snapshot(now, f, reduced: reduced && pin == null, edge: 0);
      f
        ..leanX = 0
        ..leanY = 0
        ..squeeze = 0
        ..pulse = -1;
      return;
    }
    if (!_haveHistory) _handoff(now);
    final raw = _mood.sample(now), m = _M.clamp(raw, 0, 6), prev = _look.mood;
    if (fingerDown && !_heldPrevious) _direction = 0;
    _heldPrevious = fingerDown;
    final inst = (m - prev).abs() / dt;
    _speed = _M.mix(_speed, inst, 1 - math.exp(-dt / 0.05));
    if (inst > 0.4 && m != prev) _direction = m > prev ? 1 : -1;
    final wasHolding = _holdTarget == 1;
    final wantHold =
        !reduced &&
        fingerDown &&
        _direction != 0 &&
        _speed < (wasHolding ? 0.6 : 0.4);
    if (wantHold != wasHolding) {
      _holdFrom = _M.holdProfile(_holdFrom, _holdTarget, now - _holdAt);
      _holdTarget = wantHold ? 1 : 0;
      _holdAt = now;
    }
    final lo = math.max(0.0, m - 1.6), hi = math.min(6.0, m + 1.6);
    for (var k = 0; k < 7; k++) {
      var h = m;
      if (k > 0 && !reduced) {
        final tau = _returning ? 0.08 : k * 0.096;
        h = _M.clamp(
          _history[k] +
              (m - _history[k]) * (1 - math.exp(-dt / math.max(0.001, tau))),
          lo,
          hi,
        );
      }
      _history[k] = h;
      if (k > 0 && !reduced) {
        final nested = _M.clamp(m - _direction * k * 0.22, 0, 6);
        h = _M.mix(
          h,
          nested,
          _M.holdProfile(_holdFrom, _holdTarget, now - _holdAt - k * 0.04),
        );
      }
      _look.echoes[k] = h;
    }
    final holdNow = _M.holdProfile(_holdFrom, _holdTarget, now - _holdAt);
    _look
      ..mood = m
      ..wake = reduced
          ? 0
          : math.max(_M.clamp(inst / 10), _look.wake * math.exp(-dt / 0.18))
      ..press = _press.sample(now)
      ..breath = reduced ? 0 : 1.2 * math.sin(now * math.pi) * holdNow
      ..radiate = 0
      ..time = 0;
    final next = _M.settle(index, m);
    if (next != index) {
      if (reduced) {
        _M.settled(next, widths, lengths, _lab);
      } else {
        while (_events.length > 1 && now - _events[1].time > 2) {
          _events.removeAt(0);
        }
        if (_events.length >= 10) _events.removeAt(0);
        _events.add(NeonContourMoodEvent(now, index, next));
      }
      index = next;
      if (!_returning) {
        _cue(
          now,
          'detent',
          weight: next == 0 || next == 6 ? 2 : (next == 3 ? 0 : 1),
        );
      }
    }
    if (!reduced)
      _M.label(_events, _events.length, now, index, widths, lengths, _lab);
    if (_endTarget >= 0 &&
        !fingerDown &&
        (m - _endTarget).abs() < 0.01 &&
        _speed < 0.05)
      _endTarget = -1;
    if (auto && !fingerDown && now - _touched >= 2 && pin == null) {
      if (!_returning) {
        _returning = true;
        if (reduced) {
          _mood.set(1, now);
          _fadeAt = now;
        } else {
          _mood.move(1, now, stiffness: 157.9, damping: 22.1);
        }
      }
      if (!reduced &&
          now - _touched >= 2.6 &&
          (m - 1).abs() < 0.002 &&
          _echoesAtRest()) {
        _mood.set(1, now);
        _epoch = null;
        _playing = true;
        _returning = false;
      }
    }
    _snapshot(
      now,
      f,
      reduced: reduced,
      edge: reduced ? 0 : (raw - m) * 45 * scale,
    );
  }

  bool _echoesAtRest() {
    for (final e in _look.echoes) {
      if ((e - 1).abs() >= 0.004) return false;
    }
    return true;
  }

  /// Whether a frame needs another one after it (springs, label strikes, the hold, a return).
  bool live(double now) =>
      fingerDown ||
      !_mood.settled ||
      !_press.settled ||
      !_leanX.settled ||
      !_leanY.settled ||
      !_squeeze.settled ||
      !_button.settled ||
      !_close.settled ||
      _events.isNotEmpty && now - _events.last.time < 1.3 ||
      now - _holdAt < 1 ||
      _pulseAt >= 0 && now - _pulseAt < 0.6 ||
      _look.wake > 0.001;

  void _snapshot(
    double now,
    NeonContourMoodFrame f, {
    required bool reduced,
    required double edge,
  }) {
    f.look.copyFrom(_look);
    f.lab.setAll(0, _lab);
    f
      ..leanX = _leanX.sample(now)
      ..leanY = _leanY.sample(now)
      ..squeeze = _squeeze.sample(now)
      ..pulse = _pulseAt >= 0 && now - _pulseAt < 0.5 ? now - _pulseAt : -1
      ..press = _press.sample(now)
      ..buttonPress = _button.sample(now)
      ..closePress = _close.sample(now)
      ..edge = edge
      ..fade = 1;
    if (reduced) {
      final t = _M.clamp((now - _fadeAt) / 0.12);
      f.fade = t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
    }
  }

  void _handoff(double now) {
    _history.setAll(0, _look.echoes);
    _holdFrom = 0;
    _holdTarget = 0;
    _holdAt = now;
    _direction = 0;
    _speed = 0;
    _haveHistory = true;
    if (_playing) {
      final n = _M.crossedBy(_lastLoopTime);
      _events = [
        for (var i = math.max(0, n - 4); i < n; i++)
          NeonContourMoodEvent(
            now - (_lastLoopTime - _M.crossings[i].time),
            _M.crossings[i].from,
            _M.crossings[i].to,
          ),
      ];
    }
  }

  void _takeOver(double now) {
    if (!_haveHistory) _handoff(now);
    _mood.set(_look.mood, now);
    _playing = false;
    _touched = now;
    _returning = false;
  }

  void begin(double now, {required bool reduced, required bool hero}) {
    if (fingerDown) return;
    _takeOver(now);
    _grab = _look.mood;
    fingerDown = true;
    _endTarget = -1;
    _gestureStart = now;
    _heroPanning = false;
    _press.move(reduced ? 0 : 1, now, stiffness: 322.3, damping: 30.5);
    _cue(now, 'onset');
  }

  /// [dx], [dy]: the finger's travel since it went down; [x], [y]: where it is.
  void move(
    double dx,
    double dy,
    double x,
    double y, {
    required NeonContourMoodGeometry l,
    required bool hero,
    required bool reduced,
    required double now,
  }) {
    if (hero && !_heroPanning) {
      if (math.sqrt(dx * dx + dy * dy) < 6) return;
      _heroPanning = true;
    }
    if (reduced) return;
    final perStop = (hero ? 56 : 45) * l.scale;
    _mood.set(_M.rubber(_grab + dx / perStop), now);
    if (hero) {
      _squeeze.set(3.12 * _tanh(dy / 6 / 3.12), now);
      final ddx = (x - l.width / 2) / l.scale, ddy = (y - l.heroY) / l.scale;
      final r = math.sqrt(ddx * ddx + ddy * ddy),
          k = r > 0.000001 ? 10 * _tanh(r / 64) / r : 0.0;
      _leanX.set(ddx * k, now);
      _leanY.set(ddy * k, now);
    }
  }

  void end(
    double dx,
    double x,
    double velocityX, {
    required NeonContourMoodGeometry l,
    required bool hero,
    required bool reduced,
    required double now,
  }) {
    final moved = dx.abs() > 5 * l.scale;
    if (hero && !_heroPanning) {
      if (!reduced && now - _gestureStart <= 0.5) {
        _pulseAt = now;
        _cue(now, 'pulse');
      }
    } else {
      final v = velocityX / ((hero ? 56 : 45) * l.scale);
      final target = moved && !reduced
          ? _M.projected(_mood.sample(now), v)
          : hero
          ? _M.clamp(_mood.sample(now), 0, 6).roundToDouble()
          : _M
                .clamp((x - l.firstX) / (l.lastX - l.firstX) * 6, 0, 6)
                .roundToDouble();
      _endTarget = target;
      if (reduced) {
        _mood.set(target, now);
        _fadeAt = now;
      } else {
        _mood.move(
          target,
          now,
          stiffness: 220,
          damping: 18,
          velocity: moved ? v : 0,
        );
        if (hero && _squeeze.sample(now).abs() > 3.12 * 0.3) _pulseAt = now;
      }
      _cue(now, target == 0 || target == 6 ? 'limit' : 'release');
    }
    finalize(now);
  }

  void finalize(double now) {
    fingerDown = false;
    _touched = now;
    _press.move(0, now, stiffness: 322.3, damping: 30.5);
    _leanX.move(0, now, stiffness: 200, damping: 14);
    _leanY.move(0, now, stiffness: 200, damping: 14);
    _squeeze.move(0, now, stiffness: 200, damping: 14);
  }

  void select(double target, double now, {required bool reduced}) {
    _takeOver(now);
    _endTarget = _M.clamp(target, 0, 6);
    if (reduced) {
      _mood.set(_endTarget, now);
      _fadeAt = now;
    } else {
      _mood.move(_endTarget, now, stiffness: 220, damping: 18, velocity: 0);
    }
  }

  void buttonDown(bool isClose, double now, {required bool reduced}) {
    (isClose ? _close : _button).set(reduced ? 0 : 1, now);
  }

  /// Returns the word chosen by a successful Next, else null.
  String? buttonUp(
    bool isClose, {
    required bool success,
    required double now,
    required bool reduced,
  }) {
    String? chosen;
    if (success) {
      _cue(now, isClose ? 'release' : 'next');
      select(
        isClose ? 1 : _M.clamp(_look.mood, 0, 6).roundToDouble(),
        now,
        reduced: reduced,
      );
      if (!isClose) {
        chosen = NeonContourMoodTheme
            .moods[_M.clamp(_look.mood, 0, 6).round()]
            .word
            .toLowerCase();
      }
    }
    (isClose ? _close : _button).move(0, now, stiffness: 322.3, damping: 30.5);
    return chosen;
  }

  /// The source's haptic cues (its strike sound is not ported: no audio here).
  void _cue(double now, String cue, {int weight = 1}) {
    if (now - _lastCue < 0.035) return;
    _lastCue = now;
    if (cue == 'limit' || (cue == 'detent' && weight == 2)) {
      HapticFeedback.mediumImpact();
    } else if (cue == 'pulse' || (cue == 'detent' && weight == 0)) {
      HapticFeedback.selectionClick();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  static double _tanh(double x) {
    if (x > 20) return 1;
    if (x < -20) return -1;
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}

/// What the driver needs from the layout.
abstract interface class NeonContourMoodGeometry {
  double get scale;
  double get width;
  double get heroY;
  double get firstX;
  double get lastX;
}
