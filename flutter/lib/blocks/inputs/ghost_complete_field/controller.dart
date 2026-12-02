import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'layout.dart';
import 'motion.dart';

typedef _M = GhostCompleteFieldMotion;
typedef _L = GhostCompleteFieldLayout;
typedef _Tw = GhostCompleteFieldTween;
typedef _E = GhostCompleteFieldEase;

/// What a person's typing does to one field: the tweens behind its pose, and its layout.
/// Timers of the Swift version are times on the block's clock, checked by [tick].
class GhostCompleteFieldController {
  GhostCompleteFieldController({
    required this.style,
    required this.width,
    required this.lineHeight,
    required this.multiline,
    required this.suggests,
    required this.clock,
  });

  final TextStyle style;
  final double width, lineHeight;
  final bool multiline, suggests;
  final double Function() clock;
  bool still = false;
  void Function(String)? onChange;

  /// Writes to the real input.
  void Function(String)? write;

  String typed = '', pending = '';
  _L layout = _L.empty;
  bool _focused = false;
  double? _armAt;

  int _n = 0, _run = -1, _caretFrom = 0, _caretTo = 0;
  double _appearFrom = 0;
  double? _blinkFrom;
  final fade = _Tw(1),
      sweep = _Tw(),
      caretMix = _Tw(1),
      caretFade = _Tw(),
      keycapPop = _Tw(),
      keycapPress = _Tw(),
      ink = _Tw(1);

  double get _now => clock();

  void pose(double at, GhostCompleteFieldPose p) {
    p
      ..n = _n
      ..run = _run
      ..appear = still ? 9 : at - _appearFrom
      ..fade = fade.value(at)
      ..sweep = sweep.value(at)
      ..caretFrom = _caretFrom
      ..caretTo = _caretTo
      ..caretMix = caretMix.value(at);
    final from = _blinkFrom;
    if (from != null) {
      final phase = (at - from) % 1.14;
      p.caret = phase < .5
          ? 1
          : phase < .64
          ? 1 - (phase - .5) / .14
          : phase < 1
          ? 0
          : (phase - 1) / .14;
    } else {
      p.caret = caretFade.value(at);
    }
    p
      ..keycap = keycapPop.value(at)
      ..keycapPress = keycapPress.value(at)
      ..ink = ink.value(at);
    p.hint = _n == 0 ? 1 : 1 - p.ink;
  }

  void tick(double now) {
    final at = _armAt;
    if (at != null && now >= at) {
      _armAt = null;
      _propose();
    }
  }

  void _kickCaret(bool on) {
    if (on) {
      if (still) {
        _blinkFrom = null;
        caretFade.set(1);
      } else {
        _blinkFrom = _now;
      }
    } else {
      if (_blinkFrom != null) caretFade.set(1);
      _blinkFrom = null;
      caretFade.to(0, .1, now: _now);
    }
  }

  void _arm([double delay = _M.debounceS]) {
    _armAt = null;
    if (!suggests) return;
    _armAt = _now + delay;
  }

  void _propose() {
    if (pending.isNotEmpty) return;
    final rest = _L.suggestPhrase(typed);
    if (rest != null) offer(rest);
  }

  _L _lay(String text, String rest) {
    final length = text.length;
    final ranges = rest.isEmpty
        ? const <(int, int)>[]
        : [(length, length + rest.length)];
    final next = _L(style, text + rest, ranges, width, lineHeight);
    layout = next;
    _n = length;
    _caretFrom = length;
    _caretTo = length;
    caretMix.set(1);
    sweep.set(0);
    return next;
  }

  /// Puts a suggestion behind the caret. [quiet] skips the blur-in and the keycap (a picked chip).
  void offer(String rest, {bool quiet = false}) {
    final clean = _L.cleanText(rest, multiline: multiline);
    if (clean.isEmpty) return;
    pending = clean;
    final next = _lay(typed, clean);
    _run = 0;
    fade.set(1);
    _appearFrom = quiet || still ? _now - 9 : _now;
    keycapPop.set(0);
    if (!quiet) {
      final words = next.runs.isEmpty ? 1 : next.runs.first.words.length;
      keycapPop.to(
        1,
        still ? 0 : _M.keycapS,
        now: _now,
        curve: _E.outBack,
        back: 1.6,
        delay: still ? 0 : words * _M.wordGap + .12,
      );
    }
  }

