import 'dart:math' as math;

/// One visible jar: its car, signed distance from the middle (cars), centre x and scale.
class GlassDomeJar {
  int index = 0;
  double d = 0, x = 0, scale = 1;
}

/// GlassDomeShowroomMotion: everything on screen is a function of φ, the carousel's position in
/// cars (φ = 2 puts car 2 in the middle; it wraps every [count] cars), and φ of the clock.
abstract final class GlassDomeShowroomMotion {
  static const loop = 10.0;
  static const count = 5;
  static const spacing = 272.0;
  static const idle = 2.0;
  static const back = 1.6;
  static const steps = [1.5, 3.2, 5.3, 7.0, 8.7];
  static const stepSettle = .85;
  static const heartIndex = 2;
  static const heartAt = 4.3;

  static const centreX = 196.5;
  static const jarWidth = 260.0;
  static const jarHeight = 318.0;
  static const jarRadius = 64.0;
  static const carWidth = 248.0;
  static const headlinePitch = 66.0;

  /// The heart's centre in a jar's local space (origin on the floor line under the jar's middle).
  static const heartX = jarWidth / 2 - 24 - 19;
  static const heartY = 4 - jarHeight + 30 + 19;

  static double floorY(double height, double safeBottom) =>
      height - safeBottom - 136;

  static double clamp(double x, double lo, double hi) =>
      math.min(math.max(x, lo), hi);

  static double spring(
    double t, {
    required double from,
    required double to,
    double velocity = 0,
    required double response,
    required double damping,
    required double settle,
  }) {
    if (t <= 0) return from;
    if (t >= settle) return to;
    final w = 2 * math.pi / response;
    final zw = damping * w;
    final wd = w * math.sqrt(1 - damping * damping);
    final a = from - to;
    final b = (velocity + zw * a) / wd;
    return to +
        math.exp(-zw * t) * (a * math.cos(wd * t) + b * math.sin(wd * t));
  }

  static double loopTime(double time) =>
      time - (time / loop).floorToDouble() * loop;

  /// Rest on A, then one car every ~1.9 s, all the way round back to A.
  static double loopPhi(double time) {
    final t = loopTime(time);
    var phi = 0.0;
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      if (t < s) continue;
      phi = spring(
        t - s,
        from: i.toDouble(),
        to: i + 1.0,
        response: .55,
        damping: .8,
        settle: stepSettle,
      );
    }
    return phi == count ? 0 : phi;
  }

  /// d wrapped into [-count/2, count/2).
  static double wrap(double d) {
    const n = count * 1.0;
    final m = (d + n / 2) - ((d + n / 2) / n).floorToDouble() * n;
    return m - n / 2;
  }

  static int index(double phi) {
    final i = phi.round() % count;
    return i < 0 ? i + count : i;
  }

  /// Fills [out] with the visible jars for φ, back to front; returns how many.
  static int jars(double phi, List<GlassDomeJar> out) {
    var n = 0;
    for (var i = 0; i < count; i++) {
      final d = wrap(i - phi);
      final a = d.abs();
      final scale = 1 - .16 * math.min(a, 1) - .04 * math.max(a - 1, 0);
      final x = centreX + d * spacing;
      if ((x - centreX).abs() > centreX + jarWidth * scale / 2 + 4) continue;
      out[n++]
        ..index = i
        ..d = d
        ..x = x
        ..scale = scale;
    }
    // Insertion sort by |d| descending (at most five).
    for (var i = 1; i < n; i++) {
      final j0 = out[i];
      var j = i - 1;
      while (j >= 0 && out[j].d.abs() < j0.d.abs()) {
        out[j + 1] = out[j];
        j--;
      }
      out[j + 1] = j0;
    }
    return n;
  }

  /// Scale of a heart popped [t] s ago.
  static double heartScale(double t) {
    if (t < 0 || t > 1.2) return 1;
    return 1 + .6 * math.exp(-7 * t) * math.sin(11 * t);
  }
}

enum GlassDomeFeedback { none, snap, like, unlike }

/// Touch state (GlassDomeShowroomTouch).
class GlassDomeShowroomTouch {
  bool touching = false;
  double live = 0;
  double dragVelocity = 0;
  double _startPhi = 0, _downClock = 0, _lastClock = 0, _lastPhi = 0;
  double _moved = 0;
  int _detent = 0;
  double? release;
  double _from = 0, _velocity = 0, _target = 0, _home = 0;
  final likes = List<bool>.filled(GlassDomeShowroomMotion.count, false);
  double popClock = -10;
  int popIndex = -1;
  final _hit = List.generate(5, (_) => GlassDomeJar());

