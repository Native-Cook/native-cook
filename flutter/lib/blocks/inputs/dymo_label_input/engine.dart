import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';

typedef _M = DymoLabelInputMotion;

enum DymoLabelInputMode { auto, user, back, still }

enum _WheelKind { fixed, tween, spring }

/// The loop clock, the wheel and the user's tape, stepped once a frame by the widget's ticker.
class DymoLabelInputEngine {
  static const returnFor = .8;
  static const maxLetters = _M.maxLetters;

  bool autoEnabled = false;
  bool reduced = false;
  double now = 0;
  double loopT = 0;
  DymoLabelInputMode mode = DymoLabelInputMode.still;
  double _modeAt = 0;
  double lastTouch = -100;
  bool focused = false;
  bool touching = false;

  // The wheel's angle as a function of time: held, a timed spin, or a spring after a flick.
  _WheelKind _kind = _WheelKind.fixed;
  double _wFrom = 0, _wTo = 0, _wV0 = 0, _wStart = 0, _wDur = 0;
  int _lastSlot = 0;
  DymoLabelInputUserTape user = DymoLabelInputUserTape();
  int _lastLoopText = -1;

  /// Haptic moments still to come (light impacts at the letters' strikes and the strip's landing).
  final haptics = <double>[];

  // Threshold events for the view.
  String? pendingText;
  int? pendingTape;

  final _pose = DymoLabelInputPose();
  final restPose = _M.loopPose(0, DymoLabelInputPose());

  void setMode({required bool auto, required bool reduced}) {
    autoEnabled = auto;
    this.reduced = reduced;
    if (mode != DymoLabelInputMode.user) {
      mode = auto ? DymoLabelInputMode.auto : DymoLabelInputMode.still;
    }
  }

  // MARK: Wheel

  void _fixed(double v) {
    _kind = _WheelKind.fixed;
    _wFrom = v;
  }

  void _tween(double from, double to, double start, double duration) {
    _kind = _WheelKind.tween;
    _wFrom = from;
    _wTo = to;
    _wStart = start;
    _wDur = duration;
  }

  double wheelAt(double t) {
    switch (_kind) {
      case _WheelKind.fixed:
        return _wFrom;
      case _WheelKind.tween:
        return _wFrom +
            (_wTo - _wFrom) * _M.spinEase(_M.seg(t, _wStart, _wStart + _wDur));
      case _WheelKind.spring:
        // Damping ratio 0.8, settling in about 0.4 s, starting with the finger's speed.
        final u = math.max(0.0, t - _wStart);
        const zeta = .8, w0 = 14.4;
        final wd = w0 * math.sqrt(1 - zeta * zeta);
        final x0 = _wFrom - _wTo;
        final e = math.exp(-zeta * w0 * u);
        return _wTo +
            e *
                (x0 * math.cos(wd * u) +
                    (_wV0 + zeta * w0 * x0) / wd * math.sin(wd * u));
    }
  }

  bool get _wheelSettled => switch (_kind) {
    _WheelKind.fixed => true,
    _WheelKind.tween => now > _wStart + _wDur,
    _WheelKind.spring => now > _wStart + 1,
  };

  // MARK: Frame

  /// One frame of [dt] seconds (already clamped by the caller). Returns how many haptics are due.
  int step(double dt) {
    final t = now + dt;
    now = t;
    if (mode == DymoLabelInputMode.auto) {
      loopT = (loopT + dt) % _M.loop;
    }
    final busy = user.cutAt > 0 && t < user.cutAt + 3.6;
    final lastE = user.e.isEmpty ? -100.0 : user.e.last;
    if (mode == DymoLabelInputMode.user &&
        autoEnabled &&
        !focused &&
        !touching &&
        !busy &&
        t - math.max(lastTouch, lastE) > 2) {
      mode = DymoLabelInputMode.back;
      _modeAt = t;
      final w = wheelAt(t);
      _tween(w, _M.angleFor(0, w), t, .7);
      pendingText = '';
      pendingTape = 0;
    }
    if (mode == DymoLabelInputMode.back && t - _modeAt >= returnFor) {
      mode = DymoLabelInputMode.auto;
      loopT = 0;
      user = DymoLabelInputUserTape();
      _fixed(0);
      _lastLoopText = -1;
      haptics.clear();
    }
    if (mode == DymoLabelInputMode.auto) {
      final n = _M.loopText(loopT);
      if (n != _lastLoopText) {
        _lastLoopText = n;
        pendingText = _M.word.substring(0, n);
      }
    }
    var due = 0;
    for (var i = haptics.length - 1; i >= 0; i--) {
      if (haptics[i] <= t) {
        haptics.removeAt(i);
        due++;
      }
    }
    return due;
  }

  bool get wantsFrames {
    switch (mode) {
      case DymoLabelInputMode.auto:
      case DymoLabelInputMode.back:
        return true;
      case DymoLabelInputMode.still:
        return false;
      case DymoLabelInputMode.user:
        if (autoEnabled || touching || !_wheelSettled || haptics.isNotEmpty) {
          return true;
        }
        if (user.cutAt > 0 && now < user.cutAt + 3.7) return true;
        return now -
                math.max(lastTouch, user.e.isEmpty ? -100.0 : user.e.last) <
            1;
    }
  }

  double get returnK => mode == DymoLabelInputMode.back
      ? _M.easeInOut(_M.seg(now, _modeAt, _modeAt + returnFor))
      : 0;

