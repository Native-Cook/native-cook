import 'dart:math' as math;

import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';

/// Layout and timing (Swift's `Metrics`).
abstract final class SmartTokenInputMetrics {
  static const width = 350.0;
  static const height = 200.0;
  static const rest = 44.0;
  static const radius = 14.0;
  static const line = 20.0;
  static const textTop = 12.0;
  static const gap = 3.6;
  static const fontSize = 13.5;

  static const menuWidth = 172.0;
  static const menuGap = 8.0;
  static const menuLead = 12.0;
  static const menuHeader = 28.0;
  static const menuRow = 34.0;
  static const command = '/file';

  static const typeAt = .8;
  static const key = .058;
  static const rhythm = [1.0, .72, 1.3, .85, 1.12, .64, 1.42, .95];
  static const rowAfter = .75;
  static const pickAfter = .65;
  static const moreAfter = .55;
  static const fileAfter = .8;
  static const clearAfter = 2.2;
  static const loopMin = 9.6;
  static const resumeAfter = 3.0;

  static const blink = .53;
  static const wipe = .18;
  static const chipLoad = .8;
  static const chipClose = .3;
  static const chipHold = .5;
  static const spin = .8;
  static const dotDelay = .12;
  static const bow = 5.0;
  static const bowIn = .12;
}

typedef _K = SmartTokenInputMetrics;

enum SmartTokenAnimKind { hold, spring, ease }

/// A value animated SwiftUI-style: retargeted from wherever it is, read against the clock.
class SmartTokenAnim {
  SmartTokenAnim(double v) : from = v, to = v;

  SmartTokenAnimKind kind = SmartTokenAnimKind.hold;
  double from, to, start = 0, velocity = 0;
  double stiffness = 1, damping = 1, duration = 0;
  Curve curve = Curves.linear;

  double value(double t) {
    switch (kind) {
      case SmartTokenAnimKind.hold:
        return to;
      case SmartTokenAnimKind.spring:
        if (t <= start) return from;
        final v = spring(
          from,
          to,
          t - start,
          velocity: velocity,
          stiffness: stiffness,
          damping: damping,
        );
        // Taken as arrived within a twentieth of a point after its first swing (closes the loop).
        return t - start > .3 && (v - to).abs() < .05 ? to : v;
      case SmartTokenAnimKind.ease:
        if (t <= start) return from;
        return from +
            (to - from) *
                curve.transform(
                  duration <= 0 ? 1 : clamp01((t - start) / duration),
                );
    }
  }

  double _velocity(double t) {
    if (kind == SmartTokenAnimKind.hold || t <= start) return 0;
    const h = 1e-3;
    return (value(t) - value(t - h)) / h;
  }

  void jump(double v) {
    kind = SmartTokenAnimKind.hold;
    from = to = v;
  }

  /// SwiftUI `interpolatingSpring(mass: 1, stiffness: k, damping: c)`, keeping the velocity.
  void springTo(double v, double t, double k, double c, {double delay = 0}) {
    final cur = value(t);
    velocity = _velocity(t);
    from = cur;
    to = v;
    start = t + delay;
    stiffness = k;
    damping = c / (2 * math.sqrt(k));
    kind = SmartTokenAnimKind.spring;
  }

  void easeTo(double v, double t, double seconds, {Curve c = Curves.easeOut}) {
    from = value(t);
    to = v;
    start = t;
    duration = seconds;
    curve = c;
    kind = SmartTokenAnimKind.ease;
  }

  /// Still moving at t (springs within a hundredth of a point).
  bool busy(double t) {
    switch (kind) {
      case SmartTokenAnimKind.hold:
        return false;
      case SmartTokenAnimKind.ease:
        return t < start + duration;
      case SmartTokenAnimKind.spring:
        return t <
            start +
                springSettleTime(
                  stiffness: stiffness,
                  damping: damping,
                  epsilon: 1e-4,
                );
    }
  }
}

