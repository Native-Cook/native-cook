import 'dart:math' as math;

/// The film of the autoplay (SapphireWatchCrownMotion.swift): the crown winds the hands round
/// twelve hours, the watch turns over to show its movement and back, then a swatch recasts the case.
abstract final class SapphireWatchCrownMotion {
  static const loop = 10.0;
  static const restHours = 10.0 + 8.0 / 60;

  static double clamp(double v) => math.min(1, math.max(0, v));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double inOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double modulo(double x, double p) => ((x % p) + p) % p;

  /// cubic-bezier(.77, 0, .175, 1), solved by bisection as in Swift.
  static double bezier(double x) {
    double at(double p, double a, double b) =>
        3 * (1 - p) * (1 - p) * p * a + 3 * (1 - p) * p * p * b + p * p * p;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final p = (lo + hi) / 2;
      if (at(p, .77, .175) < x) {
        lo = p;
      } else {
        hi = p;
      }
    }
    return at((lo + hi) / 2, 0, 1);
  }

  /// Writes the film's frame at loop time [t] into [f].
  static SapphireWatchCrownFrame frameAt(
    double t, [
    SapphireWatchCrownFrame? into,
  ]) {
    final f = (into ?? SapphireWatchCrownFrame())..reset();
    final w = inOut(seg(t, .7, 2.4));
    f.hours = restHours + 12 * w;
    f.crown = w * 12 * math.pi;
    f.flip = inOut(seg(t, 3.1, 3.9)) * (1 - inOut(seg(t, 6.4, 7.2)));
    if (t >= 7.8 && t < 9.2) {
      f
        ..metalFrom = 1
        ..metalTo = 2
        ..metalK = inOut(seg(t, 7.8, 8.4));
    } else if (t >= 9.2) {
      f
        ..metalFrom = 2
        ..metalTo = 1
        ..metalK = inOut(seg(t, 9.2, 9.8));
    }
    final a = out(seg(t, .5, .66)) * (1 - out(seg(t, 2.4, 2.56)));
    if (a > f.finger) {
      f
        ..finger = a
        ..fingerU = w
        ..press = a;
    }
    final b =
        out(seg(t, 3.1 - .22, 3.1 - .05)) *
        (1 - out(seg(t, 3.1 + .2, 3.1 + .36)));
    if (b > f.finger) {
      f
        ..finger = b
        ..fingerAt = 1
        ..fingerU = seg(t, 3.0, 3.35)
        ..press = b;
    }
    final c =
        out(seg(t, 6.4 - .22, 6.4 - .05)) *
        (1 - out(seg(t, 6.4 + .2, 6.4 + .36)));
    if (c > f.finger) {
      f
        ..finger = c
        ..fingerAt = 1
        ..fingerU = seg(t, 6.3, 6.65)
        ..press = c;
    }
    final g =
        out(seg(t, 7.8 - .2, 7.8 - .04)) *
        (1 - out(seg(t, 7.8 + .1, 7.8 + .26)));
    if (g > f.finger) {
      f
        ..finger = g
        ..fingerAt = 2
        ..press = g;
    }
    final r =
        out(seg(t, 9.2 - .2, 9.2 - .04)) *
        (1 - out(seg(t, 9.2 + .1, 9.2 + .26)));
    if (r > f.finger) {
      f
        ..finger = r
        ..fingerAt = 3
        ..press = r;
    }
    return f;
  }
}

class SapphireWatchCrownFrame {
  double hours = SapphireWatchCrownMotion.restHours;
  double crown = 0, flip = 0;
  int metalFrom = 1, metalTo = 1;
  double metalK = 0, finger = 0;

  /// 0 the crown, 1 across the watch, 2 the yellow gold swatch, 3 the rose gold swatch.
  int fingerAt = 0;
  double fingerU = 0, press = 0;

  int get selectedMetal => metalK > .5 ? metalTo : metalFrom;

