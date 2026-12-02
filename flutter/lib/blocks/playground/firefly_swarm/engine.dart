import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = FireflyMotion;

/// What the engine asks the widget to do once a step is over (haptics are not fired from here).
enum FireflyCue { none, sync, scatter }

/// The swarm's state, stepped at a fixed 60 Hz like the React Native frame callback (Swift
/// `FireflySwarmEngine`). Times are the block's own clock in seconds, never a wall clock.
class FireflyEngine {
  static const n = _M.count;
  final _t = FireflyTraits.shared;

  final x = Float64List(n),
      y = Float64List(n),
      vx = Float64List(n),
      vy = Float64List(n);
  final drift = Float64List(n);
  Float64List bend = Float64List(0);
  Float64List _bendSpeed = Float64List(0);
  Float64List _push = Float64List(0);
  double elapsed = 0;
  double _spare = 0;
  double width = 0, height = 0;
  bool ready = false;

  bool fingerDown = false;
  double fingerX = 0, fingerY = 0;
  double pull = 0;
  bool holding = false;
  double sync = 0, syncX = 0, syncY = 0;
  double home = 0;

  /// The script's clock, 0...loop.
  double clock = 0;
  bool autoFinger = false;

  /// Seconds left before autoPlay comes back after a touch (counts only while no finger is down).
  double hold = 0;
  bool _started = false;

  // The touch under way.
  double? touchStart;
  double touchFromX = 0, touchFromY = 0, touchAtX = 0, touchAtY = 0;
  bool panning = false, pressFailed = false, pressed = false;

  /// One frame of [rawDt] seconds at the block's time [now]. Returns a cue for a haptic, and sets
  /// [wrapped] on the frame the script's clock runs past the loop.
  bool wrapped = false;

  FireflyCue step(
    double now,
    double rawDt,
    double w,
    double h, {
    required bool autoPlay,
    required bool reducedMotion,
  }) {
    wrapped = false;
    final dt = math.min(rawDt, 0.05);
    if (!(dt > 0) || w <= 0) {
      if (!ready && w > 0) reset(w, h);
      return FireflyCue.none;
    }
    if (!_started) {
      _started = true;
      home = autoPlay ? 1 : 0;
    }
    if (!ready || w != width || h != height) {
      reset(w, h);
      return FireflyCue.none;
    }
    var cue = FireflyCue.none;

    // A finger held still long enough syncs the blinking.
    final start = touchStart;
    if (start != null &&
        !pressed &&
        !pressFailed &&
        now - start >= _M.holdTime) {
      pressed = true;
      _startSync(touchAtX, touchAtY);
      cue = FireflyCue.sync;
    }

    // autoPlay moves a finger along the script; a touch hands control back for a while.
    if (hold > 0) {
      if (!fingerDown) hold -= dt;
      if (hold <= 0) clock = _M.homeFrom;
    } else if (autoPlay) {
      final raw = clock + dt;
      if (raw >= _M.loop) wrapped = true;
      final t = raw % _M.loop;
      clock = t;
      if (_scriptFinger(t, w, h)) {
        if (!autoFinger) {
          autoFinger = true;
          fingerDown = true;
        }
        fingerX = _sx;
        fingerY = _sy;
        if (_sHold && !holding) _startSync(_sx, _sy);
      } else if (autoFinger) {
        autoFinger = false;
        fingerDown = false;
        holding = false;
        // The script's swipe ends in a flick.
        if (t < _M.pressFrom) {
          scatter(
            _M.swipeToX * w,
            _M.swipeToY * h,
            _M.swipeToX - 0.5,
            _M.swipeToY - _M.eightY,
            reducedMotion: reducedMotion,
          );
        }
      }
      // Held home while resting; let go as the finger arrives; called home again at the end.
      var held = 0.0;
      if (t < _M.eightFrom) {
        held = 1;
      } else if (t < _M.eightFrom + 1) {
        held = 1 - _M.smooth(t - _M.eightFrom);
      } else if (t >= _M.homeFrom) {
        held = _M.smooth((t - _M.homeFrom) / _M.homeTime);
      }
      home = held;
    }

    // The finger's pull and the sync come and go smoothly; held still, the finger keeps a
    // gentle pull so the calmed swarm drifts in round it.
    final pulling = fingerDown ? (holding ? _M.heldPull : 1.0) : 0.0;
    pull += (pulling - pull) * math.min(1.0, _M.gather * dt);
    sync +=
        ((holding ? 1.0 : 0.0) - sync) *
        math.min(1.0, (holding ? _M.syncIn : _M.syncOut) * dt);

    // Fixed steps of the swarm.
    var acc = _spare + dt;
    var steps = 0;
    while (acc >= _M.step && steps < _M.maxSteps) {
      acc -= _M.step;
      steps += 1;
      _advance(w, h, reducedMotion);
    }
    _spare = acc;
    return cue;
  }

