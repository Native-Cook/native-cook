import 'dart:math' as math;
import 'dart:typed_data';

/// Swift's `WindChimeTonesMotion` (a direct translation of wct-motion.ts). Seconds and points.
abstract final class WindChimeTonesMotion {
  static const double loop = 10, piece = 8, speed = 420;
  static const double play = .7, start = .8, pause = 8.6;

  /// (time, amplitude, pitch) of each chime in the piece.
  static const notes = <(double, double, double)>[
    (0.180, 0.58, 587),
    (0.730, 0.36, 880),
    (1.090, 0.43, 740),
    (1.820, 0.65, 659),
    (2.160, 0.32, 988),
    (2.910, 0.40, 1175),
    (3.370, 0.53, 880),
    (3.660, 0.30, 740),
    (4.420, 0.72, 587),
    (5.070, 0.39, 988),
    (5.480, 0.46, 659),
    (6.230, 0.61, 880),
    (6.890, 0.34, 1175),
    (7.570, 0.49, 740),
  ];

  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double timing(double x) =>
      x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;

  /// The loop's frame at [t] (Swift's `frameAt`), written into [f]; glow is left as it was.
  static void frameAt(double t, WindChimeTonesFrame f) {
    double tap(double at) =>
        easeOut(seg(t, at - .18, at - .03)) *
        (1 - easeOut(seg(t, at + .08, at + .24)));
    final finger = math.max(tap(play), tap(pause));
    f
      ..playing = t >= play && t < pause
      ..music = t >= start ? t - start : -1
      ..cut = pause - start
      ..laps = 1
      ..finger = finger
      ..press = finger
      ..power = 1
      ..time = t;
  }

  /// The spring each card rides on after the ring reaches it: (offset, velocity).
  static (double, double) kickAt(
    double t,
    double distance,
    double cut,
    int laps, [
    double mass = 1,
  ]) {
    final m = math.sqrt(mass), w = 17 / m, a = 5 / m;
    var x = 0.0, v = 0.0;
    for (final (at, amplitude, _) in notes) {
      if (at > cut) continue;
      for (var lap = 0; lap < laps; lap++) {
        final tau = t - (at - lap * piece) - distance / speed;
        if (tau > 0 && tau < 1.2 * m) {
          final amp = amplitude * 11 / m, e = math.exp(-a * tau);
          x += amp * e * math.sin(w * tau);
          v += amp * e * (w * math.cos(w * tau) - a * math.sin(w * tau));
        }
      }
    }
    return (x, v);
  }

  /// How far the cone pushes out.
  static double pushAt(double t, double cut, int laps) {
    var p = 0.0;
    for (final (at, amplitude, _) in notes) {
      if (at > cut) continue;
      for (var lap = 0; lap < laps; lap++) {
        final tau = t - (at - lap * piece);
        if (tau > 0 && tau < 1.5) {
          p += amplitude * math.exp(-6 * tau) * math.cos(28 * tau);
        }
      }
    }
    return p;
  }

  /// The eight newest rings as (age, amplitude) pairs into [out], (-1, 0) for none.
  static void ringsAt(double t, double cut, int laps, Float64List out) {
    var n = 0;
    if (t >= 0) {
      for (var lap = 0; lap < laps; lap++) {
        for (var i = notes.length - 1; i >= 0; i--) {
          final (at, amplitude, _) = notes[i];
          if (at > cut) continue;
          final age = t - (at - lap * piece);
          if (age >= 0 && age < 2.2 && n < 16) {
            out[n++] = age;
            out[n++] = amplitude;
          }
        }
      }
    }
    while (n < 16) {
      out[n++] = -1;
      out[n++] = 0;
    }
  }

  /// The loop at [t] with the one history-dependent value (glow) replayed at 60 Hz.
  static WindChimeTonesFrame pinned(double t) {
    final f = WindChimeTonesFrame(), s = WindChimeTonesFrame();
    var at = 0.0, glow = 0.0;
    while (at < t) {
      final dt = math.min(1 / 60, t - at);
      at += dt;
      frameAt(at, s);
      glow += (math.min(1, s.kick.abs()) - glow) * math.min(1, dt * 6);
    }
    frameAt(t, f);
    f.glow = glow;
    return f;
  }
}

