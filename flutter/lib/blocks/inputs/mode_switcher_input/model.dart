import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = ModeSwitcherInputMetrics;
typedef _Slot = ModeSwitcherInputSlot;
typedef _Tint = ModeSwitcherInputTint;

/// The controls a finger (or the script's finger) can hold down.
enum ModeSwitcherInputControl { add, tone, mode, voice, send }

/// Everything the composer shows, as discrete state and animated slots; the widget reads it at
/// `now`. The autoplay script and the finger write it the same way, so a preview frame is the
/// same events replayed up to its time.
class ModeSwitcherInputModel {
  ModeSwitcherInputModel({
    required this.modes,
    required this.tones,
    required this.initialMode,
    required this.script,
    required this.modeWidths,
    required this.toneWidths,
    this.reduced = false,
  }) : keys = _K.keyTimes(script.length),
       mode = initialMode,
       roll = _Slot(initialMode.toDouble()),
       modeWidth = _Slot(modeWidths[initialMode]),
       toneRoll = _Slot(0),
       toneWidth = _Slot(toneWidths.isEmpty ? 0 : toneWidths[0]),
       rowIn = [for (final _ in modes) _Slot(0)],
       rowDown = [for (final _ in modes) _Slot(0)],
       presses = [for (final _ in ModeSwitcherInputControl.values) _Slot(0)];

  final List<ModeSwitcherInputMode> modes;
  final List<String> tones;
  final int initialMode;
  final String script;
  final List<double> keys, modeWidths, toneWidths;
  bool reduced;

  int mode, tone = 0;

  /// The script is running: the field is not focused and the composer draws its own caret.
  bool playing = false;

  /// The script's stand-in for focus, and its text.
  bool engaged = false;
  String draft = '';
  double keyAt = 0;
  bool menuOpen = false;
  int? heldRow;

  /// The text on its way out of the field.
  String ghost = '';

  final _Slot roll, modeWidth, toneRoll, toneWidth;
  final _Slot panel = _Slot(0), chevron = _Slot(0);
  final List<_Slot> rowIn, rowDown, presses;
  final _Slot shift = _Slot(1), lap = _Slot(1);
  final _Slot ghostGone = _Slot(1), placeholder = _Slot(1);
  (_Tint, _Tint)? _leaving;

  late final List<_Slot> _slots = [
    roll,
    modeWidth,
    toneRoll,
    toneWidth,
    panel,
    chevron,
    ...rowIn,
    ...rowDown,
    ...presses,
    shift,
    lap,
    ghostGone,
    placeholder,
  ];

  bool settled(double now) => _slots.every((s) => s.settled(now));

  /// The colours of the glows: those of the mode in use, or on the way to them.
  (_Tint, _Tint) tints(double now) {
    final m = modes[mode];
    final target = (_Tint.hex(m.warm), _Tint.hex(m.cool));
    final leaving = _leaving;
    if (leaving == null || reduced) return target;
    final k = clamp01(shift.at(now));
    return (leaving.$1.mixed(target.$1, k), leaving.$2.mixed(target.$2, k));
  }

  void _rollTo(_Slot slot, double target, double now) {
    if (reduced) {
      slot.timing(target, now, Curves.easeOut, .2);
    } else {
      slot.springTo(target, now, _K.rollStiffness, _K.rollDamping);
    }
  }

  void choose(int slot, double now) {
    if (slot < 0 || slot >= modes.length || slot == mode) return;
    _leaving = tints(now);
    mode = slot;
    shift
      ..jump(0)
      ..timing(1, now, Curves.easeInOut, _K.shift);
    _rollTo(roll, slot.toDouble(), now);
    _rollTo(modeWidth, modeWidths[slot], now);
  }

  void stepTone(double now) {
    if (tones.isEmpty) return;
    tone = (tone + 1) % tones.length;
    _rollTo(toneRoll, tone.toDouble(), now);
    _rollTo(toneWidth, toneWidths[tone], now);
  }

