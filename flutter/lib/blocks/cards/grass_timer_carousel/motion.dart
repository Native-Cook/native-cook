import 'dart:math' as math;

/// Reference-space geometry (402 pt wide design) of the morphing aperture.
class GrassTimerCarouselRect {
  const GrassTimerCarouselRect(
    this.x,
    this.y,
    this.width,
    this.height,
    this.cornerRadius,
  );
  final double x, y, width, height, cornerRadius;
}

enum GrassTimerCarouselPhase { idle, pressing, morphing, active, returning }

abstract final class GrassTimerCarouselTiming {
  static const loop = 8.0;
  static const quickTapDuration = .16;
  static const holdDuration = .65;
  static const morphDuration = .80;
  static const returnDuration = .75;
  static const reducedFadeDuration = .15;
  static const grassDuration = 8 * 60 * 60;
  static const quietDuration = 24 * 60 * 60;
  static const carouselSpacing = 249.0;
  static const carouselSettleDuration = .65;
  static const restingCard = GrassTimerCarouselRect(14, 0, 232, 327, 36);
  static const timerAperture = GrassTimerCarouselRect(50, 50, 302, 302, 151);
}

abstract final class GrassTimerCarouselMath {
  static double clamp(double v, [double lower = 0, double upper = 1]) =>
      v < lower ? lower : (v > upper ? upper : v);

  static double _bezier(double t, double p1, double p2) {
    final i = 1 - t;
    return 3 * i * i * t * p1 + 3 * i * t * t * p2 + t * t * t;
  }

  static double cubicBezier(
    double progress,
    double x1,
    double y1,
    double x2,
    double y2,
  ) {
    final x = clamp(progress);
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 18; i++) {
      final t = (low + high) * .5;
      if (_bezier(t, x1, x2) < x) {
        low = t;
      } else {
        high = t;
      }
    }
    return _bezier((low + high) * .5, y1, y2);
  }

  static double strongOut(double p) => cubicBezier(p, .23, 1, .32, 1);
  static double strongInOut(double p) => cubicBezier(p, .77, 0, .175, 1);
  static double linear(double p) => p;

  static double springBack(double elapsed, double initial) {
    if (elapsed <= 0) return initial;
    const omega = 15.7, damping = .8;
    final damped = omega * math.sqrt(1 - damping * damping);
    return math.max(
      0,
      initial *
          math.exp(-damping * omega * elapsed) *
          (math.cos(damped * elapsed) +
              damping * omega / damped * math.sin(damped * elapsed)),
    );
  }
}

/// Every value the hero draws, as one frame (GrassTimerCarouselFrame.swift). Mutable and reused.
class GrassTimerCarouselFrame {
  GrassTimerCarouselPhase phase = GrassTimerCarouselPhase.idle;
  int selectedCard = 0;
  double apX = 14, apY = 0, apW = 232, apH = 327, apR = 36;
  double morph = 0, pressProgress = 0, chipScale = 1, imageParallax = 0;
  double secondCardOpacity = 1, copyOpacity = 1, timerOpacity = 0;
  double ringOpacity = 0, ringProgress = 0, landingHighlightOpacity = 0;
  int remainingSeconds = GrassTimerCarouselTiming.grassDuration;
  int activationSequence = 0, selectionSequence = 0;
  double carouselOffset = 0, neighborCardX = 263;

