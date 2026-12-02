import 'dart:math' as math;

import 'motion.dart';

typedef _M = SpinToLogoSplashMotion;

enum SpinMode { auto, manual, story }

/// One frame of the block: the film time, the turn, the ghost finger's visibility multiplier.
class SpinFrame {
  SpinFrame(this.t, this.yaw, this.live, this.mode);
  final double t, yaw, live;
  final SpinMode mode;
}

/// The block's one source of truth (Swift's SpinToLogoSplashController): the film's clock and whatever a finger set.
/// `frame(now)` is a function of the stored fields and the engine's `now`. Four modes: the film (auto); a finger
/// turning the sculpture with the film held (manual); the fold, hand-off and welcome screen on their own clock once the
/// turn is complete (story); and the ease back to the poster 2 s after an unfinished turn (inside manual).
class SpinToLogoSplashController {
  SpinToLogoSplashController({required bool autoPlay, required this.reduced})
    : film = autoPlay && !reduced,
      _mode = reduced
          ? SpinMode.story
          : (autoPlay ? SpinMode.auto : SpinMode.manual);

  final bool film;
  final bool reduced;

  SpinMode _mode;
  double? _start;
  // manual
  double _tHeld = 0, _yawStill = 0;
  double? _decayX0, _decayV0, _decayT0;
  double? _liveFrom, _liveT0;
  double _lastActivity = 0;
  double? _retT0, _retTFrom, _retYawFrom;
  bool dragging = false;
  // story
  double _storyStart = 0;
  double? _springFrom, _springTo, _springT0;
  double unlockedAt = -1;
  double _yawFrom = 0;

  SpinMode get mode => _mode;

  // Reanimated's withDecay (deceleration 0.996 per ms): position and velocity (deg/s).
  static const _decel = .996;
  (double, double) _decayAt(double now) {
    final t0 = _decayT0;
    if (t0 == null) return (_yawStill, 0);
    final ms = math.max(0.0, now - t0) * 1000;
    final kv = math.pow(_decel, ms).toDouble();
    final kx = _decel * (1 - kv) / (1 - _decel);
    return (_decayX0! + _decayV0! / 1000 * kx, _decayV0! * kv);
  }

  double _manualYaw(double now) => dragging ? _yawStill : _decayAt(now).$1;

  double _liveAt(double now) {
    final from = _liveFrom;
    if (from == null) return _mode == SpinMode.auto ? 1 : 0;
    return from * (1 - _M.clamp01((now - _liveT0!) / .22));
  }

  /// withSpring(target, { duration: 500, dampingRatio: 0.85 }).
  double _springYaw(double now) {
    final from = _springFrom;
    if (from == null) return 360;
    const w = 2 * math.pi / .5 * .95, z = .85;
    final wd = w * math.sqrt(1 - z * z);
    final t = math.max(0.0, now - _springT0!);
    final x0 = from - _springTo!;
    final x =
        math.exp(-z * w * t) *
        (x0 * math.cos(wd * t) + z * w * x0 / wd * math.sin(wd * t));
    return _springTo! + x;
  }

