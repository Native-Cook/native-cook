import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = BeamShapeTorchMotion;

/// The haptics the driver asks for (UIKit's soft, medium and rigid impacts and the selection tick).
enum BeamShapeTorchBuzz { soft, medium, rigid, selection }

class _Track {
  _Track(
    this.from,
    this.to,
    this.start, {
    this.duration = 0,
    this.stiffness = 0,
    this.damping = 0,
    this.velocity = 0,
    this.curve = _ease,
  });
  static const _ease = [.25, .1, .25, 1.0];
  final double from, to, start, duration, stiffness, damping, velocity;

  /// Empty: the quadratic ease in-out.
  final List<double> curve;

  double sample(double now) {
    final t = math.max(now - start, 0.0);
    if (now < start) return from;
    if (stiffness == 0) {
      if (duration <= 0) return to;
      final x = _M.clamp01(t / duration);
      final k = curve.isEmpty
          ? (x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2)
          : _M.bezier(curve[0], curve[1], curve[2], curve[3], x);
      return _M.mix(from, to, k.toDouble());
    }
    final omega = math.sqrt(stiffness),
        decay = damping / 2,
        z = decay / omega,
        x0 = from - to;
    double value;
    if (z < 1) {
      final wd = math.sqrt(stiffness - decay * decay);
      value =
          math.exp(-decay * t) *
          (x0 * math.cos(wd * t) +
              (velocity + decay * x0) / wd * math.sin(wd * t));
    } else {
      value = math.exp(-omega * t) * (x0 + (velocity + omega * x0) * t);
    }
    // Reanimated's relative energy threshold; makes an at-rest track exact.
    final initial = math.max(stiffness * x0 * x0 + velocity * velocity, 1e-12);
    final v = speed(now);
    if (t > 0 && (stiffness * value * value + v * v) / initial < 6e-9)
      return to;
    return to + value;
  }

  double speed(double now) {
    if (now < start || stiffness <= 0) return 0;
    final t = now - start,
        omega = math.sqrt(stiffness),
        decay = damping / 2,
        x = from - to;
    if (decay < omega) {
      final wd = math.sqrt(stiffness - decay * decay),
          b = (velocity + decay * x) / wd;
      return math.exp(-decay * t) *
          ((b * wd - decay * x) * math.cos(wd * t) -
              (x * wd + decay * b) * math.sin(wd * t));
    }
    final b = velocity + omega * x;
    return math.exp(-omega * t) * (b - omega * (x + b * t));
  }

  bool done(double now) =>
      now >= start + (stiffness == 0 ? duration : 0) && sample(now) == to;
}

class _Grip {
  int region = 0, axis = 0;
  double x0 = 0, y0 = 0, t0 = 0, b0 = 1, w0 = 1, d0 = 0, moved = 0, rawB = 1;
  bool pinch = false, handle = false, glide = false, wasOff = false;
  double wp0 = 1;
  int tickB = 10, tickT = 8;
  double tickAt = -1, degPrev = 0, degAt = -1, degSpeed = 0;
}

/// Interruptible RN gesture tracks (BeamShapeTorchDriver.swift). Autoplay reads only the analytic loop.
class BeamShapeTorchDriver {
  static const _b = 0, _w = 1, _m = 2, _mw = 3, _press = 4, _sun = 5;
  final _tracks = <int, _Track>{};
  var _grip = _Grip();
  final _values = <double>[1, 1, 1, 1, 1, 0];
  double _hot = 1, _after = 0, _dwell = 0;
  double? _afterAt, _focusAt, _reducedChangeAt;
  double _previousB = 1, _previousW = 1, _velocityB = 0, _velocityW = 0;
  double clock = 0, loopTime = 0, touchedAt = -1e9;
  bool _resuming = false,
      playing = false,
      open = true,
      _ceilingOn = false,
      _reducedOpen = true;
  double _lastOn = 1, _fx = 0, _fy = 0;
  double accessibilityB = 1, accessibilityW = 1;
  bool accessibilityExpanded = true;
  final look = BeamShapeTorchLook();
  double sunGrab = 0, fade = 1;
  bool fingerDown = false;
  bool _started = false, _reduce = false, _auto = false;
  final buzz = <BeamShapeTorchBuzz>[];
  final _o = BeamShapeTorchOptics();

  bool get resting =>
      !fingerDown &&
      _tracks.isEmpty &&
      _reducedChangeAt == null &&
      _focusAt == null &&
      _afterAt == null &&
      _hot == _values[_b];

