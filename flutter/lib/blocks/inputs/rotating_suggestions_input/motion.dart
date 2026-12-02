import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// Layout numbers of Rotating Suggestions Input (Swift's `Metrics`).
abstract final class RsiMetrics {
  static const double panelWidth = 350, panelHeight = 400, panelRadius = 40;
  static const double titleY = 36, markY = 108, markSize = 60;

  static const int slots = 3;
  static const double stackTop = 176, pillHeight = 34, pillGap = 8;
  static const double pillPadLeft = 11, pillPadRight = 14;
  static const double iconSize = 15, iconGap = 7, pillFont = 14;

  /// How far a text travels on its way out and on its way in.
  static const double slide = 6;

  static const double plusX = 32, fieldX = 56, fieldTop = 306;
  static const double fieldWidth = 278, fieldHeight = 44, fieldPadX = 16;
  static const double fieldFont = 15, sendSize = 32, footnoteY = 372;

  static const double liftScale = 1.05, liftRise = 5, flownScale = .6;
  static const double returnScale = .8, popScale = .4, pressScale = .86;
  static const double clearRise = 6;

  static double pillTop(int slot) => stackTop + slot * (pillHeight + pillGap);

  static TextStyle pillStyle(Color color) =>
      typeStyle(pillFont, color, family: systemFamily(pillFont));

  static double textWidth(String text, double size) => text.isEmpty
      ? 0
      : textPainter(text, typeStyle(size, const Color(0xFF000000))).width;

  static double pillWidth(String label) {
    const chrome = pillPadLeft + iconSize + iconGap + pillPadRight;
    return math.min(fieldWidth, chrome + textWidth(label, pillFont).ceil());
  }
}

/// Springs (mass 1, stiffness, damping coefficient) and timings of the picked pill.
abstract final class RsiTiming {
  static const double liftK = 380, liftC = 20, popK = 420, popC = 24;

  // A picked suggestion, in seconds from the tap.
  static const double lift = .16, fly = .3, typeAt = .4, typeSpan = .8;
  static const double slowestKey = .045, pressAt = 1.9, press = .12, clear = .2;

  // The autoplay loop, in seconds from its start.
  static const double rotateEvery = 1.4, change = .35, stagger = .1;
  static const rotateAt = [.8, 2.2];
  static const double pickAt = 3.2, homeAt = 6.85, loop = 8.4, resumeAfter = 3;
  static const int pickSlot = 2;

  static const flyCurve = Cubic(.5, 0, .8, .4);
  static const changeCurve = Cubic(.4, 0, .2, 1);
  static const easeOut = Cubic(0, 0, .58, 1);
  static const easeIn = Cubic(.42, 0, 1, 1);

  /// The press style's ease (`timingCurve(0.23, 1, 0.32, 1)`).
  static const pressCurve = Cubic(.23, 1, .32, 1);

  static const suggestions = [
    [
      'Make an image of a rocket',
      'Top books of the year',
      'Discuss the theory of relativity',
    ],
    [
      'Show the concept of time travel',
      'Top books of the year',
      'Explain weather versus climate',
    ],
    [
      'Capture a serene mountain lake',
      'Fashion trends for next season',
      'What are the Seven Wonders?',
    ],
    [
      'Render a superhero in action',
      'Current environmental issues',
      'How do neural networks work?',
    ],
  ];
}

typedef _T = RsiTiming;
typedef _M = RsiMetrics;

/// A value animated on the block's clock: a curve with a delay, a SwiftUI interpolating spring,
/// or a jump. Retargeting starts from the value shown at that moment.
class RsiAnim {
  RsiAnim(double value) : _from = value, _to = value;

  double _from, _to, _start = -1e9, _delay = 0, _duration = 0;
  Curve? _curve;
  double _k = 0, _damping = 1, _settle = 0;

  double get target => _to;

  double value(double now) {
    final t = now - _start - _delay;
    if (_curve != null) {
      if (_duration <= 0) return _to;
      return _from + (_to - _from) * _curve!.transform(clamp01(t / _duration));
    }
    if (_k > 0) {
      if (t >= _settle) return _to;
      return spring(_from, _to, t, stiffness: _k, damping: _damping);
    }
    return _to;
  }

  bool running(double now) {
    final t = now - _start - _delay;
    if (_curve != null) return t < _duration;
    if (_k > 0) return t < _settle;
    return false;
  }