  /// The state Swift's first frame makes: the script's home hold, everyone on their spot.
  void prime(double w, double h, {required bool autoPlay}) {
    _started = true;
    home = autoPlay ? 1 : 0;
    reset(w, h);
  }

  /// Everyone on their resting spot, moving as the hover moves.
  void reset(double w, double h) {
    width = w;
    height = h;
    final t = _t;
    for (var i = 0; i < n; i++) {
      x[i] = t.homeX[i] * w + t.bobX[i] * math.sin(t.bobXP[i]);
      y[i] = t.homeY[i] * h + t.bobY[i] * math.sin(t.bobYP[i]);
      vx[i] = t.bobX[i] * t.bobXK[i] * _M.w0 * math.cos(t.bobXP[i]);
      vy[i] = t.bobY[i] * t.bobYK[i] * _M.w0 * math.cos(t.bobYP[i]);
      drift[i] = 0;
    }
    final buckets = (w / _M.bucket).ceil() + 1;
    bend = Float64List(buckets);
    _bendSpeed = Float64List(buckets);
    _push = Float64List(buckets);
    ready = true;
  }

  static int _cell(double v) {
    if (!v.isFinite) return 0;
    return math.max(-1000000.0, math.min(1000000.0, v.floorToDouble())).toInt();
  }

  double _sx = 0, _sy = 0;

  /// Steering towards a desired velocity, capped at `turn`, into [_sx], [_sy].
  void _steer(double dx, double dy, double vx, double vy, double speed) {
    final l = math.sqrt(dx * dx + dy * dy);
    if (l < 1e-6) {
      _sx = _sy = 0;
      return;
    }
    var sx = dx / l * speed - vx;
    var sy = dy / l * speed - vy;
    final m = math.sqrt(sx * sx + sy * sy);
    if (m > _M.turn) {
      sx = sx / m * _M.turn;
      sy = sy / m * _M.turn;
    }
    _sx = sx;
    _sy = sy;
  }

