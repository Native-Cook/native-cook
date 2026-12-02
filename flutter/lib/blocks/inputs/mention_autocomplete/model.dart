import '../../../shared/paint_kit.dart';
import 'data.dart';
import 'motion.dart';

typedef _M = MentionMotion;
typedef _V = MentionValue;

class MentionMessage {
  const MentionMessage(this.id, this.author, this.time, this.doc);
  final String id;
  final MentionPerson author;
  final String time;
  final MentionDoc doc;
}

/// What the composer holds at a moment: the doc, how its chip is drawn and the open mention.
class MentionContent {
  MentionContent({
    required this.doc,
    required this.mode,
    required this.active,
    required this.query,
    required this.from,
    required this.broke,
    required this.step,
  });

  final MentionDoc doc;
  final MentionChipMode mode;
  final int active;
  final ({int at, String query})? query;
  final String from;
  final ({String prefix, String label}) broke;
  final int step;
}

double _out(double x) => easeOutStrong.transform(clamp01(x));

/// The hand-over between the loop and a person (Swift's MentionAutocompleteModel). While the loop
/// plays everything comes from the script step and `MentionMotion.pose(t)`; a touch copies the
/// frame at that moment into `MentionValue`s and the person types from there. Two seconds after
/// the last touch, with the keyboard down, it eases back and the loop starts again.
class MentionModel {
  static final history = [
    MentionMessage(
      'h1',
      MentionData.people[0],
      '9:41',
      const MentionDoc(
        'Hero copy v3 is in the doc. The second line still feels long to me.',
        [],
        -1,
      ),
    ),
    MentionMessage(
      'h2',
      MentionData.people[1],
      '9:44',
      const MentionDoc(
        'Agreed. It wraps to three lines on the small phones.',
        [],
        -1,
      ),
    ),
    MentionMessage(
      'h3',
      MentionData.people[3],
      '9:46',
      const MentionDoc('Who signs off on copy before Thursday?', [], -1),
    ),
  ];

  bool user = false;
  MentionDoc uDoc = MentionDoc.empty;
  int uCaret = 0;
  MentionChipMode uMode = MentionChipMode.none;
  int uActive = 0;
  ({int at, String query})? uQuery;
  String uFrom = _M.morphFrom;
  ({String prefix, String label}) uBroke = (prefix: '', label: '');
  List<MentionMessage> messages = history;

  /// 0 = the loop, 1 = a person, 2 = easing back.
  int mode = 0;
  double loopStart = 0, lastTouch = 0, returnAt = 0;
  bool editing = false, auto = true, still = false, reduced = false;
  int sent = 0;

  final focus = _V(0), placeholder = _V(1), send = _V(0), pop = _V(0);
  final count = _V(0), morph = _V(1), select = _V(0), breakUp = _V(0);
  final rowY = [for (final _ in MentionData.people) _V(0)];
  final rowA = [for (final _ in MentionData.people) _V(0)];

  /// The thread's height as drawn, as laid out, and with only the history in it.
  final thread = _V(0);
  double threadFull = 0, threadRest = 0;
  final _pending = <(double, void Function())>[];

  /// Set by the haptics the widget plays: 1 selection, 2 light impact.
  int haptic = 0;

  void configure({
    required bool autoPlay,
    required bool reduced,
    double now = 0,
  }) {
    this.reduced = reduced;
    auto = autoPlay && !reduced;
    still = autoPlay && reduced;
    loopStart = now;
  }

  // MARK: time and what is shown

  double loopTime(double now) {
    if (still) return _M.tStill;
    if (!auto) return 0;
    final e = now - loopStart;
    return e <= 0 ? 0 : e.remainder(_M.loop);
  }

  final _pose = MentionPose();

  MentionPose pose(double now) {
    if (mode == 0) return _M.pose(loopTime(now), _pose);
    final p = _pose
      ..focus = focus.value(now)
      ..caret = 0
      ..placeholder = placeholder.value(now)
      ..send = send.value(now)
      ..pop = pop.value(now)
      ..count = count.value(now)
      ..morph = morph.value(now)
      ..select = select.value(now)
      ..breakUp = breakUp.value(now);
    for (var i = 0; i < rowY.length; i++) {
      p.rowY[i] = rowY[i].value(now);
      p.rowA[i] = rowA[i].value(now);
    }
    return p;
  }

  /// The thread hangs from the composer's top edge and is lifted by its own height, so a sent
  /// message is laid out out of sight: only this offset moves.
  void threadLaidOut(double h, double now) {
    final first = threadFull == 0;
    threadFull = h;
    if (identical(messages, history)) threadRest = h;
    if (first || reduced) {
      thread.set(h);
    } else if (mode != 2) {
      thread.timing(h, _M.sendLen, now: now, curve: _out);
    }
  }

  final _dot = MentionDot();
  MentionDot dot(double now) {
    if (mode == 0 && auto) return _M.dot(loopTime(now), _dot);
    return _dot
      ..alpha = 0
      ..target = 0
      ..scale = 1;
  }

