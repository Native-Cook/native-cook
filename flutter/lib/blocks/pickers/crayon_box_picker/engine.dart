import 'dart:math' as math;

import 'art.dart';
import 'motion.dart';

typedef _M = CbpMotion;

enum CbpMode { auto, user, back, still }

/// The pull's motion after release: held, a short timing to fully out, or a spring back.
enum _PullKind { fixed, tween, spring }

/// The loop clock and the user's pick, stepped once a frame.
class CbpEngine {
  static const returnFor = .8;

  bool autoEnabled = false;
  bool reduced = false;
  bool artReady = false;
  double now = 0;
  double loopT = 0;
  CbpMode mode = CbpMode.still;
  double _modeAt = 0;
  double lastTouch = -100;
  bool touching = false;
  int active = -1;
  _PullKind _pullKind = _PullKind.fixed;
  double _pullFrom = 0, _pullStart = 0;
  double wobble = 0;
  double releaseAt = -100;
  bool _freed = false;

  /// The chosen colour (from, to, since) and the swatch (old, new, since).
  (int, int, double) _colourState = (_M.restColour, _M.restColour, -100);
  (int, int, double) _swatchState = (_M.restColour, _M.restColour, -100);

  void setMode({required bool auto, required bool reduced}) {
    autoEnabled = auto;
    this.reduced = reduced;
    if (mode != CbpMode.user) mode = auto ? CbpMode.auto : CbpMode.still;
  }

  void _fixPull(double v) {
    _pullKind = _PullKind.fixed;
    _pullFrom = v;
  }

  double pull(double t) {
    switch (_pullKind) {
      case _PullKind.fixed:
        return _pullFrom;
      case _PullKind.tween:
        return _pullFrom +
            (1 - _pullFrom) *
                _M.easeInOut(_M.seg(t, _pullStart, _pullStart + .12));
      case _PullKind.spring:
        // Damping ratio 0.7, settling in about 0.4 s.
        final u = math.max(0.0, t - _pullStart);
        const zeta = .7, w0 = 16.4;
        final wd = w0 * math.sqrt(1 - zeta * zeta);
        return _pullFrom *
            math.exp(-zeta * w0 * u) *
            (math.cos(wd * u) + zeta * w0 / wd * math.sin(wd * u));
    }
  }

  bool _pullSettled(double t) => switch (_pullKind) {
    _PullKind.fixed => true,
    _PullKind.tween => t > _pullStart + .12,
    _PullKind.spring => t > _pullStart + 1,
  };

  void step(double dt) {
    if (!artReady) return;
    final t = now + dt;
    now = t;
    if (mode == CbpMode.auto) {
      loopT = (loopT + dt) % _M.loop;
      if (_M.loop - loopT < 1e-9) loopT = 0;
    }
    final r = releaseAt;
    if (r > 0 && t >= r + 2.25) {
      active = -1;
      releaseAt = -100;
      _fixPull(0);
      lastTouch = t;
    }
    if (r < 0 &&
        active >= 0 &&
        !touching &&
        _pullSettled(t) &&
        pull(t).abs() < .004)
      active = -1;
    wobble *= math.exp(-dt * 5);
    if (mode == CbpMode.user &&
        autoEnabled &&
        !touching &&
        active < 0 &&
        t - lastTouch > 2) {
      mode = CbpMode.back;
      _modeAt = t;
    }
    if (mode == CbpMode.back && t - _modeAt >= returnFor) {
      mode = CbpMode.auto;
      loopT = 0;
    }
  }

  bool get wantsFrames => switch (mode) {
    CbpMode.auto || CbpMode.back => true,
    CbpMode.still => false,
    CbpMode.user =>
      autoEnabled ||
          touching ||
          active >= 0 ||
          !_pullSettled(now) ||
          now - lastTouch < 1 ||
          now < _colourState.$3 + .5,
  };

  double get returnK => mode == CbpMode.back
      ? _M.easeInOut(_M.seg(now, _modeAt, _modeAt + returnFor))
      : 0;

