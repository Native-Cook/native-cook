import 'dart:math' as math;

import 'motion.dart';

typedef _M = ImagePromptCardMotion;

/// One thumbnail in the row: where it flew from, its slot, and the values its views animate.
class PromptThumb {
  PromptThumb(this.id, this.image, this.home, this.fromX, this.fromY, double x)
    : restX = Track(x);

  final int id;

  /// Index into the card's images.
  final int image;

  /// The slot it flew to, and where the plus was when it took off.
  final int home;
  final double fromX, fromY;

  /// Count of the thumbnails before it that are not leaving.
  int slot = 0;

  /// Popped out by its badge, about to be dropped from the row.
  bool leaving = false;

  final Track restX;
  final landed = Track(0), departed = Track(0), leave = Track(0);
  final pileTilt = Track(0), badge = Track(1), held = Track(0);

  Iterable<Track> get tracks => [
    restX,
    landed,
    departed,
    leave,
    pileTilt,
    badge,
    held,
  ];
}

class _Event {
  _Event(this.at, this.seq, this.run);
  final double at;
  final int seq;
  final void Function() run;
}

/// Swift's view state and its `Task.sleep` chains, as a plain model on one clock: every change
/// is an event at a time, so the live card and a replayed `previewTime` run the same code.
class ImagePromptCardModel {
  ImagePromptCardModel({
    required this.imageCount,
    required this.script,
    this.reduced = false,
    this.autoPlay = false,
  });

  final int imageCount;
  final String script;
  final bool reduced, autoPlay;

  double now = 0;
  String text = '';

  bool playing = false, caretShown = false, pressed = false, focused = false;
  bool busy = false, stacked = false, sending = false, gulp = false;
  int added = 0, nextThumb = 0;
  int? lifted;
  PromptThumb? peek;
  double peekX = 0;

  final thumbs = <PromptThumb>[];
  final row = Track(0), plus = Track(0), wipe = Track(0), sendScale = Track(1);
  final sendingT = Track(0), ring = Track(0), shown = Track(0);

  // The caret's blink: restarted whenever the text, `playing` or `caretShown` change.
  double _caretStart = 0, _caretFrom = 1;
  bool _blinking = false;

  int _run = 0, _play = 0, _resume = 0, _seq = 0;
  final _queue = <_Event>[];

  // Hooks the widget sets (null in a replay).
  void Function(bool medium)? haptic;
  void Function(String text)? onText;
  void Function()? onUnfocus;
  void Function(String prompt, List<int> images)? onSend;
  void Function(int image)? onAdd, onRemove;

  List<PromptThumb> get live => [
    for (final t in thumbs)
      if (!t.leaving) t,
  ];
  bool get rowOpen => thumbs.any((t) => !t.leaving);
  bool get hasEvents => _queue.isNotEmpty;

  Iterable<Track> get tracks sync* {
    yield* [row, plus, wipe, sendScale, sendingT, ring, shown];
    for (final t in thumbs) {
      yield* t.tracks;
    }
  }

  bool settled() {
    var all = true;
    for (final t in tracks) {
      if (!t.settled(now)) all = false;
    }
    return all;
  }

  /// The caret's own fade (0...1), before it is gated by `playing`, `caretShown` and focus.
  double caretOn(double t) {
    final u = t - _caretStart;
    if (!_blinking || u < _M.blink) {
      return lerp(_caretFrom, 1, ease(u / .08));
    }
    final n = (u / _M.blink).floor();
    final on = n.isEven ? 1.0 : 0.0;
    return lerp(1 - on, on, ease((u - n * _M.blink) / .08));
  }

  static double ease(double x) => _M.easeOut.transform(x.clamp(0.0, 1.0));

  /// The caret's opacity at [t].
  double caret(double t) => playing && caretShown && !focused ? caretOn(t) : 0;

  void _caretRestart() {
    _caretFrom = caretOn(now);
    _caretStart = now;
    _blinking = playing && caretShown;
  }

  // MARK: clock

  void _at(double at, void Function() run) {
    final e = _Event(at, _seq++, run);
    var i = _queue.length;
    while (i > 0 && _queue[i - 1].at > at) {
      i--;
    }
    _queue.insert(i, e);
  }

  /// Runs every event up to [t] at its own time, then stands at [t].
  void advance(double t) {
    while (_queue.isNotEmpty && _queue.first.at <= t) {
      final e = _queue.removeAt(0);
      now = math.max(now, e.at);
      e.run();
    }
    now = math.max(now, t);
  }

