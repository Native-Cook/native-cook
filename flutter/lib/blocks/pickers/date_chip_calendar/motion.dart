import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;

import 'data.dart';

/// Every number the calendar uses (the Swift `DateChipCalendarMotion`, from the RN block's motion.ts).
abstract final class DccMotion {
  /// Seconds. One autoPlay loop; rest at both ends (0–0.55 and 8.22–10).
  static const double loop = 10, resumeAfter = 2;

  static const ghostIn = .55,
      open = 1.0,
      pick = 2.2,
      dragStart = 2.55,
      dragSpan = 1.1;
  static const commit = 3.75,
      rollSpan = .42,
      done = 4.6,
      fold = 4.65,
      clear = 7.8,
      rest = 8.22;

  /// Springs as (response, damping ratio).
  static const openSpring = (.5, .82),
      foldSpring = (.42, .92),
      capSpring = (.32, .6),
      pageSpring = (.38, .9);

  static const revealDelay = .12, revealIn = .75, revealOut = .3;
  static const cellSpread = .55, cellSpan = .45, cellRise = 10.0;
  static const dragDay = .1,
      pageThreshold = .28,
      pageVelocity = 500.0,
      pageRubber = .3;

  static const chipHeight = 68.0,
      gridPad = 12.0,
      titleRow = 40.0,
      weekRow = 22.0,
      dayRow = 40.0;
  static const gridRows = 6, gridBottom = 12.0;
  static const openHeight =
      chipHeight + titleRow + weekRow + dayRow * gridRows + gridBottom;
  static const gridTop = titleRow + weekRow;
  static const bandInset = 2.0,
      cap = 36.0,
      line = 22.0,
      radiusClosed = 20.0,
      radiusOpen = 24.0;

  static const side = 16.0,
      header = 72.0,
      artMin = 64.0,
      artMax = 220.0,
      gap = 12.0;
  static const option = 58.0,
      facts = 76.0,
      note = 20.0,
      bar = 76.0,
      ghost = 44.0;

  static const ink = 0x16262E,
      mute = 0x6E7F86,
      card = 0xFDFCF8,
      tide = 0x1C6B7A,
      tideSoft = 0xCFE4E6;
  static const chipFill = 0xEDF1EF, paper = 0xEEF2EF, pageFill = 0xE6ECE9;

  /// rgba(22, 38, 46, .26) and rgba(22, 38, 46, .09).
  static const faintAlpha = .26, hairlineAlpha = .09;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double mix(double u, double a, double b) => a + (b - a) * u;
  static double seg(double t, double start, double span) =>
      clamp01((t - start) / span);
  static double easeInOutCubic(double x) {
    if (x < .5) return 4 * x * x * x;
    final y = -2 * x + 2;
    return 1 - y * y * y / 2;
  }

  static double easeInOutQuad(double x) {
    if (x < .5) return 2 * x * x;
    final y = -2 * x + 2;
    return 1 - y * y / 2;
  }

  /// The closed-form step response of a spring from rest, so autoPlay is a pure function of t.
  static double springAt(double t, (double, double) s) {
    if (t <= 0) return 0;
    final (response, ratio) = s;
    final w = 2 * math.pi / response;
    final wd = w * math.sqrt(1 - ratio * ratio);
    return 1 -
        math.exp(-ratio * w * t) *
            (math.cos(wd * t) + (ratio * w / wd) * math.sin(wd * t));
  }
}

typedef _M = DccMotion;

/// One animated number read as a pure function of time, like a Reanimated shared value driven by
/// `withTiming` / `withSpring`. Springs keep the velocity of what they interrupt.
class DccAnim {
  DccAnim(double value) : _from = value, _to = value;

  /// 0 still, 1 timing, 2 spring.
  int _kind = 0;
  double _from, _to, _v0 = 0, _start = 0, _duration = 0, _w = 0, _zeta = 0;

  double get target => _to;

  double value(double time) {
    final te = time - _start;
    if (te <= 0) return _from;
    switch (_kind) {
      case 1:
        return _from +
            (_to - _from) * _M.easeInOutQuad(math.min(te / _duration, 1));
      case 2:
        return _spring(te);
      default:
        return _to;
    }
  }