  void make({
    required GrassTimerCarouselPhase phase,
    required int selectedCard,
    required double morph,
    required double press,
    required double timerVisible,
    required double elapsed,
    required double landing,
    required int activationSequence,
    required double carouselOffset,
    required int selectionSequence,
  }) {
    const m = GrassTimerCarouselMath.clamp;
    final p = m(morph);
    final duration = selectedCard == 0
        ? GrassTimerCarouselTiming.grassDuration
        : GrassTimerCarouselTiming.quietDuration;
    const a = GrassTimerCarouselTiming.restingCard;
    const b = GrassTimerCarouselTiming.timerAperture;
    this.phase = phase;
    this.selectedCard = selectedCard;
    apX = a.x + (b.x - a.x) * p;
    apY = a.y + (b.y - a.y) * p;
    apW = a.width + (b.width - a.width) * p;
    apH = a.height + (b.height - a.height) * p;
    apR = a.cornerRadius + (b.cornerRadius - a.cornerRadius) * p;
    this.morph = p;
    pressProgress = m(press);
    chipScale = .97 + .03 * (1 - m(press));
    imageParallax = -4 * m(press);
    secondCardOpacity = 1 - p;
    copyOpacity = (1 - m(p / .4)) * (1 - timerVisible);
    timerOpacity = timerVisible;
    ringOpacity = p == 0 ? 0 : timerVisible;
    ringProgress = p == 0 ? 0 : math.max(0, 1 - elapsed / duration);
    landingHighlightOpacity = landing;
    remainingSeconds = math.max(0, duration - elapsed.floor());
    this.activationSequence = activationSequence;
    this.carouselOffset = carouselOffset;
    neighborCardX =
        (selectedCard == 0 ? 263 : -235) +
        carouselOffset +
        (selectedCard == 0 ? 1 : -1) * 160 * p;
    this.selectionSequence = selectionSequence;
  }

  static double timerVisibility(double morph) =>
      GrassTimerCarouselMath.clamp((morph - .6) / .4);

  /// The deterministic 8 s demo: hold the chip, the card becomes the timer, it counts, it returns.
  void demo(double elapsed, [int selectedCard = 0]) {
    const loop = GrassTimerCarouselTiming.loop;
    final r = elapsed % loop;
    final time = r >= 0 ? r : r + loop;
    double press, morph, active;
    GrassTimerCarouselPhase phase;
    if (time < 1.6) {
      press = morph = active = 0;
      phase = GrassTimerCarouselPhase.idle;
    } else if (time < 1.72) {
      press = morph = active = 0;
      phase = GrassTimerCarouselPhase.pressing;
    } else if (time < 2.25) {
      press = (time - 1.72) / .53;
      morph = active = 0;
      phase = GrassTimerCarouselPhase.pressing;
    } else if (time < 3.05) {
      press = 1;
      morph = GrassTimerCarouselMath.strongInOut((time - 2.25) / .8);
      active = 0;
      phase = GrassTimerCarouselPhase.morphing;
    } else if (time < 6.45) {
      press = morph = 1;
      active = time - 3.05;
      phase = GrassTimerCarouselPhase.active;
    } else if (time < 7.2) {
      press = 0;
      morph = 1 - GrassTimerCarouselMath.strongOut((time - 6.45) / .75);
      active = 3.4;
      phase = GrassTimerCarouselPhase.returning;
    } else {
      press = morph = active = 0;
      phase = GrassTimerCarouselPhase.idle;
    }
    final anticipation = time >= 1.6 && time < 1.72
        ? GrassTimerCarouselMath.strongOut((time - 1.6) / .12)
        : 0.0;
    make(
      phase: phase,
      selectedCard: selectedCard,
      morph: morph,
      press: press,
      timerVisible: timerVisibility(morph),
      elapsed: active,
      landing: phase == GrassTimerCarouselPhase.active
          ? math.max(0, 1 - active / .18)
          : 0,
      activationSequence: 0,
      carouselOffset: 0,
      selectionSequence: 0,
    );
    chipScale = 1 - anticipation * .03;
  }
}

enum GrassTimerCarouselCadence { stopped, animation, seconds }

class _Transition {
  double from = 0, to = 0, startedAt = 0, duration = .001;
  double Function(double) curve = GrassTimerCarouselMath.linear;
  void set(
    double from,
    double to,
    double at,
    double duration,
    double Function(double) curve,
  ) {
    this.from = from;
    this.to = to;
    startedAt = at;
    this.duration = duration;
    this.curve = curve;
  }