class SmartTokenFile {
  SmartTokenFile(this.id, this.at, this.name, this.born);
  final int id;
  final int at; // character offset of the text the chip sits at
  final String name;
  final double born;
}

/// A word of the sentence, or a file chip between two of them.
class SmartTokenPiece {
  SmartTokenPiece(this.id, this.text, this.index, this.start, this.file);
  final String id;
  final String text;
  final int index; // position among the words; -1 for a chip
  final int start;
  final SmartTokenFile? file;
  double x = 0, y = 0, width = 0;
}

List<SmartTokenPiece> smartTokenPieces(
  String value,
  List<SmartTokenFile> files,
) {
  final pieces = <SmartTokenPiece>[];
  final word = StringBuffer();
  var start = 0, words = 0;
  void close() {
    if (word.isEmpty) return;
    pieces.add(SmartTokenPiece('w$words', word.toString(), words, start, null));
    words++;
    word.clear();
  }

  void chips(int offset) {
    for (final f in files) {
      if (f.at != offset) continue;
      close();
      pieces.add(SmartTokenPiece('f${f.id}', f.name, -1, offset, f));
    }
  }

  for (var offset = 0; offset < value.length; offset++) {
    chips(offset);
    final c = value[offset];
    if (c.trim().isEmpty) {
      close();
    } else {
      if (word.isEmpty) start = offset;
      word.write(c);
    }
  }
  chips(value.length);
  close();
  return pieces;
}

enum SmartTokenMenu { none, schedule, attach }

enum _Act { type, row, date, file, clear }

class _Step {
  const _Step(this.at, this.act, [this.text = '', this.row = 0]);
  final double at;
  final _Act act;
  final String text;
  final int row;
}

/// Everything the composer keeps, with every animation a closed form of the model's clock. Script
/// steps, the wipe's completion and the resume wait are timed events fired in order by [advanceTo],
/// so the film is a pure function of time.
class SmartTokenInputModel {
  SmartTokenInputModel({
    required this.script,
    required this.scriptMore,
    required this.today,
    required this.measureWord,
    required this.chipWidth,
    required this.fieldWidth,
    required this.autoPlay,
    required this.still,
    this.fileName = 'Redesign.doc',
  }) {
    steps = _stepsFor(script, scriptMore);
    period = periodFor(script, scriptMore);
    playing = autoPlay && !still;
    _derive(0, first: true);
  }

  final String script, scriptMore;
  final DateTime today;
  final double Function(String) measureWord;
  final double Function(String) chipWidth;
  final double fieldWidth;
  final bool autoPlay;
  bool still;

  late final List<_Step> steps;
  late final double period;

  double time = 0;
  String value = '';
  final files = <SmartTokenFile>[];
  int _nextFile = 0;
  int? pickIndex;
  String pickWord = '';
  int row = 0;
  final days = <DateTime>[];
  bool playing = false, focused = false;

  // the script: where the current play began and the next step
  double _playOrigin = 0;
  int _step = 0;
  double? _wipeEnd, _resumeAt;

  // derived
  List<SmartTokenPiece> pieces = [];
  SmartTokenMenu menu = SmartTokenMenu.none;
  SmartTokenPiece? open;
  double textHeight = _K.line;
  double scheduleX = 0, attachX = 0;
  double scheduleY = _K.rest + _K.menuGap, attachY = _K.rest + _K.menuGap;

  // animations
  final cardHeight = SmartTokenAnim(_K.rest);
  final bowIn = SmartTokenAnim(0);
  double _bowTarget = 0, _bowAt = -10;
  final bowOut = SmartTokenAnim(0);
  final scheduleShown = SmartTokenAnim(0);
  final attachShown = SmartTokenAnim(0);
  final highlight = SmartTokenAnim(0);
  final dot = SmartTokenAnim(0);
  final placeholder = SmartTokenAnim(1);
  final wiped = SmartTokenAnim(0);
  double caretSince = 0;
  String _caretKey = '';

