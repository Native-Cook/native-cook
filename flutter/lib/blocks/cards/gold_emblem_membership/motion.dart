import 'dart:math' as math;

/// The 10 s loop of Gold Emblem Membership (GoldEmblemMembershipMotion): a finger swipes the card
/// three times; each swipe melts the plate from the swiped side, pours in the next metal and
/// stamps a new medal (Gold → Platinum → Black → Gold).
abstract final class GoldEmblemMembershipMotion {
  static const loop = 10.0;
  static const cast = 1.7;
  static const times = [0.8, 3.8, 7.3];

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double timing(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;

  /// Writes the scripted pose at loop time [t] into [f].
  static void frameAt(double t, GoldEmblemMembershipFrame f) {
    f
      ..from = 0
      ..to = 0
      ..cast = 0
      ..side = 1
      ..drag = 0
      ..finger = 0
      ..fingerX = 0;
    for (var i = 0; i < 3; i++) {
      final at = times[i];
      if (t < at - .5) continue;
      f
        ..from = i
        ..to = i == 2 ? 0 : i + 1
        ..side = i == 2 ? -1 : 1
        ..cast = seg(t, at, at + cast);
      final sw = seg(t, at - .45, at + .05);
      final finger =
          easeOut(seg(t, at - .5, at - .4)) *
          (1 - easeOut(seg(t, at + .02, at + .16)));
      if (finger > 0) {
        f
          ..finger = finger
          ..fingerX = f.side * (90 - 200 * easeInOut(sw));
      }
      f.drag = -f.side * 26 * math.sin(math.pi * easeInOut(sw));
    }
    if (f.cast >= 1) {
      f
        ..from = f.to
        ..cast = 0;
    }
    f.press = f.finger;
  }
}

class GoldEmblemMembershipFrame {
  int from = 0, to = 0;
  double cast = 0, side = 1, drag = 0, finger = 0, fingerX = 0, press = 0;
  int get shown => cast >= .5 ? to : from;
  double get words => cast <= 0
      ? 1
      : cast < .3
      ? 1 - cast / .3
      : cast < .82
      ? 0
      : (cast - .82) / .18;
  double get wordsY => cast > 0 && cast < .5 ? cast / .3 * 4 : 0;
}

/// The live clock: the scripted loop, a swipe that takes over from it, and the return to the loop
/// two seconds after the last touch (GoldEmblemMembershipClock.swift / Driver.kt).
class GoldEmblemMembershipDriver {
  GoldEmblemMembershipDriver({
    required this.auto,
    required this.reduced,
    required this.buzz,
  }) : _mode = auto && !reduced ? 0 : 1;

  final bool auto, reduced;

  /// Called with true for the stamp, false for the start of a cast.
  final void Function(bool stamp) buzz;

  final frame = GoldEmblemMembershipFrame();
  double now = 0;
  double _autoStart = 0, _lastTouch = -100;
  int _mode;
  bool dragging = false, _resumeAsked = false, _stamped = false;
  double? _castAt;
  double _castStart = 0, _castDuration = GoldEmblemMembershipMotion.cast;
  double _fingerAt = -1, _fingerFrom = 0;
  double _dragAt = -1, _dragX = 0, _dragV = 0, _dragEnergy = 0;
  double _stiffness = 0, _damping = .55;

  bool get moving =>
      (auto && !reduced) ||
      dragging ||
      _castAt != null ||
      _dragAt >= 0 ||
      _fingerAt >= 0;

  void step(double dt) {
    now += dt;
    final f = frame;
    if (_fingerAt >= 0) {
      final p = GoldEmblemMembershipMotion.clamp01((now - _fingerAt) / .15);
      f.finger = _fingerFrom * (1 - GoldEmblemMembershipMotion.timing(p));
      if (p >= 1) _fingerAt = -1;
    }
    if (_dragAt >= 0) {
      final h = math.min(dt, .064), w = math.sqrt(_stiffness / 4);
      final z = _damping, wd = w * math.sqrt(1 - z * z);
      final env = math.exp(-z * w * h), x = _dragX, v = _dragV;
      final frag =
          env *
          (math.sin(wd * h) * (v + z * w * x) / wd + x * math.cos(wd * h));
      _dragV =
          -z * w * frag +
          env *
              (math.cos(wd * h) * (v + z * w * x) - wd * x * math.sin(wd * h));
      _dragX = frag;
      f.drag = frag;
      if (_dragEnergy == 0 ||
          (.5 * _stiffness * frag * frag + 2 * _dragV * _dragV) / _dragEnergy <=
              6e-9) {
        f.drag = 0;
        _dragAt = -1;
      }
    }
    final at = _castAt;
    if (at != null) {
      f.cast =
          _castStart +
          (1 - _castStart) *
              GoldEmblemMembershipMotion.clamp01((now - at) / _castDuration);
      if (f.cast > .86 && !_stamped) {
        _stamped = true;
        buzz(true);
      }
      if (f.cast >= 1) {
        f
          ..from = f.to
          ..cast = 0;
        _castAt = null;
      }
    }
    if (_mode == 0 && auto && !reduced) {
      GoldEmblemMembershipMotion.frameAt(
        (now - _autoStart) % GoldEmblemMembershipMotion.loop,
        f,
      );
      return;
    }
    if (auto && !reduced && !dragging && f.cast == 0 && now - _lastTouch >= 2) {
      if (!_resumeAsked) {
        _resumeAsked = true;
        if (f.to != 0) _castTo(0, -1);
      } else if (f.from == 0 &&
          f.to == 0 &&
          f.drag.abs() < .3 &&
          now - _lastTouch > 2.4) {
        _resumeAsked = false;
        _autoStart = now;
        _mode = 0;
      }
    }
  }

