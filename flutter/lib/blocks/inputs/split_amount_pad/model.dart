// Split Amount Pad — the amount, the split and the clock (SplitAmountPadModel.swift). A key press
// edits the typed codes and retargets closed-form values; the painter reads them at [clock].

import 'dart:math' as math;

import 'motion.dart';

typedef _M = SplitAmountPadMotion;

/// The numbers that change with the screen: a phone under 740 pt tall gets the compact set.
class SapLayout {
  SapLayout({
    required this.width,
    required this.height,
    required this.top,
    required this.bottom,
  }) : compact = height < 740 {
    gap = compact ? 8 : 10;
    keyH = compact ? 54 : 64;
    keyW = (width - side * 2 - gap * 2) / 3;
    amount = compact ? 54 : 64;
    line = (amount * 1.14).roundToDouble();
    disc = compact ? 46 : 52;
    cta = compact ? 48 : 54;
    block = compact ? 10 : 16;
    column = (width - side * 2) / 4;
    ctaY = height - (math.max(bottom, 12) + 8) - cta;
    padY = ctaY - block - (keyH * 4 + gap * 3);
    seatsY = padY - block - (disc + 8 + label + 2 + shareLine);
    betweenY = seatsY - 10 - label;
  }

  static const side = 20.0, label = 16.0, shareLine = 20.0;

  final double width, height, top, bottom;
  final bool compact;
  late final double gap, keyH, keyW, amount, line, disc, cta, block, column;
  late final double ctaY, padY, seatsY, betweenY;

  @override
  bool operator ==(Object other) =>
      other is SapLayout &&
      other.width == width &&
      other.height == height &&
      other.top == top &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(width, height, top, bottom);
}

/// The amount's glyph widths, pt.
class SapMetrics {
  const SapMetrics(this.digit, this.dot, this.comma, this.dollar);
  final double digit, dot, comma, dollar;

  @override
  bool operator ==(Object other) =>
      other is SapMetrics &&
      other.digit == digit &&
      other.dot == dot &&
      other.comma == comma &&
      other.dollar == dollar;

  @override
  int get hashCode => Object.hash(digit, dot, comma, dollar);
}

enum SapTileState { hidden, live, leaving }

class SapTile {
  SapTileState state = SapTileState.hidden;
  int glyph = 0, born = -1, order = 0;
  double centre = 0, seenCentre = 0, turn = 0;
  SapValue x = SapValue(0), enter = SapValue(0), leave = SapValue(0);
}

enum _Mode { auto, touch, returning }

enum SapOutcome { done, ignored, refused }

class SplitAmountPadModel {
  static const pool = 12;
  static const dollarGap = 4.0;

  /// The small rolling share: cell widths at 15 pt semibold tabular digits.
  static const shareDigit = 9.6, shareMark = 4.4;

  // the amount
  List<int> typed = [];
  List<int> _seats = [];
  final tiles = List.generate(pool, (_) => SapTile());
  int _cursor = 0, _births = 0;
  final dollarX = SapValue(0), commaX = SapValue(0), commaOn = SapValue(0);
  final empty = SapValue(1);
  final shake = SapSequence(), limit = SapSequence();
  int _cents = 0;

  // the split
  List<int> active = [1, 1, 1, 1];
  List<int> _shares = [0, 0, 0, 0];
  final friendOn = List.generate(4, (_) => SapValue(1));
  final friendPress = List.generate(4, (_) => SapValue(0));

  /// Per friend, six digit columns (0 the cents' ones … 5 the thousands) and whether each shows.
  final digit = List.generate(4, (_) => List.generate(6, (_) => SapValue(0)));
  final shown = List.generate(
    4,
    (_) => List.generate(6, (p) => SapValue(p <= 2 ? 1 : 0)),
  );

  /// The width of the leading columns that are hidden.
  final hidden = List.generate(4, (_) => SapValue(shareDigit * 3 + shareMark));
  final thousands = List.generate(4, (_) => SapValue(0));