  double get restCardHeight => textHeight + _K.rest - _K.line;

  /// The loop's length for a script pair.
  static double periodFor(String script, String scriptMore) =>
      math.max(_K.loopMin, _stepsFor(script, scriptMore).last.at + _K.typeAt);

  static List<_Step> _stepsFor(String script, String scriptMore) {
    final out = <_Step>[];
    var at = _K.typeAt;
    var typed = '';
    void type(String s) {
      for (var i = 0; i < s.length; i++) {
        typed += s[i];
        out.add(_Step(at, _Act.type, typed));
        at += _K.key * _K.rhythm[(typed.length - 1) % _K.rhythm.length];
      }
    }

    type(script);
    at += _K.rowAfter;
    out.add(_Step(at, _Act.row, '', 1));
    at += _K.pickAfter;
    out.add(_Step(at, _Act.date));
    at += _K.moreAfter;
    type(scriptMore);
    at += _K.fileAfter;
    out.add(_Step(at, _Act.file));
    at += _K.clearAfter;
    out.add(_Step(at, _Act.clear));
    return out;
  }

  // ------------------------------------------------------------ the clock

  /// Fires every event up to [t] at its own time, then sets the clock to [t].
  void advanceTo(double t) {
    while (true) {
      double next = double.infinity;
      var which = 0;
      if (playing) {
        final at = _playOrigin + steps[_step].at;
        if (at < next) {
          next = at;
          which = 1;
        }
      }
      final wipe = _wipeEnd;
      if (wipe != null && wipe < next) {
        next = wipe;
        which = 2;
      }
      final resume = _resumeAt;
      if (resume != null && resume < next) {
        next = resume;
        which = 3;
      }
      if (next > t) break;
      time = next;
      switch (which) {
        case 1:
          _run(steps[_step]);
          _step++;
          if (_step >= steps.length) {
            _step = 0;
            _playOrigin += period;
          }
        case 2:
          _wipeEnd = null;
          reset();
        case 3:
          _resumeAt = null;
          if (value.isEmpty && files.isEmpty && !focused) startPlaying();
      }
    }
    time = t;
  }

  /// Moves a fresh model's clock to [t] without firing anything, so the script starts there.
  void startAt(double t) {
    time = t;
    _playOrigin = t;
    caretSince = t;
  }

  void startPlaying() {
    playing = true;
    _playOrigin = time;
    _step = 0;
    _caret();
  }

  void _run(_Step s) {
    switch (s.act) {
      case _Act.type:
        edit(s.text);
      case _Act.row:
        _setRow(s.row);
      case _Act.date:
        choose(row, byHand: false);
      case _Act.file:
        attach(byHand: false);
      case _Act.clear:
        wipe();
    }
  }

  /// Whether a frame is still needed.
  bool busy(double t) =>
      playing ||
      focused ||
      _wipeEnd != null ||
      _resumeAt != null ||
      cardHeight.busy(t) ||
      bowIn.busy(t) ||
      t < _bowAt + _K.bowIn + 3 ||
      scheduleShown.busy(t) ||
      attachShown.busy(t) ||
      highlight.busy(t) ||
      dot.busy(t) ||
      placeholder.busy(t) ||
      wiped.busy(t) ||
      files.any((f) => t < f.born + 2.5);

  // ------------------------------------------------------------ actions

  void _setRow(int r) {
    if (r == row) return;
    row = r;
    if (still) {
      highlight.jump(r.toDouble());
    } else {
      highlight.springTo(r.toDouble(), time, 480, 34);
    }
  }

  void edit(String next) {
    if (next == value) return;
    files.removeWhere((f) => f.at > next.length);
    final p = pickIndex;
    if (p != null) {
      String? word;
      for (final piece in smartTokenPieces(next, files)) {
        if (piece.index == p) word = piece.text;
      }
      if (word != pickWord) _setPick(null, '');
    }
    value = next;
    _derive(time);
  }