  void reset() {
    hours = SapphireWatchCrownMotion.restHours;
    crown = flip = metalK = finger = fingerU = press = 0;
    metalFrom = metalTo = 1;
    fingerAt = 0;
  }
}

/// The page in design points: a 402-point wide screen, stretched between the safe insets.
class SapphireWatchCrownLayout {
  SapphireWatchCrownLayout(this.w, this.h, double top, double bottom)
    : top = math.max(top, 44),
      bottom = math.max(bottom, 20);

  final double w, h, top, bottom;
  double get sx => w / 402;
  double get k => (h - top - bottom) / 778;
  double y(double v) => v < 62 ? v * top / 62 : top + (v - 62) * k;
  double get cx => 195 * sx;
  double get cy => y(345);
  double get r => 84 * sx;
  double get crownX => cx + .749 * r;
  double get crownY => cy - .655 * r;

  static const swatches = [35.0, 73, 112, 145];
  static const sizes = [236.0, 273, 311, 354];

  (double, double) finger(SapphireWatchCrownFrame f) => switch (f.fingerAt) {
    0 => (crownX + 14 - 30 * f.fingerU, crownY + 10 + 30 * f.fingerU),
    1 => (cx + 70 - 140 * f.fingerU, cy + 40),
    _ => ((f.fingerAt == 2 ? 112 : 73) * sx, y(683)),
  };

  @override
  bool operator ==(Object other) =>
      other is SapphireWatchCrownLayout &&
      other.w == w &&
      other.h == h &&
      other.top == top &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(w, h, top, bottom);
}

class _Tween {
  double a = 0, b = 0, start = 0, duration = 0;
  bool custom = true, on = false;

  void set(double a, double b, double start, double duration, bool custom) {
    this.a = a;
    this.b = b;
    this.start = start;
    this.duration = duration;
    this.custom = custom;
    on = true;
  }

  double value(double now) {
    final p = SapphireWatchCrownMotion.clamp(
      (now - start) / math.max(duration, 1e-6),
    );
    final k = custom
        ? SapphireWatchCrownMotion.bezier(p)
        : (p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2);
    return a + (b - a) * k;
  }

  bool done(double now) => now >= start + duration;
}

/// SapphireWatchCrownClock.swift: the film while untouched; after a touch, tweens from where the
/// film was; two seconds after the last touch it eases back to rest and the film starts again.
class SapphireWatchCrownDriver {
  SapphireWatchCrownDriver({
    required this.auto,
    required this.reduced,
    this.buzz,
    this.detent,
  }) : _mode = auto && !reduced ? 0 : 1;

  final bool auto, reduced;

  /// Haptics: 0 a light tap (swatch), 1 a medium tap (the turn), 2 a selection tick (a crown detent).
  final void Function(int kind)? buzz;
  final void Function()? detent;

  final frame = SapphireWatchCrownFrame();
  double now = 0;

  /// The movement's clock on the watch's back.
  double time = 0;
  int _mode;
  double _autoStart = 0,
      _lastTouch = -100,
      _hours0 = SapphireWatchCrownMotion.restHours;
  bool _turning = false, _resumeAsked = false;
  int _lastDetent = 0;
  final _flip = _Tween(),
      _metal = _Tween(),
      _hours = _Tween(),
      _crown = _Tween(),
      _finger = _Tween();

  bool get filmPlaying => _mode == 0;

  bool get moving =>
      (auto && !reduced) ||
      frame.flip > .001 ||
      _turning ||
      _flip.on ||
      _metal.on ||
      _hours.on ||
      _finger.on ||
      _crown.on;

  void takeOver() {
    _lastTouch = now;
    _resumeAsked = false;
    if (_mode != 0) return;
    _mode = 1;
    _finger.set(frame.finger, 0, now, .15, false);
    frame.press = 0;
    if (frame.flip > .001 && frame.flip < .999) {
      _flip.set(frame.flip, frame.flip > .5 ? 1 : 0, now, .4, false);
    }
    if (frame.metalK > 0) _recast(frame.selectedMetal);
    frame.hours = SapphireWatchCrownMotion.modulo(frame.hours, 12);
  }