  double velocity(double time) {
    final te = time - _start;
    switch (_kind) {
      case 1:
        if (te <= 0 || te >= _duration) return 0;
        return (value(time + .001) - value(time - .001)) / .002;
      case 2:
        if (te <= 0) return _v0;
        return (_spring(te + .0005) - _spring(math.max(0, te - .0005))) /
            (te > .0005 ? .001 : .0005 + te);
      default:
        return 0;
    }
  }

  bool done(double time) {
    final te = time - _start;
    switch (_kind) {
      case 1:
        return te >= _duration;
      case 2:
        final wd = _w * math.sqrt(1 - _zeta * _zeta);
        final a = _from - _to, b = (_v0 + _zeta * _w * a) / wd;
        return math.exp(-_zeta * _w * math.max(te, 0)) *
                math.sqrt(a * a + b * b) <
            math.max(.001, a.abs() * .0015);
      default:
        return true;
    }
  }

  double _spring(double te) {
    final wd = _w * math.sqrt(1 - _zeta * _zeta);
    final a = _from - _to, b = (_v0 + _zeta * _w * a) / wd;
    return _to +
        math.exp(-_zeta * _w * te) *
            (a * math.cos(wd * te) + b * math.sin(wd * te));
  }

  void set(double value) {
    _kind = 0;
    _from = value;
    _to = value;
    _v0 = 0;
  }

  void timing(double target, double duration, double time) {
    _from = value(time);
    _to = target;
    _v0 = 0;
    _start = time;
    _kind = 1;
    _duration = math.max(duration, .0001);
  }

  void spring(
    double target,
    (double, double) s,
    double time, {
    double? velocity,
  }) {
    final inherited = velocity ?? this.velocity(time);
    _from = value(time);
    _to = target;
    _v0 = inherited;
    _start = time;
    _kind = 2;
    _w = 2 * math.pi / s.$1;
    _zeta = s.$2;
  }
}

/// Where everything sits on the screen, in points.
class DccGeometry {
  double width = 393, height = 852, top = 62, bottomInset = 34;

  double get cardWidth => width - _M.side * 2;
  double get barHeight => _M.bar + math.max(bottomInset, 12);

  /// The picture takes what is left, as long as the open calendar still clears the bar.
  double get artHeight {
    final room = height - top - _M.header - _M.gap - barHeight;
    final fitsOpen = room - _M.openHeight - 8;
    final fillsClosed =
        room -
        _M.chipHeight -
        _M.gap -
        (_M.option * 2 + _M.facts + _M.note + _M.gap * 3) -
        16;
    return math.max(
      _M.artMin,
      math.min(_M.artMax, math.min(fitsOpen, fillsClosed)),
    );
  }

  double get chipTop => top + _M.header + artHeight + _M.gap;
  double get pageWidth => cardWidth - _M.gridPad * 2;
  double get cell => pageWidth / 7;
  double get gridX => _M.side + _M.gridPad;
  double get gridY => chipTop + _M.chipHeight + _M.gridTop;
  double get chipX => _M.side + cardWidth / 2;
  double get chipY => chipTop + _M.chipHeight / 2;
  double get doneX => _M.side + cardWidth - 42;
  double get clearX => _M.side + cardWidth - 27;
}

/// Every animated value of the calendar at one instant.
class DccFrame {
  double open = 0, reveal = 0, roll = 0, hasValue = 0, start = -1, head = -1;
  bool complete = false, auto = false;
  double capStart = 0, capEnd = 0, page = 1, press = 0;
  double ghostX = 0, ghostY = 0, ghostOpacity = 0, ghostPress = 0;
}

/// Who drives the calendar: the loop's clock or a finger (the Swift `DateChipCalendarModel`).
class DccModel {
  // What the controls show.
  bool isOpen = false, hasRange = false, breakfast = false;
  String label = DccStay.scriptLabel;
  int page = DccStay.december, guests = 2;
  int rangeStart = -1, rangeEnd = -1;

  /// The total keeps the last range's nights while it rolls out, so a cleared range never flashes the script's.
  int shownNights = DccStay.scriptEnd - DccStay.scriptStart;

  final months = DccStay.months;
  final geometry = DccGeometry();
  bool reducedMotion = false;
  int held = 0;

  /// 0 auto, 1 manual, 2 returning.
  int mode = 0;
  double _epoch = 0, _last = 0, _idle = 0;

