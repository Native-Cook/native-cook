import 'dart:math' as math;

/// The reference's ten second script, in seconds and design points (Swift's `SmokedClocheRevealMotion`).
abstract final class ScrvMotion {
  static const double loop = 10;
  static const seal = .14;
  static const refill = 8.7;
  static const landAt = .72;
  static const landHop = .03;

  static double clamp(double x) => math.min(1, math.max(0, x));
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double io(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  static double setDown(double p) {
    if (p <= 0) return 1;
    if (p >= 1) return 0;
    if (p < landAt) return 1 - io(p / landAt);
    return landHop * math.sin(math.pi * (p - landAt) / (1 - landAt));
  }

  static double bezier(
    double x, [
    double x1 = .77,
    double y1 = 0,
    double x2 = .175,
    double y2 = 1,
  ]) {
    double b(double t, double a, double c) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * c + t * t * t;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final m = (lo + hi) / 2;
      if (b(m, x1, x2) < x) {
        lo = m;
      } else {
        hi = m;
      }
    }
    return b((lo + hi) / 2, y1, y2);
  }

  /// Fills [f] with the script at loop time [t].
  static void at(double t, ScrvFrame f) {
    var lift = .55 * io(seg(t, .6, 1.55));
    if (t >= 1.55) lift = .55 + .45 * math.pow(seg(t, 1.55, 2.05), 3);
    lift *= setDown(seg(t, 8.1, 8.9));
    f
      ..lift = lift
      ..cart = io(seg(t, 6.2, 6.9)) * (1 - out(seg(t, 7.4, 8)))
      ..mode = t < .85 || t >= refill ? (t >= refill ? 2 : 0) : 1
      ..finger = 0
      ..fingerAt = 0
      ..fingerU = 0
      ..press = 0
      ..time = t
      ..hasDemoPoint = false;
    final knob = out(seg(t, .35, .5)) * (1 - out(seg(t, 1.55, 1.71)));
    if (knob > f.finger) {
      f
        ..finger = knob
        ..fingerAt = 0
        ..fingerU = io(seg(t, .6, 1.55))
        ..press = knob;
    }
    final stir = out(seg(t, 2.12, 2.28)) * (1 - out(seg(t, 3.3, 3.46)));
    if (stir > f.finger) {
      f
        ..finger = stir
        ..fingerAt = 1
        ..fingerU = seg(t, 2.3, 3.3)
        ..press = stir;
    }
    final c = out(seg(t, 6, 6.16)) * (1 - out(seg(t, 6.34, 6.5)));
    if (c > f.finger) {
      f
        ..finger = c
        ..fingerAt = 2
        ..press = out(seg(t, 6.16, 6.25)) * (1 - out(seg(t, 6.3, 6.42)));
    }
  }

  static double fingerX(ScrvFrame f, ScrvLayout l) {
    if (f.fingerAt == 0) return l.cx;
    if (f.fingerAt == 1) return l.cx + (f.fingerU - .5) * 260;
    return l.ctaX;
  }

  static double fingerY(ScrvFrame f, ScrvLayout l) {
    if (f.fingerAt == 0) return l.cy - 220 * math.min(f.lift, .55) * 1.6;
    if (f.fingerAt == 1) return l.cy + math.sin(f.fingerU * math.pi * 2) * 50;
    return l.ctaY;
  }
}

/// One frame of the script or of the hand.
class ScrvFrame {
  double lift = 0, cart = 0, finger = 0, fingerU = 0, press = 0;
  int mode = 0, fingerAt = 0;
  double time = 0, dt = 0, fx = -999, fy = -999, dx = 0, dy = 0;
  bool down = false;
  bool hasDemoPoint = false;
  double demoX = 0, demoY = 0;

  void copyFrom(ScrvFrame o) {
    lift = o.lift;
    cart = o.cart;
    finger = o.finger;
    fingerU = o.fingerU;
    press = o.press;
    mode = o.mode;
    fingerAt = o.fingerAt;
    time = o.time;
    dt = o.dt;
    fx = o.fx;
    fy = o.fy;
    dx = o.dx;
    dy = o.dy;
    down = o.down;
    hasDemoPoint = o.hasDemoPoint;
    demoX = o.demoX;
    demoY = o.demoY;
  }
}

/// The source's layout: a 402 × 874 design stretched to the screen between its safe areas.
class ScrvLayout {
  ScrvLayout(this.w, this.h, double top, double bottom)
    : top = math.max(top, 44),
      bottom = math.max(bottom, 20);