typedef _M = WindChimeTonesMotion;

/// A card's place relative to the speaker: distance, unit direction, half its width and mass.
class WindChimeTonesBody {
  const WindChimeTonesBody(this.d, this.ux, this.uy, this.half, this.mass);
  final double d, ux, uy, half, mass;
}

/// A card's ride: RN's T · R · S, centred on the card.
class WindChimeTonesPose {
  double x = 0, y = 0, rotation = 0, scaleX = 1, scaleY = 1;
  void rest() {
    x = 0;
    y = 0;
    rotation = 0;
    scaleX = 1;
    scaleY = 1;
  }
}

class WindChimeTonesFrame {
  bool playing = false;
  double music = -1, cut = _M.piece;
  int laps = 1;
  double finger = 0, press = 0, power = 1, glow = 0, time = 0;

  double get kick => music >= 0 ? _M.pushAt(music, cut, laps) : 0;

  double get progress => music < 0
      ? .52
      : math.min(
          1,
          .52 + ((music % _M.piece) + _M.piece) % _M.piece / _M.piece * .3,
        );

  void copyFrom(WindChimeTonesFrame o) {
    playing = o.playing;
    music = o.music;
    cut = o.cut;
    laps = o.laps;
    finger = o.finger;
    press = o.press;
    power = o.power;
    glow = o.glow;
    time = o.time;
  }

  void ride(WindChimeTonesBody body, bool reduced, WindChimeTonesPose out) {
    if (reduced || music < 0 || power < .001) {
      out.rest();
      return;
    }
    final (kx, kv) = _M.kickAt(music, body.d, cut, laps, body.mass);
    final near = _M
        .kickAt(music, body.d - body.half * body.ux.abs(), cut, laps, body.mass)
        .$1;
    final far = _M
        .kickAt(music, body.d + body.half * body.ux.abs(), cut, laps, body.mass)
        .$1;
    final sign = body.ux > 0
        ? 1.0
        : body.ux < 0
        ? -1.0
        : 0.0;
    final rock = body.uy * (far - near) * sign / (2 * body.half);
    final stretch = 1 + (kv / 3000 * power).clamp(-.035, .035);
    out
      ..x = kx * body.ux * power
      ..y = kx * body.uy * power
      ..rotation = rock * power
      ..scaleX = 1 / math.sqrt(stretch)
      ..scaleY = stretch;
  }
}

/// Swift's `WindChimeTonesLayout`: the 402 x 874 design laid on the screen.
class WindChimeTonesLayout {
  WindChimeTonesLayout(this.w, this.h, double safeTop, double safeBottom)
    : top = math.max(safeTop, 44),
      sx = w / 402,
      k =
          (h - math.max(safeTop, 44) - math.max(safeBottom, 20)) /
          (874 - 62 - 34);

  final double w, h, top, sx, k;

  double y(double value) =>
      value < 62 ? value * top / 62 : top + (value - 62) * k;
  double get cx => 200 * sx;
  double get cy => y(290);
  double get radius => 101 * sx;
  double toolX(int i) => const [37.0, 152, 270][i] * sx;

  WindChimeTonesBody body(double x, double y, double half, double mass) {
    final d = math.max(
      1.0,
      math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)),
    );
    return WindChimeTonesBody(d, (x - cx) / d, (y - cy) / d, half, mass);
  }

  WindChimeTonesBody toolBody(int i) =>
      body(toolX(i) + 47 * sx, y(510) + 45 * k, 47 * sx, 1);
  WindChimeTonesBody get playerBody =>
      body((37 + 327 / 2) * sx, y(625) + 40, 327 * sx / 2, 2.4);
  WindChimeTonesBody get powerBody => body(317 * sx, y(292), 32, .6);
}

/// Swift's `WindChimeTonesClock`: the autoplay loop, the hand's play / pause / power, the glow.
/// Silent: the port plays no sound.
class WindChimeTonesClock {
  WindChimeTonesClock(bool auto) {
    reset(auto);
  }