  /// The colour's name: (from, to, roll 0..1).
  CbpColour get colour {
    switch (mode) {
      case CbpMode.auto:
        return _M.loopColour(loopT);
      case CbpMode.still:
        return (_M.restColour, _M.restColour, 1);
      case CbpMode.back:
        final c = _colourState;
        return c.$2 == _M.restColour
            ? (c.$2, c.$2, 1)
            : (c.$2, _M.restColour, returnK);
      case CbpMode.user:
        final c = _colourState;
        return (c.$1, c.$2, _M.easeInOut(_M.seg(now, c.$3, c.$3 + .35)));
    }
  }

  /// The user's pick, its phase now, and the swatches.
  (int, CbpPhase, CbpSwatch) userFrame() {
    final t = now;
    final CbpPhase phase;
    if (releaseAt > 0 && t >= releaseAt) {
      final r = releaseAt;
      phase = _M.pickPhase([
        r - 1,
        r,
        r + .35,
        r + 1.35,
        r + 1.85,
        r + 2.25,
      ], t);
    } else {
      phase = CbpPhase(1, pull(t), wobble);
    }
    final sw = _swatchState;
    final prog = _M.seg(t, sw.$3, sw.$3 + 1.0);
    return (active, phase, (sw.$1, 1 - prog, sw.$2, prog));
  }

  /// The loop hands over: the colour and swatch it shows become the user's.
  void _takeOver() {
    final t = now;
    lastTouch = t;
    if (mode == CbpMode.user) return;
    var shown = _M.restColour;
    if (mode == CbpMode.auto) {
      final c = _M.loopColour(loopT);
      shown = c.$3 >= .5 ? c.$2 : c.$1;
      final s = _M.loopSwatch(loopT);
      final sw = s.$4 >= .5 ? s.$3 : s.$1;
      _swatchState = (sw, sw, -100);
    } else {
      _swatchState = (_M.restColour, _M.restColour, -100);
    }
    _colourState = (shown, shown, -100);
    active = -1;
    releaseAt = -100;
    _fixPull(0);
    mode = CbpMode.user;
  }

  /// A finger comes down at a point; true when it is on a crayon.
  bool begin(double x, double y, CbpGeo g) {
    if (releaseAt > 0) return false;
    final i = g.crayonAt(x, y);
    if (i < 0) return false;
    _takeOver();
    touching = true;
    active = i;
    _freed = false;
    return true;
  }

  /// The finger has moved; true when the crayon has just come free (a tick).
  bool move(double translationY, double velocityX, CbpGeo g) {
    if (!touching || active < 0) return false;
    final s = g.slot(active);
    final out = g.cl - s.$4 + 6;
    // Friction inside the box, rubber-band once it is fully out.
    final raw = math.max(0.0, -translationY * .85);
    final over = math.max(0.0, raw - out);
    final shown = raw <= out ? raw : out + over / (1 + over / 60);
    _fixPull(shown / out);
    wobble = (wobble * .7 + velocityX * .0012).clamp(-1.0, 1.0);
    lastTouch = now;
    if (!_freed && raw >= out) {
      _freed = true;
      return true;
    }
    return false;
  }

  /// The finger lifts; true when the crayon is picked.
  bool end() {
    try {
      if (active < 0 || !touching) return false;
      final t = now;
      final cur = _colourState;
      final shown = _M.seg(t, cur.$3, cur.$3 + .35) >= .5 ? cur.$2 : cur.$1;
      final p = pull(t);
      if (p >= .75) {
        if (reduced) {
          _colourState = (shown, active, t - 1);
          _swatchState = (shown, active, t - 2);
          _fixPull(0);
          return true;
        }
        // Finish coming out (0.12 s), then the pick runs from its release.
        final r = t + .12;
        _pullKind = _PullKind.tween;
        _pullFrom = p;
        _pullStart = t;
        releaseAt = r;
        _swatchState = (_swatchState.$2, active, r + .35);
        _colourState = (shown, active, r + 1.35);
        return true;
      }
      _pullKind = _PullKind.spring;
      _pullFrom = p;
      _pullStart = t;
      return false;
    } finally {
      touching = false;
      lastTouch = now;
    }
  }
}
