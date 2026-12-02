import 'dart:math' as math;

/// Tiny World Picker: the 9 s script (four worlds, 2.25 s each: a 1.35 s hold, a 0.75 s morph and
/// a wobble as the new world lands) and the touch clock (a port of TinyWorldPickerMotion.swift and
/// TinyWorldPickerClock.swift).
abstract final class TinyWorldPickerMotion {
  static const double loop = 9;
  static const double segment = 2.25;
  static const double hold = 1.35;
  static const double morph = .75;
  static const double idleSpin = .25;
  static const double spin = (4 * math.pi - idleSpin * loop) / 4;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double smoother(double x) {
    final c = clamp(x);
    return c * c * c * (c * (c * 6 - 15) + 10);
  }

  static double smooth(double a, double b, double x) {
    final c = clamp((x - a) / (b - a));
    return c * c * (3 - 2 * c);
  }

  /// The scripted frame at [time] (taken `% loop`), written into [f].
  static TinyWorldPickerFrame at(double time, [TinyWorldPickerFrame? into]) {
    final f = into ?? TinyWorldPickerFrame();
    final t = time % loop;
    final k = (t / segment).floor();
    final u = t - k * segment;
    final mm = clamp((u - hold) / morph);
    final m = smoother(mm);
    const done = hold + morph;
    final tau = u >= done ? u - done : u + segment - done;
    final wobble = tau < 0
        ? 0.0
        : -.07 * math.exp(-7 * tau) * math.sin(17 * tau);
    f
      ..cur = k % 4
      ..nxt = (k + 1) % 4
      ..m = m
      ..yaw = -(idleSpin * t + spin * (k + m))
      ..sq = (mm > 0 && mm < 1 ? .12 * math.sin(math.pi * mm) : 0) + wobble
      ..glow = 0
      ..t = t
      ..tm = t;
    return f;
  }

  /// How much of world [i] shows (its glyph, its dot).
  static double visibility(int i, TinyWorldPickerFrame f) {
    final s = smooth(.35, .65, f.m);
    return (i == f.cur ? (f.nxt == f.cur ? 1 : 1 - s) : 0) +
        (i == f.nxt && f.nxt != f.cur ? s : 0);
  }

  /// How much of world [i]'s labels show: the old ones leave before the new ones arrive.
  static double labelVisibility(int i, TinyWorldPickerFrame f) {
    if (f.nxt == f.cur) return i == f.cur ? 1 : 0;
    if (i == f.cur) return 1 - smooth(.14, .46, f.m);
    if (i == f.nxt) return smooth(.48, .82, f.m);
    return 0;
  }
}

class TinyWorldPickerFrame {
  int cur = 0, nxt = 0;
  double m = 0, yaw = 0, sq = 0, glow = 0, t = 0, tm = 0;
}

class TinyWorldPickerWorld {
  const TinyWorldPickerWorld(
    this.name,
    this.status,
    this.cta,
    this.halo,
    this.glyph,
    this.stats,
  );

  final String name, status, cta;
  final int halo, glyph;
  final List<String> stats;
  bool get done => status == 'COMPLETED';

  static const all = [
    TinyWorldPickerWorld(
      'Cloud Nest',
      'COMPLETED',
      'Replay world',
      0x2FB9D3,
      984464,
      ['2:41', '24/24', '3/3'],
    ),
    TinyWorldPickerWorld(
      'Kart Loop',
      'COMPLETED',
      'Replay world',
      0x7BD13A,
      983612,
      ['1:58', '18/18', '2/2'],
    ),
    TinyWorldPickerWorld(
      'Bun Summit',
      '3 / 5 STARS',
      'Continue',
      0xF29A3D,
      984709,
      ['4:12', '11/20', '1/3'],
    ),
    TinyWorldPickerWorld(
      'Old Arena',
      'NEW WORLD',
      'Start world',
      0xE8BE84,
      984834,
      ['--:--', '0/16', '0/4'],
    ),
  ];
}

typedef _M = TinyWorldPickerMotion;

/// The wall clock drives the script; only the touch integrator has a 50 ms clamp. Haptics are
/// reported through [onHaptic] (0 selection, 1 light, 2 medium).
class TinyWorldPickerClock {
  TinyWorldPickerClock({this.onHaptic});

  void Function(int kind)? onHaptic;
  final frame = TinyWorldPickerFrame();
  final _script = TinyWorldPickerFrame();
  int pressed = -1;
  double now = 0;
  double _mV = 0, _target = -1, _yawV = 0, _sqV = 0;
  bool drag = false;
  double _edge = 0, _p0 = 0, _yaw0 = 0;
  double _lastTouch = -100, _loopT = 0, _yawOff = 0;
  bool _scripted = false, _armed = false;

  /// True while a spring, a spin or the glow still moves (the clock may sleep otherwise under
  /// Reduce Motion).
  bool get settled =>
      !drag &&
      _target < 0 &&
      frame.m == 0 &&
      _mV.abs() < 1e-4 &&
      _yawV.abs() < 1e-3 &&
      _sqV.abs() < 1e-4 &&
      frame.sq.abs() < 1e-4 &&
      frame.glow < 1e-3;

  void _buzz(int i) => onHaptic?.call(i);