  void _setPick(int? index, String word) {
    final had = pickIndex != null;
    pickIndex = index;
    pickWord = word;
    final has = index != null;
    if (had == has) return;
    if (has && !still) {
      dot.springTo(1, time, 520, 15, delay: _K.dotDelay);
    } else {
      dot.easeTo(has ? 1 : 0, time, .15);
    }
  }

  void choose(int chosen, {required bool byHand}) {
    final o = open;
    if (menu != SmartTokenMenu.schedule || o == null) return;
    if (chosen < 0 || chosen >= days.length) return;
    _setRow(chosen);
    _setPick(o.index, o.text);
    _derive(time);
  }

  /// Swaps the slash command for a file chip.
  void attach({required bool byHand}) {
    final o = open;
    if (menu != SmartTokenMenu.attach || o == null) return;
    final kept = value.substring(0, o.start);
    files.add(SmartTokenFile(_nextFile++, kept.length, fileName, time));
    edit(kept);
    _derive(time);
  }

  /// The file chip's name.
  final String fileName;

  void wipe() {
    wiped.easeTo(1, time, _K.wipe);
    _wipeEnd = time + _K.wipe;
  }

  void reset() {
    files.clear();
    _setPick(null, '');
    wiped.jump(0);
    _wipeEnd = null;
    if (value.isEmpty) {
      _derive(time);
    } else {
      edit('');
    }
  }

  void setFocused(bool on) {
    if (on == focused) return;
    focused = on;
    if (on) {
      _resumeAt = null;
      if (playing) {
        playing = false;
        reset();
      }
    } else if (autoPlay && !playing && !still) {
      _resumeAt = time + _K.resumeAfter;
    }
    _caret();
  }

  void _caret() {
    final key = '$value|${files.length}|$focused|$playing';
    if (key == _caretKey) return;
    _caretKey = key;
    caretSince = time;
  }

  /// 0..1: the caret's opacity (solid while keys arrive, then blinking every 0.53 s).
  double caretAlpha(double t) {
    final since = t - caretSince;
    if (!(focused || playing) || since < _K.blink) return 1;
    final k = (since / _K.blink).floor();
    final target = k.isEven ? 1.0 : 0.0;
    final phase = since - k * _K.blink;
    return (1 - target) +
        (target - (1 - target)) *
            Curves.easeOut.transform(clamp01(phase / .08));
  }

  // ------------------------------------------------------------ what follows from the text