  void configure(bool auto, bool reduced) {
    final wasReduced = _reduce;
    if (_auto != auto) {
      playing = auto && !reduced;
      loopTime = 0;
    }
    _auto = auto;
    _reduce = reduced;
    if (wasReduced && !reduced) {
      playing = auto;
      loopTime = 0;
    }
    if (!_started) {
      _started = true;
      playing = auto && !reduced;
    }
    if (reduced) {
      playing = false;
      _after = 0;
      _afterAt = null;
      look.set(
        _val(_b),
        _val(_w),
        _val(_m),
        _val(_mw),
        _val(_press),
        _val(_b),
        0,
        0,
      );
      _hot = _val(_b);
    }
  }

  double _val(int key) => _values[key];

  double _quad(double x) {
    final t = _M.clamp01(x);
    return t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  }

  /// One frame at [now] (seconds on the block's clock); [loopDt] is the raw frame time for the loop.
  void frame(double now, double loopDt, BeamShapeTorchLayout layout) {
    final dt = loopDt.clamp(0.0, .05);
    clock += dt;
    if (playing) {
      loopTime = (loopTime + loopDt) % _M.loop;
      _M.lookAt(loopTime, look);
      return;
    }
    for (final e in _tracks.entries) {
      _values[e.key] = e.value.sample(now);
    }
    _tracks.removeWhere((_, t) => t.done(now));
    final change = _reducedChangeAt;
    if (change != null) {
      final t = now - change;
      fade = t < .1 ? 1 - _quad(t / .1) : _quad((t - .1) / .1);
      if (t >= .1) _values[_m] = _values[_mw] = _reducedOpen ? 1 : 0;
      if (t >= .2) {
        fade = 1;
        _reducedChangeAt = null;
      }
    }
    if (fingerDown && _grip.handle) {
      final s = _M.mix(.55, 1, math.min(_val(_m), _val(_mw))) * _val(_press);
      final (sb, sw) = _M.solveSun(
        (_fx - layout.cx).abs() / (layout.scale * s),
        (layout.top + (layout.lensY - layout.top) * s - _fy) /
            (layout.scale * s),
        _grip.b0,
        _grip.w0,
      );
      final x = _grip.glide ? math.min((now - _grip.t0) / .12, 1.0) : 1.0;
      final e = x >= 1
          ? 1.0
          : _M.springAt(x * .12, .35, .85) / _M.springAt(.12, .35, .85);
      _grip.rawB = _M.mix(_grip.b0, sb, e);
      _values[_b] = _M.rubber(_grip.rawB);
      _values[_w] = _M.rubber(_M.mix(_grip.w0, sw, e));
      _tick(now);
      touchedAt = now;
    }
    final b = _val(_b), w = _val(_w), bc = _M.clamp01(b), wc = _M.clamp01(w);
    _hot += (b - _hot) * (1 - math.exp(-dt / (b > _hot ? .06 : .14)));
    _velocityB = _velocityB * .6 + .4 * ((b - _previousB) / math.max(dt, .001));
    _velocityW = _velocityW * .6 + .4 * ((w - _previousW) / math.max(dt, .001));
    _previousB = b;
    _previousW = w;
    final due = _focusAt;
    if (due != null && now >= due) {
      _focusAt = null;
      if (!fingerDown && !_reduce) buzz.add(BeamShapeTorchBuzz.rigid);
    }
    if (!_reduce) {
      if (wc < .12 && bc > .5) {
        _dwell += dt;
      } else {
        if (_dwell >= 1.2 && bc > .3) _afterAt = now;
        _dwell = 0;
      }
      final start = _afterAt;
      if (start != null) {
        final t = now - start;
        _after = t < .08
            ? _quad(t / .08)
            : math.pow(1 - _M.clamp01((t - .08) / .9), 2).toDouble();
        if (t >= .98) {
          _afterAt = null;
          _after = 0;
        }
      }
      // RN reads its previous derived look here, before publishing the new one.
      _M.opticsOf(look.b, look.w, _o);
      final reach = _o.reach;
      if (!_ceilingOn && reach >= 205 && bc > .9 && wc < .1) {
        _ceilingOn = true;
        buzz.add(BeamShapeTorchBuzz.rigid);
      } else if (_ceilingOn && (reach < 190 || wc > .15)) {
        _ceilingOn = false;
      }
    }
    if ((_hot - b).abs() < 1e-4) _hot = b;
    final shimmer =
        !_reduce &&
        bc > .01 &&
        1 - wc > .02 &&
        (fingerDown || now - touchedAt < 2);
    look.set(
      b,
      w,
      _val(_m),
      _val(_mw),
      _val(_press),
      _reduce ? b : _hot,
      shimmer ? (clock % 9) / 9 : look.phase,
      _reduce ? 0 : _after,
    );
    sunGrab = _val(_sun);
    if (_auto && !_reduce && !fingerDown && now - touchedAt >= 2) {
      if (!_resuming) {
        _resuming = true;
        open = true;
        for (final key in const [_b, _w, _m, _mw, _press]) {
          _timing(key, 1, .6, const [.65, 0, .35, 1], now);
        }
      } else if ((b - 1).abs() < .002 &&
          (w - 1).abs() < .002 &&
          (_val(_m) - 1).abs() < .002 &&
          (_val(_mw) - 1).abs() < .002 &&
          (_hot - 1).abs() < .01) {
        _resuming = false;
        loopTime = 0;
        playing = true;
        _M.lookAt(0, look);
      }
    }
  }

