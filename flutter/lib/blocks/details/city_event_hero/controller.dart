import 'dart:math' as math;

import 'motion.dart';

enum CehMode { auto, touch, returning }

enum CehHit { none, sky, guests, like, view }

/// The block's state machine (CityEventHeroController of the Kotlin build): the loop, the finger's
/// take-over, the evening scrub, the show, and the eased return to the loop two seconds after the last
/// touch. Times are the engine clock's seconds; every animation is a closed form of `now - start`.
class CehController {
  CehController(bool autoPlay)
    : mode = autoPlay ? CehMode.auto : CehMode.touch,
      animating = autoPlay {
    cehFrameAt(0, frame);
  }

  final frame = CehFrame();
  CehMode mode;
  bool fanned = false, liked = false;
  int spotlight = -1;

  double _phase = 0;
  double? _last;
  double _touch = -1e9;
  double _returnAt = 0;
  final _returnFrom = CehFrame();
  double _transitionAt = 0;
  bool _transitionPending = false;
  final _transitionFrom = CehFrame();
  final _target = CehFrame();
  int _transitionName = 0;
  bool _transitionLiked = false, _transitionFanned = false;
  bool _pressedView = false, _viewCommitted = false;
  double _viewReleased = -1;
  double _timeOfDay = 0,
      _todFrom = 0,
      _todTo = 0,
      _todStart = -1,
      _todDuration = 0,
      _todVelocity = 0;
  bool _todSpring = false, _todNightTap = false;
  bool _skyDragging = false, _holding = false;
  double _panTod = 0, _panCamX = 0, _panCamY = 0;
  double _camX = 0,
      _camY = 0,
      _camFromX = 0,
      _camFromY = 0,
      _camVelX = 0,
      _camVelY = 0,
      _camSpringAt = -1;
  double _showAt = -1, _showDelay = 0, _showCamFromX = 0, _showCamFromY = 0;
  bool _reducedStill = false;
  double _reducedStillFrom = 1, _reducedStillTo = 1, _reducedStillAt = -1;
  double _titleAt = -1, _titleHold = 0;
  double _showHaptic = -1;

  /// Whether the last tick changed the frame (or the loop is waiting to take over again).
  bool animating;

  /// One frame. Returns whether the frame changed.
  bool tick(double now, bool autoPlay, bool reduced) {
    final dt = _last == null ? 0.0 : math.max(0.0, now - _last!);
    _last = now;
    switch (mode) {
      case CehMode.auto:
        if (!autoPlay) return animating = false;
        _phase = (_phase + dt) % cehLoop;
        cehFrameAt(_phase, frame);
        return animating = true;
      case CehMode.touch:
        final moving = _manualNeedsFrame(now);
        if (moving) _manualFrame(now, reduced);
        final showRunning = _showIsRunning(now);
        if (autoPlay &&
            !_holding &&
            !_skyDragging &&
            !_pressedView &&
            !showRunning &&
            now - _touch >= cehResumeAfter) {
          _beginReturn(now);
          return animating = true;
        }
        // While the loop waits to take over again, keep the clock running.
        animating = moving || (autoPlay && !_holding);
        return moving;
      case CehMode.returning:
        _returnFrame(math.max(0, now - _returnAt));
        if (now - _returnAt >= cehReturn) {
          _phase = 0;
          cehFrameAt(0, frame);
          mode = autoPlay ? CehMode.auto : CehMode.touch;
        }
        return animating = true;
    }
  }

  /// Seconds into the loop while it plays (for the test's beat checks).
  double get phase => _phase;

  bool get holding => _holding;

  void beginGesture(double now) {
    _holding = true;
    takeOver(now);
  }

  void endGesture(double now) {
    _holding = false;
    _touch = now;
  }

  void cancelSkyDrag(double now) {
    _skyDragging = false;
    _touch = now;
  }

