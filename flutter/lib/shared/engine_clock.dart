import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The frame clock of a painted block. Mix into a State after a ticker provider
/// (`with SingleTickerProviderStateMixin, EngineClock`); implement [onTick] and [moving].
/// The ticker runs only while [moving] is true: call [wake] after anything that starts motion.
mixin EngineClock<T extends StatefulWidget> on State<T>, TickerProvider {
  late final Ticker _engineTicker = createTicker(_engineTick);
  double _base = 0;

  /// Seconds of motion so far. Stands still while the ticker is stopped, so springs and presses
  /// written as closed forms of `now - start` survive a pause. Never read a wall clock instead.
  double now = 0;

  /// The system's Reduce Motion setting, kept up to date. A block holds its rest frame under it
  /// (an [AutoplayLoop] does that when it is passed on with `loop.reduced = reducedMotion`).
  bool reducedMotion = false;

  /// One frame. [dt] is the raw time since the previous frame and 0 on the first frame after a
  /// start (a ticker's first tick carries no time). Loop clocks add [dt]; live models add [liveStep].
  void onTick(double now, double dt);

  /// Whether another frame is needed. Read after every tick; false stops the ticker.
  bool get moving;

  /// Called when [reducedMotion] changes, before the clock is woken.
  void onReducedMotion(bool reduced) {}

  /// The step for a model integrated per frame: a late frame may not throw a spring.
  static double liveStep(double dt) => math.min(.05, dt);

  /// Starts the ticker if something moves and it is not running. Safe to call at any time.
  void wake() {
    if (mounted && moving && !_engineTicker.isActive) _engineTicker.start();
  }

  void _engineTick(Duration elapsed) {
    final time = _base + elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final dt = math.max(0.0, time - now);
    now = time;
    onTick(now, dt);
    if (!moving) {
      _base = now;
      _engineTicker.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != reducedMotion) {
      reducedMotion = reduced;
      onReducedMotion(reduced);
    }
    wake();
  }

  @override
  void dispose() {
    _engineTicker.dispose();
    super.dispose();
  }
}

/// The autoplay rule every block shares: the loop plays from t = 0; a touch stops it and hands
/// the block to the finger ([live]); [quiet] seconds after the last touch the block eases back
/// to rest over [ease] seconds ([returning] 0...1) and the loop starts again at t = 0.
/// Call [advance] from `onTick` with the raw dt, and [touchDown]/[touchUp]/[touch] from pointers.
class AutoplayLoop {
  AutoplayLoop({
    required this.loop,
    this.autoPlay = true,
    this.previewTime,
    this.restTime = 0,
    this.quiet = 2,
    this.ease = .4,
  });

  /// One period in seconds.
  final double loop;
  bool autoPlay;

  /// Freezes the loop at one moment (taken `% loop`, so [loop] itself is the first frame).
  double? previewTime;

  /// The loop time shown when nothing plays: reduced motion, or no autoplay.
  final double restTime;
  final double quiet;
  final double ease;

  /// Set from `EngineClock.reducedMotion`: the loop holds [restTime]; touch still works.
  bool reduced = false;

  double _time = 0, _lastTouch = 0, _returnAt = -1, _now = 0;
  int _fingers = 0;
  bool _live = false;

  /// True from the first touch until the return to rest has finished.
  bool get live => _live;
  bool get previewing => previewTime != null;
  bool get _plays => autoPlay && !reduced && !previewing;

  /// The loop time to draw, 0 <= time < loop. It stands still while [live], at the moment the
  /// finger took over, so the live model can start from that frame.
  double get time {
    final preview = previewTime;
    if (preview != null) return preview % loop;
    return _plays ? _time : restTime;
  }

  /// 0 while the finger owns the block, rising to 1 over [ease] seconds on the way back to rest.
  /// Blend the live state towards the rest frame with it (through an ease of the block's choice).
  double get returning => _returnAt < 0 ? 0 : (ease <= 0 ? 1 : ((_now - _returnAt) / ease).clamp(0.0, 1.0));

  /// Whether the loop itself needs frames; `moving` is this or the block's own live motion.
  bool get moving => !previewing && (_plays || _live && autoPlay);

  void touchDown(double now) {
    if (previewing) return;
    _fingers++;
    touch(now);
  }

  void touchUp(double now) {
    if (previewing) return;
    _fingers = math.max(0, _fingers - 1);
    touch(now);
  }

  /// Any touch activity (a move, a semantic action): takes the block over and restarts the quiet period.
  void touch(double now) {
    if (previewing) return;
    _live = true;
    _lastTouch = _now = now;
    _returnAt = -1;
  }

  /// Advances by one frame; returns true on the frame the loop restarts at t = 0 after a touch
  /// (reset the live model there).
  bool advance(double now, double dt) {
    _now = now;
    if (previewing) return false;
    if (!_live) {
      if (_plays) {
        _time = (_time + dt) % loop;
        if (loop - _time < 1e-9) _time = 0;
      } else {
        _time = 0;
      }
      return false;
    }
    if (!autoPlay || _fingers > 0) return false;
    // Counted from the touch, not from the frame that notices: late frames do not delay the return.
    if (_returnAt < 0 && now - _lastTouch >= quiet) _returnAt = _lastTouch + quiet;
    if (_returnAt >= 0 && now - _returnAt >= ease) {
      _live = false;
      _returnAt = -1;
      _time = 0;
      return true;
    }
    return false;
  }
}