  void _takeOver(double now) {
    _resuming = false;
    _tracks.clear();
    if (playing) {
      playing = false;
      _values
        ..[_b] = look.b
        ..[_w] = look.w
        ..[_m] = look.m
        ..[_mw] = look.mw
        ..[_press] = look.press
        ..[_sun] = sunGrab;
      _hot = look.hot;
      open = look.m > .5;
      _previousB = look.b;
      _previousW = look.w;
    }
    touchedAt = now;
  }

  void _timing(
    int key,
    double to,
    double duration,
    List<double> curve,
    double now, {
    double delay = 0,
  }) {
    _values[key] = _tracks[key]?.sample(now) ?? _val(key);
    _tracks[key] = _Track(
      _val(key),
      to,
      now + delay,
      duration: duration,
      curve: curve,
    );
  }

  void _spring(
    int key,
    double to,
    double stiffness,
    double damping,
    double now, {
    double velocity = 0,
    double delay = 0,
  }) {
    final previous = _tracks[key];
    var inherited = 0.0;
    if (previous != null && previous.stiffness > 0) {
      inherited = previous.sample(now) == previous.to ? 0 : previous.speed(now);
    }
    _values[key] = previous?.sample(now) ?? _val(key);
    _tracks[key] = _Track(
      _val(key),
      to,
      now + delay,
      stiffness: stiffness,
      damping: damping,
      velocity: velocity + inherited,
    );
  }

  void _response(
    int key,
    double to,
    double r,
    double z,
    double now, {
    double delay = 0,
  }) {
    final k = math.pow(2 * math.pi / r, 2).toDouble();
    _spring(key, to, k, 2 * z * math.sqrt(k), now, delay: delay);
  }

  void begin(Offset point, double now, BeamShapeTorchLayout l) {
    final rect = l.rect(look);
    _focusAt = null;
    fingerDown = true;
    touchedAt = now;
    final inCap = rect.inflate(6 * l.scale).contains(point);
    final inIsland = l.island.inflate(14).contains(point);
    final region = look.m > .9 && inCap
        ? 1
        : (look.m <= .9 && inIsland ? 2 : 3);
    _grip = _Grip()
      ..region = region
      ..x0 = point.dx
      ..y0 = point.dy
      ..t0 = now;
    if (region != 1) return;
    _takeOver(now);
    final b = _val(_b), w = _val(_w);
    _M.opticsOf(b, w, _o);
    final deg = _o.theta * 180 / math.pi;
    _grip
      ..b0 = b
      ..w0 = w
      ..rawB = b
      ..d0 = (point.dx - l.cx).abs()
      ..tickB = (_M.clamp01(b) * 10 + 1e-4).floor()
      ..tickT = (deg / 5).floor()
      ..wasOff = b < .01
      ..degPrev = deg;
    final s = l.innerScale(look),
        so = _M.sunOffset(_M.clamp01(b), _M.clamp01(w));
    final sx = l.cx + so.dx * l.scale * s,
        sy = l.top + (l.lensY - l.top) * s - so.dy * l.scale * s;
    final away = (point - Offset(sx, sy)).distance;
    if (away <= 22 * l.scale) {
      _grip
        ..handle = true
        ..glide = away > 12 * l.scale;
      _fx = point.dx;
      _fy = point.dy;
      if (!_reduce) _spring(_sun, 1, 322.3, 30.5, now);
    }
    if (!_reduce) _spring(_press, 1.012, 322.3, 30.5, now);
    buzz.add(BeamShapeTorchBuzz.soft);
  }