  final _open = DccAnim(0),
      _reveal = DccAnim(0),
      _roll = DccAnim(0),
      _hasValue = DccAnim(0);
  double _startDay = -1;
  final _head = DccAnim(-1);
  bool _complete = false;
  final _capStart = DccAnim(0), _capEnd = DccAnim(0);
  final _pageV = DccAnim(DccStay.december.toDouble()), _press = DccAnim(0);

  late final _anims = [
    _open,
    _reveal,
    _roll,
    _hasValue,
    _head,
    _capStart,
    _capEnd,
    _pageV,
    _press,
  ];

  int _dragKind = 0, _lastDay = -1, _pageBase = DccStay.december;

  bool get hasRangeValue => rangeStart >= 0;

  void _setRange(int s, int e) {
    rangeStart = s;
    rangeEnd = e;
    shownNights = e - s;
  }

  void _clearRange() {
    rangeStart = -1;
    rangeEnd = -1;
  }

  bool resting(double time) {
    if (mode != 1 || held != 0) return false;
    for (final a in _anims) {
      if (!a.done(time)) return false;
    }
    return true;
  }

  /// The frame at [time]; [playing] is autoPlay without Reduce Motion.
  void frame(double time, bool playing, DccFrame f) {
    final dt = math.min(math.max(time - _last, 0.0), .048);
    _last = time;
    if (mode == 0 && !playing) {
      mode = 1;
      _restValues();
      _resetAll();
    }
    switch (mode) {
      case 0:
        return pose(math.max(0, (time - _epoch) % _M.loop), f);
      case 1:
        if (playing) {
          if (held > 0) {
            _idle = 0;
          } else {
            _idle += dt;
            if (_idle >= _M.resumeAfter) {
              _settleForReturn(time);
              mode = 2;
            }
          }
        }
      case 2:
        if (_open.value(time).abs() < .01 &&
            _roll.value(time) < .01 &&
            (_pageV.value(time) - DccStay.december).abs() < .01) {
          _restValues();
          _epoch = time;
          mode = 0;
          _resetAll();
          return pose(0, f);
        }
    }
    _live(time, f);
  }

  void _live(double time, DccFrame f) {
    f
      ..open = _open.value(time)
      ..reveal = _reveal.value(time)
      ..roll = _roll.value(time)
      ..hasValue = _hasValue.value(time)
      ..start = _startDay
      ..head = _head.value(time)
      ..complete = _complete
      ..capStart = _capStart.value(time)
      ..capEnd = _capEnd.value(time)
      ..page = _pageV.value(time)
      ..press = _press.value(time)
      ..auto = false
      ..ghostOpacity = 0
      ..ghostPress = 0;
  }

  /// Every animated value at loop time [t]: a pure function, so the last frame equals the first.
  void pose(double t, DccFrame f) {
    final up = _M.springAt(t - _M.open, _M.openSpring);
    final down = _M.springAt(t - _M.fold, _M.foldSpring);
    final picked = t >= _M.pick && t < _M.clear;
    final s = DccStay.scriptStart.toDouble(), e = DccStay.scriptEnd.toDouble();
    final rollIn = _M.easeInOutCubic(_M.seg(t, _M.commit, _M.rollSpan));
    final rollOut = _M.easeInOutCubic(_M.seg(t, _M.clear, _M.rollSpan));
    f
      ..open = t < _M.fold ? up : math.max(0, 1 - down)
      ..reveal =
          _M.seg(t, _M.open + _M.revealDelay, _M.revealIn) *
          (1 - _M.seg(t, _M.fold, _M.revealOut))
      ..start = picked ? s : -1
      ..head = picked
          ? _M.mix(
              _M.easeInOutCubic(_M.seg(t, _M.dragStart, _M.dragSpan)),
              s,
              e,
            )
          : -1
      ..capStart = picked
          ? math.max(0, _M.springAt(t - _M.pick, _M.capSpring))
          : 0
      ..capEnd = picked
          ? math.max(0, _M.springAt(t - _M.dragStart, _M.capSpring))
          : 0
      ..complete = t >= _M.commit && t < _M.clear
      ..roll = rollIn * (1 - rollOut)
      ..hasValue = _M.seg(t, _M.commit, .16) * (1 - _M.seg(t, _M.clear, .16))
      ..press = t > _M.open - .1 && t < _M.open + .12 ? ghostPress(t) : 0
      ..page = DccStay.december.toDouble()
      ..auto = true;

    // The ghost finger: chip, first day, along the range, Done, clear.
    final g = geometry;
    var x = g.chipX, y = g.chipY;
    if (t >= _M.open + .3 && t < _M.dragStart) {
      final u = _M.easeInOutCubic(_M.seg(t, _M.pick - .42, .34));
      x = _M.mix(u, g.chipX, _dayX(s));
      y = _M.mix(u, g.chipY, _dayY(s));
    } else if (t >= _M.dragStart && t < _M.commit) {
      x = _dayX(f.head);
      y = _dayY(f.head);
    } else if (t >= _M.commit && t < _M.fold + .2) {
      final u = _M.easeInOutCubic(_M.seg(t, _M.commit + .3, .44));
      x = _M.mix(u, _dayX(e), g.doneX);
      y = _M.mix(u, _dayY(e), g.chipY);
    } else if (t >= _M.clear - .5) {
      x = g.clearX;
      y = g.chipY;
    }
    f
      ..ghostX = x
      ..ghostY = y
      ..ghostOpacity = ghostOpacity(t)
      ..ghostPress = ghostPress(t);
  }

