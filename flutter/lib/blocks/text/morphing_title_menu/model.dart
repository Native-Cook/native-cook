import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MorphingTitleMenuMotion;
typedef _T = MorphingTitleMenuMorph;

/// A value animated by a closed form from the moment it was set: SwiftUI's `withAnimation` on one
/// number (a spring, a timing curve, or nothing).
class MtmTrack {
  MtmTrack(double v) : _from = v, _to = v;
  double _from, _to, _start = 0, _duration = 0, _stiffness = 0, _damping = 1;
  Curve? _curve;
  bool _spring = false;

  double get target => _to;

  double value(double t) {
    final u = t - _start;
    if (_spring) {
      if (u <= 0) return _from;
      return spring(_from, _to, u, stiffness: _stiffness, damping: _damping);
    }
    if (_duration <= 0 || u >= _duration) return _to;
    if (u <= 0) return _from;
    return _from + (_to - _from) * _curve!.transform(u / _duration);
  }

  /// When the value stops moving.
  double get end => _spring
      ? _start + springSettleTime(stiffness: _stiffness, damping: _damping)
      : _start + _duration;

  void set(double v) {
    _from = _to = v;
    _duration = 0;
    _spring = false;
  }

  void timing(double target, double duration, Curve curve, double t) {
    _from = value(t);
    _to = target;
    _start = t;
    _duration = duration;
    _curve = curve;
    _spring = false;
  }

  void springTo(double target, double stiffness, double damping, double t) {
    _from = value(t);
    _to = target;
    _start = t;
    _stiffness = stiffness;
    _damping = damping;
    _spring = true;
  }
}

/// The screen's state (Swift's `@State`s and `Task.sleep` steps) on one clock: every animation is a
/// closed form from the moment it started, and the delayed steps are timers run at their own time.
class MorphingTitleMenuModel {
  MorphingTitleMenuModel(this.pageCount, this.slots)
    : pageOn = [for (var i = 0; i < pageCount; i++) MtmTrack(i == 0 ? 1 : 0)];

  final int pageCount;

  /// The letter slots of a morph between two pages (the longer title's length).
  final int Function(int a, int b) slots;
  bool reduced = false;

  int selected = 0;
  bool menuOpen = false;

  /// The popover, 0 closed … 1 open.
  final menu = MtmTrack(0);

  /// The highlight's row.
  final highlight = MtmTrack(0);

  /// Each page's presence (1 shown).
  final List<MtmTrack> pageOn;

  /// The title morph in flight: from, to, start; [morphFrom] < 0 when none.
  int morphFrom = -1, morphTo = 0;
  double morphStart = 0, _morphEnd = 0;

  // Timers: at, kind, argument. Kinds: 0 close (pick), 1 commit (pick), 2 morph end, 3 close
  // (return), 4 commit (return).
  final _at = <double>[], _kind = <int>[], _arg = <int>[];

  void reset() {
    selected = 0;
    menuOpen = false;
    menu.set(0);
    highlight.set(0);
    for (var i = 0; i < pageCount; i++) {
      pageOn[i].set(i == 0 ? 1 : 0);
    }
    morphFrom = -1;
    _at.clear();
    _kind.clear();
    _arg.clear();
  }

  bool get hasTimers => _at.isNotEmpty;

  /// The last moment anything animates (timers aside).
  double get busyUntil {
    var end = math.max(menu.end, highlight.end);
    for (final p in pageOn) {
      end = math.max(end, p.end);
    }
    return morphFrom >= 0 ? math.max(end, _morphEnd) : end;
  }

  void _schedule(double at, int kind, [int arg = 0]) {
    _at.add(at);
    _kind.add(kind);
    _arg.add(arg);
  }