  void takeOver(double now) {
    if (mode != CehMode.touch) {
      _timeOfDay = frame.night > 0 ? 1 + frame.night : frame.day;
      _camX = frame.camX;
      _camY = frame.camY;
      fanned = frame.fan.any((v) => v > .5);
      liked = frame.like > .5;
      var best = -1;
      for (var i = 0; i < 7; i++) {
        if (frame.spot[i] > .5 &&
            (best < 0 || frame.spot[i] > frame.spot[best]))
          best = i;
      }
      spotlight = best;
      if (frame.show >= 0 && frame.show < cehShowEnd) {
        _showAt = now - frame.show;
        _showDelay = 0;
      }
      mode = CehMode.touch;
    }
    _beginTransition(now);
    _touch = now;
  }

  void tapGuests(double now, int slot) {
    _beginTransition(now);
    if (!fanned) {
      fanned = true;
    } else if (slot >= 0 && slot != spotlight) {
      spotlight = slot;
    } else {
      spotlight = -1;
      fanned = false;
    }
    _touch = now;
  }

  void tapLike(double now) {
    _beginTransition(now);
    liked = !liked;
    _touch = now;
  }

  void setViewPressed(
    double now,
    bool pressed, {
    bool commit = false,
    bool reduced = false,
  }) {
    _beginTransition(now);
    _pressedView = pressed;
    if (!pressed) {
      _viewReleased = now;
      _viewCommitted = commit;
      if (commit) _startShow(now, reduced);
    }
    _touch = now;
  }

  void toggleEvening(double now, bool reduced) {
    if (_showIsRunning(now)) return;
    final target = _timeOfDay > 1 ? 0.0 : 2.0;
    _startTimeOfDay(
      now,
      target,
      reduced ? .2 : CehNight.toggle,
      spring: false,
      nightTap: !reduced,
    );
    if (reduced) {
      _titleAt = -1;
    } else {
      _titleAt = now;
      _titleHold = CehNight.toggle;
    }
    _touch = now;
  }

  void startSkyDrag(double now, bool reduced) {
    _skyDragging = true;
    _panTod = _timeOfDay;
    _panCamX = _camX;
    _panCamY = _camY;
    _todStart = -1;
    _camSpringAt = -1;
    _titleAt = reduced ? -1 : now;
    _titleHold = reduced ? 0 : double.infinity;
    _touch = now;
  }

  void scrubSky(
    double now,
    double dx,
    double dy,
    double scrubX,
    double scrubY,
    bool reduced,
  ) {
    _timeOfDay = (_panTod - dx / scrubX + dy / scrubY).clamp(0.0, 2.0);
    if (!reduced) {
      _camX = cehRubber(
        _panCamX + dx * CehSpace.follow / CehSpace.ampX,
        CehSpace.reach,
      );
      _camY = cehRubber(
        _panCamY + dy * CehSpace.follow / CehSpace.ampY,
        CehSpace.reach,
      );
    }
    _touch = now;
  }

  void finishSkyDrag(
    double now,
    double vx,
    double vy,
    double scrubX,
    double scrubY,
    bool reduced,
  ) {
    _skyDragging = false;
    final velocity = -vx / scrubX + vy / scrubY;
    final target =
        velocity > CehNight.flick ||
            (velocity > -CehNight.flick && _timeOfDay > 1)
        ? 2.0
        : 0.0;
    _todFrom = _timeOfDay;
    _todTo = target;
    _todVelocity = velocity;
    _todStart = now;
    _todDuration = .9;
    _todSpring = true;
    _todNightTap = false;
    _camFromX = _camX;
    _camFromY = _camY;
    _camVelX = vx * CehSpace.follow / CehSpace.ampX;
    _camVelY = vy * CehSpace.follow / CehSpace.ampY;
    _camSpringAt = now;
    if (!reduced) {
      _titleAt = now;
      _titleHold = .9 + CehTitle.hold;
    } else {
      _titleAt = -1;
    }
    _touch = now;
  }

  bool consumeShowHaptic(double now) {
    if (_showHaptic < 0 || now < _showHaptic) return false;
    _showHaptic = -1;
    return true;
  }