  double value(double now) =>
      from +
      (to - from) *
          curve(GrassTimerCarouselMath.clamp((now - startedAt) / duration));
  bool finished(double now) => now - startedAt >= duration;
}

class _Spring {
  _Spring(this.from, this.to, this.velocity, this.startedAt);
  final double from, to, velocity;
  double startedAt;
  static const _omega = 15.7, _damping = .8;
  static final _damped = _omega * math.sqrt(1 - _damping * _damping);

  double value(double now) {
    final e = math.max(0.0, now - startedAt), d = from - to;
    final s = (velocity + _damping * _omega * d) / _damped;
    return to +
        math.exp(-_damping * _omega * e) *
            (d * math.cos(_damped * e) + s * math.sin(_damped * e));
  }

  double velocityAt(double now) {
    final e = math.max(0.0, now - startedAt), d = from - to;
    const decay = _damping * _omega;
    final s = (velocity + decay * d) / _damped;
    final c = math.cos(_damped * e), sn = math.sin(_damped * e);
    return math.exp(-decay * e) *
        (-decay * (d * c + s * sn) + (-d * _damped * sn + s * _damped * c));
  }
}

/// Gesture and lifecycle state; rendering stays a pure function of time
/// (GrassTimerCarouselController.swift, ported line for line).
class GrassTimerCarouselController {
  final _transition = _Transition();
  double? _holdStartedAt, _releaseStartedAt, _activeStartedAt;
  double _releaseProgress = 0;
  double? _demoOrigin, _interruptedAt;
  bool _quiet = false, _autoPlay = false, _resumeDemoAfterReturn = false;
  double _carouselOffset = 0;
  _Spring? _carouselSpring;

  GrassTimerCarouselPhase phase = GrassTimerCarouselPhase.idle;
  int selectedCard = 0;
  bool isFingerDown = false, isCarouselDragging = false;
  int activationSequence = 0, selectionSequence = 0;

  static const _idle = GrassTimerCarouselPhase.idle;
  static const _pressing = GrassTimerCarouselPhase.pressing;
  static const _morphing = GrassTimerCarouselPhase.morphing;
  static const _active = GrassTimerCarouselPhase.active;
  static const _returning = GrassTimerCarouselPhase.returning;
  static const _t = GrassTimerCarouselTiming.carouselSpacing;

  final _scratch = GrassTimerCarouselFrame();

  void appear(double now) => _demoOrigin ??= now;

  void autoPlayChanged(bool enabled, double now) {
    _autoPlay = enabled;
    if (phase != _idle || isFingerDown || _quiet) {
      if (!enabled) {
        _demoOrigin = null;
        _resumeDemoAfterReturn = false;
      } else if (!_quiet &&
          (phase == _morphing || phase == _active || phase == _returning)) {
        _interruptedAt = now;
      }
      return;
    }
    _demoOrigin = enabled ? now : null;
    _interruptedAt = null;
  }

  bool beginCarousel(double now) {
    if (!_carouselAvailable(now) || isFingerDown) return false;
    _carouselOffset = _carouselValue(now);
    _carouselSpring = null;
    isCarouselDragging = true;
    _interrupt(now);
    return true;
  }

  void updateCarousel(double translation) {
    if (!isCarouselDragging) return;
    if (selectedCard == 0) {
      if (translation > 0) {
        _carouselOffset = _rubber(translation);
      } else if (translation < -_t) {
        _carouselOffset = -_t + _rubber(translation + _t);
      } else {
        _carouselOffset = translation;
      }
    } else {
      if (translation < 0) {
        _carouselOffset = _rubber(translation);
      } else if (translation > _t) {
        _carouselOffset = _t + _rubber(translation - _t);
      } else {
        _carouselOffset = translation;
      }
    }
  }