  /// One frame of [rawDt] wall seconds. [ambient] false freezes the stars and the bob (Reduce Motion).
  void sample(double rawDt, bool auto, bool reduced) {
    final wall = math.min(.5, math.max(0.0, rawDt));
    final dt = math.min(wall, .05);
    now += wall;
    frame.tm = (frame.tm + wall) % _M.loop;
    final canScript =
        auto &&
        !reduced &&
        !drag &&
        now - _lastTouch > 3.5 &&
        (_scripted || (_target < 0 && frame.m == 0));
    if (canScript) {
      if (!_scripted) {
        _scripted = true;
        _loopT = frame.cur * _M.segment + .6;
        _yawOff = frame.yaw - _M.at(_loopT, _script).yaw;
      }
      _loopT = (_loopT + wall) % _M.loop;
      final s = _M.at(_loopT, _script);
      frame
        ..cur = s.m >= 1 ? s.nxt : s.cur
        ..nxt = s.m > 0 ? s.nxt : s.cur
        ..m = s.m >= 1 ? 0 : s.m
        ..yaw = s.yaw + _yawOff
        ..sq = s.sq;
      _sqV = 0;
      _mV = 0;
      _yawV = -_M.idleSpin;
    } else {
      _scripted = false;
      if (!drag) {
        if (frame.m > 0 || _target >= 0) {
          final tgt = _target >= 0 ? _target : (frame.m > .5 ? 1.0 : 0.0);
          final k = reduced ? 700.0 : 160.0;
          final c = reduced ? 53.0 : 2 * .82 * math.sqrt(k);
          _mV += (k * (tgt - frame.m) - c * _mV) * dt;
          frame.m += _mV * dt;
          if (frame.m < 0) {
            frame.m = 0;
            _mV = 0;
          }
          if (frame.m > 1.03) frame.m = 1.03;
          final dir = frame.nxt > frame.cur ? 1.0 : -1.0;
          if (!reduced) frame.yaw -= dir * _mV * dt * 1.9;
          if (tgt == 1 && (1 - frame.m).abs() < .004 && _mV.abs() < .08) {
            frame
              ..cur = frame.nxt
              ..m = 0;
            _mV = 0;
            _target = -1;
            if (!reduced) _sqV -= 2.4;
            _buzz(2);
          } else if (tgt == 0 && frame.m < .004 && _mV.abs() < .08) {
            frame
              ..m = 0
              ..nxt = frame.cur;
            _mV = 0;
            _target = -1;
          }
        }
        final idle = reduced ? 0.0 : -_M.idleSpin;
        _yawV += (idle - _yawV) * (1 - math.exp(-1.6 * dt));
        frame.yaw += _yawV * dt;
      }
      var sqT = reduced ? 0.0 : .12 * math.sin(math.pi * _M.clamp(frame.m));
      if (!reduced && drag && _edge != 0) sqT = .07 * _tanh(_edge.abs() * 3);
      _sqV += (260 * (sqT - frame.sq) - 9 * _sqV) * dt;
      frame.sq += _sqV * dt;
      frame.sq = math.min(.3, math.max(-.25, frame.sq));
      if (reduced && frame.sq.abs() < 1e-5 && _sqV.abs() < 1e-5) {
        frame.sq = 0;
        _sqV = 0;
      }
    }
    frame.glow += ((drag ? 1.0 : 0.0) - frame.glow) * (1 - math.exp(-8 * dt));
    if (!drag && frame.glow < 1e-3) frame.glow = 0;
    if (!reduced) frame.t = now;
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  void begin() => _lastTouch = now;

  void startDrag() {
    final dir = frame.m > 0 ? (frame.nxt > frame.cur ? 1.0 : -1.0) : 0.0;
    drag = true;
    _scripted = false;
    _target = -1;
    _mV = 0;
    _p0 = dir * frame.m;
    _yaw0 = frame.yaw;
    _armed = _p0.abs() > .42;
  }

  void update(double translation, double width, bool reduced) {
    var p = _p0 - translation / (width * .62);
    while (p >= 1 && frame.cur < 3) {
      frame.cur += 1;
      _p0 -= 1;
      p -= 1;
      _buzz(2);
    }
    while (p <= -1 && frame.cur > 0) {
      frame.cur -= 1;
      _p0 += 1;
      p += 1;
      _buzz(2);
    }
    _edge = 0;
    if (p > 0 && frame.cur < 3) {
      frame
        ..nxt = frame.cur + 1
        ..m = math.min(p, 1);
    } else if (p < 0 && frame.cur > 0) {
      frame
        ..nxt = frame.cur - 1
        ..m = math.min(-p, 1);
    } else {
      frame
        ..nxt = frame.cur
        ..m = 0;
      _edge = p;
    }
    frame.yaw = _yaw0 + (reduced ? 0 : translation * .0105);
    final value = frame.m > .42;
    if (value != _armed) {
      _armed = value;
      _buzz(0);
    }
    _lastTouch = now;
  }

  void end(double velocity, double width, bool reduced) {
    if (!drag) return;
    drag = false;
    _edge = 0;
    final dir = frame.nxt > frame.cur
        ? 1.0
        : (frame.nxt < frame.cur ? -1.0 : 0.0);
    if (dir != 0) {
      final along = (-velocity / (width * .62)) * dir;
      final commit =
          (frame.m > .42 && along > -.9) || (along > .9 && frame.m > .04);
      _target = commit ? 1 : 0;
      _mV = along;
    }
    _yawV = reduced ? 0 : math.max(-12, math.min(12, velocity * .0105));
    _lastTouch = now;
  }

  void tap(bool reduced) {
    _lastTouch = now;
    _scripted = false;
    if (frame.m > 0 && _target < 0) _target = frame.m > .5 ? 1 : 0;
    if (!reduced) {
      _sqV -= 2.6;
      _yawV -= 3;
    }
    _buzz(1);
  }

  void goTo(int i) {
    _lastTouch = now;
    _scripted = false;
    if (i < 0 || i > 3 || i == frame.cur || drag) return;
    if (frame.m > 0) frame.cur = frame.m > .5 ? frame.nxt : frame.cur;
    frame
      ..nxt = i
      ..m = 0;
    _mV = 0;
    _target = 1;
  }
}