  void _derive(double t, {bool first = false}) {
    pieces = smartTokenPieces(value, files);
    // lay the pieces out like text, wrapping whole pieces
    var x = 0.0, y = 0.0;
    for (final p in pieces) {
      p.width = p.file != null ? chipWidth(p.text) : measureWord(p.text);
      if (x > 0 && x + p.width > fieldWidth) {
        x = 0;
        y += _K.line;
      }
      p
        ..x = x
        ..y = y;
      x += p.width + _K.gap;
    }
    final height = pieces.isEmpty ? _K.line : math.max(_K.line, y + _K.line);

    final last = pieces.isEmpty ? null : pieces.last;
    open =
        last != null &&
            last.file == null &&
            value.isNotEmpty &&
            value[value.length - 1].trim().isNotEmpty
        ? last
        : null;
    var next = SmartTokenMenu.none;
    final o = open;
    if (o != null) {
      if (o.text.startsWith('/')) {
        next = SmartTokenMenu.attach;
      } else if (pickIndex != o.index && dayOffset(o.text) != null) {
        next = SmartTokenMenu.schedule;
      }
    }

    if (pieces.isEmpty) {
      if (placeholder.to != 1) placeholder.easeTo(1, t, .2);
    } else {
      placeholder.jump(0);
    }

    if (next != menu) {
      final was = menu;
      menu = next;
      if (next == SmartTokenMenu.schedule && o != null) {
        _setRow(0);
        final offset = dayOffset(o.text)!;
        days
          ..clear()
          ..add(DateTime(today.year, today.month, today.day + offset))
          ..add(DateTime(today.year, today.month, today.day + offset + 7));
      }
      _openMenu(was, false, t);
      _openMenu(next, true, t);
    }
    if (height != textHeight && !first) {
      final grew = height > textHeight;
      textHeight = height;
      if (still) {
        cardHeight.jump(restCardHeight);
      } else {
        cardHeight.springTo(restCardHeight, t, 320, 22);
        // the bottom edge bows out as the card gains a line, then rings back to straight
        final cur = bow(t);
        bowIn
          ..from = cur
          ..to = grew ? _K.bow : -_K.bow / 2
          ..start = t
          ..duration = _K.bowIn
          ..curve = Curves.easeOut
          ..kind = SmartTokenAnimKind.ease;
        _bowTarget = bowIn.to;
        _bowAt = t;
        bowOut
          ..from = _bowTarget
          ..to = 0
          ..start = t + _K.bowIn
          ..velocity = 0
          ..stiffness = 300
          ..damping = 9 / (2 * math.sqrt(300))
          ..kind = SmartTokenAnimKind.spring;
      }
    }
    _placeMenu();
    _caret();
  }

  /// How far the middle of the card's bottom edge hangs below its corners.
  double bow(double t) {
    if (t < _bowAt) return 0;
    if (t < _bowAt + _K.bowIn) return bowIn.value(t);
    // The ring is let go once its envelope is under a third of a point, so the loop closes.
    final since = t - _bowAt - _K.bowIn;
    if (_bowTarget.abs() * math.exp(-bowOut.damping * math.sqrt(300) * since) <
        .34) {
      return 0;
    }
    return bowOut.value(t);
  }

  void _openMenu(SmartTokenMenu m, bool on, double t) {
    if (m == SmartTokenMenu.none) return;
    final a = m == SmartTokenMenu.schedule ? scheduleShown : attachShown;
    if (on && !still) {
      a.springTo(1, t, 420, 26);
    } else {
      a.easeTo(on ? 1 : 0, t, .14);
    }
  }

  /// Hangs the open menu under the word the caret is in, kept inside the card's width.
  void _placeMenu() {
    final o = open;
    if (o == null || menu == SmartTokenMenu.none) return;
    final ox = fieldLeft + o.x;
    final x = math.min(
      math.max(ox + _K.menuLead - _K.menuWidth / 2, 4.0),
      _K.width - _K.menuWidth - 4,
    );
    final y = restCardHeight + _K.menuGap;
    if (menu == SmartTokenMenu.schedule) {
      scheduleX = x;
      scheduleY = y;
    } else {
      attachX = x;
      attachY = y;
    }
  }

  /// Left edge of the sentence inside the component.
  static const fieldLeft = 12.0 + 18 + 10;

  static const dayNames = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];
  static const monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// Days from `today` to the day a word names, or null when it is not a date word.
  int? dayOffset(String word) {
    final key = word.toLowerCase().replaceAll(RegExp(r'^[^\w]+|[^\w]+$'), '');
    if (key == 'today') return 0;
    if (key == 'tomorrow') return 1;
    var target = -1;
    for (var i = 0; i < 7; i++) {
      final d = dayNames[i].toLowerCase();
      if (key == d || key == d.substring(0, 3)) {
        target = i;
        break;
      }
    }
    if (target < 0) return null;
    final now = today.weekday % 7;
    final ahead = (target - now + 7) % 7;
    return ahead == 0 ? 7 : ahead;
  }

  static String dayLabel(DateTime d) =>
      '${dayNames[d.weekday % 7].substring(0, 3)}, ${monthNames[d.month - 1]} ${d.day}';
}