  DymoLabelInputPose pose() => switch (mode) {
    DymoLabelInputMode.auto => _M.loopPose(loopT, _pose),
    DymoLabelInputMode.still => restPose,
    _ => user.pose(now, wheelAt(now), reduced, _pose),
  };

  // MARK: Actions

  /// Hands the machine to the user as the loop left it.
  void takeOver() {
    final t = now;
    lastTouch = t;
    switch (mode) {
      case DymoLabelInputMode.user:
        return;
      case DymoLabelInputMode.auto:
        final p = _M.loopPose(loopT, _pose);
        final cut = loopT >= 4.7 && loopT < 8.4;
        final text = p.tape.substring(0, p.count);
        user = DymoLabelInputUserTape()
          ..text = text
          ..e = List.filled(text.length, t - 1, growable: true)
          ..strip = cut ? _M.word : ''
          ..cutAt = cut ? t - (loopT - 4.75) : -100;
        _fixed(p.wheel);
        _lastSlot = _M.slotAt(p.wheel);
        pendingText = text;
      case DymoLabelInputMode.still:
      case DymoLabelInputMode.back:
        final w = mode == DymoLabelInputMode.back ? wheelAt(t) : 0.0;
        user = DymoLabelInputUserTape();
        _fixed(w);
    }
    mode = DymoLabelInputMode.user;
  }

  /// Presses [added] letters after the ones on the tape, spinning the wheel to each unless [spun].
  void _press(String current, String added, {required bool spun}) {
    final t = now;
    final e = user.e.sublist(0, math.min(user.e.length, current.length));
    var lastAt = e.isEmpty ? t - 1 : e.last;
    var angle = wheelAt(t);
    for (var i = 0; i < added.length; i++) {
      final target = _M.angleFor(_M.slotOf(added[i]), angle);
      final needsSpin = !spun && (target - angle).abs() > .5;
      final at = math.max(t + (needsSpin ? .36 : .04), lastAt + .42);
      if (needsSpin && !reduced) {
        _tween(wheelAt(t), target, at - .36, .32);
      } else if (needsSpin) {
        _fixed(target);
      }
      angle = target;
      e.add(at);
      lastAt = at;
      haptics.add(at);
    }
    user
      ..text = current + added
      ..e = e;
    lastTouch = t;
  }

  /// The field's new text; returns what the field should show.
  String type(String value) {
    final buffer = StringBuffer();
    for (final ch in value.toUpperCase().split('')) {
      if (buffer.length >= maxLetters) break;
      if (_M.wheelChars.contains(ch)) buffer.write(ch);
    }
    final clean = buffer.toString();
    if (mode != DymoLabelInputMode.user) takeOver();
    final prev = user.text;
    if (clean.startsWith(prev)) {
      _press(prev, clean.substring(prev.length), spun: false);
    } else {
      // Edited in the middle or deleted: the tape shows the new text, already pressed.
      user
        ..text = clean
        ..e = List.filled(clean.length, now - 1, growable: true);
      lastTouch = now;
    }
    return clean;
  }

  /// Cuts the strip; false when there is nothing to cut. The medium impact is the caller's.
  bool cut() {
    if (mode != DymoLabelInputMode.user) takeOver();
    if (user.text.isEmpty) return false;
    final t = now;
    user
      ..strip = user.text
      ..stripColour = user.colour
      ..text = ''
      ..e = []
      ..cutAt = t;
    lastTouch = t;
    haptics.add(t + (reduced ? 0 : 1.2));
    return true;
  }

  void pickTape(int i) {
    if (mode != DymoLabelInputMode.user) takeOver();
    final t = now;
    final shown = _M.seg(t, user.colourAt, user.colourAt + .25) >= 1
        ? user.colour
        : user.colourFrom;
    user
      ..colourFrom = shown
      ..colour = i
      ..colourAt = t;
    lastTouch = t;
  }

  /// Presses the letter under the head; returns the new tape text, or null.
  String? pressTrigger() {
    final ch = _M.wheelChars[_M.slotAt(wheelAt(now))];
    if (ch == ' ') return null;
    final prev = user.text;
    if (prev.length >= maxLetters) return null;
    _press(prev, ch, spun: true);
    return user.text;
  }

  // MARK: Touch on the machine

  void touchDown() {
    touching = true;
    lastTouch = now;
  }

  /// Tangential finger motion turns the wheel about its centre; true when a detent was crossed.
  bool turn(Offset p, Offset d, Offset wheel) {
    if (mode != DymoLabelInputMode.user) takeOver();
    final x = p.dx - wheel.dx;
    final y = p.dy - wheel.dy;
    final r2 = math.max(200.0, x * x + y * y);
    final deg = (x * d.dy - y * d.dx) / r2 * 180 / math.pi;
    final w = wheelAt(now) + deg;
    _fixed(w);
    lastTouch = now;
    final slot = _M.slotAt(w);
    if (slot != _lastSlot) {
      _lastSlot = slot;
      return true;
    }
    return false;
  }

  void release(Offset p, Offset v, Offset wheel, {required bool turned}) {
    if (turned) {
      final x = p.dx - wheel.dx;
      final y = p.dy - wheel.dy;
      final r2 = math.max(200.0, x * x + y * y);
      final vd = (x * v.dy - y * v.dx) / r2 * 180 / math.pi;
      final w = wheelAt(now);
      final target = _M.angleFor(_M.slotAt(w + vd * .12), w);
      if (reduced) {
        _fixed(target);
      } else {
        _kind = _WheelKind.spring;
        _wFrom = w;
        _wTo = target;
        _wV0 = vd;
        _wStart = now;
      }
    }
    touching = false;
    lastTouch = now;
  }
}