  double _index(double day) {
    final month = months[DccStay.december];
    return day - month.first + month.offset;
  }

  double _dayX(double day) {
    final index = _index(day);
    final row = (index / 7).floorToDouble();
    var col = index - row * 7;
    if (col > 6.5) {
      col = 0;
    } else if (col > 6) {
      col = 6;
    }
    return geometry.gridX + (col + .5) * geometry.cell;
  }

  double _dayY(double day) {
    final index = _index(day);
    var row = (index / 7).floorToDouble();
    if (index - row * 7 > 6.5) row += 1;
    return geometry.gridY + (row + .5) * _M.dayRow;
  }

  static const _taps = [_M.open, _M.pick, _M.done, _M.clear];

  static double ghostPress(double t) {
    var p = 0.0;
    for (final tap in _taps) {
      final d = t - tap;
      if (d > -.1 && d < .12) p = math.max(p, d < 0 ? 1 + d / .1 : 1 - d / .12);
    }
    // The finger stays down through the drag.
    if (t >= _M.dragStart - .08 && t <= _M.dragStart + _M.dragSpan) p = 1;
    return p;
  }

  static double ghostOpacity(double t) {
    final a = _M.seg(t, _M.ghostIn, .2) * (1 - _M.seg(t, _M.open + .26, .2));
    final b = _M.seg(t, _M.pick - .42, .2) * (1 - _M.seg(t, _M.done + .16, .2));
    final c =
        _M.seg(t, _M.clear - .45, .2) * (1 - _M.seg(t, _M.clear + .18, .2));
    return math.max(a, math.max(b, c));
  }

  // MARK: takeover and return

  void touch(int fingers, double time) {
    held = fingers;
    bump(time);
  }

  void bump(double time) {
    _idle = 0;
    if (mode == 1) return;
    if (mode == 0) _takeOver(time);
    mode = 1;
  }

  final _scratch = DccFrame();

  void _takeOver(double time) {
    final f = _scratch;
    pose(math.max(0, (time - _epoch) % _M.loop), f);
    _open.set(f.open);
    _reveal.set(f.reveal);
    _roll.set(f.roll);
    _hasValue.set(f.hasValue);
    _startDay = f.start;
    _head.set(f.head);
    _complete = f.complete;
    _capStart.set(f.capStart);
    _capEnd.set(f.capEnd);
    _pageV.set(f.page);
    _press.set(0);
    if (f.head >= 0) _head.timing(f.head.roundToDouble(), .1, time);
    if (_startDay >= 0 && (f.head - _startDay).abs() > .5) {
      _complete = true;
      _capEnd.timing(1, .1, time);
      _hasValue.timing(1, .16, time);
      _roll.timing(1, .2, time);
    } else {
      _hasValue.timing(0, .16, time);
      _roll.timing(0, .2, time);
    }
    final opened = f.open > .5;
    if (opened) {
      _open.spring(1, _M.openSpring, time);
      _reveal.timing(1, .16, time);
    } else {
      _open.spring(0, _M.foldSpring, time);
      _reveal.timing(0, .16, time);
    }
    // What the controls show becomes real.
    isOpen = opened;
    if (_startDay >= 0) {
      final s = _startDay.round(), end = f.head.round();
      if (end != s) {
        hasRange = true;
        label = DccMonth.formatRange(math.min(s, end), math.max(s, end));
        _setRange(math.min(s, end), math.max(s, end));
      }
    }
  }