  void jump(double v) {
    _from = _to = v;
    _curve = null;
    _k = 0;
  }

  void curve(
    double v,
    double now,
    Curve c,
    double duration, [
    double delay = 0,
  ]) {
    if (v == _to && !running(now)) return;
    _from = value(now);
    _to = v;
    _start = now;
    _delay = delay;
    _duration = duration;
    _curve = c;
    _k = 0;
  }

  /// `interpolatingSpring(mass: 1, stiffness: k, damping: c)`.
  void springTo(double v, double now, double k, double c) {
    if (v == _to && !running(now)) return;
    _from = value(now);
    _to = v;
    _start = now;
    _delay = 0;
    _curve = null;
    _k = k;
    _damping = c / (2 * math.sqrt(k));
    _settle = springSettleTime(stiffness: k, damping: _damping, epsilon: 1e-5);
  }
}

enum RsiStage { idle, lifted, flown, away }

/// One pill: its label (and the one leaving), the label change's timing, and the picked look.
class RsiPill {
  RsiPill(this.label);

  String label;
  String? previous;
  double changeAt = -1e9, changeDelay = 0;
  final scale = RsiAnim(1), dx = RsiAnim(0), dy = RsiAnim(0);
  final opacity = RsiAnim(1), lift = RsiAnim(0);

  /// 0 → 1 through the label change.
  double changeProgress(double now) {
    if (previous == null) return 1;
    return _T.changeCurve.transform(
      clamp01((now - changeAt - changeDelay) / _T.change),
    );
  }

  bool changing(double now) =>
      previous != null && now - changeAt - changeDelay < _T.change;

  double width(double now) {
    final u = changeProgress(now);
    final to = _M.pillWidth(label);
    if (u >= 1 || previous == null) return to;
    return lerpDouble(_M.pillWidth(previous!), to, u)!;
  }
}

/// The SwiftUI view's state and its `.task(id:)` chains as one model with its own clock: each
/// pending step runs at its own time in [advance], so the loop, a finger and `previewTime`
/// share one code path.
class RsiModel {
  RsiModel({required this.autoPlay, required this.reduced});

  final bool autoPlay, reduced;
  double clock = 0;
  String value = '';
  bool focused = false, scripted = false;
  int set = 0;
  double lastRotation = 0;
  int? picked;
  bool pickedByHand = false;
  RsiStage stage = RsiStage.idle;
  String _pickText = '';
  bool caretOn = false, clearing = false;
  double lastKey = -1e9;
  final pressed = RsiAnim(1), clear = RsiAnim(0);
  final placeholder = RsiAnim(1), sendScale = RsiAnim(_M.popScale);
  final sendOpacity = RsiAnim(0);
  final pills = [
    for (var i = 0; i < _M.slots; i++) RsiPill(_T.suggestions[0][i]),
  ];

  /// What the widget hears about: the field's text, a send, a pick, a haptic.
  void Function(String)? onText, onSend, onSelect;
  void Function()? onHaptic;

  // Pending steps, sorted by time: (at, tag, kind, arg).
  final _steps = <(double, int, int, int)>[];
  static const _tRun = 0, _tPick = 1, _tSend = 2, _tResume = 3;
  static const _advance = 0,
      _pick = 1,
      _home = 2,
      _loop = 3,
      _free = 4,
      _scriptStart = 5,
      _fly = 10,
      _key = 11,
      _away = 12,
      _press = 13,
      _sendPick = 14,
      _nextSet = 15,
      _return = 16,
      _finishSend = 20,
      _resume = 30;

  bool get hasText => value.isNotEmpty;

  bool get busy =>
      _steps.isNotEmpty ||
      pressed.running(clock) ||
      clear.running(clock) ||
      placeholder.running(clock) ||
      sendScale.running(clock) ||
      sendOpacity.running(clock) ||
      (caretOn && !focused) ||
      pills.any(
        (p) =>
            p.changing(clock) ||
            p.scale.running(clock) ||
            p.dx.running(clock) ||
            p.dy.running(clock) ||
            p.opacity.running(clock) ||
            p.lift.running(clock),
      );

  void _schedule(double at, int tag, int kind, [int arg = 0]) {
    var i = _steps.length;
    while (i > 0 && _steps[i - 1].$1 > at) {
      i--;
    }
    _steps.insert(i, (at, tag, kind, arg));
  }

  void _cancel(int tag) => _steps.removeWhere((s) => s.$2 == tag);

