import 'dart:math' as math;

import 'motion.dart';

typedef _M = RgrMotion;

/// A button's press scale (ReededGlassRevealDriver.Press): a quick squeeze while held, an exact
/// damped spring on release (a quadratic ease under Reduce Motion).
class RgrPress {
  double value = 1, from = 1, target = 1, velocity = 0, elapsed = 0;
  bool held = false, reduced = false;
  double initialEnergy = 0;

  void begin(bool reduce) {
    held = true;
    reduced = reduce;
    from = value;
    target = reduce ? .82 : .96;
    elapsed = 0;
    velocity = 0;
  }

  void end(bool reduce) {
    held = false;
    reduced = reduce;
    from = value;
    target = 1;
    elapsed = 0;
    if (velocity < 0) velocity = 0;
    initialEnergy =
        .5 * 322.3 * (value - 1) * (value - 1) + .5 * velocity * velocity;
  }

  void step(double dt) {
    elapsed += dt;
    if (held) {
      value = from + (target - from) * _M.bezier(.23, 1, .32, 1, elapsed / .1);
    } else if (reduced) {
      final t = _M.clamp(elapsed / .16);
      final k = t < .5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
      value = from + (1 - from) * k;
    } else {
      final w = math.sqrt(322.3),
          z = 30.5 / (2 * w),
          wd = w * math.sqrt(1 - z * z);
      final a = value - 1, b = (velocity + z * w * a) / wd;
      final e = math.exp(-z * w * dt),
          c = math.cos(wd * dt),
          s = math.sin(wd * dt);
      value = 1 + e * (a * c + b * s);
      velocity = e * (-z * w * (a * c + b * s) + wd * (-a * s + b * c));
      final energy =
          .5 * 322.3 * (value - 1) * (value - 1) + .5 * velocity * velocity;
      if (initialEnergy == 0 || energy / initialEnergy <= 6e-9) {
        value = 1;
        velocity = 0;
      }
    }
  }

  bool get settled => !held && value == 1 && velocity == 0;

  void reset() {
    value = from = target = 1;
    velocity = elapsed = initialEnergy = 0;
    held = reduced = false;
  }
}

/// ReededGlassRevealDriver.swift without the display link: [tick] is fed by the widget's ticker.
/// It plays the analytic loop until a touch takes over, then runs the live solver; 2 s after the
/// last touch the glass returns to rest and the loop starts again.
class RgrEngine {
  final look = RgrLook();
  bool revealed = false, targetRevealed = false;
  double swapHeld = 1, plusHeld = 1, contentOpacity = 0;

  bool _gateDone = false;
  double _gateWait = 0, _appearanceTime = 0;
  int _gateSmooth = 0;

  void Function()? onReveal, onMask;

  /// Haptic cues: 0 press, 1 rib tick, 2 edge, 3 revealed, 4 masked.
  void Function(int kind)? onCue;

  /// Spoken announcements (the number shown or hidden).
  void Function(String message)? onAnnounce;

  RgrGeo g = RgrGeo(402);
  late RgrLive live = RgrLive(g);
  bool auto = false, reduce = false, playing = false, haptics = true;
  double loopT = 0, clock = 0, autoMask = 8;
  double _touchedAt = -1e9, _revealedAt = -1e9;
  double? pin;
  double _startX = 0, _frontStart = 0;
  bool _dragged = false, _fingerDown = false, _command = false;
  bool _configured = false;
  double _lastCue = -double.infinity, _lastTick = -double.infinity;
  final swapPress = RgrPress(), plusPress = RgrPress();

  void configure({
    required double width,
    required bool auto,
    required bool reduce,
    double? pin,
    bool haptics = true,
    double autoMask = 8,
  }) {
    this.haptics = haptics;
    this.autoMask = autoMask;
    if (_configured &&
        g.width == width &&
        this.auto == auto &&
        this.reduce == reduce &&
        this.pin == pin) {
      return;
    }
    _configured = true;
    this.auto = auto;
    this.reduce = reduce;
    this.pin = pin;
    if (g.width != width) g = RgrGeo(width);
    live.reset(g);
    loopT = 0;
    playing = auto && !reduce;
    revealed = false;
    targetRevealed = false;
    _fingerDown = false;
    swapPress.reset();
    plusPress.reset();
    swapHeld = plusHeld = 1;
    _M.timeline(pin ?? 0, g, look);
    _gateDone = pin != null;
    _gateWait = 0;
    _gateSmooth = 0;
    _appearanceTime = 0;
    contentOpacity = pin == null ? 0 : 1;
    if (pin != null) {
      final t = _M.wrap(pin);
      revealed = t >= 3.46 && t < 6.5;
      targetRevealed = look.front >= (g.front0 + g.front1) / 2;
    } else if (reduce) {
      // Swift's live model at rest under Reduce Motion.
      _M.liveLook(live, look);
    }
  }

  /// Whether the clock has to keep running.
  bool get moving {
    if (pin != null) return false;
    if (!_gateDone || contentOpacity < 1 || playing) return true;
    if (_command || _fingerDown) return true;
    final idle =
        !live.touching &&
        live.mode != RgrMode.drag &&
        live.mode != RgrMode.sweep &&
        live.mode != RgrMode.hold;
    if (auto && !reduce) return true;
    if (idle && live.revealed && autoMask > 0) return true;
    return !(idle &&
        _M.atRest(live, g) &&
        swapPress.settled &&
        plusPress.settled);
  }