  // the keys
  final keyPress = List.generate(12, (_) => SapValue(0));
  final _keyDown = List.filled(12, false);
  final _friendDown = List.filled(4, false);
  double? holdAt;

  // the clock and the hand-over
  double clock = 0;
  _Mode _mode = _Mode.auto;
  double _autoStart = 0, _prevT = -1, _lastTouch = 0, _returnAt = 0;
  int _held = 0;
  double ghostX = 0, ghostY = 0, _ghostAuto = 0;
  final _ghostFade = SapValue(0);
  int autoKey = -1, autoFriend = -1;
  double autoPress = 0;

  /// Selection haptics (`true`) and refusals (`false`) since the widget last read them.
  final haptics = <bool>[];

  SapLayout? _layout;
  SapMetrics _metrics = const SapMetrics(41, 19, 19, 23);
  bool auto = false;

  /// Reduced motion: no springs.
  bool _instant = false;
  bool _finalShown = false;

  double get ghostAlpha =>
      _mode == _Mode.auto ? _ghostAuto : _ghostFade.at(clock);
  bool get playing => _mode == _Mode.auto && auto;
  bool get returning => _mode == _Mode.returning;
  bool get waitingToReturn => _mode == _Mode.touch && auto;
  bool get held => _held > 0;

  // MARK: set-up

  void configure(
    SapLayout next,
    SapMetrics m, {
    required bool autoPlay,
    required bool reduced,
  }) {
    final first = _layout == null;
    _layout = next;
    if (auto != autoPlay || _instant != reduced) {
      auto = autoPlay;
      _instant = reduced;
      if (!first && _mode == _Mode.auto) {
        _rest();
        _autoStart = clock;
        _prevT = -1;
      }
    }
    if (first || m != _metrics) {
      _metrics = m;
      if (first) dollarX.set(-(m.dollar + dollarGap + m.digit) / 2);
      // lay the amount out again with the real widths
      final was = _instant;
      _instant = true;
      _show(typed, _seats);
      _instant = was;
    }
    if (reduced && !_finalShown) {
      _finalShown = true;
      if (typed.isEmpty) {
        _show([1, 2, 8, _M.keyDot, 4, 0], List.filled(6, -1));
      }
    }
    if (!reduced) _finalShown = false;
  }

  // MARK: the amount

  /// Where everything sits for these codes, x relative to the row's middle: the dollar's left
  /// edge, the comma's centre (null without one), one centre per code.
  (double, double?, List<double>) _amountLayout(List<int> codes) {
    final m = _metrics;
    final dot = _M.dotAt(codes);
    final whole = dot < 0 ? codes.length : dot;
    final hasComma = whole >= 4;
    var total = m.dollar + dollarGap + (hasComma ? m.comma : 0);
    if (codes.isEmpty) total += m.digit;
    for (final code in codes) {
      total += code == _M.keyDot ? m.dot : m.digit;
    }
    double? comma;
    final centres = <double>[];
    var x = -total / 2 + m.dollar + dollarGap;
    for (var i = 0; i < codes.length; i++) {
      if (hasComma && i == whole - 3) {
        comma = x + m.comma / 2;
        x += m.comma;
      }
      final w = codes[i] == _M.keyDot ? m.dot : m.digit;
      centres.add(x + w / 2);
      x += w;
    }
    return (-total / 2, comma, centres);
  }

  int _takeTile() {
    for (var n = 0; n < pool; n++) {
      final i = (_cursor + n) % pool;
      if (tiles[i].state != SapTileState.live) {
        _cursor = i + 1;
        return i;
      }
    }
    return _cursor % pool;
  }

