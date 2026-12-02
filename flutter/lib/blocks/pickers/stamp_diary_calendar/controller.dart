import 'dart:math' as math;

import 'motion.dart';

typedef _M = StampMotion;

enum StampMode { auto, finger, snap, story, idle, quiet }

enum StampHaptic { selection, light, medium }

/// The frame callback and the touch handlers (StampDiaryCalendarController.swift). Coordinates are
/// reference points (402 pt wide); `now` is seconds on the block's clock.
class StampController {
  StampController() {
    _M.detachCurl(autoMemory, release);
    _M.restPose(autoMemory, pose);
  }

  /// May 12, the wreath.
  static const autoMemory = 3;

  StampMode mode = StampMode.idle;
  int memory = autoMemory;
  double t0 = 0, tau0 = 0, stopAt = 0, prevTau = 0, lastTouch = -100;
  double cornerX = 0, cornerY = 0, dx = 0, dy = 0, lift = 1, rate = 1;
  bool moved = false, quietShow = false, restSent = false;
  final release = StampCurl();
  final pose = StampPose();
  final _next = StampPose();
  final _detach = StampCurl();

  bool _autoOn = false, _quiet = false, _may = true;
  bool get autoOn => _autoOn;
  set autoOn(bool v) {
    _autoOn = v;
    _restartRest();
  }

  bool get quiet => _quiet;
  set quiet(bool v) {
    _quiet = v;
    _restartRest();
  }

  bool get may => _may;
  set may(bool v) {
    _may = v;
    _restartRest();
  }

  void Function(int memory) onActor = (_) {};
  void Function(StampHaptic kind) onHaptic = (_) {};
  void Function(int day) onEmptyDay = (_) {};

  double emptyStart = -100;

  /// Ring over a tapped empty day: 120 ms in, 1.2 s hold, 300 ms out.
  double emptyAlpha(double now) {
    double io(double t) {
      final x = _M.clamp01(t);
      return x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
    }

    final t = now - emptyStart;
    if (t < 0) return 0;
    if (t < .12) return io(t / .12);
    if (t < 1.32) return 1;
    return 1 - io((t - 1.32) / .3);
  }

  void _restartRest() {
    mode = StampMode.idle;
    memory = autoMemory;
    lastTouch = -100;
    quietShow = false;
    restSent = false;
  }

  bool isRunning(double now) {
    if (now - emptyStart < 1.7) return true;
    if (mode == StampMode.idle) return !restSent || (_autoOn && _may);
    return true;
  }

  void tick(double now) {
    switch (mode) {
      case StampMode.idle:
        if (_autoOn && _may && now - lastTouch > _M.resumeAfter) {
          final previous = memory;
          mode = StampMode.auto;
          memory = autoMemory;
          t0 = now;
          restSent = false;
          if (previous != autoMemory) onActor(autoMemory);
          return;
        }
        if (restSent) return;
        restSent = true;
        _M.restPose(memory, _next);
      case StampMode.auto:
        _M.detachCurl(memory, _detach);
        _M.storyPose(memory, (now - t0) % _M.loop, _detach, _next);
      case StampMode.finger:
        _M.fingerPose(
          memory,
          now - t0,
          cornerX,
          cornerY,
          cornerX + dx,
          cornerY + dy,
          _next,
        );
        if (!moved) _next.curl.flatten();
      case StampMode.snap:
        final k = _M.settle(now - t0);
        _M.fingerPose(
          memory,
          1,
          cornerX,
          cornerY,
          cornerX + dx * k,
          cornerY + dy * k,
          _next,
        );
        _next.lift = _M.mix(1, lift, k);
        _next.cy =
            _M.cellY(StampData.memories[memory].day, _M.may2026) -
            _M.peelRise * ((_next.lift - 1) / (_M.peelLift - 1));
        if (now - t0 > _M.snapFor) {
          mode = StampMode.idle;
          restSent = false;
          _M.restPose(memory, _next);
        }
      case StampMode.story:
        var tau = tau0 + (now - t0) * rate;
        if (tau >= stopAt) tau = stopAt;
        if (prevTau < _M.land && tau >= _M.land) onHaptic(StampHaptic.medium);
        if (prevTau < _M.rest - .12 && tau >= _M.rest - .12)
          onHaptic(StampHaptic.light);
        _M.storyPose(memory, tau, release, _next);
        if (tau >= stopAt && stopAt >= _M.rest) {
          mode = StampMode.idle;
          lastTouch = now;
          restSent = false;
          prevTau = tau;
        } else if (tau >= stopAt &&
            _autoOn &&
            now - lastTouch > _M.resumeAfter) {
          // Held after a touch: two seconds later the stamp goes home and the loop restarts.
          tau0 = _M.holdEnd;
          t0 = now;
          stopAt = _M.rest;
          prevTau = tau;
          rate = 1;
        } else {
          prevTau = tau;
        }
      case StampMode.quiet:
        final v = _M.clamp01((now - t0) / _M.fade);
        _M.quietPose(memory, quietShow ? v : 1 - v, _next);
        if (!quietShow && v >= 1) {
          mode = StampMode.idle;
          restSent = false;
        }
    }
    pose.copyFrom(_next);
  }

  void _startStory(
    int memory,
    double tau0,
    double stopAt,
    double now,
    StampCurl release,
  ) {
    final previous = this.memory;
    mode = StampMode.story;
    this.memory = memory;
    this.tau0 = tau0;
    this.stopAt = stopAt;
    t0 = now;
    prevTau = tau0;
    lastTouch = now;
    this.release.copyFrom(release);
    restSent = false;
    rate = 1;
    if (memory != previous) onActor(memory);
  }