  void setMenu(bool open, double now) {
    if (open == menuOpen) return;
    menuOpen = open;
    final target = open ? 1.0 : 0.0;
    if (reduced) {
      panel.timing(target, now, Curves.easeOut, .2);
      chevron.jump(target);
    } else if (open) {
      panel.springTo(1, now, _K.menuStiffness, _K.menuDamping);
      chevron.springTo(1, now, _K.menuStiffness, _K.menuDamping);
    } else {
      panel.timing(0, now, Curves.easeIn, .14);
      chevron.timing(0, now, Curves.easeIn, .14);
    }
    for (var i = 0; i < rowIn.length; i++) {
      if (open) {
        rowIn[i].timing(1, now, Curves.easeOut, .2, .05 + i * .04);
      } else {
        rowIn[i].timing(0, now, Curves.easeOut, .1);
      }
    }
  }

  void setHeldRow(int? row, double now) {
    heldRow = row;
    for (var i = 0; i < rowDown.length; i++) {
      rowDown[i].timing(row == i ? 1 : 0, now, Curves.easeOut, .12);
    }
  }

  void press(ModeSwitcherInputControl control, bool down, double now) =>
      presses[control.index].timing(down ? 1 : 0, now, easeOutStrong, _K.press);

  /// The placeholder waits for the sent text to clear the field before it returns.
  void syncPlaceholder(bool empty, double now) {
    if (!empty) {
      placeholder.jump(0);
    } else if (placeholder.to == 0) {
      placeholder.timing(1, now, Curves.easeOut, .15, _K.placeholderDelay);
    }
  }

  /// The text leaves the field and a light runs around the border.
  void deliver(String message, double now) {
    ghost = message;
    // One frame at the starting pose, then the text moves.
    ghostGone
      ..jump(0)
      ..timing(1, now, Curves.easeOut, .25, .02);
    placeholder
      ..jump(0)
      ..timing(1, now, Curves.easeOut, .15, .02 + _K.placeholderDelay);
    lap
      ..jump(0)
      ..timing(1, now, Curves.easeInOut, _K.lap);
  }

  /// A touch takes the composer away from the script.
  void stopScript(double now) {
    if (!playing) return;
    playing = false;
    engaged = false;
    press(ModeSwitcherInputControl.mode, false, now);
    press(ModeSwitcherInputControl.send, false, now);
    setHeldRow(null, now);
  }

  /// Plays the script's moments in (from, to] of a loop that began at [loopStart].
  void playBetween(double from, double to, double loopStart) {
    void at(double t, void Function(double now) step) {
      if (t > from && t <= to) step(loopStart + t);
    }

    final home = initialMode.clamp(0, modes.length - 1);
    final away = (home + 1) % modes.length;

    // Opens the menu from the pill, rests on a row, and chooses it.
    void pick(int slot, double s) {
      at(s, (now) => press(ModeSwitcherInputControl.mode, true, now));
      at(s + _K.pressLead, (now) {
        press(ModeSwitcherInputControl.mode, false, now);
        setMenu(true, now);
      });
      at(s + _K.pointAfter, (now) => setHeldRow(slot, now));
      at(s + _K.chooseAfter, (now) {
        setHeldRow(null, now);
        choose(slot, now);
        setMenu(false, now);
      });
    }

    pick(away, _K.openAt);
    at(_K.focusAt, (now) {
      engaged = true;
      keyAt = now;
    });
    for (var i = 0; i < keys.length; i++) {
      at(keys[i], (now) {
        draft = script.substring(0, i + 1);
        keyAt = now;
        syncPlaceholder(false, now);
      });
    }
    at(_K.sendAt - _K.pressLead, (now) {
      press(ModeSwitcherInputControl.send, true, now);
    });
    at(_K.sendAt, (now) {
      press(ModeSwitcherInputControl.send, false, now);
      engaged = false;
      final message = draft;
      draft = '';
      deliver(message, now);
    });
    pick(home, _K.reopenAt);
  }

  /// The caret is lit on even half-beats from the last key.
  bool caretOn(double now) => ((now - keyAt + .05) / _K.blink).floor().isEven;
}
