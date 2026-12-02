import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = FoldingMessageBarMetrics;

/// Everything the bar shows, as text and animated slots; the widget reads it at `now`.
/// The autoplay script and the finger write it the same way, so a preview frame is the same
/// events replayed up to its time.
class FoldingMessageBarModel {
  FoldingMessageBarModel(this.script)
    : keys = _K.keyTimes(script.length),
      sent = script;

  final String script;
  final List<double> keys;
  bool reduced = false;

  /// The script is running: the field is not focused and the bar draws its own caret.
  bool playing = false;

  /// The script's stand-in for focus, its finger on the button, and its text.
  bool engaged = false, pressed = false;
  String draft = '';
  double keyAt = 0;
  String sent, ghost = '';
  bool _active = false;

  final placeholder = FoldingMessageBarSlot(1);
  final tools = [
    FoldingMessageBarSlot(0),
    FoldingMessageBarSlot(0),
    FoldingMessageBarSlot(0),
  ];
  final glyph = FoldingMessageBarSlot(0);
  final press = FoldingMessageBarSlot(0);
  final ghostGone = FoldingMessageBarSlot(1);
  final grown = FoldingMessageBarSlot(1);
  final bubble = FoldingMessageBarSlot(0);
  final label = FoldingMessageBarSlot(0);
  final lifted = FoldingMessageBarSlot(0);

  late final _slots = [
    placeholder,
    ...tools,
    glyph,
    press,
    ghostGone,
    grown,
    bubble,
    label,
    lifted,
  ];

  bool settled(double now) => _slots.every((s) => s.settled(now));

  /// Folded: someone is writing, or has written.
  void setActive(bool active, double now) {
    if (active == _active) return;
    _active = active;
    if (active) {
      placeholder.timing(0, now, Curves.easeOut, .15);
      for (var i = 0; i < 3; i++) {
        tools[i].timing(
          1,
          now,
          easeOutStrong,
          _K.fold,
          (2 - i) * _K.foldStagger,
        );
      }
      glyph.timing(1, now, easeOutStrong, .2);
    } else {
      placeholder.timing(1, now, Curves.easeOut, .15, _K.placeholderDelay);
      for (var i = 0; i < 3; i++) {
        tools[i].springTo(0, now, 320, 22, i * _K.unfoldStagger);
      }
      glyph.timing(0, now, easeOutStrong, .2, _K.micDelay);
    }
  }

  bool get active => _active;

  void setPressed(bool down, double now) =>
      press.timing(down ? 1 : 0, now, easeOutStrong, .13);

  /// The text leaves the field and comes back as a bubble above the bar.
  void deliver(String message, double now) {
    sent = message;
    ghost = message;
    ghostGone.jump(0);
    grown.jump(0);
    bubble.jump(0);
    label.jump(0);
    // One frame at the starting pose, then everything moves.
    final at = now + .02;
    ghostGone.timing(1, at, Curves.easeOut, .2);
    grown.springTo(1, at, 260, 20);
    bubble.timing(1, at, Curves.easeOut, .2);
    label.timing(1, at, Curves.easeOut, .22, .22);
    if (reduced) {
      lifted.timing(1, at, Curves.easeOut, .25);
    } else {
      lifted.springTo(1, at, 200, 22);
    }
  }

  void clearSent(double now) {
    bubble.timing(0, now, Curves.easeOut, _K.fade);
    label.timing(0, now, Curves.easeOut, _K.fade);
    if (reduced) {
      lifted.timing(0, now, Curves.easeOut, .25);
    } else {
      // On the way down it waits for the sent bubble to fade.
      lifted.springTo(0, now, 200, 22, _K.dropDelay);
    }
  }

  /// Plays the script's moments in (from, to] of a loop that began at [loopStart].
  void playBetween(double from, double to, double loopStart) {
    void at(double t, void Function(double now) step) {
      if (t > from && t <= to) step(loopStart + t);
    }

    at(_K.focusAt, (now) {
      engaged = true;
      keyAt = now;
      setActive(true, now);
    });
    for (var i = 0; i < keys.length; i++) {
      at(keys[i], (now) {
        draft = script.substring(0, i + 1);
        keyAt = now;
      });
    }
    at(_K.pressAt, (now) {
      pressed = true;
      setPressed(true, now);
    });
    at(_K.sendAt, (now) {
      pressed = false;
      setPressed(false, now);
      engaged = false;
      final message = draft;
      draft = '';
      setActive(false, now);
      deliver(message, now);
    });
    at(_K.clearAt, clearSent);
  }

  /// The model as the loop stands at [t] (seconds into it), replayed from rest.
  static FoldingMessageBarModel at(String script, double t) {
    final m = FoldingMessageBarModel(script)..playing = true;
    m.playBetween(-1, t, 0);
    return m;
  }

  /// The caret is lit on even half-beats from the last key.
  bool caretOn(double now) => ((now - keyAt + .05) / _K.blink).floor().isEven;
}