  void _startShow(double now, bool reduced) {
    if (reduced) {
      _todStart = -1;
      _reducedStill = !_reducedStill;
      _reducedStillFrom = _reducedStill ? 0 : 1;
      _reducedStillTo = _reducedStill ? 1 : 0;
      _reducedStillAt = now;
      if (_reducedStill) _timeOfDay = 2;
      return;
    }
    if (_showIsRunning(now)) return;
    final wait = _timeOfDay >= 1.98 ? 0.0 : CehCta.dusk;
    if (wait > 0) _startTimeOfDay(now, 2, wait, spring: false, nightTap: false);
    _showAt = now;
    _showDelay = wait;
    _showCamFromX = _camX;
    _showCamFromY = _camY;
    _showHaptic = now + wait + CehLed.fire + CehFire.bursts[0].at;
  }

  bool _showIsRunning(double now) {
    if (_showAt < 0) return false;
    final elapsed = now - _showAt - _showDelay;
    return elapsed >= 0 && elapsed < cehShowEnd;
  }

  void _startTimeOfDay(
    double now,
    double target,
    double duration, {
    required bool spring,
    required bool nightTap,
  }) {
    _todFrom = _timeOfDay;
    _todTo = target;
    _todStart = now;
    _todDuration = duration;
    _todVelocity = 0;
    _todSpring = spring;
    _todNightTap = nightTap;
  }

  void _beginTransition(double now) {
    _transitionFrom.copyFrom(frame);
    _transitionAt = now;
    _transitionPending = true;
    _transitionName = frame.nameProgress > .5 ? frame.nameTo : frame.nameFrom;
    _transitionLiked = frame.like > .5;
    _transitionFanned = fanned;
    _viewReleased = -1;
    _viewCommitted = false;
  }

  void _beginReturn(double now) {
    _returnFrom.copyFrom(frame);
    _returnAt = now;
    fanned = false;
    liked = false;
    spotlight = -1;
    _showAt = -1;
    _reducedStill = false;
    mode = CehMode.returning;
    _returnFrame(0);
  }

  bool _manualNeedsFrame(double now) {
    if (_skyDragging ||
        _todStart >= 0 ||
        _camSpringAt >= 0 ||
        _reducedStillAt >= 0)
      return true;
    if (_titleAt >= 0) {
      final elapsed = math.max(0.0, now - _titleAt);
      final end = _titleHold == double.infinity
          ? .16
          : .16 + _titleHold + CehTitle.fade;
      if (elapsed <= end) return true;
      if (_titleHold != double.infinity && frame.title != 0) return true;
    }
    if (_transitionPending) return true;
    if (_showAt >= 0) {
      final showTime = now - _showAt - _showDelay;
      if (showTime < cehShowEnd + .9) return true;
      if (frame.camX != 0 || frame.camY != 0 || frame.camZ != 0) return true;
    }
    return false;
  }

  void _returnFrame(double elapsed) {
    final from = _returnFrom, r = frame;
    final glide = cehEaseInOut(cehSegment(elapsed, 0, cehReturn - .1));
    cehFrameAt(0, r);
    for (var slot = 0; slot < 7; slot++) {
      final rank = (slot - 3).abs();
      r.fan[slot] =
          from.fan[slot] *
          (1 - cehSpringAt(elapsed - rank * .045, cehFanSpring));
      r.spot[slot] =
          from.spot[slot] * (1 - cehSpringAt(elapsed, cehSpotSpring));
    }
    final shown = from.nameProgress > .5 ? from.nameTo : from.nameFrom;
    r.nameFrom = shown;
    r.nameTo = 0;
    r.nameProgress = shown == 0 ? 0 : cehEaseInOut(cehSegment(elapsed, 0, .32));
    r.like = from.like * (1 - cehEaseOut(cehSegment(elapsed, 0, .2)));
    r.count = from.count * (1 - cehEaseInOut(cehSegment(elapsed, 0, .3)));
    final pop = cehSpringAt(elapsed, cehUiSpring);
    r.pop = from.pop + (1 - from.pop) * pop;
    r.ring = from.ring;
    r.press = from.press * (1 - pop);
    r.chevron = from.chevron * (1 - cehSpringAt(elapsed, cehNudgeSpring));
    r.sweep = from.sweep;
    r.mist = from.mist * (1 - glide);
    r.drift = from.drift;
    r.day = from.night > 0 ? 0 : from.day * (1 - glide);
    r.night = from.night * (1 - glide);
    r.show = -1;
    r.camX = from.camX * (1 - glide);
    r.camY = from.camY * (1 - glide);
    r.camZ = from.camZ * (1 - glide);
    r.title = from.title * (1 - glide);
    r.still = from.still + (1 - from.still) * glide;
    r.guestOpacity = 1;
  }