  void move(
    Offset point,
    Offset translation,
    double now,
    BeamShapeTorchLayout l,
  ) {
    final dist = translation.distance;
    _grip.moved = math.max(_grip.moved, dist);
    if (_grip.region != 1) return;
    if (_grip.handle) {
      _fx = point.dx;
      _fy = point.dy;
      return;
    }
    if (_grip.axis == 0 && dist > 10 * l.scale)
      _grip.axis = translation.dx.abs() > translation.dy.abs() ? 1 : 2;
    final gy = _grip.axis == 1 ? .6 : 1.0, gx = _grip.axis == 2 ? .6 : 1.0;
    _grip.rawB = _grip.b0 - translation.dy * gy / (220 * l.scale);
    _values[_b] = _M.rubber(_grip.rawB);
    _tracks.remove(_b);
    if (!_grip.pinch) {
      _values[_w] = _M.rubber(
        _grip.w0 + ((point.dx - l.cx).abs() - _grip.d0) * gx / (120 * l.scale),
      );
      _tracks.remove(_w);
    }
    touchedAt = now;
    _tick(now);
  }

  void _tick(double now) {
    final b = _val(_b);
    _M.opticsOf(b, _val(_w), _o);
    final deg = _o.theta * 180 / math.pi;
    final tb = (_M.clamp01(b) * 10 + 1e-4).floor(), tt = (deg / 5).floor();
    final inst = _grip.degAt >= 0
        ? (deg - _grip.degPrev).abs() / math.max(now - _grip.degAt, .001)
        : 0.0;
    final speed = _grip.degAt >= 0 ? _grip.degSpeed * .7 + inst * .3 : 0.0;
    if ((tb != _grip.tickB || tt != _grip.tickT) &&
        now - _grip.tickAt > (speed > 60 ? .035 : .06)) {
      _grip.tickAt = now;
      if (_grip.wasOff && b > .02) {
        _grip.wasOff = false;
        buzz.add(BeamShapeTorchBuzz.medium);
      } else {
        buzz.add(BeamShapeTorchBuzz.selection);
      }
    }
    _grip
      ..tickB = tb
      ..tickT = tt
      ..degPrev = deg
      ..degAt = now
      ..degSpeed = speed;
  }

  void end(
    Offset point,
    Offset velocity,
    double now,
    BeamShapeTorchLayout l, {
    bool cancelled = false,
  }) {
    final tap = _grip.moved < 8 * l.scale && now - _grip.t0 < .35;
    if (!cancelled) {
      if (_grip.region == 1) {
        if (!_grip.handle && tap) {
          _toggle(now);
        } else if (_grip.rawB < -.06) {
          _lastOn = math.max(_grip.b0, .35);
          _timing(_b, 0, .18, const [.23, 1, .32, 1], now);
          buzz.add(BeamShapeTorchBuzz.medium);
        } else {
          final gy = _grip.axis == 1 ? .6 : 1.0,
              gx = _grip.axis == 2 ? .6 : 1.0;
          final vb = _grip.handle
              ? _velocityB
              : -velocity.dy * gy / (220 * l.scale);
          final vw = _grip.handle
              ? _velocityW
              : (point.dx >= l.cx ? 1.0 : -1.0) *
                    velocity.dx *
                    gx /
                    (120 * l.scale);
          final bt = _M.clamp01(_M.clamp01(_val(_b)) + vb * .08);
          _timing(_b, bt, .14, const [.23, 1, .32, 1], now);
          if (_grip.handle || !_grip.pinch) {
            final wt = _M.clamp01(_M.clamp01(_val(_w)) + vw * .12);
            _settleFocus(wt, vw, now);
            if ((wt - _grip.w0).abs() > .08 && !_reduce) _focusAt = now + .26;
          }
        }
      } else if (tap && _grip.region == 2) {
        _takeOver(now);
        _setOpen(true, now);
      } else if (_grip.region == 3 &&
          _grip.moved < 10 &&
          now - _grip.t0 < .4 &&
          look.m >= .9) {
        _takeOver(now);
        _setOpen(false, now);
      }
    }
    if (_grip.handle) _spring(_sun, 0, 322.3, 30.5, now);
    if (_grip.region == 1 && !_reduce) _spring(_press, 1, 322.3, 30.5, now);
    if (_grip.region != 0) {
      accessibilityB = _M.clamp01(_val(_b));
      accessibilityW = _M.clamp01(_val(_w));
      accessibilityExpanded = open;
    }
    fingerDown = false;
    touchedAt = now;
    _grip
      ..region = 0
      ..handle = false;
  }