  void endCarousel(double translation, double predicted, double now) {
    if (!isCarouselDragging) return;
    updateCarousel(translation);
    isCarouselDragging = false;
    _interruptedAt = now;
    final commits = selectedCard == 0
        ? predicted < -_t * .45 || translation < -_t * .5
        : predicted > _t * .45 || translation > _t * .5;
    final target = commits ? (selectedCard == 0 ? -_t : _t) : 0.0;
    final velocity = GrassTimerCarouselMath.clamp(
      (predicted - translation) / .2,
      -1600,
      1600,
    );
    _carouselSpring = _Spring(_carouselOffset, target, velocity, now);
  }

  void cancelCarousel(double now) {
    if (!isCarouselDragging) return;
    isCarouselDragging = false;
    _interruptedAt = now;
    _carouselSpring = _Spring(_carouselOffset, 0, 0, now);
  }

  void setQuiet(bool quiet, bool autoPlay, double now) {
    if (_quiet == quiet) return;
    _autoPlay = autoPlay;
    if (quiet) {
      if (isFingerDown || phase == _pressing) cancelPress(now);
      if (isCarouselDragging) cancelCarousel(now);
      _releaseStartedAt = null;
      _releaseProgress = 0;
      _demoOrigin = null;
      _interruptedAt = null;
      _resumeDemoAfterReturn = false;
      final current = _morph(now);
      if (phase == _morphing) {
        _transition.set(
          current,
          1,
          now,
          GrassTimerCarouselTiming.reducedFadeDuration,
          GrassTimerCarouselMath.linear,
        );
        _activeStartedAt = now + GrassTimerCarouselTiming.reducedFadeDuration;
      } else if (phase == _returning) {
        _transition.set(
          current,
          0,
          now,
          GrassTimerCarouselTiming.reducedFadeDuration,
          GrassTimerCarouselMath.linear,
        );
      }
    } else if (autoPlay) {
      if (phase == _idle) {
        _demoOrigin = now;
        _interruptedAt = null;
      } else if (phase == _morphing ||
          phase == _active ||
          phase == _returning) {
        _interruptedAt = now;
      }
    }
    _quiet = quiet;
  }

  void beginPress(double now) {
    if (isFingerDown) return;
    final current = _presentationMorph(now);
    isFingerDown = true;
    _interrupt(now);
    if (phase != _idle && phase != _returning) {
      isFingerDown = false;
      return;
    }
    _transition.set(current, current, now, .001, GrassTimerCarouselMath.linear);
    _holdStartedAt = now;
    _releaseStartedAt = null;
    phase = _pressing;
  }

  void endPress(double now, bool reduced) {
    if (!isFingerDown) return;
    isFingerDown = false;
    if (reduced) {
      if (phase == _pressing) activate(now, true);
      return;
    }
    final held = _holdStartedAt;
    if (phase != _pressing || held == null) {
      if (_autoPlay && (phase == _morphing || phase == _active)) {
        _interruptedAt = now;
      }
      return;
    }
    final elapsed = math.max(0.0, now - held);
    if (elapsed <= GrassTimerCarouselTiming.quickTapDuration) {
      activate(now, false);
    } else if (elapsed >= GrassTimerCarouselTiming.holdDuration) {
      _commitHold(now);
    } else {
      cancelPress(now);
    }
  }

  void cancelPress(double now) {
    isFingerDown = false;
    if (phase != _pressing) return;
    final progress = _pressProgress(now);
    final current = _morph(now);
    _holdStartedAt = null;
    _releaseProgress = progress;
    _releaseStartedAt = now;
    _transition.set(
      current,
      0,
      now,
      math.max(.12, current * GrassTimerCarouselTiming.returnDuration),
      GrassTimerCarouselMath.strongOut,
    );
    phase = current > .001 ? _returning : _idle;
  }

  bool activate(double now, bool reduced) {
    if (phase == _active || phase == _morphing) return false;
    final current = _presentationMorph(now);
    isFingerDown = false;
    _interrupt(now);
    _holdStartedAt = null;
    _releaseStartedAt = null;
    _transition.set(
      current,
      1,
      now,
      reduced
          ? GrassTimerCarouselTiming.reducedFadeDuration
          : math.max(
              .12,
              (1 - current) * GrassTimerCarouselTiming.morphDuration,
            ),
      reduced
          ? GrassTimerCarouselMath.linear
          : GrassTimerCarouselMath.strongInOut,
    );
    _activeStartedAt = now + _transition.duration;
    phase = reduced ? _active : _morphing;
    activationSequence++;
    return true;
  }