  void _advance(double w, double h, bool reducedMotion) {
    final t = _t;
    final now = elapsed + _M.step;
    elapsed = now;
    final a = reducedMotion ? pull * 0.4 : pull;
    final hh = home;
    final hush = holding ? _M.hush : 0.0;
    final fx = fingerX;
    final fy = fingerY;
    final maxSpeed = _M.cruise + (_M.rush - _M.cruise) * a;
    const sight2 = _M.sight * _M.sight;
    const space2 = _M.space * _M.space;
    final s = sync;
    for (var i = 0; i < n; i++) {
      final px = x[i];
      final py = y[i];
      final pvx = vx[i];
      final pvy = vy[i];
      var sepX = 0.0,
          sepY = 0.0,
          aliX = 0.0,
          aliY = 0.0,
          cohX = 0.0,
          cohY = 0.0;
      var seen = 0.0;
      // Everyone within `sight` (Swift bins by sight-sized cells first; the set is the same).
      for (var j = 0; j < n; j++) {
        if (j == i) continue;
        final dx = px - x[j];
        final dy = py - y[j];
        final d2 = dx * dx + dy * dy;
        if (d2 > sight2 || d2 < 1e-6) continue;
        seen += 1;
        aliX += vx[j];
        aliY += vy[j];
        cohX += x[j];
        cohY += y[j];
        if (d2 < space2) {
          sepX += dx / d2;
          sepY += dy / d2;
        }
      }
      var ax = 0.0;
      var ay = 0.0;
      final flock = 1 - 0.6 * a;
      if (sepX != 0 || sepY != 0) {
        _steer(sepX, sepY, pvx, pvy, maxSpeed);
        ax += _sx * _M.separate;
        ay += _sy * _M.separate;
      }
      if (seen > 0) {
        _steer(aliX / seen, aliY / seen, pvx, pvy, maxSpeed);
        ax += _sx * _M.align * flock;
        ay += _sy * _M.align * flock;
        _steer(cohX / seen - px, cohY / seen - py, pvx, pvy, maxSpeed);
        ax += _sx * _M.cohere * flock;
        ay += _sy * _M.cohere * flock;
      }
      // Wander: a heading that drifts on two slow sines of its own.
      final heading =
          t.wanderA[i] +
          1.7 * math.sin(2 * _M.w0 * now + t.wanderB[i]) +
          0.9 * math.sin(5 * _M.w0 * now + t.wanderA[i]);
      _steer(math.cos(heading), math.sin(heading) * 0.7, pvx, pvy, _M.cruise);
      ax += _sx * _M.wander * (1 - a);
      ay += _sy * _M.wander * (1 - a);
      // Stay over the meadow.
      if (py < _M.bandTop * h) ay += (_M.bandTop * h - py) * _M.edgePush;
      if (py > _M.bandBottom * h) ay -= (py - _M.bandBottom * h) * _M.edgePush;
      if (px < _M.margin) ax += (_M.margin - px) * _M.edgePush;
      if (px > w - _M.margin) ax -= (px - (w - _M.margin)) * _M.edgePush;
      // Orbit the finger, each on its own radius.
      if (a > 0.001 && hush == 0) {
        final dx = px - fx;
        final dy = py - fy;
        final l = math.sqrt(dx * dx + dy * dy);
        final r = l == 0 ? 1.0 : l;
        final spin = t.spin[i];
        final radial = math.max(
          -_M.rush,
          math.min(_M.rush, (t.orbit[i] - r) * 2.4),
        );
        final wantX = (-dy / r) * _M.orbitSpeed * spin + (dx / r) * radial;
        final wantY = (dx / r) * _M.orbitSpeed * spin + (dy / r) * radial;
        ax += (wantX - pvx) * 3 * a;
        ay += (wantY - pvy) * 3 * a;
      } else if (hush > 0) {
        // Held still: only the far ones drift in, so the swarm stays spread for the wave.
        final dx = fx - px;
        final dy = fy - py;
        final l = math.sqrt(dx * dx + dy * dy);
        final r = l == 0 ? 1.0 : l;
        final inward = math.max(0.0, r - _M.heldReach) * 0.6;
        ax += dx / r * inward;
        ay += dy / r * inward;
      }
      ax -= pvx * hush;
      ay -= pvy * hush;
      // Held home: a critically damped spring to the hovering spot.
      if (hh > 0.001) {
        final kx = t.bobXK[i] * _M.w0;
        final ky = t.bobYK[i] * _M.w0;
        final tx = t.homeX[i] * w + t.bobX[i] * math.sin(kx * now + t.bobXP[i]);
        final ty = t.homeY[i] * h + t.bobY[i] * math.sin(ky * now + t.bobYP[i]);
        final tvx = t.bobX[i] * kx * math.cos(kx * now + t.bobXP[i]);
        final tvy = t.bobY[i] * ky * math.cos(ky * now + t.bobYP[i]);
        const o = _M.homeOmega;
        final hx = o * o * (tx - px) + 2 * o * (tvx - pvx);
        final hy = o * o * (ty - py) + 2 * o * (tvy - pvy);
        ax = ax * (1 - hh) + hx * hh;
        ay = ay * (1 - hh) + hy * hh;
      }
      var nvx = pvx + ax * _M.step;
      var nvy = pvy + ay * _M.step;
      // A flick may throw them faster for a moment; drag brings them back under the cap.
      final speed = math.sqrt(nvx * nvx + nvy * nvy);
      final cap = maxSpeed + (1000 - maxSpeed) * hh;
      if (speed > cap) {
        final k = math.max(cap / speed, math.exp(-3 * _M.step));
        nvx *= k;
        nvy *= k;
      }
      vx[i] = nvx;
      vy[i] = nvy;
      x[i] = px + nvx * _M.step;
      y[i] = py + nvy * _M.step;
      // Blink drift: pulled towards the travelling wave while synced, back to its own rhythm after.
      final own = t.blinkP[i] + (t.blinkK[i] / _M.loop) * now;
      var d = drift[i];
      if (s > 0.001) {
        final ddx = px - syncX;
        final ddy = py - syncY;
        final dist = math.sqrt(ddx * ddx + ddy * ddy);
        final wave =
            _M.syncRate * now -
            dist / (_M.waveSpeed / _M.syncRate) * _M.syncRate;
        d +=
            (s * _M.syncPull * math.sin(_M.tau * (wave - own - d))) /
            _M.tau *
            _M.step;
      }
      // JavaScript's Math.round: halves go up.
      d -= (1 - s) * _M.driftBack * (d - (d + 0.5).floorToDouble()) * _M.step;
      drift[i] = d;
    }

    // The grass under the swarm bends with the fireflies passing low over it.
    final push = _push;
    push.fillRange(0, push.length, 0);
    for (var i = 0; i < n; i++) {
      final low = _M.clamp01((y[i] - h * 0.6) / (h * 0.2));
      if (low <= 0) continue;
      final k = _cell(x[i] / _M.bucket);
      if (k < 0 || k >= bend.length) continue;
      push[k] += vx[i] * low * _M.bendGain;
    }
    for (var k = 0; k < bend.length; k++) {
      final left = k > 0 ? push[k - 1] : 0.0;
      final right = k + 1 < push.length ? push[k + 1] : 0.0;
      final target = math.max(
        -_M.bendMax,
        math.min(_M.bendMax, push[k] + 0.4 * (left + right)),
      );
      _bendSpeed[k] +=
          (-_M.bendOmega * _M.bendOmega * (bend[k] - target) -
              2 * _M.bendDamping * _M.bendOmega * _bendSpeed[k]) *
          _M.step;
      bend[k] += _bendSpeed[k] * _M.step;
    }
  }