  // MARK: the script

  void startPlay() {
    _setPlaying(true);
    _iteration(now, _play);
  }

  void _setPlaying(bool value) {
    if (playing == value) return;
    playing = value;
    _play++;
    _caretRestart();
  }

  void _iteration(double origin, int token) {
    bool ok() => playing && _play == token;
    for (final at in _M.addAt) {
      _at(origin + at, () {
        if (ok()) add(byHand: false);
      });
    }
    _at(origin + _M.liftAt, () {
      if (!ok()) return;
      final l = live;
      if (l.length > 1) lift(l[1].id, byHand: false);
    });
    _at(origin + _M.dropAt, () {
      if (ok()) setLifted(null);
    });
    var at = _M.typeAt;
    _at(origin + at - _M.caretLead, () {
      if (ok()) _setCaretShown(true);
    });
    var typed = '';
    for (var i = 0; i < script.length; i++) {
      final next = typed = typed + script[i];
      _at(origin + at, () {
        if (ok()) edit(next);
      });
      at += _M.key * _M.rhythm[i % _M.rhythm.length];
    }
    at += _M.sendAfter;
    _at(origin + at - _M.press, () {
      if (ok()) _setPressed(true);
    });
    _at(origin + at, () {
      if (ok()) send(byHand: false);
    });
    final next =
        origin +
        math.max(
          _M.loop,
          at +
              _M.stackTime +
              _M.ringAfter +
              _M.spinTime +
              _M.rowSettle +
              _M.addAt[0],
        );
    _at(next, () {
      if (ok()) _iteration(next, token);
    });
  }

  // MARK: actions

  /// Any touch outside the field stops the script where it is.
  void touch() {
    _setPlaying(false);
    _setCaretShown(false);
    _setPressed(false);
    setLifted(null);
    _armResume();
  }

  void setFocused(bool value) {
    if (focused == value) return;
    focused = value;
    // A touch takes the field over from the script and starts from an empty card.
    if (value && playing) {
      _setPlaying(false);
      reset();
    }
    _armResume();
  }

  /// Left alone with an empty field, the card empties itself and the script resumes.
  void _armResume() {
    final token = ++_resume;
    if (!autoPlay || reduced || playing || focused) return;
    _at(now + _M.resumeAfter, () {
      if (token != _resume || text.isNotEmpty || busy) return;
      for (final t in live) {
        remove(t.id, byHand: false);
      }
      _at(now + _M.rowSettle, () {
        if (token == _resume && !playing) startPlay();
      });
    });
  }

  void edit(String value) {
    if (value == text) return;
    text = value;
    _caretRestart();
    onText?.call(value);
  }

  void _setCaretShown(bool value) {
    if (caretShown == value) return;
    caretShown = value;
    _caretRestart();
  }

  void _setPressed(bool value) {
    pressed = value;
    sendScale.to(pressed ? .9 : (gulp ? 1.1 : 1), now, _M.pressOut);
  }

  void _setGulp(bool value) {
    gulp = value;
    sendScale.to(
      pressed ? .9 : (gulp ? 1.1 : 1),
      now,
      gulp || reduced ? _M.pressOut : _M.settle,
    );
  }

  void _setSending(bool value) {
    sending = value;
    sendingT.to(value ? 1 : 0, now, _M.sendingOut);
  }

  /// Slots, rest positions, the pile's fan and the row, after any change to the thumbnails.
  void _layout({bool badges = false}) {
    row.to(rowOpen ? 1 : 0, now, reduced ? null : _M.row);
    var slot = 0;
    final pile = stacked && !reduced;
    for (final t in thumbs) {
      t.slot = slot;
      t.restX.to(
        _M.thumbX + slot * (pile ? _M.pileStep : _M.thumbStep),
        now,
        reduced ? null : _M.slide,
      );
      t.pileTilt.to(
        pile ? (slot - 1) * _M.pileTilt : 0,
        now,
        reduced ? null : _M.slide,
      );
      if (badges) {
        t.badge.to(stacked || lifted == t.id ? 0 : 1, now, _M.popOut);
      }
      if (!t.leaving) slot++;
    }
  }