  void stop(double now, bool reduced) {
    final current = _presentationMorph(now);
    final visibleDemo =
        _autoPlay &&
        !_quiet &&
        phase == _idle &&
        _demoOrigin != null &&
        _interruptedAt == null &&
        current > .001;
    if (phase != _active && phase != _morphing && !visibleDemo) return;
    isFingerDown = false;
    _interrupt(now);
    _activeStartedAt = null;
    _transition.set(
      current,
      0,
      now,
      reduced
          ? GrassTimerCarouselTiming.reducedFadeDuration
          : math.max(.12, current * GrassTimerCarouselTiming.returnDuration),
      reduced
          ? GrassTimerCarouselMath.linear
          : GrassTimerCarouselMath.strongOut,
    );
    phase = _returning;
  }

  /// Writes the frame at [now] into [f].
  void frame(
    double now,
    bool autoPlay,
    bool reduced,
    GrassTimerCarouselFrame f,
  ) {
    _autoPlay = autoPlay;
    final offset = _carouselValue(now);
    if (autoPlay && !reduced && !_quiet && _resumeDue(now)) {
      if (phase == _idle) {
        _demoOrigin = now;
        _interruptedAt = null;
      } else if (phase == _morphing || phase == _active) {
        _beginAutoReturn(now);
      }
    }
    if (autoPlay &&
        !reduced &&
        !_quiet &&
        _demoOrigin != null &&
        _interruptedAt == null &&
        phase == _idle) {
      f.demo(now - _demoOrigin!, selectedCard);
      return;
    }
    if (phase == _pressing && !reduced && !_quiet && _pressProgress(now) >= 1) {
      _commitHold(now);
    }
    final p = _morph(now);
    if (phase == _morphing && p >= .999) phase = _active;
    if (phase == _returning && p <= .001) {
      phase = _idle;
      if (_resumeDemoAfterReturn && autoPlay && !reduced && !_quiet) {
        _resumeDemoAfterReturn = false;
        _demoOrigin = now;
        _interruptedAt = null;
        f.demo(0, selectedCard);
        return;
      }
    }
    final press = _pressProgress(now);
    final timer = _activeStartedAt == null
        ? 0.0
        : math.max(0.0, now - _activeStartedAt!);
    f.make(
      phase: phase,
      selectedCard: selectedCard,
      morph: reduced ? 0 : p,
      press: reduced ? 0 : press,
      timerVisible: reduced ? p : GrassTimerCarouselFrame.timerVisibility(p),
      elapsed: timer,
      landing: phase == _active ? math.max(0, 1 - timer / .18) : 0,
      activationSequence: activationSequence,
      carouselOffset: offset,
      selectionSequence: selectionSequence,
    );
  }

  GrassTimerCarouselCadence cadence(double now, bool autoPlay, bool reduced) {
    if (reduced && phase == _pressing) return GrassTimerCarouselCadence.stopped;
    if (isCarouselDragging || _carouselSpring != null) {
      return GrassTimerCarouselCadence.animation;
    }
    final demoRunning =
        autoPlay &&
        !reduced &&
        !_quiet &&
        phase == _idle &&
        (_demoOrigin != null || _interruptedAt != null);
    if (demoRunning) return GrassTimerCarouselCadence.animation;
    if (autoPlay && !reduced && !_quiet && _interruptedAt != null) {
      return GrassTimerCarouselCadence.animation;
    }
    if (phase == _pressing ||
        phase == _morphing ||
        phase == _returning ||
        isFingerDown ||
        _releaseStartedAt != null ||
        !_transition.finished(now)) {
      return GrassTimerCarouselCadence.animation;
    }
    if (phase == _active) {
      final a = _activeStartedAt;
      if (a != null && now - a < .18)
        return GrassTimerCarouselCadence.animation;
      return _remaining(now) > 0
          ? GrassTimerCarouselCadence.seconds
          : GrassTimerCarouselCadence.stopped;
    }
    return GrassTimerCarouselCadence.stopped;
  }

