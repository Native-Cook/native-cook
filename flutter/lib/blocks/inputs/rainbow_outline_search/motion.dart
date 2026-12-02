import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// Numbers of Rainbow Outline Search (Swift's `Metrics`).
abstract final class RainbowOutlineSearchMotion {
  static const double width = 350, height = 170;

  // The three shapes the outline takes, all centred in the box.
  static const double pillWidth = 330, pillHeight = 64;
  static const double cardWidth = 330, cardHeight = 116, cardRadius = 24;
  static const double lineWidth = 290, lineHeight = 2.5;

  /// How far the middle of the line rises as it fades.
  static const double lineBow = 9, glowWidth = 8, glowBlur = 6;
  static const double shadowBlur = 14, shadowDrop = 8, stroke = 2.5;

  /// Centre of the search icon from the pill's left end.
  static const double iconX = 44, textX = 20;

  /// Centre of the tools from the card's bottom edge.
  static const double toolY = 34;

  // Positions on the outline run 0…1 from the right end of the top edge, leftwards, down the left
  // side, back along the bottom and up the right side.
  static const double ribbonFrom = .27, ribbonTo = .86;
  static const int ribbonPieces = 72;

  /// How much of the colour wheel the ribbon shows at once; the wheel turns once per loop.
  static const double rampSpan = .9;
  static const double streakFrom = .62, streakLength = .24;
  static const int streakPieces = 30;

  /// Whole laps of the streak per loop, so the loop closes.
  static const double streakLaps = 4;

  // autoPlay (seconds). Keys land `key` apart on average, stretched by `rhythm` in turn.
  static const double openAt = .8;

  /// From the tap on the pill to the first key.
  static const double typeAfter = .75, key = .052;
  static const rhythm = [1.0, .72, 1.3, .85, 1.12, .64, 1.42, .95];

  /// From the last key to the tap on the arrow.
  static const double sendAfter = .85, loop = 7.6;

  /// After the field is left empty, the card closes and the script waits this long.
  static const double resumeAfter = 3;

  static const double blink = .53, press = .12, openTime = .45;
  static const double foldTime = .36, goneTime = .55;

  /// From the line fading out to the outline starting to draw.
  static const double drawAfter = .15, drawTime = .95;

  /// Opens past its size and settles back.
  static const snap = Cubic(.34, 1.4, .64, 1);
  static const sweep = Cubic(.3, 0, .2, 1);

  /// `Ease.out` of the Swift project and SwiftUI's `.easeInOut` / `.easeOut`.
  static const out = Cubic(.23, 1, .32, 1);
  static const easeInOut = Cubic(.42, 0, .58, 1);
  static const easeOut = Cubic(0, 0, .58, 1);

  static const script = 'Best hikes near Lisbon in May';
}

typedef _K = RainbowOutlineSearchMotion;