  /// Attaches the next image: it starts at the plus and flies to the end of the row.
  void add({required bool byHand}) {
    final slot = live.length;
    if (busy || imageCount == 0 || slot >= _M.most) return;
    final image = added % imageCount;
    final fromY = _M.restHeight + (rowOpen ? _M.rowHeight : 0) - _M.toolY;
    final thumb = PromptThumb(
      nextThumb++,
      image,
      slot,
      _M.plusX,
      fromY,
      _M.thumbX + slot * _M.thumbStep,
    );
    thumbs.add(thumb);
    added++;
    plus.to(added.toDouble(), now, reduced ? null : _M.turn);
    _layout();
    // A new thumbnail is laid at the plus first; a moment later it takes off for its slot.
    _at(now + .02, () {
      thumb.landed.to(1, now, reduced ? _M.popOut : _M.land);
    });
    if (byHand) haptic?.call(false);
    onAdd?.call(image);
  }

  /// Pops a thumbnail out; the ones after it slide over, and the row closes after the last.
  void remove(int id, {required bool byHand}) {
    if (busy) return;
    final thumb = _find(id);
    if (thumb == null) return;
    if (byHand) haptic?.call(false);
    onRemove?.call(thumb.image);
    thumb.leaving = true;
    thumb.leave.to(1, now, _M.popOut);
    _layout();
    _at(now + _M.pop, () => thumbs.remove(thumb));
  }

  PromptThumb? _find(int id) {
    for (final t in thumbs) {
      if (t.id == id && !t.leaving) return t;
    }
    return null;
  }

  void lift(int id, {required bool byHand}) {
    if (busy) return;
    final thumb = _find(id);
    if (thumb == null) return;
    peek = thumb;
    peekX = _M.thumbX + thumb.slot * _M.thumbStep;
    setLifted(id);
    if (byHand) haptic?.call(true);
  }

  void setLifted(int? id) {
    if (lifted == id) return;
    lifted = id;
    final anim = reduced ? _M.popOut : _M.lift;
    for (final t in thumbs) {
      final held = t.id == id;
      t.held.to(held ? 1 : 0, now, anim);
      t.badge.to(stacked || held ? 0 : 1, now, anim);
    }
    shown.to(
      id != null ? 1 : 0,
      now,
      id != null && !reduced ? _M.lift : _M.popOut,
    );
  }

  void send({required bool byHand}) {
    final prompt = text.trim();
    if (focused) onUnfocus?.call();
    if (busy || (prompt.isEmpty && !rowOpen)) return;
    busy = true;
    _setPressed(false);
    _setCaretShown(false);
    setLifted(null);
    if (byHand) haptic?.call(false);
    onSend?.call(prompt, [for (final t in live) t.image]);
    _afterSend(++_run);
  }

  void _after(double delay, int token, void Function() run) {
    _at(now + delay, () {
      if (token == _run) run();
    });
  }

  /// What a send sets off: the pile, its dive into the button, the ring, and the empty card.
  void _afterSend(int token) {
    final had = thumbs.isNotEmpty && !reduced;
    wipe.to(1, now, _M.wipeOut);
    void depart() {
      for (final t in thumbs) {
        t.departed.to(
          1,
          now,
          reduced ? _M.popOut : _M.sink,
          delay: reduced ? 0 : t.slot * _M.sinkStagger,
        );
      }
    }

    void ring() {
      edit('');
      wipe.to(0, now, null);
      _setSending(true);
      this.ring.to(1, now, _M.spin);
      final dive =
          _M.sinkTime + math.max(0, thumbs.length - 1) * _M.sinkStagger;
      final wait = had ? dive - _M.ringAfter : _M.pop;
      _after(wait, token, () {
        // The pile is inside the button: it swallows, and the row closes.
        _setGulp(had);
        thumbs.clear();
        stacked = false;
        _layout();
        _after(_M.press, token, () {
          _setGulp(false);
          _after(_M.spinTime - wait - _M.press, token, () {
            _setSending(false);
            this.ring.to(0, now, null);
            busy = false;
          });
        });
      });
    }

    if (had) {
      stacked = true;
      _layout(badges: true);
      _after(_M.stackTime, token, () {
        depart();
        _after(_M.ringAfter, token, ring);
      });
    } else {
      depart();
      _after(_M.wipe, token, ring);
    }
  }

  /// Back to the empty card at once, whatever was going on.
  void reset() {
    busy = false;
    _setPressed(false);
    _setCaretShown(false);
    setLifted(null);
    thumbs.clear();
    stacked = false;
    _layout();
    _setSending(false);
    ring.to(0, now, null);
    _setGulp(false);
    wipe.to(0, now, null);
    _run++;
    edit('');
  }
}