  double phi(double clock, bool autoPlay) {
    if (touching) return live;
    final r = release;
    if (r != null) {
      final dt = clock - r;
      if (dt < _GM.idle) {
        return _GM.spring(
          dt,
          from: _from,
          to: _target,
          velocity: _velocity,
          response: .55,
          damping: .8,
          settle: 1.4,
        );
      }
      final b = dt - _GM.idle;
      if (b < _GM.back) {
        return _GM.spring(
          b,
          from: _target,
          to: _home,
          response: .8,
          damping: .8,
          settle: _GM.back,
        );
      }
      return autoPlay ? _home + _GM.loopPhi(b - _GM.back) : _home;
    }
    return autoPlay ? _GM.loopPhi(clock) : 0;
  }

  double? loopTime(double clock, bool autoPlay) {
    if (!autoPlay || touching) return null;
    final r = release;
    if (r != null) {
      final b = clock - r - _GM.idle - _GM.back;
      return b >= 0 ? _GM.loopTime(b) : null;
    }
    return _GM.loopTime(clock);
  }

  double get restsAfter =>
      math.max((release ?? 0) + _GM.idle + _GM.back, popClock + 1.2) + .2;

  bool liked(int i, double clock, bool autoPlay) {
    if (likes[i]) return true;
    if (i == _GM.heartIndex) {
      final t = loopTime(clock, autoPlay);
      if (t != null) return t >= _GM.heartAt;
    }
    return false;
  }

  double popAge(int i, double clock, bool autoPlay) {
    if (i == popIndex && clock - popClock < 1.2) return clock - popClock;
    if (i == _GM.heartIndex && !likes[i]) {
      final t = loopTime(clock, autoPlay);
      if (t != null) return t - _GM.heartAt;
    }
    return 10;
  }

  void begin(double clock, bool autoPlay) {
    final current = phi(clock, autoPlay);
    touching = true;
    live = current;
    _startPhi = current;
    _downClock = clock;
    _lastClock = clock;
    _lastPhi = current;
    dragVelocity = 0;
    _moved = 0;
    _detent = current.round();
  }

  /// True when the car in the middle changed (a detent haptic).
  bool move(double dx, double dy, double clock) {
    _moved = math.max(_moved, math.sqrt(dx * dx + dy * dy));
    if (_moved < 8) return false;
    live = _startPhi - dx / _GM.spacing;
    final dt = clock - _lastClock;
    if (dt > .004) {
      dragVelocity = .6 * dragVelocity + .4 * (live - _lastPhi) / dt;
      _lastClock = clock;
      _lastPhi = live;
    }
    final d = live.round();
    if (d != _detent) {
      _detent = d;
      return true;
    }
    return false;
  }

  /// [px], [py] are in the design space; [floorY] is the floor line.
  GlassDomeFeedback end(
    double clock,
    double velocityX,
    double px,
    double py,
    double floorY,
  ) {
    var feedback = GlassDomeFeedback.snap;
    dragVelocity = 0;
    if (_moved < 8 && clock - _downClock < .5) {
      _velocity = 0;
      _target = live.roundToDouble();
      feedback = GlassDomeFeedback.none;
      final n = _GM.jars(live, _hit);
      for (var k = n - 1; k >= 0; k--) {
        final jar = _hit[k];
        final s = jar.scale;
        final hx = jar.x + _GM.heartX * s, hy = floorY + _GM.heartY * s;
        if (jar.d.abs() < .5 &&
            (px - hx) * (px - hx) + (py - hy) * (py - hy) < 30 * 30) {
          likes[jar.index] = !likes[jar.index];
          if (likes[jar.index]) {
            popClock = clock;
            popIndex = jar.index;
            feedback = GlassDomeFeedback.like;
          } else {
            if (popIndex == jar.index) popIndex = -1;
            feedback = GlassDomeFeedback.unlike;
          }
          break;
        }
        final half = _GM.jarWidth * s / 2;
        if (px > jar.x - half &&
            px < jar.x + half &&
            py > floorY + (4 - _GM.jarHeight) * s &&
            py < floorY + 40) {
          if (jar.d.abs() >= .5) {
            _target = (live + jar.d).roundToDouble();
            feedback = GlassDomeFeedback.snap;
          }
          break;
        }
      }
    } else {
      _velocity = _GM.clamp(-velocityX / _GM.spacing, -12, 12);
      final nearest = live.roundToDouble();
      _target = _GM.clamp(
        (live + .22 * _velocity).roundToDouble(),
        nearest - 2,
        nearest + 2,
      );
    }
    _from = live;
    release = clock;
    _home = _GM.count * (_target / _GM.count).roundToDouble();
    touching = false;
    return feedback;
  }
}

typedef _GM = GlassDomeShowroomMotion;