double clampUnit(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

double smooth(double from, double to, double x) {
  final t = clampUnit((x - from) / (to - from));
  return t * t * (3 - 2 * t);
}

double lerpD(double a, double b, double t) => a + (b - a) * t;

/// A number animating towards a target on the block's clock (Swift's `Tween`).
class RosTween {
  RosTween(double value) : _from = value, _to = value;

  double _from, _to, _start = -1e9, duration = 0;
  Curve _curve = Curves.linear;

  double value(double now) {
    if (duration <= 0) return _to;
    final t = clampUnit((now - _start) / duration);
    return _from + (_to - _from) * _curve.transform(t);
  }

  bool running(double now) => duration > 0 && now - _start < duration;

  void retarget(double target, double now, double duration, Curve curve) {
    _from = value(now);
    _to = target;
    _start = now;
    this.duration = duration;
    _curve = curve;
  }

  void set(double value) {
    _from = _to = value;
    duration = 0;
  }
}

/// The SwiftUI view's state and its `Task.sleep` chains as one model with its own clock: each
/// pending step runs at its own time in [advance], so the loop, a finger and `previewTime` share
/// one code path.
class RainbowOutlineSearchModel {
  RainbowOutlineSearchModel({required this.autoPlay, required this.reduced});

  final bool autoPlay, reduced;

  double clock = 0;
  String value = '';
  bool playing = false, pressed = false, opened = false, busy = false;
  bool focused = false;

  final open = RosTween(0), fold = RosTween(0), gone = RosTween(0);
  final draw = RosTween(1);

  /// The colours' clock origin (Swift's `started`): the loop's start.
  double started = 0;

  /// The send arrow's script press (`.animation(.easeOut(0.12), value: pressed)`).
  double _pressFrom = 1, _pressTo = 1, _pressAt = -1e9;

  /// Caret blink: restarted when the value, playing or opened change.
  double caretSince = 0;
  String _caretKey = '';

  double? resumeAt;
  String _resumeKey = '';

  /// Pending steps, sorted by time: (at, kind, arg, fromScript).
  final _steps = <(double, int, int, bool)>[];

  /// Called when the script or a close changes the text (the widget mirrors it into its field).
  void Function(String)? onText;

  static const _open = 0,
      _key = 1,
      _press = 2,
      _send = 3,
      _restart = 4,
      _folded = 5,
      _drawAgain = 6,
      _done = 7,
      _reducedDone = 8;

  bool get ready => value.trim().isNotEmpty;

  double get time => reduced ? 0 : clock - started;

  double get pressScale {
    final u = clampUnit((clock - _pressAt) / _K.press);
    return _pressFrom + (_pressTo - _pressFrom) * _K.easeOut.transform(u);
  }

  /// Something is still on its way, so the clock must run.
  bool get busyAnimating =>
      _steps.isNotEmpty ||
      resumeAt != null ||
      open.running(clock) ||
      fold.running(clock) ||
      gone.running(clock) ||
      draw.running(clock) ||
      clock - _pressAt < _K.press ||
      (playing && opened);

  void start() {
    playing = autoPlay && !reduced;
    if (playing) _play(clock);
    _sync();
  }

  void _schedule(double at, int kind, [int arg = 0, bool script = false]) {
    var i = _steps.length;
    while (i > 0 && _steps[i - 1].$1 > at) {
      i--;
    }
    _steps.insert(i, (at, kind, arg, script));
  }

  /// One pass of Swift's `play()` from [origin].
  void _play(double origin) {
    started = origin;
    _schedule(origin + _K.openAt, _open, 0, true);
    var at = _K.openAt + _K.typeAfter;
    for (var i = 0; i < _K.script.length; i++) {
      _schedule(origin + at, _key, i + 1, true);
      at += _K.key * _K.rhythm[i % _K.rhythm.length];
    }
    at += _K.sendAfter;
    _schedule(origin + at - _K.press, _press, 0, true);
    _schedule(origin + at, _send, 0, true);
    const back = _K.foldTime + _K.goneTime + _K.drawAfter + _K.drawTime;
    _schedule(
      origin + math.max(_K.loop, at + back + _K.openAt),
      _restart,
      0,
      true,
    );
  }

  /// Runs every step due by [to], each at its own time, then moves the clock to [to].
  void advance(double to) {
    while (_steps.isNotEmpty || resumeAt != null) {
      final next = _steps.isEmpty ? double.infinity : _steps.first.$1;
      final resume = resumeAt ?? double.infinity;
      final at = math.min(next, resume);
      if (at > to) break;
      clock = math.max(clock, at);
      if (resume <= next) {
        resumeAt = null;
        _resume();
      } else {
        final s = _steps.removeAt(0);
        _run(s.$2, s.$3);
      }
      _sync();
    }
    clock = math.max(clock, to);
  }

  void _run(int kind, int arg) {
    switch (kind) {
      case _open:
        openUp(byHand: false);
      case _key:
        edit(_K.script.substring(0, arg));
      case _press:
        _setPressed(true);
      case _send:
        close(sending: true, byHand: false);
      case _restart:
        _play(clock);
      case _folded:
        edit('');
        gone.retarget(1, clock, _K.goneTime, _K.out);
      case _drawAgain:
        open.set(0);
        fold.set(0);
        gone.set(0);
        draw
          ..set(0)
          ..retarget(1, clock, _K.drawTime, _K.sweep);
      case _done:
        opened = false;
        busy = false;
      case _reducedDone:
        edit('');
        opened = false;
        busy = false;
    }
  }

  void _resume() {
    if (value.isNotEmpty) return;
    if (opened) {
      close(sending: false, byHand: false);
    } else {
      playing = true;
      _play(clock);
    }
  }

  /// Keeps the caret blink and the resume wait keyed like Swift's `.task(id:)`s.
  void _sync() {
    final caretKey = '$value|$playing|$opened';
    if (caretKey != _caretKey) {
      _caretKey = caretKey;
      caretSince = clock;
    }
    final resumeKey = '$focused|$opened|$busy|$playing';
    if (resumeKey != _resumeKey) {
      _resumeKey = resumeKey;
      // Under Reduce Motion the script never resumes: the block rests.
      resumeAt = autoPlay && !reduced && !playing && !focused && !busy
          ? clock + _K.resumeAfter
          : null;
    }
  }

  void _setPressed(bool on) {
    final target = on ? .88 : 1.0;
    if (target == _pressTo) return;
    _pressFrom = pressScale;
    _pressTo = target;
    _pressAt = clock;
    pressed = on;
  }

  void edit(String next, {bool fromField = false}) {
    if (next == value) return;
    value = next;
    if (!fromField) onText?.call(next);
    _sync();
  }

  /// A touch takes over from the script.
  void stopScript() {
    if (!playing) return;
    playing = false;
    _steps.removeWhere((s) => s.$4);
    _sync();
  }

  void openUp({required bool byHand}) {
    if (opened || busy) return;
    opened = true;
    open.retarget(1, clock, _K.openTime, reduced ? _K.out : _K.snap);
    _sync();
  }

  /// Folds the card away, after sending what it holds or because it was dismissed. Returns
  /// whether it closed.
  bool close({required bool sending, required bool byHand}) {
    if (byHand) {
      stopScript();
      _setPressed(false);
    }
    if (!opened || busy || (sending && !ready)) return false;
    focused = false;
    _setPressed(false);
    busy = true;
    if (reduced) {
      open.retarget(0, clock, _K.openTime, _K.out);
      _schedule(clock + _K.openTime, _reducedDone);
    } else {
      fold.retarget(1, clock, _K.foldTime, _K.easeInOut);
      _schedule(clock + _K.foldTime, _folded);
      const drawAt = _K.foldTime + _K.goneTime + _K.drawAfter;
      _schedule(clock + drawAt, _drawAgain);
      _schedule(clock + drawAt + _K.drawTime, _done);
    }
    _sync();
    return true;
  }

  void setFocused(bool on) {
    if (on == focused) return;
    focused = on;
    if (on && playing) {
      stopScript();
      edit('');
    }
    _sync();
  }

  /// The caret of autoplay: on, blinking every [RainbowOutlineSearchMotion.blink] once keys stop,
  /// each change eased over 0.08 s.
  double get caretOpacity {
    if (!(playing && opened && !focused)) return 0;
    final d = clock - caretSince;
    final k = (d / _K.blink).floor();
    if (k <= 0) return 1;
    final on = k.isEven ? 1.0 : 0.0;
    final u = clampUnit((d - k * _K.blink) / .08);
    return lerpD(1 - on, on, _K.easeOut.transform(u));
  }
}
