import 'dart:math' as math;

import 'motion.dart';

typedef _M = GlassOrbShelfMotion;

/// The shelf's geometry (GlassOrbShelfLayout.swift).
class GlassOrbShelfLayout {
  GlassOrbShelfLayout(this.w, double top)
    : headerTop = top + 12,
      orbR = math.min(172, w * .42),
      cardW = math.min(300, w - 102) {
    orbX = w / 2;
    orbY = headerTop + 44 + 24 + orbR;
    cardLeft = (w - cardW) / 2;
    cardTop = orbY + orbR + 44;
    step = cardW + 14;
    dotsTop = cardTop + 196 + 18;
  }

  final double w, headerTop, orbR, cardW;
  late final double orbX, orbY, cardLeft, cardTop, step, dotsTop;
  static const cardH = 196.0;
  double get stripTop => orbY - orbR - 8;
  double get stripBottom => cardTop + 196 + 12;
}

/// What one frame draws.
class GlassOrbShelfLook {
  double offset = 0, lean = 0, spin = 0, pop = 0;
}

/// The pager and the orb (GlassOrbShelfDriver.swift): the loop, the takeover by a finger, the
/// spring to a page, the tap that pops and spins the orb, and the ease home 2 s after the last touch.
class GlassOrbShelfDriver {
  bool autoPlay = true, reduced = false;
  double? pin;
  double _epoch = 0;
  bool _manual = false, dragging = false;
  double _lastTouch = -100, held = 0, _startOffset = 0;
  double _moveStart = 0, _moveFrom = 0, _moveTo = 0, _moveVelocity = 0;
  double _moveDuration = .42, _moveDamping = .82;
  double _spinBase = 0, _spinStart = 0, tapTime = -100;
  bool _panActive = false, _panFailed = false;
  double _leanTime = -1, _previousOffset = 0, _filteredLean = 0;
  final look = GlassOrbShelfLook();

  void configure({
    required bool auto,
    required bool reduce,
    required double now,
    double? pinTime,
  }) {
    autoPlay = auto;
    reduced = reduce;
    pin = pinTime;
    _epoch = now;
    _leanTime = -1;
    _previousOffset = 0;
    _filteredLean = 0;
    _manual = false;
    dragging = false;
    held = _moveFrom = _moveTo = _moveStart = 0;
    tapTime = -100;
  }

  double time(double now) => now - _epoch;

  bool isAuto(double t) =>
      pin != null ||
      autoPlay && !reduced && (!_manual || (!dragging && t - _lastTouch > 3));

  double loopTime(double t) {
    final p = pin;
    if (p != null) return p % _M.loop;
    final start = _manual ? _lastTouch + 3 : 0;
    return math.max(0.0, t - start) % _M.loop;
  }

  double offset(double t) {
    if (isAuto(t)) return _M.offsetAt(loopTime(t));
    if (dragging) return held;
    if (autoPlay && !reduced && t - _lastTouch > 2) {
      final homeFrom = _spring(_lastTouch + 2);
      return homeFrom *
          (1 -
              _M.bezier(
                _M.seg(t, _lastTouch + 2, _lastTouch + 2.9),
                .77,
                0,
                .175,
                1,
              ));
    }
    return _spring(t);
  }

  double _spring(double t) {
    if (reduced) return _moveTo;
    return _M.spring(
      t - _moveStart,
      from: _moveFrom,
      to: _moveTo,
      velocity: _moveVelocity,
      duration: _moveDuration,
      damping: _moveDamping,
    );
  }

  double spin(double t) {
    if (reduced) return 0;
    if (isAuto(t)) return loopTime(t) / _M.loop * math.pi * 2;
    return _spinBase +
        (t - _spinStart) * .35 +
        (tapTime > -99
            ? math.pi *
                  .6 *
                  _M.bezier(_M.seg(t, tapTime, tapTime + .9), .23, 1, .32, 1)
            : 0);
  }

  double pop(double t) {
    if (reduced) return 0;
    final d = t - tapTime;
    if (d < .09) {
      final x = math.max(0.0, d / .09);
      return x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
    }
    return _M.spring(d - .09, from: 1, to: 0, duration: .7, damping: .3);
  }

  double _lean(double t) {
    if (reduced) return 0;
    if (isAuto(t)) {
      _filteredLean = _M.leanAt(loopTime(t));
      _previousOffset = offset(t);
      _leanTime = t;
      return _filteredLean;
    }
    if (t == _leanTime) return _filteredLean;
    final dt = math.min(
      .05,
      math.max(.001, _leanTime < 0 ? .016 : t - _leanTime),
    );
    final value = offset(t);
    final aim = (-(value - _previousOffset) / dt * .16).clamp(-.5, .5);
    _filteredLean += (aim - _filteredLean) * math.min(1, dt * 9);
    _previousOffset = value;
    _leanTime = t;
    return _filteredLean;
  }

  /// Works out the frame at [now] into [look].
  GlassOrbShelfLook frame(double now) {
    final t = time(now);
    look
      ..offset = offset(t)
      ..lean = _lean(t)
      ..spin = spin(t)
      ..pop = pop(t);
    return look;
  }

  void _takeOver(double t) {
    final currentOffset = offset(t), currentSpin = spin(t);
    _manual = true;
    _lastTouch = t;
    held = _moveFrom = _moveTo = currentOffset;
    _moveStart = t;
    _spinBase = currentSpin;
    _spinStart = t;
    tapTime = -100;
  }

  void _animate(
    double next,
    double t, {
    double velocity = 0,
    double duration = .42,
    double damping = .82,
  }) {
    _moveFrom = held;
    _moveTo = next;
    _moveStart = t;
    _moveVelocity = velocity;
    _moveDuration = duration;
    _moveDamping = damping;
  }

  /// VoiceOver's increment / decrement.
  void adjust(int direction, double now) {
    final t = time(now);
    _takeOver(t);
    _animate((held.roundToDouble() + direction).clamp(0.0, 3.0), t);
  }

  void began(double now) {
    final t = time(now);
    _takeOver(t);
    dragging = true;
    _startOffset = held;
    _panActive = false;
    _panFailed = false;
  }

  void changed(double now, double dx, double dy, GlassOrbShelfLayout l) {
    final t = time(now);
    _lastTouch = t;
    if (!_panActive && dy.abs() > 14) _panFailed = true;
    if (!_panFailed && dx.abs() > 8) _panActive = true;
    if (_panActive) held = _M.rubber(_startOffset - dx / l.step);
  }

  /// The finger lifted at [point] (block coordinates); returns true when it tapped the orb.
  bool ended(
    double now,
    double velocityX,
    double x,
    double y,
    GlassOrbShelfLayout l, {
    bool cancelled = false,
  }) {
    final t = time(now);
    dragging = false;
    _lastTouch = t;
    if (_panActive) {
      final v = -velocityX / l.step;
      _animate(
        (held + v * .18).roundToDouble().clamp(0.0, 3.0),
        t,
        velocity: v,
      );
    } else if (!cancelled && !_panFailed) {
      final dx = x - l.orbX, dy = y - l.orbY;
      if (dx * dx + dy * dy < l.orbR * l.orbR * 1.2) {
        tapTime = t;
        return true;
      } else if (y >= l.cardTop) {
        final cur = held.roundToDouble();
        if (x > l.cardLeft + l.cardW && cur < 3) {
          _animate(cur + 1, t, duration: .48, damping: .85);
        } else if (x < l.cardLeft && cur > 0) {
          _animate(cur - 1, t, duration: .48, damping: .85);
        }
      }
    }
    return false;
  }
}