  SpinFrame frame(double now) {
    switch (_mode) {
      case SpinMode.auto:
        final start = _start ??= now;
        final t = math.max(0.0, (now - start) % _M.loop);
        return SpinFrame(t, _M.filmYaw(t), 1, SpinMode.auto);

      case SpinMode.story:
        if (reduced) return SpinFrame(_M.reducedT, 0, 0, SpinMode.story);
        final t = math.min(_M.storyT0 + (now - _storyStart), _M.holdEnd);
        if (t >= _M.holdEnd && film && now - _lastActivity >= _M.idle) {
          // the welcome screen held; 2 s after the last touch the film's own return plays
          _mode = SpinMode.auto;
          _start = now - _M.holdEnd;
          _liveFrom = null;
          return frame(now);
        }
        return SpinFrame(t, _springYaw(now), 0, SpinMode.story);

      case SpinMode.manual:
        final r0 = _retT0;
        if (r0 != null) {
          final k = _M.easeInOutTouch(
            _M.clamp01((now - r0) / _M.returnDuration),
          );
          if (k >= 1) {
            _retT0 = null;
            _mode = SpinMode.auto;
            _start = now;
            _liveFrom = null;
            return frame(now);
          }
          return SpinFrame(
            _retTFrom! * (1 - k),
            _retYawFrom! * (1 - k),
            0,
            SpinMode.manual,
          );
        }
        final d = _decayAt(now);
        final moving = dragging || (_decayT0 != null && d.$2.abs() > 1);
        if (moving) _lastActivity = now;
        final yaw = _manualYaw(now);
        if (yaw.abs() >= 360) {
          _unlock(now, yaw);
          return frame(now);
        }
        if (film && now - _lastActivity >= _M.idle) {
          _retT0 = now;
          _retTFrom = _tHeld;
          _retYawFrom = yaw;
          return frame(now);
        }
        return SpinFrame(_tHeld, yaw, _liveAt(now), SpinMode.manual);
    }
  }

  /// Whether frames are still needed without autoplay (a finger's momentum, the story, a return).
  bool needsFrames(double now) {
    if (reduced) return false;
    if (film) return true;
    if (_mode == SpinMode.story) {
      return now - _storyStart < _M.holdEnd - _M.storyT0 + .1 ||
          now - (_springT0 ?? -10) < 2;
    }
    return dragging ||
        (_decayT0 != null && _decayAt(now).$2.abs() > 1) ||
        (_liveFrom != null && now - _liveT0! < .25);
  }

  void _unlock(double now, double yaw) {
    final target = yaw < 0 ? -360.0 : 360.0;
    _decayT0 = null;
    dragging = false;
    _springFrom = yaw;
    _springTo = target;
    _springT0 = now;
    _storyStart = now;
    _lastActivity = now;
    _mode = SpinMode.story;
    unlockedAt = now;
  }

  /// A touch: the film pauses where it is while the sculpture is still whole; once it has folded, the story runs on
  /// and the welcome screen holds for as long as touches come.
  void touch(double now) {
    final f = frame(now);
    _lastActivity = now;
    switch (_mode) {
      case SpinMode.manual:
        if (_retT0 != null) {
          _retT0 = null;
          _tHeld = f.t;
          _yawStill = f.yaw;
          _decayT0 = null;
        }
      case SpinMode.auto:
        if (f.t < _M.turnEnd) {
          _tHeld = f.t;
          _yawStill = f.yaw;
          _decayT0 = null;
          _liveFrom = 1;
          _liveT0 = now;
          _mode = SpinMode.manual;
        } else if (f.t < _M.holdEnd) {
          _storyStart = now - (f.t - _M.storyT0);
          _springFrom = null;
          _mode = SpinMode.story;
        }
      case SpinMode.story:
        break;
    }
  }

  void dragBegan(double now) {
    touch(now);
    if (_mode != SpinMode.manual) return;
    _yawStill = _manualYaw(now);
    _decayT0 = null;
    dragging = true;
    _yawFrom = _yawStill;
  }

  void dragChanged(double now, double dx) {
    if (_mode != SpinMode.manual || !dragging) return;
    _lastActivity = now;
    _yawStill = _yawFrom + dx * _M.yawPerPt;
  }

  void dragEnded(double now, double vx) {
    final was = dragging;
    dragging = false;
    _lastActivity = now;
    if (_mode != SpinMode.manual || !was || reduced) return;
    _decayX0 = _yawStill;
    _decayV0 = vx * _M.yawPerPt;
    _decayT0 = now;
  }

  void skip(double now) {
    touch(now);
    if (_mode == SpinMode.manual) _unlock(now, _manualYaw(now));
  }

  /// Whether a finger (or its momentum) is turning the sculpture, for the detent haptics.
  bool isTurning(double now) =>
      _mode == SpinMode.manual &&
      _retT0 == null &&
      (dragging || (_decayT0 != null && _decayAt(now).$2.abs() > 1));
}