  void _manualFrame(double now, bool reduced) {
    _updateTimeOfDay(now);
    _updateCamera(now);
    final elapsed = math.max(0.0, now - _transitionAt);
    final target = _target;
    cehFrameAt(0, target);
    target.fan.fillRange(0, 7, fanned ? 1 : 0);
    if (spotlight >= 0 && !reduced) target.spot[spotlight] = 1;
    final image = spotlight >= 0 ? cehSlots[spotlight].img : 0;
    target.nameFrom = target.nameTo = image;
    target.like = target.count = liked ? 1 : 0;
    _animateInteraction(target, elapsed, now, reduced);
    final r = frame;
    r.day = _timeOfDay < 1 ? _timeOfDay : 1;
    r.night = _timeOfDay > 1 ? _timeOfDay - 1 : 0;
    r.camX = _camX;
    r.camY = _camY;
    r.mist = _transitionFrom.mist;
    r.drift = _transitionFrom.drift;
    if (_showAt >= 0) {
      final showTime = now - _showAt - _showDelay;
      r.show = showTime < 0 ? -1 : math.min(showTime, cehShowEnd);
      if (showTime >= 0) _applyShowCamera(r, showTime);
    }
    final stillVisible =
        reduced &&
        (_reducedStill || (_reducedStillAt >= 0 && _reducedStillTo == 0));
    if (stillVisible) {
      r.show = cehLedStill;
      r.night = 1;
      r.day = 1;
      r.camX = r.camY = r.camZ = 0;
    }
    if (_reducedStillAt >= 0) {
      final fade = cehEaseInOut(cehSegment(now - _reducedStillAt, 0, .4));
      r.still =
          _reducedStillFrom + (_reducedStillTo - _reducedStillFrom) * fade;
      if (fade >= 1 && !_reducedStill) {
        r.show = -1;
        r.day = 0;
        r.night = 0;
        _timeOfDay = 0;
        r.still = 1;
      }
      if (fade >= 1) _reducedStillAt = -1;
    }
    r.title = _titleValue(now, reduced);
  }

  void _updateTimeOfDay(double now) {
    if (_todStart < 0) return;
    final elapsed = math.max(0.0, now - _todStart);
    if (_todSpring) {
      _timeOfDay = cehSpringValue(
        _todFrom,
        _todTo,
        _todVelocity,
        elapsed,
        CehSpring(_todDuration, 1),
      ).clamp(0.0, 2.0);
    } else {
      final s = cehSegment(elapsed, 0, _todDuration);
      final p = _todNightTap ? cehEaseNightTap(s) : cehEaseInOut(s);
      _timeOfDay = _todFrom + (_todTo - _todFrom) * p;
    }
    if (elapsed >= _todDuration) {
      _timeOfDay = _todTo;
      _todStart = -1;
    }
  }

  void _updateCamera(double now) {
    if (_camSpringAt < 0) return;
    final elapsed = math.max(0.0, now - _camSpringAt);
    _camX = cehSpringValue(_camFromX, 0, _camVelX, elapsed, cehCameraSpring);
    _camY = cehSpringValue(_camFromY, 0, _camVelY, elapsed, cehCameraSpring);
    if (elapsed >= cehCameraSpring.duration) {
      _camX = _camY = 0;
      _camSpringAt = -1;
    }
  }

  void _applyShowCamera(CehFrame f, double showTime) {
    f.camX =
        _showCamFromX * (1 - cehEaseShowCamera(cehSegment(showTime, 0, .6)));
    final back =
        1 -
        cehEaseShowCamera(cehSegment(showTime, cehShowEnd, cehShowEnd + .9));
    if (showTime < 2.55) {
      f.camZ = cehEaseShowCamera(cehSegment(showTime, 0, 2.55));
    } else {
      f.camZ = showTime < cehShowEnd ? 1 : back;
    }
    if (showTime < CehLed.avatarIn - .05) {
      f.camY = _showCamFromY;
    } else if (showTime < CehLed.climbEnd) {
      f.camY =
          _showCamFromY +
          (1 - _showCamFromY) *
              cehEaseShowCamera(
                cehSegment(showTime, CehLed.avatarIn - .05, CehLed.climbEnd),
              );
    } else {
      f.camY = showTime < cehShowEnd ? 1 : back;
    }
  }