  final double w, h, top, bottom;
  double get sx => w / 402;
  double get k => (h - top - bottom) / 778;
  double get scale => math.min(sx, k);
  double y(double v) => v < 62 ? v * top / 62 : top + (v - 62) * k;
  double get cx => 200 * sx;
  double get cy => y(304);
  double get half => 206 * scale / .92;
  double get radius => 188 * scale;
  double get ctaX => 276 * sx;
  double get ctaY => y(807);

  @override
  bool operator ==(Object other) =>
      other is ScrvLayout &&
      other.w == w &&
      other.h == h &&
      other.top == top &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(w, h, top, bottom);
}

class _Tween {
  _Tween(this.from, this.to, this.at, this.duration, this.curve);
  final double from, to, at, duration;
  final int curve;
  bool impacted = false;

  double? get contact => curve == 4
      ? at + duration * ScrvMotion.landAt
      : (curve == 5 ? at + duration - .22 : null);

  double value(double now) {
    final p = ScrvMotion.seg(now, at, at + duration);
    if (p == 0) return from;
    if (p == 1) return to;
    final c = contact;
    if (c != null) {
      // Touch uses three timings; the scripted setDown uses a sine for its rock.
      final down = c - at, rock = (duration - down) / 2, t = now - at;
      if (t < down) {
        final u = t / down;
        return from * (1 - (curve == 4 ? ScrvMotion.bezier(u) : u * u));
      }
      if (t < down + rock)
        return from *
            ScrvMotion.landHop *
            (1 - math.pow(1 - (t - down) / rock, 2));
      return from *
          ScrvMotion.landHop *
          (1 - math.pow((t - down - rock) / rock, 2));
    }
    final double q;
    switch (curve) {
      case 1:
        q = p * p * p;
      case 2:
        q = ScrvMotion.bezier(p);
      case 3:
        q = ScrvMotion.out(p);
      default:
        q = p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
    }
    return from + (to - from) * q;
  }
}

/// The page's clock: the script, the hand's tweens, the cart and the return to the script
/// (Swift's `SmokedClocheRevealClock`). Times are the block's seconds.
class ScrvClock {
  double now = 0;
  double _autoStart = 0, lastTouch = -100, _prevT = -1;
  bool _manual = false,
      auto = false,
      reduced = false,
      _resumeAsked = false,
      lifting = false,
      _dragged = false;
  final f = ScrvFrame();
  final result = ScrvFrame();
  _Tween? _lift, _cart, _finger;
  double _prevX = -999, _prevY = -999;
  double? _cartReturn;
  bool _cartCounted = false;
  int count = 0;

  /// Haptics owed: 0 selection, 1 light, 2 medium (-1 none).
  int haptic = -1;

  bool get manual => _manual;
  bool get busy =>
      _lift != null || _cart != null || _finger != null || _cartReturn != null;

  void reset(bool autoplay, bool reduce) {
    now = 0;
    _autoStart = 0;
    lastTouch = -100;
    _prevT = -1;
    auto = autoplay && !reduce;
    _manual = !auto;
    reduced = reduce;
    _resumeAsked = false;
    ScrvMotion.at(0, f);
    f.mode = 0;
    _lift = _cart = _finger = null;
    _cartReturn = null;
  }

  /// Advances by [dt] and fills [result] (whose `mode` is 3 on the frame the smoke refills).
  void sample(double dt, ScrvLayout l) {
    now += dt;
    if (!_manual) {
      final t = (now - _autoStart) % ScrvMotion.loop;
      ScrvMotion.at(t, f);
      if (_prevT < ScrvMotion.refill && t >= ScrvMotion.refill) f.mode = 3;
      _prevT = t;
    } else {
      final lift = _lift;
      if (lift != null) {
        f.lift = lift.value(now);
        _impact(lift);
        if (now >= lift.at + lift.duration) _lift = null;
      }
      final cart = _cart;
      if (cart != null) {
        f.cart = cart.value(now);
        _impact(cart);
        if (now >= cart.at + cart.duration) _cart = null;
      }
      final finger = _finger;
      if (finger != null) {
        f.finger = finger.value(now);
        if (now >= finger.at + finger.duration) _finger = null;
      }
      final returnAt = _cartReturn;
      if (returnAt != null) {
        if (!_cartCounted && now >= returnAt - .5) {
          count++;
          _cartCounted = true;
        }
        if (now >= returnAt) {
          _animateCart(0, reduced ? .001 : .6, 3);
          _cartReturn = null;
        }
      }
      if (auto && !lifting && !f.down && now - lastTouch >= 2) {
        if (!_resumeAsked) {
          _resumeAsked = true;
          if (f.lift > .01) putOn();
        } else if (f.lift < .001 && f.cart < .001 && now - lastTouch > 3.4) {
          _autoStart = now;
          _prevT = -1;
          _manual = false;
          _resumeAsked = false;
        }
      }
    }
    f
      ..time = now % ScrvMotion.loop
      ..dt = reduced ? 0 : math.min(dt, .05);
    if (!_manual) {
      final down = f.fingerAt == 1 && f.finger > .5;
      f
        ..down = down
        ..fx = down ? ScrvMotion.fingerX(f, l) : -999
        ..fy = down ? ScrvMotion.fingerY(f, l) : -999;
    }
    f
      ..dx = f.down && _prevX > -900 ? f.fx - _prevX : 0
      ..dy = f.down && _prevX > -900 ? f.fy - _prevY : 0;
    _prevX = f.fx;
    _prevY = f.fy;
    result.copyFrom(f);
    if (f.mode == 3) f.mode = 2;
  }