  /// Puts these codes on screen: tiles of codes that are gone leave, new codes (seat -1) are born,
  /// the rest slide.
  void _show(List<int> codes, List<int> nextSeats) {
    final next = [...nextSeats];
    var leaving = 0;
    for (final seat in _seats.reversed) {
      if (next.contains(seat)) continue;
      tiles[seat].state = SapTileState.leaving;
      if (_instant) {
        tiles[seat].leave.set(1);
      } else {
        tiles[seat].leave.timingTo(
          1,
          clock,
          delay: leaving * _M.flickStagger,
          duration: _M.flick,
          ease: _M.outQuad,
        );
      }
      leaving++;
    }
    final (dollar, comma, centres) = _amountLayout(codes);
    var arriving = 0;
    for (var i = 0; i < codes.length; i++) {
      final centre = centres[i];
      if (next[i] < 0) {
        final t = _takeTile();
        next[i] = t;
        _births++;
        final tile = SapTile()
          ..state = SapTileState.live
          ..glyph = codes[i]
          ..born = _births
          ..order = arriving
          ..turn =
              (_births.isEven ? 1 : -1) *
              (_M.dropTurnMin + (_births * 13) % _M.dropTurnSpan).toDouble();
        tile.x.set(centre);
        if (_instant) {
          tile.enter.set(1);
        } else {
          tile.enter.springTo(
            1,
            clock,
            _M.drop,
            delay: arriving * _M.dropStagger,
          );
        }
        tiles[t] = tile;
        arriving++;
      } else if (centre != tiles[next[i]].seenCentre) {
        if (_instant) {
          tiles[next[i]].x.set(centre);
        } else {
          tiles[next[i]].x.springTo(centre, clock, _M.slide);
        }
      }
      tiles[next[i]]
        ..centre = centre
        ..seenCentre = centre;
    }
    typed = codes;
    _seats = next;

    if (_instant) {
      dollarX.set(dollar);
      if (comma != null) commaX.set(comma);
      commaOn.set(comma == null ? 0 : 1);
      empty.set(codes.isEmpty ? 1 : 0);
    } else {
      dollarX.springTo(dollar, clock, _M.slide);
      if (comma != null) {
        // a comma that was hidden appears in place; one on screen slides with the digits
        if (commaOn.at(clock) < .05) {
          commaX.set(comma);
        } else {
          commaX.springTo(comma, clock, _M.slide);
        }
        commaOn.springTo(1, clock, _M.drop);
      } else {
        commaOn.timingTo(0, clock, duration: .12);
      }
      empty.timingTo(
        codes.isEmpty ? 1 : 0,
        clock,
        duration: codes.isEmpty ? .22 : .09,
      );
    }
    _cents = _M.centsOf(codes);
    _setShares(_M.splitShares(_cents, active));
  }

  void _setShares(List<int> next) {
    for (var friend = 0; friend < _M.friends; friend++) {
      final value = next[friend];
      // someone who sits out keeps the digits they had
      if (value == _shares[friend] || value < 0) continue;
      var power = 1;
      for (var place = 0; place < 6; place++) {
        final d = ((value ~/ power) % 10).toDouble();
        final on = place <= 2 || value >= power ? 1.0 : 0.0;
        if (_instant) {
          digit[friend][place].set(d);
          shown[friend][place].set(on);
        } else {
          digit[friend][place].springTo(
            d,
            clock,
            _M.roll,
            delay: friend * _M.rollFriend + place * _M.rollPlace,
          );
          shown[friend][place].timingTo(on, clock, duration: .14);
        }
        power *= 10;
      }
      final gone =
          (value < 1000 ? 1 : 0) +
          (value < 10000 ? 1 : 0) +
          (value < 100000 ? 1 : 0);
      final w = gone * shareDigit + (value < 100000 ? shareMark : 0);
      final comma = value >= 100000 ? 1.0 : 0.0;
      if (_instant) {
        hidden[friend].set(w);
        thousands[friend].set(comma);
      } else {
        hidden[friend].springTo(w, clock, _M.slide);
        thousands[friend].timingTo(comma, clock, duration: .14);
      }
    }
    _shares = [...next];
  }

  void _setActive(List<int> next) {
    for (var i = 0; i < _M.friends; i++) {
      if (next[i] == active[i]) continue;
      if (_instant) {
        friendOn[i].set(next[i].toDouble());
      } else {
        friendOn[i].springTo(next[i].toDouble(), clock, _M.toggle);
      }
    }
    active = next;
    _setShares(_M.splitShares(_cents, next));
  }

