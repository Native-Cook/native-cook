import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Swift's `Metrics`, `Springs`, `Enter`, `Script` and `Palette` (points, seconds).
abstract final class ModelPickerPromptMotion {
  static const width = 350.0, height = 500.0;
  static const glowY = 236.0, glowRadius = 250.0;

  static const titleY = 150.0, titleHeight = 48.0, markSize = 30.0;
  static const titleLift = 42.0, titleLiftScale = .86;

  static const answerTop = 136.0, answerLine = 10.0, answerGap = 9.0;
  static const answerWidths = [262.0, 290.0, 184.0];

  static const boxX = 14.0,
      boxTop = 196.0,
      boxWidth = 322.0,
      boxHeight = 100.0,
      boxRadius = 18.0;
  static const padX = 16.0, padTop = 14.0, textWidth = boxWidth - padX * 2;
  static const enterBlur = 12.0, enterScale = .92;

  static const fontSize = 16.0, placeholderSize = 15.0, line = 21.0;
  static const maxLines = 2, caretHeight = 19.0, caretRoom = 3.0;

  static const rowY = 77.0, rowHeight = 30.0, plusX = 24.0, actionX = 299.0;
  static const modelRight = 276.0, modelName = 110.0, roll = 9.0;
  static const sendSize = 30.0, sendRadius = 9.0;
  static const ringSize = 26.0, ringArc = .78, stopSize = 9.0;
  static const swapScale = .4, pressScale = .88;

  static const maxChips = 4,
      chipGap = 14.0,
      chipHeight = 30.0,
      chipRadius = 9.0,
      chipSpacing = 6.0,
      chipFlyX = 44.0,
      chipFlyY = 30.0;

  static const menuGap = 6.0,
      menuWidth = 262.0,
      menuRow = 50.0,
      menuPad = 6.0,
      menuRadius = 14.0,
      menuScale = .9;

  // Entrance, from the first appearance.
  static const boxAt = .1, boxIn = .5, chipsAt = .3, chipEvery = .12;

  // The autoplay loop, from its start.
  static const caretAt = .5, typeAt = .8, typeSpan = 1.5, slowestKey = .06;
  static const pressAt = 2.75, press = .12, menuAt = 5.9, flash = .16;
  static const chooseAt = 7.0, loop = 8.6;

  /// Two loops: the label goes to the second model and back, so the frames repeat every 17.2 s.
  static const cycle = loop * 2;

  static const fade = .2, rollTime = .3, menuClose = .16;
  static const answerAt = .15, answerStagger = .15, answerGrow = .35;
  static const shimmerSweep = 1.2, ringTurn = 1.6, resumeAfter = 3.0;
  static const generateFor = 2.4;

  static const name = 'Atlas';
  static const placeholder = 'How can I help you today?';
  static const script = 'Plan three days in Lisbon in May';
  static const models = [
    ('Swift', 'Fastest for everyday tasks'),
    ('Balanced', 'Smart and quick for most work'),
    ('Deep', 'Thinks longer on hard problems'),
  ];
  static const chips = ['Create', 'Write', 'Learn', 'Code'];

  // SwiftUI interpolatingSpring(stiffness:damping:) as (stiffness, damping ratio).
  static final lift = PromptMotion.spring(220, 22 / (2 * math.sqrt(220)));
  static final swap = PromptMotion.spring(420, 24 / (2 * math.sqrt(420)));
  static final chip = PromptMotion.spring(300, 20 / (2 * math.sqrt(300)));
  static final menu = PromptMotion.spring(420, 28 / (2 * math.sqrt(420)));

  static const fadeOut = PromptMotion.ease(Curves.easeOut, fade);
  static const pressOut = PromptMotion.ease(Curves.easeOut, press);
  static const tap = PromptMotion.ease(easeOutStrong, .13);
  static const glow = PromptMotion.ease(Curves.easeInOut, .6);
  static const closeMenu = PromptMotion.ease(Curves.easeOut, menuClose);
  static const lit = PromptMotion.ease(Curves.easeOut, .12);
  static const rollCurve = Cubic(.4, 0, .2, 1);