  void _impact(_Tween tween) {
    final contact = tween.contact;
    if (contact != null && !tween.impacted && now >= contact) {
      tween.impacted = true;
      haptic = 1;
    }
  }

  void _animateLift(double target, double duration, int curve) =>
      _lift = _Tween(f.lift, target, now, duration, curve);
  void _animateCart(double target, double duration, int curve) =>
      _cart = _Tween(f.cart, target, now, duration, curve);

  void takeOver(ScrvLayout l) {
    lastTouch = now;
    _resumeAsked = false;
    if (!_manual) {
      f
        ..hasDemoPoint = true
        ..demoX = ScrvMotion.fingerX(f, l)
        ..demoY = ScrvMotion.fingerY(f, l);
      _manual = true;
      _finger = _Tween(f.finger, 0, now, .15, 0);
      f
        ..press = 0
        ..down = false;
      if (f.lift > .02 && f.lift < .98)
        _animateLift(f.lift > .5 ? 1 : 0, .3, 0);
      if (f.cart > .01) _animateCart(0, .4, 0);
    }
  }

  void takeOff() {
    _animateLift(1, reduced ? .25 : .42, 1);
    f.mode = 1;
    haptic = 2;
  }

  void putOn() {
    _animateLift(0, reduced ? .25 : .8, reduced ? 2 : 4);
    f.mode = 3;
    if (reduced) haptic = 1;
  }

  void toCart(ScrvLayout l) {
    takeOver(l);
    if (f.cart > .01) return;
    _animateCart(1, reduced ? .001 : .7, 2);
    _cartReturn = now + (reduced ? .001 : .7) + .5;
    _cartCounted = false;
    haptic = 0;
  }

  /// Swift's touch phases: 0 down, 1 first move past 4 pt, 2 move, 3 up, 4 cancel.
  void touch(
    int phase,
    double x,
    double y,
    double translation,
    double velocity,
    ScrvLayout l,
  ) {
    if (phase == 0) {
      takeOver(l);
      f
        ..fx = x
        ..fy = y;
      _prevX = x;
      _prevY = y;
      _dragged = false;
      if (f.lift > .98) f.down = true;
      return;
    }
    if (phase == 1 || phase == 2) {
      if (phase == 1) {
        _dragged = true;
        if (f.lift < .02) lifting = true;
      }
      lastTouch = now;
      f
        ..fx = x
        ..fy = y;
      if (lifting) {
        final raw = math.max(0.0, -translation / 260);
        final lift = raw < ScrvMotion.seal
            ? raw * .35
            : ScrvMotion.seal * .35 + (raw - ScrvMotion.seal) * 1.1;
        f.lift = lift < .6 ? lift : .6 + .15 * _tanh((lift - .6) / .15);
        _lift = null;
        if (f.lift > .12 && f.mode != 1) {
          f.mode = 1;
          haptic = 1;
        }
      }
      return;
    }
    if (phase == 3 && lifting) {
      if (f.lift > .35 || velocity < -700) {
        takeOff();
      } else {
        _animateLift(
          0,
          math.max(.12, .42 * math.sqrt(math.min(1, f.lift / .35))) + .22,
          5,
        );
      }
    } else if (phase == 3 && !_dragged && f.lift > .98) {
      putOn();
    }
    lastTouch = now;
    lifting = false;
    f.down = false;
  }

  void accessibilityToggle(ScrvLayout l) {
    takeOver(l);
    if (f.lift > .5) {
      putOn();
    } else {
      takeOff();
    }
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}