  void _settleFocus(double to, double velocity, double now) {
    if (_reduce) {
      _values[_w] = to;
      _tracks.remove(_w);
    } else {
      _spring(_w, to, 195, 19, now, velocity: velocity);
    }
  }

  void pinch(
    double scale,
    double now, {
    bool ended = false,
    double velocity = 0,
  }) {
    if (_grip.region != 1 || _grip.handle) return;
    if (!_grip.pinch) {
      _grip
        ..pinch = true
        ..wp0 = _val(_w);
      _tracks.remove(_w);
    }
    if (ended) {
      final v = velocity * 1.1, wt = _M.clamp01(_M.clamp01(_val(_w)) + v * .12);
      _settleFocus(wt, v, now);
      if (!_reduce) _focusAt = now + .26;
    } else {
      _values[_w] = _M.rubber(_grip.wp0 + (scale - 1) * 1.1);
    }
  }

  void _toggle(double now) {
    if (_val(_b) > .01) {
      _lastOn = math.max(_val(_b), .35);
      _timing(_b, 0, _reduce ? .2 : .22, const [.32, 0, .67, 0], now);
    } else if (_reduce) {
      _timing(_b, _lastOn, .2, const [], now);
    } else {
      _response(_b, _lastOn, .45, 1, now);
    }
    buzz.add(BeamShapeTorchBuzz.medium);
  }

  void _setOpen(bool isOpen, double now) {
    open = isOpen;
    if (_reduce) {
      _reducedOpen = isOpen;
      _reducedChangeAt = now;
    } else {
      _response(_m, isOpen ? 1 : 0, isOpen ? .75 : .8, isOpen ? .8 : .9, now);
      _response(
        _mw,
        isOpen ? 1 : 0,
        isOpen ? .75 : .8,
        isOpen ? .8 : .9,
        now,
        delay: isOpen ? 0 : .05,
      );
    }
    if (isOpen && _val(_b) < .01)
      _response(_b, _lastOn, .9, 1, now, delay: .25);
    buzz.add(BeamShapeTorchBuzz.soft);
  }

  void accessibility(String action, double now) {
    _takeOver(now);
    final b = _M.clamp01(_val(_b)), w = _M.clamp01(_val(_w));
    switch (action) {
      case 'increment':
        _timing(
          _b,
          math.min(1, (b * 10 + 1.5).floor() / 10),
          .2,
          const [],
          now,
        );
      case 'decrement':
        _timing(_b, math.max(0, (b * 10 - .5).floor() / 10), .2, const [], now);
      case 'narrow':
        _timing(_w, math.max(0, w - .25), .2, const [], now);
      case 'widen':
        _timing(_w, math.min(1, w + .25), .2, const [], now);
      case 'escape':
        _setOpen(false, now);
      default:
        if (!open) {
          _setOpen(true, now);
        } else {
          final target = b > .01 ? 0.0 : _lastOn;
          if (b > .01) _lastOn = math.max(b, .35);
          _timing(_b, target, .2, const [], now);
        }
    }
    accessibilityB = _tracks[_b]?.to ?? _val(_b);
    accessibilityW = _tracks[_w]?.to ?? _val(_w);
    accessibilityExpanded = open;
  }

  String get accessibilityValue =>
      describe(accessibilityB, accessibilityW, accessibilityExpanded);

  /// The value after one increment ([step] 1) or decrement (-1), for the adjustable's announcements.
  String stepped(int step) {
    final b = accessibilityB;
    final to = step > 0
        ? math.min(1.0, (b * 10 + 1.5).floor() / 10)
        : math.max(0.0, (b * 10 - .5).floor() / 10);
    return describe(to, accessibilityW, accessibilityExpanded);
  }

  static String describe(double b, double w, bool expanded) {
    if (!expanded) return 'Closed';
    if (b < .01) return 'Off';
    final beam = w < .15 ? 'focused' : 'width ${(w * 100).round()} percent';
    return 'Brightness ${(b * 100).round()} percent, beam $beam';
  }
}