  final frame = WindChimeTonesFrame();
  bool running = false, isOn = true;
  double now = 0, _autoStart = 0, _lastTouch = -100;
  bool manual = false;
  double _playStart = 0, _pausedAt = -1, _pauseClock = 0;
  double _powerFrom = 1, _powerTarget = 1, _powerAt = -100;
  double _fingerFrom = 0, _fingerAt = -100;
  int selectionEvents = 0, mediumEvents = 0;

  void reset(bool auto) {
    now = 0;
    _autoStart = 0;
    _lastTouch = -100;
    manual = !auto;
    _playStart = 0;
    _pausedAt = -1;
    _pauseClock = 0;
    _powerFrom = 1;
    _powerTarget = 1;
    _powerAt = -100;
    frame.copyFrom(WindChimeTonesFrame());
    isOn = true;
    running = false;
  }

  void configure(bool auto) {
    _autoStart = now;
    if (auto) {
      manual = false;
      return;
    }
    manual = true;
    frame
      ..playing = false
      ..finger = 0;
    _pausedAt = -1;
    _fingerFrom = 0;
    _fingerAt = -100;
    running = frame.glow > .000001 || now < _powerAt + .4;
  }

  /// Advances by [elapsed] seconds (Swift's `sample`).
  void step(double elapsed, bool auto) {
    elapsed = elapsed.clamp(0.0, .5);
    now += elapsed;
    final dt = math.min(.05, elapsed);
    if (!manual && auto) {
      final glow = frame.glow;
      _M.frameAt((now - _autoStart) % _M.loop, frame);
      frame.glow = glow;
    } else if (frame.playing) {
      final t = now - _playStart;
      frame
        ..music = t % _M.piece
        ..cut = _M.piece
        ..laps = t >= _M.piece ? 2 : 1;
    } else if (_pausedAt >= 0) {
      frame
        ..music = _pausedAt % _M.piece + (now - _pauseClock)
        ..cut = _pausedAt % _M.piece
        ..laps = _pausedAt >= _M.piece ? 2 : 1;
    } else {
      frame.music = -1;
    }
    if (manual) {
      frame
        ..power =
            _powerFrom +
            (_powerTarget - _powerFrom) *
                _M.timing(_M.seg(now, _powerAt, _powerAt + .4))
        ..finger =
            _fingerFrom *
            (1 - _M.timing(_M.seg(now, _fingerAt, _fingerAt + .15)));
    }
    frame
      ..time = now % 600
      ..glow +=
          (math.min(1, frame.kick.abs()) - frame.glow) * math.min(1, dt * 6);
    final quiet =
        !frame.playing && (frame.music < 0 || frame.music - frame.cut > 2.4);
    if (manual && auto && quiet && now - _lastTouch >= 2) {
      _pausedAt = -1;
      frame.power = 1;
      _powerFrom = 1;
      _powerTarget = 1;
      _autoStart = now;
      manual = false;
    }
    if (manual &&
        !auto &&
        quiet &&
        now > _powerAt + .4 &&
        now > _fingerAt + .15 &&
        frame.glow < .000001) {
      running = false;
    }
  }

  void _takeOver() {
    _lastTouch = now;
    if (!manual) {
      manual = true;
      _fingerFrom = frame.finger;
      _fingerAt = now;
      frame.press = 0;
      _pausedAt = frame.music >= 0 ? math.min(frame.music, frame.cut) : -1;
      _pauseClock = now;
      frame.playing = false;
    }
    running = true;
  }

  void _setPlay(bool on) {
    if (on) {
      final from = _pausedAt >= 0 ? _pausedAt : 0.0;
      _playStart = now - from;
      _pausedAt = -1;
      frame.playing = true;
    } else if (frame.playing) {
      _pausedAt = now - _playStart;
      _pauseClock = now;
      frame.playing = false;
    }
    selectionEvents++;
  }

  void togglePlay() {
    _takeOver();
    if (frame.power < .5) return;
    _setPlay(!frame.playing);
  }

  void togglePower() {
    mediumEvents++;
    isOn = !isOn;
    _takeOver();
    _powerFrom = frame.power;
    _powerTarget = isOn ? 1 : 0;
    _powerAt = now;
    if (!isOn) _setPlay(false);
  }
}