  void textChanged(String raw) {
    final v = _L.cleanText(raw, multiline: multiline);
    final prev = typed, rest = pending;
    if (v == prev) return;
    typed = v;
    onChange?.call(v);
    _armAt = null;
    if (_focused) _kickCaret(true);
    final added = v.length > prev.length && v.startsWith(prev)
        ? v.substring(prev.length)
        : '';
    if (rest.isNotEmpty && added.isNotEmpty && rest.startsWith(added)) {
      // Typing the suggested letters: the layout already has them, the ink just advances.
      pending = rest.substring(added.length);
      _n = v.length;
      _caretFrom = _n;
      _caretTo = _n;
      caretMix.set(1);
      if (pending.isEmpty) {
        _run = -1;
        keycapPop.set(0);
        _arm();
      }
      return;
    }
    if (rest.isNotEmpty) {
      // Anything else rejects it: it dissolves where the text now puts it.
      pending = '';
      _lay(v, rest);
      fade.to(0, still ? 0 : _M.dissolveS, now: _now);
      keycapPop.to(0, .1, now: _now);
    } else {
      _lay(v, '');
      _run = -1;
    }
    _arm();
  }

  /// Takes the suggestion. [velocity] (pt/s) is the swipe's and shortens the sweep.
  void accept({double velocity = 0, bool fresh = false}) {
    final rest = pending;
    if (rest.isEmpty) return;
    _armAt = null;
    final from = typed.length;
    final full = typed + rest;
    typed = full;
    pending = '';
    write?.call(full);
    onChange?.call(full);
    final at = _now;
    final left = fresh ? 1.0 : 1 - _M.clamp01(sweep.value(at));
    final duration = still
        ? 0.0
        : math.max(
            .16,
            (_M.sweepS * left) / (1 + math.max(0, velocity) / 1200),
          );
    sweep.to(1, duration, now: at, curve: _E.inOutCubic);
    _caretFrom = from;
    _caretTo = full.length;
    if (still) {
      caretMix.set(1);
    } else {
      caretMix
        ..set(0)
        ..to(1, _M.jumpS, now: at, curve: _E.outBack, back: _M.jumpBack);
    }
    keycapPop.to(0, .14, now: at);
    if (_focused) _kickCaret(true);
    HapticFeedback.lightImpact();
    _arm(duration + _M.debounceS);
  }

  /// Replaces the text from outside (the loop handing over, or a reset with '').
  void adopt(String text, {bool thenSuggest = true}) {
    _armAt = null;
    final v = _L.cleanText(text, multiline: multiline);
    typed = v;
    pending = '';
    write?.call(v);
    _lay(v, '');
    _run = -1;
    fade.set(1);
    keycapPop.set(0);
    ink.set(1);
    if (thenSuggest && v.isNotEmpty) _arm();
  }

  void didFocus() {
    _focused = true;
    _kickCaret(true);
  }

  void didBlur() {
    _focused = false;
    _kickCaret(false);
  }

  void press(bool down) =>
      keycapPress.to(down ? 1 : 0, down ? .06 : .14, now: _now);

  // MARK: swipe right to accept

  bool _swiping = false;
  double _reach = _M.swipeDist;

  void panBegan() {
    final at = _now;
    final on =
        _run == 0 &&
        layout.runs.isNotEmpty &&
        fade.value(at) > .5 &&
        sweep.value(at) < .02;
    _swiping = on;
    if (on)
      _reach = math.max(60, math.min(_M.swipeDist, layout.runs[0].length));
  }

  void panChanged(double dx) {
    if (!_swiping) return;
    sweep.set(math.min(.94, math.max(0, dx / _reach)));
  }

  void panEnded({required double velocity, required bool cancelled}) {
    if (!_swiping) return;
    _swiping = false;
    final at = _now;
    if (cancelled) {
      sweep.to(0, .2, now: at, curve: _E.outCubic);
    } else if (sweep.value(at) > _M.swipeAccept || velocity > 600) {
      accept(velocity: velocity);
    } else {
      sweep.springTo(
        0,
        velocity: -velocity / _reach,
        stiffness: 260,
        damping: 22,
        now: at,
      );
    }
  }
}