  void turnOver(double to) {
    _flip.set(frame.flip, to, now, reduced ? .25 : .85, true);
    buzz?.call(1);
  }

  void flip() {
    takeOver();
    turnOver(frame.flip > .5 ? 0 : 1);
  }

  void _recast(int to) {
    final current = frame.selectedMetal;
    if (current == to && frame.metalK == 0) return;
    frame
      ..metalFrom = current
      ..metalTo = to
      ..metalK = 0;
    _metal.set(0, 1, now, reduced ? .2 : .6, true);
  }

  void pick(int to) {
    buzz?.call(0);
    takeOver();
    _recast(to);
  }

  void windStart() {
    _turning = true;
    _hours0 = frame.hours;
    _hours.on = false;
    _lastDetent = (frame.hours * 30 + .5).floor();
  }

  void wind(double dx, double dy) {
    _lastTouch = now;
    final along = (dx - dy) * .7;
    frame
      ..hours = _hours0 + along * .06
      ..crown = along * .12;
    _crown.on = false;
    final det = (frame.hours * 30 + .5).floor();
    if (det != _lastDetent) {
      _lastDetent = det;
      buzz?.call(2);
      detent?.call();
    }
  }

  void end() {
    _lastTouch = now;
    _turning = false;
  }

  void adjust(bool increment) {
    takeOver();
    _hours.set(
      frame.hours,
      frame.hours + (increment ? .25 : -.25),
      now,
      .3,
      false,
    );
  }

  void step(double dt) {
    now += math.min(.5, math.max(0, dt));
    final lt = SapphireWatchCrownMotion.modulo(
      now - _autoStart,
      SapphireWatchCrownMotion.loop,
    );
    if (_mode == 0) {
      SapphireWatchCrownMotion.frameAt(lt, frame);
    } else {
      if (_flip.on) {
        frame.flip = _flip.value(now);
        if (_flip.done(now)) {
          frame.flip = _flip.b;
          _flip.on = false;
        }
      }
      if (_metal.on) {
        frame.metalK = _metal.value(now);
        if (_metal.done(now)) {
          frame
            ..metalFrom = frame.metalTo
            ..metalK = 0;
          _metal.on = false;
        }
      }
      if (_hours.on) {
        frame.hours = _hours.value(now);
        if (_hours.done(now)) {
          frame.hours = _hours.b;
          _hours.on = false;
        }
      }
      if (_crown.on) {
        frame.crown = _crown.value(now);
        if (_crown.done(now)) {
          frame.crown = _crown.b;
          _crown.on = false;
        }
      }
      if (_finger.on) {
        frame.finger = _finger.value(now);
        if (_finger.done(now)) {
          frame.finger = 0;
          _finger.on = false;
        }
      }
      if (auto && !reduced && !_turning && now - _lastTouch >= 2) {
        const rest = SapphireWatchCrownMotion.restHours;
        if (!_resumeAsked) {
          _resumeAsked = true;
          if (frame.flip > .001) turnOver(0);
          if (frame.selectedMetal != 1) _recast(1);
          var d = rest - SapphireWatchCrownMotion.modulo(frame.hours, 12);
          if (d > 6) d -= 12;
          if (d < -6) d += 12;
          _hours.set(frame.hours, frame.hours + d, now, .9, true);
          _crown.set(frame.crown, frame.crown + d * math.pi, now, .9, true);
        } else if (frame.flip < .001 &&
            frame.metalK == 0 &&
            frame.metalFrom == 1 &&
            (SapphireWatchCrownMotion.modulo(frame.hours, 12) - rest).abs() <
                .002 &&
            now - _lastTouch > 3.2) {
          _resumeAsked = false;
          _autoStart = now;
          frame.crown = 0;
          _mode = 0;
        }
      }
    }
    time = _mode == 0
        ? lt
        : SapphireWatchCrownMotion.modulo(now, SapphireWatchCrownMotion.loop);
  }
}