  void _settleForReturn(double time) {
    _open.spring(0, _M.foldSpring, time);
    _reveal.timing(0, _M.revealOut, time);
    _roll.timing(0, _M.rollSpan, time);
    _hasValue.timing(0, .16, time);
    _pageV.spring(DccStay.december.toDouble(), _M.foldSpring, time);
  }

  void _restValues() {
    _open.set(0);
    _reveal.set(0);
    _roll.set(0);
    _hasValue.set(0);
    _pageV.set(DccStay.december.toDouble());
    _startDay = -1;
    _head.set(-1);
    _complete = false;
    _capStart.set(0);
    _capEnd.set(0);
    _press.set(0);
  }

  void _resetAll() {
    isOpen = false;
    hasRange = false;
    page = DccStay.december;
    label = DccStay.scriptLabel;
    _clearRange();
    shownNights = DccStay.scriptEnd - DccStay.scriptStart;
  }

  /// Back to the first frame of the loop (autoPlay or Reduce Motion changed).
  void reset(double time) {
    _restValues();
    _resetAll();
    mode = 0;
    _epoch = time;
    _last = time;
    _idle = 0;
    held = 0;
  }

  // MARK: chip actions

  void _go(DccAnim anim, double value, (double, double) s, double time) {
    if (reducedMotion) {
      anim.timing(value, .18, time);
    } else {
      anim.spring(value, s, time);
    }
  }

  void openCalendar(double time) {
    bump(time);
    HapticFeedback.selectionClick();
    isOpen = true;
    _go(_open, 1, _M.openSpring, time);
    _reveal.timing(1, reducedMotion ? .12 : _M.revealIn, time);
  }

  void fold(double time) {
    bump(time);
    HapticFeedback.selectionClick();
    isOpen = false;
    _go(_open, 0, _M.foldSpring, time);
    _reveal.timing(0, reducedMotion ? .12 : _M.revealOut, time);
  }

  void _commit(int a, int b, double time) {
    bump(time);
    final s = math.min(a, b), e = math.max(a, b);
    label = DccMonth.formatRange(s, e);
    hasRange = true;
    _setRange(s, e);
    _hasValue.timing(1, .16, time);
    _roll.timing(1, reducedMotion ? .12 : _M.rollSpan, time);
  }

  void clear(double time) {
    bump(time);
    HapticFeedback.selectionClick();
    hasRange = false;
    _clearRange();
    _startDay = -1;
    _head.set(-1);
    _complete = false;
    _capStart.set(0);
    _capEnd.set(0);
    _hasValue.timing(0, .16, time);
    _roll.timing(0, reducedMotion ? .12 : _M.rollSpan, time);
  }

  void changePage(int next, double time) {
    bump(time);
    final target = math.max(0, math.min(months.length - 1, next));
    page = target;
    if (reducedMotion) {
      _pageV.set(target.toDouble());
    } else {
      _pageV.spring(target.toDouble(), _M.pageSpring, time);
    }
  }

  /// A new first day replaces a finished stay: the chip and the total go back to empty until it has an end.
  void _dropRange(double time) {
    hasRange = false;
    _clearRange();
    _hasValue.timing(0, .16, time);
    _roll.timing(0, reducedMotion ? .12 : _M.rollSpan, time);
  }

  static bool _isBlocked(int day) => DccStay.blocked.contains(day);

  static bool _blockedBetween(int a, int b) {
    final lo = math.min(a, b), hi = math.max(a, b);
    return DccStay.blocked.any((d) => d >= lo && d <= hi);
  }

  /// The furthest day from [anchor] towards [day] that a stay can reach without crossing a blocked night.
  static int _reach(int anchor, int day) {
    final step = day > anchor ? 1 : -1;
    var out = anchor;
    while (out != day) {
      final next = out + step;
      if (_isBlocked(next)) break;
      out = next;
    }
    return out;
  }