  void tick(double elapsed) {
    elapsed = math.max(0, elapsed);
    final dt = math.min(elapsed, .05);
    if (pin != null) return;
    if (!_gateDone) {
      _gateWait += elapsed;
      _gateSmooth = elapsed < .04 ? _gateSmooth + 1 : 0;
      _gateDone = _gateSmooth >= 8 && _gateWait > .3;
      if (!_gateDone) {
        loopT = 0;
        if (playing) _M.timeline(0, g, look);
        return;
      }
    }
    // FadeIn.duration(220): withTiming's default in-out quadratic.
    if (contentOpacity < 1) {
      final p = _M.clamp(_appearanceTime / .22);
      contentOpacity = p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
      _appearanceTime += elapsed;
    }
    clock += elapsed;
    swapPress.step(dt);
    plusPress.step(dt);
    swapHeld = swapPress.value;
    plusHeld = plusPress.value;
    if (_command) {
      _command = false;
      _takeOver();
      final to = live.target >= g.front1 - 1 ? g.front0 : g.front1;
      if (reduce) {
        live.target = to;
      } else if ((to - live.fx).abs() > 1) {
        _M.startSweep(live, g, to);
      }
      _touchedAt = clock;
    }
    if (playing) {
      loopT = _M.wrap(loopT + elapsed);
      _M.timeline(loopT, g, look);
      revealed = loopT >= 3.46 && loopT < 6.5;
      targetRevealed = look.front >= (g.front0 + g.front1) / 2;
      return;
    }
    final ev = _M.step(live, dt, g, reduce, clock);
    if (ev & RgrMotion.evEdge != 0) {
      _cue(2);
    } else if (ev & RgrMotion.evTick != 0) {
      _cue(1);
    }
    if (ev & RgrMotion.evRevealed != 0) {
      _revealedAt = clock;
      revealed = true;
      _cue(3);
      onReveal?.call();
      onAnnounce?.call('Bank Account, number 4829 1730 2644');
    }
    if (ev & RgrMotion.evMasked != 0) {
      revealed = false;
      _cue(4);
      onMask?.call();
      onAnnounce?.call('Bank Account, number hidden, ending 2644');
    }
    final idle =
        !live.touching &&
        live.mode != RgrMode.drag &&
        live.mode != RgrMode.sweep &&
        live.mode != RgrMode.hold;
    if (auto && !reduce) {
      if (!live.touching &&
          live.mode == RgrMode.spring &&
          live.peek < .02 &&
          clock - _touchedAt >= 2) {
        if (live.target != g.front0) {
          live.mode = RgrMode.spring;
          live.target = g.front0;
        }
        if (_M.atRest(live, g)) {
          live.reset(g);
          loopT = 0;
          playing = true;
          _M.timeline(0, g, look);
          revealed = false;
          return;
        }
      }
    } else if (idle &&
        live.revealed &&
        autoMask > 0 &&
        clock - _revealedAt > autoMask &&
        clock - _touchedAt > 2) {
      if (reduce) {
        live.target = g.front0;
      } else if (live.target != g.front0) {
        _M.startSweep(live, g, g.front0);
      }
    }
    _M.liveLook(live, look);
    targetRevealed = live.target >= g.front1 - 1;
  }

  void _takeOver() {
    if (playing) {
      _M.fromTimeline(loopT, g, live);
      playing = false;
    }
  }

  void begin(double x) {
    if (pin != null) return;
    _takeOver();
    _fingerDown = true;
    live
      ..touching = true
      ..touchX = x
      ..mode = RgrMode.hold
      ..fv = 0
      ..dragged = false
      ..holdT = 0
      ..peekRel = -1;
    _startX = x;
    _frontStart = live.fx;
    _dragged = false;
    _touchedAt = clock;
    _cue(0);
  }

  void move(double x, double translation, double velocity) {
    if (!_fingerDown) return;
    live.touchX = x;
    final dx = x - _startX;
    if (live.peek <= .3) {
      if (!reduce) {
        final dead = live.fx <= g.front0 + 1 && !live.revealed ? 12.0 : 6.0;
        if (!_dragged && dx.abs() > dead) {
          if (live.fx <= g.front0 + 1 && !live.revealed) {
            live.flip = _startX > g.width * .5 && dx < 0;
          }
          live.dragged = true;
          live.peek = 0;
          _dragged = true;
        }
        if (_dragged || dx.abs() > dead) {
          _M.drag(live, g, _frontStart, translation, velocity);
        }
      } else if (!_dragged && dx.abs() > 6) {
        live.dragged = true;
        _dragged = true;
      }
    }
    _touchedAt = clock;
  }

  void end(double velocity, {required bool success}) {
    if (!_fingerDown) return;
    _fingerDown = false;
    _M.finish(live, g, _dragged, velocity, reduce, success);
    _touchedAt = clock;
  }

  void holdButton(bool plus, {bool feedback = true}) {
    if (pin != null) return;
    _takeOver();
    live
      ..touching = true
      ..touchX = -1e9
      ..mode = RgrMode.hold
      ..fv = 0
      ..dragged = true;
    targetRevealed = live.target >= g.front1 - 1;
    _touchedAt = clock;
    (plus ? plusPress : swapPress).begin(reduce);
    if (feedback) _cue(0);
  }

  void releaseButton(bool plus) {
    if (pin != null) return;
    live
      ..touching = false
      ..mode = RgrMode.spring
      ..dragged = false;
    _touchedAt = clock;
    (plus ? plusPress : swapPress).end(reduce);
  }

  void toggle() {
    if (pin != null) return;
    _command = true;
  }

  void _cue(int kind) {
    if (!haptics) return;
    final isTick = kind == 1;
    if (clock - (isTick ? _lastTick : _lastCue) < (isTick ? .06 : .04)) return;
    if (isTick) {
      _lastTick = clock;
    } else {
      _lastCue = clock;
    }
    onCue?.call(kind);
  }
}