  // Reanimated 4's duration spring: mass 4, stiffness found by bisection.
  void _spring(double duration, double dampingRatio, [double velocity = 0]) {
    final x = frame.drag;
    var v = (_dragAt >= 0 ? _dragV : 0.0) + velocity;
    if (x * v > 0) v = 0;
    if (x == 0 && v == 0) {
      _dragAt = -1;
      return;
    }
    _damping = dampingRatio;
    double diff(double k) {
      final w = math.sqrt(k / 4) * dampingRatio, t = duration * 1.5;
      final xt = (x + (v + x * w) * t) * math.exp(-w * t);
      final vt = xt * -w + (v + x * w) * math.exp(-w * t);
      return (k * xt * xt + 4 * vt * vt) / (k * x * x + 4 * v * v) - 6e-9;
    }

    var lo = 2.220446049250313e-16, hi = 8000.0, k = 4000.0;
    final direction = diff(hi) >= diff(lo) ? 1 : -1;
    for (var i = 0; i < 100; i++) {
      if (diff(k).abs() <= 6e-12) break;
      if (diff(k) * direction < 0) {
        lo = k;
      } else {
        hi = k;
      }
      k = (lo + hi) / 2;
    }
    _stiffness = k;
    _dragX = x;
    _dragV = v;
    _dragEnergy = .5 * k * x * x + 2 * velocity * velocity;
    _dragAt = now;
  }

  void _takeOver() {
    _lastTouch = now;
    _resumeAsked = false;
    if (_mode != 0) return;
    _mode = 1;
    _fingerAt = now;
    _fingerFrom = frame.finger;
    frame.press = 0;
    _spring(.4, .7);
    if (frame.cast > 0) {
      _castStart = frame.cast;
      _castAt = now;
      _castDuration = (1 - frame.cast) * GoldEmblemMembershipMotion.cast;
    }
  }

  void _castTo(int next, double side) {
    final f = frame;
    if (next == f.to && f.cast == 0 && f.from == next) return;
    f.from = f.cast > 0 && f.cast < .5 ? f.from : f.to;
    f
      ..to = next
      ..side = side
      ..cast = 0;
    _stamped = false;
    _castAt = now;
    _castStart = 0;
    _castDuration = reduced ? .4 : GoldEmblemMembershipMotion.cast;
    buzz(false);
  }

  void begin() => _takeOver();
  void start() => dragging = true;
  void drag(double dx) {
    _lastTouch = now;
    _dragAt = -1;
    frame.drag = 34 * _tanh(dx / 110);
  }

  void release(double dx, double vx, {bool cancelled = false}) {
    final cur = frame.to, far = vx.abs() > 1800;
    var next = cur;
    if (dx < -60 || vx < -600) {
      next = far ? 2 : math.min(2, cur + 1);
    } else if (dx > 60 || vx > 600) {
      next = far ? 0 : math.max(0, cur - 1);
    }
    if (!cancelled && next != cur && frame.cast == 0) {
      _castTo(next, next > cur ? 1 : -1);
    }
    final sech = 1 / _cosh(dx / 110);
    _lastTouch = now;
    dragging = false;
    _spring(.6, .55, 34 * sech * sech / 110 * vx);
  }

  void adjust(int dir) {
    _takeOver();
    final n = (frame.to + dir).clamp(0, 2);
    if (n != frame.to) _castTo(n, n > frame.to ? 1 : -1);
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return x > 20 ? 1 : (x < -20 ? -1 : (e - 1) / (e + 1));
  }

  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
}