  /// Runs every timer due by [t], each at its own time, in order.
  void advance(double t) {
    while (true) {
      var k = -1;
      for (var i = 0; i < _at.length; i++) {
        if (_at[i] <= t && (k < 0 || _at[i] < _at[k])) k = i;
      }
      if (k < 0) return;
      final at = _at.removeAt(k),
          kind = _kind.removeAt(k),
          arg = _arg.removeAt(k);
      switch (kind) {
        case 0 || 3:
          closeMenu(at);
        case 1 || 4:
          commit(arg, at);
        case 2:
          // Only the latest morph's end clears it (Swift compares the morph's id).
          if (morphFrom >= 0 && (at - _morphEnd).abs() < 1e-9) morphFrom = -1;
      }
    }
  }

  void openMenu(double t) {
    highlight.set(selected.toDouble());
    menuOpen = true;
    if (reduced) {
      menu.timing(1, .2, mtmEaseOut, t);
    } else {
      menu.springTo(1, _M.openStiffness, _M.openDamping, t);
    }
  }

  void closeMenu(double t) {
    menuOpen = false;
    menu.timing(
      0,
      reduced ? .2 : _M.closeFor,
      reduced ? mtmEaseOut : mtmEaseIn,
      t,
    );
  }

  void moveHighlight(int i, double t) {
    if (reduced) {
      highlight.set(i.toDouble());
    } else {
      highlight.springTo(
        i.toDouble(),
        _M.highlightStiffness,
        _M.highlightDamping,
        t,
      );
    }
  }

  /// A row of the popover was picked: the highlight moves to it, the popover closes and the title morphs.
  void pick(int i, double t) {
    moveHighlight(i, t);
    cancelPick();
    _schedule(t + _M.closeAfterPick, 0);
    _schedule(t + _M.closeAfterPick + _M.commitAfterClose, 1, i);
  }

  void cancelPick() {
    for (var i = _at.length - 1; i >= 0; i--) {
      if (_kind[i] <= 1) {
        _at.removeAt(i);
        _kind.removeAt(i);
        _arg.removeAt(i);
      }
    }
  }

  /// A touch cancels the idle return in flight (Swift restarts its loop task on every touch).
  void cancelReturn() {
    for (var i = _at.length - 1; i >= 0; i--) {
      if (_kind[i] >= 3) {
        _at.removeAt(i);
        _kind.removeAt(i);
        _arg.removeAt(i);
      }
    }
  }

  void commit(int i, double t) {
    if (i == selected) return;
    morphFrom = selected;
    morphTo = i;
    morphStart = t;
    selected = i;
    final d = reduced ? _T.fade : _M.contentFor;
    for (var p = 0; p < pageCount; p++) {
      pageOn[p].timing(p == i ? 1 : 0, d, mtmEaseOut, t);
    }
    final total = reduced ? _T.fade : _T.duration(slots(morphFrom, morphTo));
    _morphEnd = t + total + .05;
    _schedule(_morphEnd, 2);
  }

  /// The idle return (Swift's `loop()` after a touch): from [t], close the popover and go back to
  /// the first page; returns when the loop may start over.
  double scheduleReturn(double t) {
    cancelPick();
    var at = t;
    if (menuOpen) {
      _schedule(at, 3);
      at += .25;
    }
    if (selected != 0) {
      _schedule(at, 4, 0);
      at += 1.0;
    }
    return at;
  }

  /// Replays the autoplay script from rest up to loop time [t].
  void playLoop(double t) {
    reset();
    for (final (offset, target) in const [(0.0, 1), (_M.half, 0)]) {
      if (target >= pageCount) continue;
      if (!_step(offset + _M.openAt, t)) break;
      openMenu(offset + _M.openAt);
      if (!_step(offset + _M.pickAt, t)) break;
      moveHighlight(target, offset + _M.pickAt);
      final close = offset + _M.pickAt + _M.closeAfterPick;
      if (!_step(close, t)) break;
      closeMenu(close);
      final commitAt = close + _M.commitAfterClose;
      if (!_step(commitAt, t)) break;
      commit(target, commitAt);
    }
    advance(t);
  }

  bool _step(double at, double t) {
    if (at > t) return false;
    advance(at);
    return true;
  }
}