  /// The day under a point of the grid view (origin at the card's left edge, under the chip).
  int _dayAt(double x, double y, double time) {
    final index = _pageV.value(time).round();
    if (index < 0 || index >= months.length) return -1;
    final month = months[index];
    final col = ((x - _M.gridPad) / geometry.cell).floor();
    final row = ((y - _M.gridTop) / _M.dayRow).floor();
    if (col < 0 || col > 6 || row < 0 || row >= _M.gridRows) return -1;
    final day = row * 7 + col - month.offset;
    if (day < 0 || day >= month.days) return -1;
    final value = month.first + day;
    if (value < DccStay.today || _isBlocked(value)) return -1;
    return value;
  }

  void _beginAt(int day, double time) {
    if (_complete) _dropRange(time);
    _startDay = day.toDouble();
    _head.set(day.toDouble());
    _complete = false;
    _capEnd.set(0);
    _capStart
      ..set(0)
      ..spring(1, _M.capSpring, time);
    _lastDay = day;
    HapticFeedback.selectionClick();
  }

  void tap(double x, double y, double time) {
    bump(time);
    final day = _dayAt(x, y, time);
    if (day < 0) return;
    final s = _startDay.round();
    if (_startDay < 0 || _complete || day == s || _blockedBetween(s, day)) {
      _beginAt(day, time);
      return;
    }
    _head.timing(day.toDouble(), _M.dragDay * 2, time);
    _capEnd.spring(1, _M.capSpring, time);
    _complete = true;
    HapticFeedback.selectionClick();
    _commit(s, day, time);
  }

  void panBegan(
    double startX,
    double startY,
    double dx,
    double dy,
    double time,
  ) {
    bump(time);
    final day = _dayAt(startX, startY, time);
    final s = _startDay.round(), h = _head.value(time).round();
    final onCap = day >= 0 && _startDay >= 0 && (day == s || day == h);
    if (!onCap && dx.abs() > dy.abs() * 1.2) {
      _dragKind = 2;
      _pageBase = _pageV.value(time).round();
      return;
    }
    if (day < 0) {
      _dragKind = 0;
      return;
    }
    _dragKind = 1;
    if (onCap && _complete) {
      // Grab either end: the other one becomes the anchor.
      if (day == s) {
        _startDay = h.toDouble();
        _head.set(s.toDouble());
      }
      _lastDay = day;
      _complete = false;
    } else {
      _beginAt(day, time);
    }
  }

  void panMoved(double x, double y, double dx, double time) {
    bump(time);
    if (_dragKind == 2) {
      var next = _pageBase - dx / geometry.pageWidth;
      final maxPage = months.length - 1.0;
      if (next < 0) {
        next *= _M.pageRubber;
      } else if (next > maxPage) {
        next = maxPage + (next - maxPage) * _M.pageRubber;
      }
      _pageV.set(next);
      return;
    }
    if (_dragKind != 1) return;
    final raw = _dayAt(x, y, time);
    if (raw < 0) return;
    final day = _reach(_startDay.round(), raw);
    if (day == _lastDay) return;
    _lastDay = day;
    _head.timing(day.toDouble(), _M.dragDay, time);
    _capEnd.spring(day == _startDay.round() ? 0 : 1, _M.capSpring, time);
    HapticFeedback.selectionClick();
  }

  void panEnded(double vx, double time) {
    bump(time);
    if (_dragKind == 2) {
      final moved = _pageV.value(time) - _pageBase;
      var next = _pageBase;
      if (moved > _M.pageThreshold || vx < -_M.pageVelocity) {
        next = _pageBase + 1;
      } else if (moved < -_M.pageThreshold || vx > _M.pageVelocity) {
        next = _pageBase - 1;
      }
      next = math.max(0, math.min(months.length - 1, next));
      _pageV.spring(
        next.toDouble(),
        _M.pageSpring,
        time,
        velocity: -vx / geometry.pageWidth,
      );
      if (next != _pageBase) page = next;
    } else if (_dragKind == 1) {
      final s = _startDay.round();
      if (_lastDay != s) {
        _complete = true;
        _commit(s, _lastDay, time);
      }
    }
    _dragKind = 0;
  }

  // MARK: form

  void stepGuests(int delta, double time) {
    bump(time);
    guests = math.max(1, math.min(4, guests + delta));
  }

  void toggleBreakfast(double time) {
    bump(time);
    breakfast = !breakfast;
  }
}