  /// Seconds after typing starts at which each letter lands: uneven like a person's typing
  /// (a beat after a space, a pause after punctuation) but the same every time.
  static final keys = () {
    const jitter = <double>[0, .45, -.2, .6, .1, -.3, .75];
    final weights = <double>[];
    String? previous;
    for (var i = 0; i < script.length; i++) {
      var weight = 1 + jitter[i % jitter.length];
      if (previous == ' ') weight += .6;
      if (previous != null && ',.?!'.contains(previous)) weight += 3.2;
      weights.add(i == 0 ? 0 : weight);
      previous = script[i];
    }
    final total = weights.fold(0.0, (a, b) => a + b);
    final unit = math.min(typeSpan / math.max(total, 1), slowestKey);
    var at = 0.0;
    return [for (final w in weights) at += w * unit];
  }();

  /// Solid while keys are landing; after half a second without one it blinks like the system caret.
  static double blink(double idle) {
    if (idle <= .5) return 1;
    final t = (idle - .5) % 1;
    if (t < .12) return 1 - t / .12;
    if (t < .5) return 0;
    if (t < .62) return (t - .5) / .12;
    return 1;
  }
}

typedef _M = ModelPickerPromptMotion;

/// How a value moves to a new target: a spring (stiffness, damping ratio), a timed curve, or at once.
class PromptMotion {
  const PromptMotion.spring(this.stiffness, this.ratio)
    : curve = null,
      duration = 0;
  const PromptMotion.ease(this.curve, this.duration) : stiffness = 0, ratio = 0;
  const PromptMotion.none()
    : curve = null,
      duration = 0,
      stiffness = 0,
      ratio = 0;

  final double stiffness, ratio, duration;
  final Curve? curve;
  bool get isSpring => stiffness > 0;
}

/// One animated number, closed form in time. A start in the future is a delay; retargeting keeps a
/// spring's velocity, a curve starts from where the value is.
class PromptChannel {
  PromptChannel(double v) : _from = v, _to = v;

  double _from, _to, _at = -1e9, _v = 0;
  PromptMotion _m = const PromptMotion.none();

  double get target => _to;

  double value(double t) {
    final u = t - _at;
    final m = _m;
    if (m.isSpring) {
      if (u > springSettleTime(stiffness: m.stiffness, damping: m.ratio)) {
        return _to;
      }
      return spring(
        _from,
        _to,
        u,
        velocity: _v,
        stiffness: m.stiffness,
        damping: m.ratio,
      );
    }
    final c = m.curve;
    if (c == null || u >= m.duration) return _to;
    if (u <= 0) return _from;
    return _from + (_to - _from) * c.transform(u / m.duration);
  }

  void animate(double target, double t, PromptMotion m, {double delay = 0}) {
    if (target == _to) return;
    final v = value(t);
    _v = m.isSpring && _m.isSpring && t > _at
        ? (v - value(t - 1e-3)) / 1e-3
        : 0;
    _from = v;
    _to = target;
    _at = t + delay;
    _m = m;
  }

  void jump(double v) {
    _from = _to = v;
    _m = const PromptMotion.none();
    _v = 0;
  }

  bool settled(double t) {
    final m = _m;
    if (m.isSpring) {
      return t - _at >
          springSettleTime(stiffness: m.stiffness, damping: m.ratio);
    }
    return t - _at >= m.duration;
  }
}

/// Everything the block shows, changed by the script and by touches at given times.
class PromptModel {
  PromptModel({this.reduced = false});

  bool reduced;

  /// The script owns the text ([typed]); otherwise it is the field's ([handText]).
  bool playing = false;
  String typed = '', handText = '';
  bool caretOn = false;
  double lastKey = -100;

  bool sending = false, generating = false, menuOpen = false;
  double genSince = -100, genStop = -100;
  double? _clearAt, _endAt;

  int selected = 0, rollFrom = 0;
  double rollAt = -100;
  int? flashed, pressedRow;

  /// Called when the answer ends by itself (the block re-arms its resume timer).
  void Function()? onIdle;