  MentionContent content(double now) {
    if (user) {
      return MentionContent(
        doc: uDoc,
        mode: uMode,
        active: uActive,
        query: uQuery,
        from: uFrom,
        broke: uBroke,
        step: -1,
      );
    }
    final k = mode == 0 ? _M.stepAt(loopTime(now)) : 0;
    return contentOfStep(k);
  }

  static final _stepContent = <int, MentionContent>{};

  static MentionContent contentOfStep(int k) => _stepContent[k] ??= () {
    final s = _M.script[k];
    final q = s.query;
    return MentionContent(
      doc: s.doc,
      mode: s.chip,
      active: 0,
      query: q == null ? null : (at: s.doc.text.lastIndexOf('@'), query: q),
      from: _M.morphFrom,
      broke: (prefix: s.doc.slice(0, _M.chipStart), label: _M.label),
      step: k,
    );
  }();

  // MARK: hand-over

  void takeOver(double now) {
    if (mode == 0) {
      final t = loopTime(now);
      final st = _M.script[_M.stepAt(t)];
      uMode = st.chip == MentionChipMode.morph
          ? MentionChipMode.chip
          : (st.chip == MentionChipMode.breaking
                ? MentionChipMode.none
                : st.chip);
      // Taken over with the caret right after a chip: give the space back, so what the person
      // types next never runs into the name.
      var doc = st.doc;
      if (uMode == MentionChipMode.chip &&
          doc.chips.isNotEmpty &&
          doc.chips.last.start + doc.chips.last.len == doc.text.length) {
        doc = doc.copyWith(text: '${doc.text} ');
      }
      uDoc = doc;
      uCaret = doc.text.length;
      uActive = 0;
      final q = st.query;
      uQuery = q == null ? null : (at: st.doc.count - q.length - 1, query: q);
      final p = _M.pose(t);
      focus.set(p.focus);
      placeholder.set(p.placeholder);
      send.set(p.send);
      pop.set(p.pop);
      count.set(p.count);
      morph.set(1);
      select.set(p.select);
      breakUp.set(0);
      for (var i = 0; i < rowY.length; i++) {
        rowY[i].set(p.rowY[i]);
        rowA[i].set(p.rowA[i]);
      }
      mode = 1;
      user = true;
      _updateRows(now);
    } else if (mode == 2) {
      mode = 1;
      thread.timing(
        threadFull,
        reduced ? 0 : _M.sendLen,
        now: now,
        curve: _out,
      );
    }
    lastTouch = now;
  }

  void _easeToRest(double d, double now) {
    focus.timing(0, d, now: now, curve: _out);
    pop.timing(0, d, now: now, curve: _out);
    send.timing(0, d, now: now, curve: _out);
    placeholder.timing(1, d, now: now, curve: _out);
    select.timing(0, d, now: now, curve: _out);
    // A message the person sent slides back down into the composer; it is dropped once out of sight.
    if (threadRest > 0) thread.timing(threadRest, d, now: now, curve: _out);
  }

  void _resetToAuto(double now) {
    _pending.clear();
    user = false;
    uDoc = MentionDoc.empty;
    uCaret = 0;
    uMode = MentionChipMode.none;
    uQuery = null;
    messages = history;
    mode = 0;
    loopStart = now;
  }

  /// Runs what is due: delayed chip states, the idle return and the loop's restart.
  void tick(double now) {
    for (var i = 0; i < _pending.length;) {
      if (now >= _pending[i].$1) {
        final fn = _pending.removeAt(i).$2;
        fn();
      } else {
        i++;
      }
    }
    if (mode == 1) {
      if (!editing && now - lastTouch > _M.idle) {
        mode = 2;
        returnAt = now;
        _easeToRest(reduced ? 0 : _M.returnLen, now);
      }
    } else if (mode == 2 && now - returnAt > _M.returnLen) {
      _resetToAuto(now);
    }
  }

  /// Whether frames are needed: the loop, a pending deadline, or a value in flight.
  bool moving(double now) {
    if (mode == 0) return auto;
    if (mode == 2 || _pending.isNotEmpty) return true;
    if (!editing)
      return true; // the idle return is a deadline compared in the tick
    for (final v in [
      focus,
      placeholder,
      send,
      pop,
      count,
      morph,
      select,
      breakUp,
      thread,
    ]) {
      if (v.isMoving(now)) return true;
    }
    for (var i = 0; i < rowY.length; i++) {
      if (rowY[i].isMoving(now) || rowA[i].isMoving(now)) return true;
    }
    return false;
  }

  void _later(double seconds, double now, void Function() fn) =>
      _pending.add((now + (reduced ? 0 : seconds), fn));

  // MARK: the person's typing