  void tapMemory(int memory, double now) {
    if (_quiet) {
      final showing =
          mode == StampMode.quiet && quietShow && this.memory == memory;
      final previous = this.memory;
      mode = StampMode.quiet;
      this.memory = memory;
      t0 = now;
      quietShow = !showing;
      lastTouch = now;
      restSent = false;
      if (memory != previous) onActor(memory);
      onHaptic(StampHaptic.selection);
      return;
    }
    _M.detachCurl(memory, _detach);
    _startStory(memory, _M.peelStart, _M.holdEnd, now, _detach);
    onHaptic(StampHaptic.selection);
  }

  void sendHome(double now) {
    if (mode == StampMode.quiet && quietShow) {
      t0 = now;
      quietShow = false;
      lastTouch = now;
      return;
    }
    if (mode == StampMode.story && stopAt == _M.holdEnd) {
      final tau = math.min(stopAt, tau0 + (now - t0) * rate);
      if (tau >= _M.land) {
        tau0 = math.max(tau, _M.holdEnd);
        t0 = now;
        stopAt = _M.rest;
        lastTouch = now;
        rate = _M.returnRate;
        onHaptic(StampHaptic.light);
      }
    }
  }

  /// Is the pin showing (nothing moving)? A touch on a running loop takes it over.
  bool _takeOver(double now) {
    switch (mode) {
      case StampMode.auto:
        final tau = (now - t0) % _M.loop;
        if (tau < _M.peelStart - .05 || tau >= _M.rest) {
          mode = StampMode.idle;
          lastTouch = now;
          restSent = false;
          return true;
        }
        mode = StampMode.story;
        tau0 = tau;
        t0 = now;
        stopAt = tau < _M.holdEnd ? _M.holdEnd : _M.rest;
        prevTau = tau;
        lastTouch = now;
        _M.detachCurl(memory, release);
        rate = 1;
        return false;
      case StampMode.idle:
        lastTouch = now;
        return true;
      case StampMode.quiet:
        return true;
      case StampMode.snap:
        mode = StampMode.idle;
        lastTouch = now;
        restSent = false;
        return true;
      default:
        lastTouch = now;
        return false;
    }
  }

  void touchBegan(double rx, double ry, double now) {
    final free = _takeOver(now);
    if (!free) {
      final landed =
          mode == StampMode.story &&
          stopAt == _M.holdEnd &&
          tau0 + (now - t0) * rate >= _M.land;
      moved = false;
      dx = 0;
      dy = 0;
      cornerX = landed ? -1 : 0;
      cornerY = 0;
      return;
    }
    if (mode == StampMode.quiet && quietShow) {
      cornerX = -1;
      moved = false;
      return;
    }
    final day = _may ? _M.dayAt(rx, ry, _M.may2026) : 0;
    final index = _may && day > 0 ? _M.memoryIndex(day, _M.may2026) : -1;
    if (index >= 0 && !_quiet) {
      final mem = StampData.memories[index];
      final previous = memory;
      mode = StampMode.finger;
      memory = index;
      t0 = now;
      moved = false;
      dx = 0;
      dy = 0;
      cornerX = mem.w / 2;
      cornerY = mem.h / 2;
      lastTouch = now;
      restSent = false;
      if (index != previous) onActor(index);
      onHaptic(StampHaptic.selection);
    } else {
      cornerX = index >= 0 ? (-2 - index).toDouble() : 0;
      cornerY = day.toDouble();
      moved = false;
    }
  }

  void touchMoved(double tx, double ty, double now) {
    if (mode != StampMode.finger) {
      if (math.sqrt(tx * tx + ty * ty) > _M.slop) moved = true;
      return;
    }
    if (!moved && math.sqrt(tx * tx + ty * ty) > _M.slop) {
      final mem = StampData.memories[memory];
      moved = true;
      // The corner opposite the pull is the one that lifts.
      cornerX = tx < 0 ? mem.w / 2 : -mem.w / 2;
      cornerY = ty < 0 ? mem.h / 2 : -mem.h / 2;
    }
    dx = tx / pose.lift;
    dy = ty / pose.lift;
    lastTouch = now;
  }

  /// Release (or cancel); [velocityY] in reference points per second.
  void touchEnded(double velocityY, double now) {
    if (mode == StampMode.finger) {
      if (!moved) {
        final lifted = _M.clamp01((now - t0) / _M.liftIn);
        _M.detachCurl(memory, _detach);
        _startStory(
          memory,
          _M.peelStart + .25 * lifted * (_M.detach - _M.peelStart),
          _M.holdEnd,
          now,
          _detach,
        );
        return;
      }
      final share = _M.peelShare(memory, dx, dy);
      if (share > _M.commitShare || velocityY < _M.commitVelocity) {
        _startStory(memory, _M.detach, _M.holdEnd, now, pose.curl);
        onHaptic(StampHaptic.light);
      } else {
        mode = StampMode.snap;
        t0 = now;
        lift = pose.lift;
        lastTouch = now;
      }
      return;
    }
    if (moved) return;
    if (cornerX == -1) return sendHome(now);
    if (cornerX <= -2) return tapMemory((-2 - cornerX).toInt(), now);
    if (cornerY > 0) {
      emptyStart = now;
      onEmptyDay(cornerY.toInt());
      onHaptic(StampHaptic.selection);
    }
  }

  /// Accessibility activation of a day.
  void select(int day, StampMonth month, double now) {
    final index = _M.memoryIndex(day, month);
    if (index >= 0) {
      tapMemory(index, now);
    } else {
      emptyStart = now;
      onEmptyDay(day);
    }
  }
}