  /// Runs every step due by [to], each at its own time, then moves the clock to [to].
  void advance(double to) {
    while (_steps.isNotEmpty && _steps.first.$1 <= to) {
      final s = _steps.removeAt(0);
      clock = math.max(clock, s.$1);
      _run(s.$3, s.$4);
    }
    clock = math.max(clock, to);
  }

  String label(int slot) => _T.suggestions[set][slot];

  void restart() {
    scripted = autoPlay && !reduced;
    cancelPick();
    _setSet(0);
    _restartRun();
  }

  void _restartRun() {
    _cancel(_tRun);
    if (scripted) {
      if (set != 0) {
        _setSet(0);
        _schedule(clock + _T.rotateEvery, _tRun, _scriptStart);
      } else {
        _startScript(clock);
      }
    } else if (!reduced) {
      _schedule(math.max(clock, lastRotation + _T.rotateEvery), _tRun, _free);
    }
  }

  void _startScript(double start) {
    for (final at in _T.rotateAt) {
      _schedule(start + at, _tRun, _advance);
    }
    _schedule(start + _T.pickAt, _tRun, _pick);
    _schedule(start + _T.homeAt, _tRun, _home);
    _schedule(start + _T.loop, _tRun, _loop);
  }

  void _run(int kind, int arg) {
    switch (kind) {
      case _advance:
        _setSet((set + 1) % _T.suggestions.length);
      case _pick:
        pick(_T.pickSlot, byHand: false);
      case _home:
        _setSet(0);
      case _loop || _scriptStart:
        _startScript(clock);
      case _free:
        final wait = _T.rotateEvery - (clock - lastRotation);
        if (wait > 1e-9) {
          _schedule(clock + wait, _tRun, _free);
        } else if (picked == null) {
          _setSet((set + 1) % _T.suggestions.length);
          _schedule(clock + _T.rotateEvery, _tRun, _free);
        } else {
          _schedule(clock + .2, _tRun, _free);
        }
      case _fly:
        _setStage(RsiStage.flown);
      case _key:
        if (arg == 1) caretOn = true;
        _setValue(_pickText.substring(0, arg));
        lastKey = clock;
      case _away:
        _setStage(RsiStage.away);
      case _press:
        pressed.curve(_M.pressScale, clock, _T.easeOut, _T.press);
      case _sendPick:
        pressed.curve(1, clock, _T.easeOut, _T.press);
        caretOn = false;
        send(byHand: pickedByHand);
      case _nextSet:
        _setSet((set + 1) % _T.suggestions.length);
      case _return:
        picked = null;
        _setStage(RsiStage.idle);
        _bumpResume();
      case _finishSend:
        _setValue('');
        clearing = false;
        clear.jump(0);
        if (picked == null) _bumpResume();
      case _resume:
        if (!focused && !hasText && picked == null) {
          scripted = true;
          _restartRun();
        }
    }
  }

  void _setSet(int next) {
    lastRotation = clock;
    if (next == set) return;
    set = next;
    for (var i = 0; i < _M.slots; i++) {
      final p = pills[i];
      final text = label(i);
      if (text == p.label) continue;
      final away = picked == i && stage == RsiStage.away;
      if (away) {
        p
          ..label = text
          ..previous = null;
      } else {
        p
          ..previous = p.label
          ..label = text
          ..changeAt = clock
          ..changeDelay = i * _T.stagger;
      }
    }
  }

  void _setStage(RsiStage next) {
    stage = next;
    for (var i = 0; i < _M.slots; i++) {
      final p = pills[i];
      final mine = picked == i;
      var scale = 1.0, dx = 0.0, dy = 0.0, opacity = 1.0, lift = 0.0;
      if (mine) {
        switch (next) {
          case RsiStage.lifted:
            scale = _M.liftScale;
            dy = -_M.liftRise;
            lift = 1;
          case RsiStage.flown:
            scale = _M.flownScale;
            final centre = _M.pillTop(i) + _M.pillHeight / 2;
            dx = _M.fieldPadX - _M.pillPadLeft;
            dy = _M.fieldTop + _M.fieldHeight / 2 - centre;
            opacity = 0;
          case RsiStage.away:
            scale = _M.returnScale;
            opacity = 0;
          case RsiStage.idle:
            break;
        }
        if (reduced) {
          scale = 1;
          dx = dy = 0;
        }
      }
      void to(RsiAnim a, double v) {
        if (reduced) {
          if (next == RsiStage.away) {
            a.jump(v);
          } else {
            a.curve(v, clock, _T.easeOut, .2);
          }
          return;
        }
        switch (next) {
          case RsiStage.lifted:
            a.springTo(v, clock, _T.liftK, _T.liftC);
          case RsiStage.flown:
            a.curve(v, clock, _T.flyCurve, _T.fly);
          case RsiStage.away:
            a.jump(v);
          case RsiStage.idle:
            a.springTo(v, clock, _T.popK, _T.popC);
        }
      }

      to(p.scale, scale);
      to(p.dx, dx);
      to(p.dy, dy);
      to(p.opacity, opacity);
      to(p.lift, lift);
    }
  }