  void _commitHold(double now) {
    if (phase != _pressing) return;
    final held = isFingerDown;
    activate(now, false);
    isFingerDown = held;
  }

  double _presentationMorph(double now) {
    final o = _demoOrigin;
    if (_autoPlay &&
        !_quiet &&
        o != null &&
        _interruptedAt == null &&
        phase == _idle) {
      _scratch.demo(now - o, selectedCard);
      return _scratch.morph;
    }
    return _morph(now);
  }

  bool _carouselAvailable(double now) {
    if (phase != _idle) return false;
    final o = _demoOrigin;
    if (_autoPlay && !_quiet && o != null && _interruptedAt == null) {
      _scratch.demo(now - o, selectedCard);
      return _scratch.phase == _idle && _scratch.morph <= .001;
    }
    return _morph(now) <= .001;
  }

  double _morph(double now) =>
      GrassTimerCarouselMath.clamp(_transition.value(now));

  double _pressProgress(double now) {
    final h = _holdStartedAt;
    if (h != null) {
      return GrassTimerCarouselMath.clamp(
        (now - h) / GrassTimerCarouselTiming.holdDuration,
      );
    }
    final r = _releaseStartedAt;
    if (r != null) {
      final v = GrassTimerCarouselMath.springBack(now - r, _releaseProgress);
      if (now - r > .8) _releaseStartedAt = null;
      return v;
    }
    return 0;
  }

  void _interrupt(double now) {
    _demoOrigin = null;
    _interruptedAt = now;
    _resumeDemoAfterReturn = false;
  }

  bool _resumeDue(double now) {
    final i = _interruptedAt;
    if (isFingerDown || isCarouselDragging || i == null) return false;
    return now - i >= 2;
  }

  double _carouselValue(double now) {
    final s = _carouselSpring;
    if (s == null) return _carouselOffset;
    final value = s.value(now);
    final crossed = selectedCard == 0
        ? s.to < 0 && value <= -_t
        : s.to > 0 && value >= _t;
    if (crossed) {
      final shifted = value + (selectedCard == 0 ? _t : -_t);
      final v = s.velocityAt(now);
      selectedCard = selectedCard == 0 ? 1 : 0;
      selectionSequence++;
      _carouselOffset = shifted;
      _carouselSpring = _Spring(shifted, 0, v, now);
      return shifted;
    }
    if (now - s.startedAt >= GrassTimerCarouselTiming.carouselSettleDuration) {
      if (s.to.abs() > .5) {
        selectedCard = selectedCard == 0 ? 1 : 0;
        selectionSequence++;
      }
      _carouselOffset = 0;
      _carouselSpring = null;
      return 0;
    }
    _carouselOffset = value;
    return value;
  }

  static double _rubber(double v) {
    final m = v.abs(), bent = m * .42 / (1 + m / 120);
    return v < 0 ? -bent : bent;
  }

  void _beginAutoReturn(double now) {
    final current = _morph(now);
    _activeStartedAt = null;
    _interruptedAt = null;
    _demoOrigin = null;
    _resumeDemoAfterReturn = true;
    _transition.set(
      current,
      0,
      now,
      math.max(.12, current * GrassTimerCarouselTiming.returnDuration),
      GrassTimerCarouselMath.strongOut,
    );
    phase = _returning;
  }

  int _remaining(double now) {
    final a = _activeStartedAt;
    final elapsed = a == null ? 0.0 : math.max(0.0, now - a);
    final d = selectedCard == 0
        ? GrassTimerCarouselTiming.grassDuration
        : GrassTimerCarouselTiming.quietDuration;
    return math.max(0, d - elapsed.floor());
  }
}