  bool _sHold = false;

  /// Where autoPlay's finger is at [t] s into the loop (false while it is up) into [_sx], [_sy], and
  /// whether it is held still into [_sHold].
  bool _scriptFinger(double t, double w, double h) {
    final eight = (t - _M.eightFrom) / _M.eightTime;
    if (eight >= 0 && eight <= 1) {
      final a = eight * _M.tau;
      _sx = w * (0.5 + _M.eightWidth * math.sin(a));
      _sy = h * (_M.eightY + _M.eightHeight * math.sin(2 * a));
      _sHold = false;
      return true;
    }
    final swipe = (t - _M.eightFrom - _M.eightTime) / _M.swipeTime;
    if (swipe > 0 && swipe <= 1) {
      final e = swipe * swipe;
      _sx = w * (0.5 + (_M.swipeToX - 0.5) * e);
      _sy = h * (_M.eightY + (_M.swipeToY - _M.eightY) * e);
      _sHold = false;
      return true;
    }
    final press = (t - _M.pressFrom) / _M.pressTime;
    if (press >= 0 && press <= 1) {
      _sx = w * _M.pressAtX;
      _sy = h * _M.pressAtY;
      _sHold = t - _M.pressFrom > _M.holdTime;
      return true;
    }
    return false;
  }

  /// Throws every firefly away from (ox, oy), harder the closer it is, a little along (dx, dy).
  void scatter(
    double ox,
    double oy,
    double dx,
    double dy, {
    required bool reducedMotion,
  }) {
    final ll = math.sqrt(dx * dx + dy * dy);
    final l = ll == 0 ? 1.0 : ll;
    for (var i = 0; i < n; i++) {
      final px = x[i] - ox;
      final py = y[i] - oy;
      final rr = math.sqrt(px * px + py * py);
      final r = rr == 0 ? 1.0 : rr;
      final power =
          _M.blast * math.exp(-r / _M.blastReach) * (reducedMotion ? 0.3 : 1);
      vx[i] += px / r * power + dx / l * power * 0.35;
      vy[i] += py / r * power + dy / l * power * 0.35;
    }
    pull = 0;
  }

  void _startSync(double sx, double sy) {
    holding = true;
    syncX = sx;
    syncY = sy;
  }

  void _touched() {
    hold = _M.resume;
    home = 0;
    if (autoFinger) {
      autoFinger = false;
      holding = false;
    }
  }

  // MARK: touches

  /// A touch gathers the swarm round the finger at once; a long press (0.45 s within 14 pt) syncs
  /// the blinking. Returns true when a new touch began (for the light haptic).
  bool touchDown(double now, double px, double py) {
    touchStart = now;
    touchFromX = px;
    touchFromY = py;
    panning = false;
    pressFailed = false;
    pressed = false;
    _touched();
    fingerDown = true;
    touchMoved(px, py);
    return true;
  }

  void touchMoved(double px, double py) {
    touchAtX = px;
    touchAtY = py;
    fingerX = px;
    fingerY = py;
    final dx = px - touchFromX;
    final dy = py - touchFromY;
    final moved = math.sqrt(dx * dx + dy * dy);
    if (moved >= 2) panning = true;
    if (moved > _M.holdSlop) pressFailed = true;
  }

  /// A release faster than 900 pt/s after a drag scatters the swarm; returns true then.
  bool touchUp(
    double px,
    double py,
    double velX,
    double velY, {
    required bool reducedMotion,
  }) {
    final speed = math.sqrt(velX * velX + velY * velY);
    var flung = false;
    if (panning && speed > _M.flick && !holding) {
      scatter(px, py, velX, velY, reducedMotion: reducedMotion);
      flung = true;
    }
    fingerDown = false;
    holding = false;
    touchStart = null;
    panning = false;
    return flung;
  }

  /// A cancelled touch: lift the finger so autoPlay can come back.
  void touchCancelled() {
    fingerDown = false;
    holding = false;
    touchStart = null;
    panning = false;
  }
}