  void _refuse({required bool hard}) {
    if (_instant) return;
    const d = _M.shakeLeg;
    shake.run([
      for (final v in hard ? _M.shakeHard : _M.shakeSoft) (v, d, 0.0),
    ], clock);
    if (hard) limit.run(const [(1, .12, 0), (0, .4, .9)], clock);
  }

  /// One key: the amount's rules.
  SapOutcome pressKey(int code) {
    final codes = typed;
    if (code == _M.keyClear) {
      if (codes.isEmpty) return SapOutcome.ignored;
      _show([], []);
      return SapOutcome.done;
    }
    if (code == _M.keyBack) {
      if (codes.isEmpty) {
        _refuse(hard: false);
        return SapOutcome.ignored;
      }
      _show(
        codes.sublist(0, codes.length - 1),
        _seats.sublist(0, _seats.length - 1),
      );
      return SapOutcome.done;
    }
    final dot = _M.dotAt(codes);
    if (code == _M.keyDot) {
      if (dot >= 0) {
        _refuse(hard: false);
        return SapOutcome.ignored;
      }
      // a dot on an empty amount brings its zero with it
      if (codes.isEmpty) {
        _show([0, _M.keyDot], [-1, -1]);
      } else {
        _show([...codes, _M.keyDot], [..._seats, -1]);
      }
      return SapOutcome.done;
    }
    List<int> nextCodes, nextSeats;
    if (dot < 0 && codes.length == 1 && codes[0] == 0) {
      // a lone zero is replaced, not followed
      if (code == 0) {
        _refuse(hard: false);
        return SapOutcome.ignored;
      }
      nextCodes = [code];
      nextSeats = [-1];
    } else {
      if (dot >= 0 && codes.length - dot - 1 >= _M.maxDecimals) {
        _refuse(hard: false);
        return SapOutcome.ignored;
      }
      if (dot < 0 && codes.length >= _M.maxIntDigits) {
        _refuse(hard: true);
        return SapOutcome.refused;
      }
      nextCodes = [...codes, code];
      nextSeats = [..._seats, -1];
    }
    if (_M.centsOf(nextCodes) > _M.limitCents) {
      _refuse(hard: true);
      return SapOutcome.refused;
    }
    _show(nextCodes, nextSeats);
    return SapOutcome.done;
  }

  /// Taps a friend in or out of the split; the payer (seat 0) always stays in.
  SapOutcome toggleFriend(int index) {
    if (index == 0) return SapOutcome.ignored;
    final next = [...active];
    next[index] = next[index] > 0 ? 0 : 1;
    _setActive(next);
    return SapOutcome.done;
  }

  /// Back to the resting screen: nothing typed, everyone in.
  void _rest() {
    if (typed.isNotEmpty) _show([], []);
    if (active.contains(0)) _setActive([1, 1, 1, 1]);
  }

  // MARK: fingers

  void _takeOver() {
    _lastTouch = clock;
    if (_mode == _Mode.touch) return;
    _ghostFade
      ..set(ghostAlpha)
      ..timingTo(0, clock, duration: .15);
    _mode = _Mode.touch;
    autoPress = 0;
    autoKey = -1;
    autoFriend = -1;
  }

  void _userKey(int code) {
    _takeOver();
    if (code != _M.keyClear) _held++;
    switch (pressKey(code)) {
      case SapOutcome.done:
        haptics.add(true);
      case SapOutcome.refused:
        haptics.add(false);
      case SapOutcome.ignored:
        break;
    }
  }

  /// The finger came down on a pad cell: the digit is committed now, not when it lifts.
  void touchDownKey(int cell, int code, double now) {
    if (_keyDown[cell]) return;
    _sync(now);
    _keyDown[cell] = true;
    keyPress[cell].timingTo(1, clock, duration: _M.keyDown);
    if (code == _M.keyBack) holdAt = clock + _M.hold;
    _userKey(code);
  }

  void touchUpKey(int cell, int code, double now) {
    if (!_keyDown[cell]) return;
    _sync(now);
    _keyDown[cell] = false;
    keyPress[cell].timingTo(0, clock, duration: _M.keyUp);
    if (code == _M.keyBack) holdAt = null;
    _release();
  }