  void _setValue(String next, {bool fromField = false}) {
    final had = hasText;
    value = next;
    if (!fromField) onText?.call(next);
    if (had != hasText) {
      final on = hasText ? 1.0 : 0.0;
      placeholder.curve(1 - on, clock, _T.easeOut, .2);
      if (reduced) {
        sendScale.jump(1);
        sendOpacity.curve(on, clock, _T.easeOut, .2);
      } else {
        sendScale.springTo(on > 0 ? 1 : _M.popScale, clock, _T.popK, _T.popC);
        sendOpacity.springTo(on, clock, _T.popK, _T.popC);
      }
    }
  }

  /// The user typed into the field.
  void edit(String next) => _setValue(next, fromField: true);

  void _bumpResume() {
    _cancel(_tResume);
    if (autoPlay && !reduced && !scripted && !focused) {
      _schedule(clock + _T.resumeAfter, _tResume, _resume);
    }
  }

  void stopScript() {
    if (!scripted) return;
    scripted = false;
    _restartRun();
  }

  void cancelPick() {
    // Only a suggestion that was on its way into the field is taken out again.
    final typing = picked != null;
    picked = null;
    _setStage(RsiStage.idle);
    caretOn = false;
    pressed.curve(1, clock, _T.easeOut, _T.press);
    clearing = false;
    clear.jump(0);
    _cancel(_tPick);
    if (typing && hasText) _setValue('');
  }

  void pick(int slot, {required bool byHand}) {
    final suggestion = label(slot);
    if (picked != null || clearing || suggestion.isEmpty) return;
    if (byHand) {
      stopScript();
      onHaptic?.call();
      onSelect?.call(suggestion);
    }
    pickedByHand = byHand;
    picked = slot;
    _pickText = suggestion;
    _setStage(RsiStage.lifted);
    _cancel(_tPick);
    final s = clock;
    _schedule(s + _T.lift, _tPick, _fly);
    final key = math.min(_T.slowestKey, _T.typeSpan / suggestion.length);
    for (var c = 1; c <= suggestion.length; c++) {
      _schedule(s + _T.typeAt + key * (c - 1), _tPick, _key, c);
    }
    _schedule(s + _T.typeAt + key * suggestion.length, _tPick, _away);
    _schedule(s + _T.pressAt, _tPick, _press);
    _schedule(s + _T.pressAt + _T.press, _tPick, _sendPick);
    const next = _T.pressAt + _T.press + _T.clear + .02;
    _schedule(s + next, _tPick, _nextSet);
    _schedule(s + next + slot * _T.stagger, _tPick, _return);
  }

  void send({required bool byHand}) {
    final message = value.trim();
    if (clearing || message.isEmpty) return;
    if (byHand) {
      if (picked == null) onHaptic?.call();
      onSend?.call(message);
    }
    clearing = true;
    clear.curve(1, clock, _T.easeIn, _T.clear);
    _cancel(_tSend);
    _schedule(clock + _T.clear, _tSend, _finishSend);
  }

  void setFocused(bool on) {
    if (on == focused) return;
    focused = on;
    if (on && scripted) {
      stopScript();
      cancelPick();
    }
    _bumpResume();
  }

  /// Solid while letters are landing; after half a second without one it blinks like the
  /// system caret.
  double get caretOpacity {
    if (!caretOn || focused) return 0;
    final idle = clock - lastKey;
    if (idle <= .5) return 1;
    final t = (idle - .5) % 1;
    if (t < .12) return 1 - t / .12;
    if (t < .5) return 0;
    if (t < .62) return (t - .5) / .12;
    return 1;
  }
}