  double _titleValue(double now, bool reduced) {
    if (reduced || _titleAt < 0) return 0;
    final elapsed = math.max(0.0, now - _titleAt);
    if (_titleHold == double.infinity)
      return cehEaseOut(cehClamp(elapsed / .16));
    if (elapsed < .16) return cehEaseOut(elapsed / .16);
    if (elapsed < .16 + _titleHold) return 1;
    final fade = (elapsed - .16 - _titleHold) / CehTitle.fade;
    if (fade >= 1) {
      _titleAt = -1;
      return 0;
    }
    return 1 - cehEaseInOut(fade);
  }

  static double _progress(
    double elapsed,
    double delay,
    CehSpring s,
    bool reduced,
  ) => reduced
      ? cehSegment(elapsed, delay, delay + .2)
      : cehSpringAt(elapsed - delay, s);

  void _animateInteraction(
    CehFrame target,
    double elapsed,
    double now,
    bool reduced,
  ) {
    final r = frame, from = _transitionFrom;
    r.copyFrom(target);
    for (var slot = 0; slot < 7; slot++) {
      final rank = (slot - 3).abs();
      final out = target.fan[slot] > from.fan[slot];
      final delay = out ? (3 - rank) * .045 : rank * .045;
      r.fan[slot] = reduced && fanned != _transitionFanned
          ? (elapsed < .1 ? from.fan[slot] : target.fan[slot])
          : from.fan[slot] +
                (target.fan[slot] - from.fan[slot]) *
                    _progress(elapsed, delay, cehFanSpring, reduced);
      r.spot[slot] =
          from.spot[slot] +
          (target.spot[slot] - from.spot[slot]) *
              _progress(elapsed, 0, cehSpotSpring, reduced);
    }
    final targetName = spotlight >= 0 ? cehSlots[spotlight].img : 0;
    r.nameFrom = _transitionName;
    r.nameTo = targetName;
    r.nameProgress = targetName == _transitionName
        ? 0
        : (reduced
              ? cehSegment(elapsed, 0, .2)
              : cehEaseInOut(cehSegment(elapsed, 0, .32)));
    if (liked != _transitionLiked) {
      if (liked) {
        if (reduced) {
          r.like = cehSegment(elapsed, 0, .2);
          r.count = r.like;
          r.pop = 1;
        } else {
          r.like = cehEaseOut(cehSegment(elapsed, .07, .19));
          r.pop = elapsed < .07
              ? 1 - .14 * cehEaseOut(elapsed / .07)
              : .86 + .14 * cehSpringAt(elapsed - .07, cehPopSpring);
          r.ring = cehEaseOut(cehSegment(elapsed, .07, .57));
          r.count = cehEaseInOut(cehSegment(elapsed, .07, .37));
        }
      } else {
        r.like = from.like * (1 - cehEaseOut(cehSegment(elapsed, 0, .2)));
        r.count =
            from.count *
            (1 - cehEaseInOut(cehSegment(elapsed, 0, reduced ? .2 : .3)));
      }
    }
    if (_pressedView) {
      r.press = cehEaseOut(cehSegment(elapsed, 0, .12));
    } else if (_viewReleased >= 0) {
      final release = math.max(0.0, now - _viewReleased);
      r.press = from.press * (1 - cehSpringAt(release, cehUiSpring));
      if (!reduced && _viewCommitted) {
        r.chevron = release < .12
            ? cehEaseOut(release / .12)
            : 1 - cehSpringAt(release - .12, cehNudgeSpring);
        r.sweep = cehEaseInOut(cehSegment(release, 0, .5));
      }
    }
    r.guestOpacity = reduced && fanned != _transitionFanned
        ? (elapsed < .1 ? 1 - elapsed / .1 : cehSegment(elapsed, .1, .2))
        : 1;
    if (elapsed >= (reduced ? .4 : 1)) _transitionPending = false;
  }
}