  void touchDownFriend(int friend, double now) {
    if (_friendDown[friend]) return;
    _sync(now);
    _friendDown[friend] = true;
    friendPress[friend].timingTo(1, clock, duration: _M.keyDown);
    _takeOver();
    _held++;
    if (toggleFriend(friend) == SapOutcome.done) haptics.add(true);
  }

  void touchUpFriend(int friend, double now) {
    if (!_friendDown[friend]) return;
    _sync(now);
    _friendDown[friend] = false;
    friendPress[friend].timingTo(0, clock, duration: _M.keyUp);
    _release();
  }

  void _release() {
    _held = math.max(0, _held - 1);
    _lastTouch = clock;
  }

  // MARK: the clock

  void _sync(double now) => clock = math.max(clock, now);

  /// Where the ghost finger aims for a script row, pt.
  (double, double) _aim(int row, SapLayout l) {
    final r = _M.script[row];
    const side = SapLayout.side;
    if (r.act == SapAct.friend) {
      return (side + (r.arg + .5) * l.column, l.seatsY + l.disc / 2);
    }
    final cell = _M.cellOf(r.arg);
    return (
      side + (cell % 3) * (l.keyW + l.gap) + l.keyW / 2,
      l.padY + (cell ~/ 3) * (l.keyH + l.gap) + l.keyH / 2,
    );
  }

  /// Once a frame.
  void advance(double now) {
    _sync(now);
    final l = _layout;
    if (l == null) return;
    final hold = holdAt;
    if (hold != null && clock >= hold) {
      holdAt = null;
      _userKey(_M.keyClear);
    }
    switch (_mode) {
      case _Mode.auto:
        if (!auto) {
          // not playing: the loop waits at t = 0
          _ghostAuto = 0;
          autoPress = 0;
          autoKey = -1;
          autoFriend = -1;
          _autoStart = clock;
          _prevT = -1;
          return;
        }
        final t = (clock - _autoStart) % _M.loop;
        if (t < _prevT) {
          _rest();
          _prevT = -1;
        }
        for (final row in _M.script) {
          if (!(_prevT < row.at && t >= row.at)) continue;
          switch (row.act) {
            case SapAct.key:
              pressKey(row.arg);
            case SapAct.friend:
              toggleFriend(row.arg);
            case SapAct.clear:
              pressKey(_M.keyClear);
          }
        }
        final row = _M.ghostRow(t);
        final (fx, fy) = _aim(_M.ghostPrev(row), l);
        final (tx, ty) = _aim(row, l);
        final g = _M.ghostGlide(t, row);
        ghostX = fx + (tx - fx) * g;
        ghostY = fy + (ty - fy) * g;
        _ghostAuto = _M.ghostAlpha(t);
        autoPress = _M.ghostPress(t, row);
        final r = _M.script[row];
        autoKey = r.act == SapAct.key ? _M.cellOf(r.arg) : -1;
        autoFriend = r.act == SapAct.friend ? r.arg : -1;
        _prevT = t;
      case _Mode.touch:
        if (auto && _held == 0 && clock - _lastTouch >= _M.idle) {
          _mode = _Mode.returning;
          _returnAt = clock;
          _rest();
        }
      case _Mode.returning:
        if (clock - _returnAt >= _M.returnTime) {
          _autoStart = clock;
          _prevT = -1;
          _mode = _Mode.auto;
        }
    }
  }

  /// The loop at [t] in a fresh model: each script row fires at its own time.
  static SplitAmountPadModel at(
    double t,
    SapLayout l,
    SapMetrics m, {
    required bool reduced,
  }) {
    final model = SplitAmountPadModel()
      ..configure(l, m, autoPlay: !reduced, reduced: reduced)
      ..advance(0);
    for (final row in _M.script) {
      if (row.at <= t) model.advance(row.at);
    }
    model
      ..advance(t)
      ..haptics.clear();
    return model;
  }
}