  void _updateRows(double now) {
    final q = uQuery;
    final list = q == null ? const <int>[] : MentionData.rank(q.query);
    final open = q != null && list.isNotEmpty;
    for (var i = 0; i < rowY.length; i++) {
      final slot = list.indexOf(i);
      final visible = open && slot >= 0;
      if (slot >= 0) {
        rowY[i].spring(
          slot.toDouble(),
          reduced ? 0 : 0.38,
          damping: 0.72,
          now: now,
        );
      }
      rowA[i].timing(
        visible ? 1 : 0,
        reduced ? 0 : (visible ? 0.22 : 0.15),
        now: now,
      );
    }
  }

  void _popUI(bool show, int n, bool hasText, double now) {
    final k = reduced ? 0.0 : 1.0;
    pop.spring(
      show ? 1 : 0,
      (show ? 0.38 : 0.22) * k,
      damping: show ? 0.62 : 1,
      now: now,
    );
    if (show) count.spring(n.toDouble(), 0.38 * k, damping: 0.8, now: now);
    send.timing(hasText ? 1 : 0, 0.18 * k, now: now);
    placeholder.timing(hasText ? 0 : 1, 0.12 * k, now: now);
    select.timing(0, 0.12 * k, now: now);
    lastTouch = now;
  }

  void _chipUI(MentionChipMode kind, double now) {
    final k = reduced ? 0.0 : 1.0;
    switch (kind) {
      case MentionChipMode.morph:
        morph.set(0);
        morph.timing(1, _M.morphLen * k, now: now);
        pop.timing(0, 0.22 * k, now: now, curve: _out);
        select.set(0);
      case MentionChipMode.selected:
        select.timing(1, _M.selectLen * k, now: now, curve: _out);
      case MentionChipMode.breaking:
        breakUp.set(0);
        breakUp.timing(1, _M.breakLen * k, now: now);
        select.timing(0, _M.breakLen * k, now: now);
      default:
    }
    lastTouch = now;
  }

  /// A change of the field's plain text: typing, or Backspace into a chip.
  void onText(String next, double now) {
    takeOver(now);
    final base = uDoc;
    switch (base.apply(next)) {
      case MentionSelectEdit(:final chip):
        uDoc = uDoc.copyWith(selected: chip);
        uMode = MentionChipMode.selected;
        uActive = chip;
        haptic = 1;
        _chipUI(MentionChipMode.selected, now);
      case MentionBreakEdit(:final chip, :final doc):
        final c = base.chips[chip];
        uBroke = (
          prefix: base.slice(0, c.start),
          label: base.slice(c.start, c.start + c.len),
        );
        uDoc = doc;
        uCaret = c.start + c.len;
        uMode = MentionChipMode.breaking;
        haptic = 2;
        _chipUI(MentionChipMode.breaking, now);
        _later(_M.breakLen + 0.04, now, () {
          if (uMode == MentionChipMode.breaking) uMode = MentionChipMode.chip;
        });
      case MentionTextEdit(:final doc, :final caret):
        uDoc = doc;
        uCaret = caret;
        if (uMode == MentionChipMode.selected) uMode = MentionChipMode.chip;
        final q = doc.activeQuery(caret);
        uQuery = q;
        final n = q == null ? 0 : MentionData.rank(q.query).length;
        _popUI(n > 0, n, doc.text.isNotEmpty, now);
        _updateRows(now);
    }
  }

  void pick(int person, double now) {
    takeOver(now);
    final q = uQuery;
    if (q == null) return;
    final r = uDoc.insertMention(q.at, q.at + 1 + q.query.length, person);
    uFrom = '@${q.query}';
    uDoc = r.doc;
    uCaret = r.caret;
    uActive = r.chip;
    uMode = MentionChipMode.morph;
    uQuery = null;
    haptic = 1;
    _chipUI(MentionChipMode.morph, now);
    send.timing(1, reduced ? 0 : 0.18, now: now);
    _updateRows(now);
    _later(_M.morphLen + 0.06, now, () {
      if (uMode == MentionChipMode.morph) uMode = MentionChipMode.chip;
    });
  }

  void sendMessage(double now) {
    takeOver(now);
    final base = uDoc;
    if (base.text.trim().isEmpty) return;
    sent++;
    messages = [
      ...messages,
      MentionMessage('m$sent', MentionData.you, 'now', base),
    ];
    uDoc = MentionDoc.empty;
    uCaret = 0;
    uMode = MentionChipMode.none;
    uQuery = null;
    haptic = 2;
    _popUI(false, 0, false, now);
    _updateRows(now);
  }

  void onReturn(double now) {
    final q = uQuery;
    if (q != null) {
      final ranked = MentionData.rank(q.query);
      if (ranked.isNotEmpty) pick(ranked.first, now);
      return;
    }
    sendMessage(now);
  }

  void focusChanged(bool on, double now) {
    if (on) takeOver(now);
    editing = on;
    focus.timing(on ? 1 : 0, 0.2, now: now);
    lastTouch = now;
  }

  void attachPicked(double now) {
    takeOver(now);
    haptic = 2;
  }
}