  String get shown => playing ? typed : handText;
  bool get hasText => shown.isNotEmpty;
  int get mode => generating ? 2 : (hasText ? 1 : 0);

  final box = PromptChannel(0);
  final chips = List.generate(_M.maxChips, (_) => PromptChannel(0));
  final lift = PromptChannel(0), glow = PromptChannel(0);
  final answer = List.generate(3, (_) => PromptChannel(0));
  final modes = [PromptChannel(1), PromptChannel(0), PromptChannel(0)];
  final textAlpha = PromptChannel(1), placeholder = PromptChannel(1);
  final sendPress = PromptChannel(1), modelPress = PromptChannel(1);
  final menu = PromptChannel(0), chevron = PromptChannel(0);
  final rows = List.generate(_M.models.length, (_) => PromptChannel(0));
  final checks = List.generate(
    _M.models.length,
    (i) => PromptChannel(i == 0 ? 1 : 0),
  );

  List<PromptChannel> get _all => [
    box,
    ...chips,
    lift,
    glow,
    ...answer,
    ...modes,
    textAlpha,
    placeholder,
    sendPress,
    modelPress,
    menu,
    chevron,
    ...rows,
    ...checks,
  ];

  bool settled(double t) =>
      _clearAt == null &&
      _endAt == null &&
      t - rollAt > _M.rollTime &&
      _all.every((c) => c.settled(t));

  PromptMotion _spring(PromptMotion m) => reduced ? _M.fadeOut : m;

  /// The box fades in from a blur, then the chips fly in one at a time; [at] is the first appearance.
  void enter(double at) {
    if (reduced) {
      entered();
      return;
    }
    box.animate(1, at + _M.boxAt, PromptMotion.ease(Curves.easeOut, _M.boxIn));
    for (var i = 0; i < chips.length; i++) {
      chips[i].animate(1, at + _M.chipsAt + i * _M.chipEvery, _M.chip);
    }
  }

  void entered() {
    box.jump(1);
    for (final c in chips) {
      c.jump(1);
    }
  }

  void _sync(double t, {required bool hadText, required int oldMode}) {
    final m = mode;
    if (m != oldMode) {
      for (var i = 0; i < 3; i++) {
        modes[i].animate(i == m ? 1 : 0, t, _spring(_M.swap));
      }
    }
    final target = hasText || caretOn ? 0.0 : 1.0;
    placeholder.animate(
      target,
      t,
      hasText != hadText ? _M.fadeOut : const PromptMotion.none(),
    );
  }

  void _change(double t, void Function() f) {
    final hadText = hasText, oldMode = mode;
    f();
    _sync(t, hadText: hadText, oldMode: oldMode);
  }

  void setCaret(bool on, double t) => _change(t, () {
    caretOn = on;
    lastKey = t;
  });

  void type(String text, double t) => _change(t, () {
    typed = text;
    lastKey = t;
  });

  void setHandText(String text, double t) => _change(t, () => handText = text);

  void setPlaying(bool on, double t) => _change(t, () => playing = on);

  void _setGenerating(bool on, double t) {
    _change(t, () => generating = on);
    if (on) {
      genSince = t;
    } else {
      genStop = t;
    }
    lift.animate(on ? 1 : 0, t, _spring(_M.lift));
    glow.animate(on ? 1 : 0, t, _M.glow);
    for (var i = 0; i < answer.length; i++) {
      if (on) {
        answer[i].animate(
          1,
          t,
          PromptMotion.ease(Curves.easeOut, _M.answerGrow),
          delay: _M.answerAt + i * _M.answerStagger,
        );
      } else {
        answer[i].animate(0, t, _M.fadeOut);
      }
    }
  }

  /// Sends what is shown. False when there is nothing to send or an answer is on its way.
  bool send(double t) {
    if (generating || sending || shown.trim().isEmpty) return false;
    sending = true;
    textAlpha.animate(0, t, _M.fadeOut);
    _change(t, () => caretOn = false);
    _setGenerating(true, t);
    _clearAt = t + _M.fade;
    _endAt = t + _M.generateFor;
    return true;
  }

  void _clearText(double t) {
    _change(t, () {
      if (playing) {
        typed = '';
      } else {
        handText = '';
      }
    });
    sending = false;
    textAlpha.jump(1);
  }

  /// Ends the answer early. Returns whether the field must be emptied.
  bool stop(double t) {
    if (!generating) return false;
    final clear = sending;
    if (sending) _clearText(t);
    _clearAt = _endAt = null;
    _setGenerating(false, t);
    return clear;
  }

  /// Applies the answer's own steps (clear the sent text, end) up to [t], each at its own time.
  /// Returns true when the hand-typed text was cleared.
  bool advance(double t) {
    var cleared = false;
    final c = _clearAt;
    if (c != null && t >= c) {
      _clearAt = null;
      cleared = !playing;
      _clearText(c);
    }
    final e = _endAt;
    if (e != null && t >= e) {
      _endAt = null;
      _setGenerating(false, e);
      onIdle?.call();
    }
    return cleared;
  }

  void pressSend(bool down, double t) =>
      sendPress.animate(down ? _M.pressScale : 1, t, _M.pressOut);
  void pressModel(bool down, double t) =>
      modelPress.animate(down ? _M.pressScale : 1, t, _M.pressOut);

  void setMenu(bool open, double t) {
    if (open == menuOpen) return;
    menuOpen = open;
    menu.animate(open ? 1 : 0, t, open ? _spring(_M.menu) : _M.closeMenu);
    chevron.animate(open ? 1 : 0, t, _M.fadeOut);
  }

  void _lightRows(double t) {
    for (var i = 0; i < rows.length; i++) {
      rows[i].animate(pressedRow == i || flashed == i ? 1 : 0, t, _M.lit);
    }
  }

  void flash(int? row, double t) {
    flashed = row;
    _lightRows(t);
  }

  void pressRow(int? row, double t) {
    pressedRow = row;
    _lightRows(t);
  }

  void choose(int index, double t) {
    if (index != selected) {
      rollFrom = selected;
      rollAt = t;
      selected = index;
    }
    for (var i = 0; i < checks.length; i++) {
      checks[i].animate(i == index ? 1 : 0, t, _M.closeMenu);
    }
    flashed = null;
    _lightRows(t);
    setMenu(false, t);
  }

  /// A touch stops the script and leaves the box at rest.
  void reset(double t) {
    _change(t, () {
      typed = '';
      caretOn = false;
    });
    pressSend(false, t);
    pressModel(false, t);
    flash(null, t);
    setMenu(false, t);
    if (sending) {
      sending = false;
      textAlpha.jump(1);
    }
    _clearAt = _endAt = null;
    if (generating) _setGenerating(false, t);
  }

  /// The answer's clock: frozen once it has ended.
  double genElapsed(double t) =>
      math.max(0, (generating ? t : genStop) - genSince);
}

/// The autoplay script played into [m] for loop times in ([from], [to]], at [origin] + loop time.
void playPromptScript(PromptModel m, double from, double to, double origin) {
  bool hit(double at) => at > from && at <= to;
  void at(double time, void Function(double t) f) {
    if (!hit(time)) return;
    m.advance(origin + time);
    f(origin + time);
  }

  at(_M.caretAt, (t) => m.setCaret(true, t));
  for (var i = 0; i < _M.keys.length; i++) {
    at(_M.typeAt + _M.keys[i], (t) => m.type(_M.script.substring(0, i + 1), t));
  }
  at(_M.pressAt, (t) => m.pressSend(true, t));
  at(_M.pressAt + _M.press, (t) {
    m.pressSend(false, t);
    m.send(t);
  });
  at(_M.menuAt - _M.press, (t) => m.pressModel(true, t));
  at(_M.menuAt, (t) {
    m.pressModel(false, t);
    m.setMenu(true, t);
  });
  // The second model, then back to the first on the next loop.
  final target = m.selected == 0 ? 1 : 0;
  at(_M.chooseAt - _M.flash, (t) => m.flash(target, t));
  at(_M.chooseAt, (t) => m.choose(target, t));
}
