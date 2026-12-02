import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';
import 'text.dart';

typedef _M = StreamFadeAnswerMotion;

class StreamFadeAnswerRow {
  const StreamFadeAnswerRow(this.day, this.title, this.detail, this.cost);
  final String day, title, detail, cost;
}

/// Positions (pt) and start times (s) of everything in the turn, measured before anything is shown.
class StreamFadeAnswerThread {
  static const question = 'Plan a 3-day trip to Lisbon under €400';
  static const thinkingText = 'Checking fares and places to stay';
  static const headingText = 'Three days in Lisbon';
  static const paragraphTexts = [
    'Here is a plan that comes to €372, flights from Berlin included. I picked the second week of May: fares drop once the holidays are over, and the hills are still cool enough to walk all day.',
    'You would stay three nights in a guesthouse in Alfama at €52 a night, a short climb from the river and two minutes from the tram.',
  ];
  static const rowTexts = [
    StreamFadeAnswerRow(
      '1',
      'Alfama and the river',
      'Tram 28, Santa Luzia lookout, sardines',
      '€118',
    ),
    StreamFadeAnswerRow(
      '2',
      'Belém by bike',
      'Riverside path, custard tarts, the tower',
      '€131',
    ),
    StreamFadeAnswerRow(
      '3',
      'Sintra day trip',
      'Train from Rossio, Pena Palace, sunset',
      '€123',
    ),
  ];
  static const tipText =
      'Buy the 24-hour transit pass each morning. It covers the trams, the metro and the lift up to Carmo.';
  static const total = 372;

  static const rowH = 56.0;
  static const chipH = 38.0;
  static const _followPad = 16.0;
  static const _followLag = 0.12;

  StreamFadeAnswerThread(this.screenW) {
    width = math.min(screenW - 40, 560);
    left = (screenW - width) / 2;
    var y = 14.0;
    final textMax = math.min(width * 0.86, 340.0) - 28;
    questionText = StreamFadeAnswerTextLayout(
      question,
      width: textMax,
      fontSize: 16,
      lineHeight: 22,
    );
    thinking = StreamFadeAnswerTextLayout(
      thinkingText,
      width: 10000,
      fontSize: 16,
      weight: FontWeight.w500,
    );
    final bw = questionText.widest.ceilToDouble() + 28;
    bubble = Rect.fromLTWH(left + width - bw, y, bw, questionText.height + 20);
    y += bubble.height + 22;
    labelY = y;
    y += 22 + 10;
    answerY = y;

    var at = 0.0;
    keyS.add(-1);
    keyY.add(answerY + 28);

    heading = StreamFadeAnswerTextLayout(
      headingText,
      width: width,
      fontSize: 22,
      weight: FontWeight.bold,
      lineHeight: 28,
      seed: 1,
    );
    headingY = y;
    headingAt = at;
    keyS.addAll([at, at + heading.lastStart]);
    keyY.addAll([y + 28, y + heading.height]);
    y += heading.height + 6;
    at += heading.lastStart + _M.blockPause;

    for (var i = 0; i < paragraphTexts.length; i++) {
      final m = StreamFadeAnswerTextLayout(
        paragraphTexts[i],
        width: width,
        fontSize: 16,
        lineHeight: 23,
        seed: 2.0 + i,
      );
      paragraphs.add((m, y, at));
      marks.add(at);
      keyS.addAll([at, at + m.lastStart]);
      keyY.addAll([y + 23, y + m.height]);
      y += m.height + (i == paragraphTexts.length - 1 ? 12 : 10);
      at += m.lastStart + _M.blockPause;
    }

    for (var i = 0; i < rowTexts.length; i++) {
      rows.add((y, at));
      marks.add(at);
      keyS.add(at + _M.rowDur * 0.5);
      keyY.add(y + rowH);
      y += rowH;
      at += _M.rowGap;
    }
    y += 12;
    at += _M.rowDur * 0.5;

    tip = StreamFadeAnswerTextLayout(
      tipText,
      width: width,
      fontSize: 16,
      lineHeight: 23,
      seed: 7,
    );
    tipY = y;
    tipAt = at;
    marks.add(at);
    keyS.addAll([at, at + tip.lastStart]);
    keyY.addAll([y + 23, y + tip.height]);
    y += tip.height + 14;
    at += tip.lastStart + _M.blockPause;

    chipY = y;
    chipAt = at;
    marks.add(at);
    keyS.add(at + _M.chipDur);
    keyY.add(y + chipH);
    y += chipH;
    height = y;
    end = at + 0.05 + _M.chipCount + 0.2;
  }

  final double screenW;
  late final double left, width;
  late final StreamFadeAnswerTextLayout questionText, thinking, heading, tip;
  late final Rect bubble;
  late final double labelY,
      answerY,
      headingY,
      headingAt,
      tipY,
      tipAt,
      chipY,
      chipAt,
      height;

  /// Stream time of the finished answer.
  late final double end;
  final paragraphs = <(StreamFadeAnswerTextLayout, double, double)>[];
  final rows = <(double, double)>[];

  /// Where each block starts on the stream clock: scrubbing ticks at these.
  final marks = <double>[];
  final keyS = <double>[];
  final keyY = <double>[];

  /// Bottom edge of what the stream has revealed at S: linear between the key frames.
  double revealed(double s) {
    if (s <= keyS[0]) return keyY[0];
    for (var i = 1; i < keyS.length; i++) {
      if (s < keyS[i]) {
        final u = (s - keyS[i - 1]) / math.max(0.0001, keyS[i] - keyS[i - 1]);
        return keyY[i - 1] + (keyY[i] - keyY[i - 1]) * u;
      }
    }
    return keyY.last;
  }

  /// How far the thread is scrolled up at S so the newest line stays in the viewport.
  double scroll(double s, double viewH) {
    var sum = 0.0;
    for (var k = 0; k < 4; k++) {
      sum += revealed(s - _followLag * k);
    }
    return math.max(0, sum / 4 + _followPad - viewH);
  }

  /// The scroll the loop shows at loop time t: at rest, gliding back for the next turn, then following the stream.
  double loopScroll(double t, {required bool playing, required double viewH}) {
    if (!playing || t < _M.scrollBackA) return scroll(end, viewH);
    if (t < _M.scrollBackB) {
      return scroll(end, viewH) *
          (1 - _M.easeInOutCubic(_M.seg(t, _M.scrollBackA, _M.scrollBackB)));
    }
    return scroll(t - _M.streamAt, viewH);
  }

  int blockIndex(double s) => marks.where((m) => s >= m).length;
}

/// One drawn frame of the turn.
class StreamFadeAnswerFrame {
  double stream = 0;
  double scroll = 0;
  double answerAlpha = 1;

  /// Seconds past either end while scrubbing (rubber-banded).
  double over = 0;
  double thinkAlpha = 0;
  double thinkBand = 0;
}

/// Holds the loop clock and, under a finger, the stream time the hand moves. Times are the block's clock.
class StreamFadeAnswerModel {
  static const _idle = 2.0;
  static const _scrubSpan = 0.8;

  double loopStart = 0;
  bool touching = false;
  double manual = 0;
  double _speed = 0;
  bool _dragging = false;
  bool _failed = false;
  bool _skipping = false;
  double _dragFrom = 0;
  double _idleFor = 0;
  double _heldAlpha = 1, _heldThink = 0, _heldScroll = 0;

  void restart(double now) {
    loopStart = now;
    touching = false;
    _dragging = false;
    _failed = false;
  }

  double clock(double now) => math.max(0.0, now - loopStart) % _M.loop;

  /// The loop's frame at loop time [t] (the film), or the finished answer when it does not play.
  static void film(
    StreamFadeAnswerFrame f,
    StreamFadeAnswerThread th,
    double t,
    double viewH, {
    required bool playing,
  }) {
    f.over = 0;
    if (playing) {
      f.stream = _M.stream(t, th.end);
      f.scroll = th.loopScroll(t, playing: true, viewH: viewH);
      f.answerAlpha = _M.answerAlpha(t);
      final (alpha, band) = _M.thinking(t);
      f.thinkAlpha = alpha;
      f.thinkBand = band;
    } else {
      f.stream = th.end;
      f.scroll = th.scroll(th.end, viewH);
      f.answerAlpha = 1;
      f.thinkAlpha = 0;
      f.thinkBand = 0;
    }
  }

  /// Everything the screen draws at [now].
  void frame(
    StreamFadeAnswerFrame f,
    double now,
    StreamFadeAnswerThread th,
    double viewH, {
    required bool playing,
  }) {
    if (touching) {
      final s = manual;
      f.stream = s;
      f.scroll = th.scroll(s, viewH) + _heldScroll;
      f.answerAlpha = _heldAlpha;
      f.over = s < 0 ? s : (s > th.end ? s - th.end : 0);
      f.thinkAlpha = _heldThink;
      f.thinkBand = 0.5;
    } else {
      film(f, th, clock(now), viewH, playing: playing);
    }
  }

  /// Moves the hand's stream time on by [dt] (s, at most 0.05).
  void step(double dt, StreamFadeAnswerThread th, double now) {
    if (!touching) return;
    final ease = math.min(1.0, dt * 10);
    _heldAlpha += (1 - _heldAlpha) * ease;
    _heldThink *= 1 - ease;
    _heldScroll *= 1 - ease;
    if (_dragging) return;
    _idleFor += dt;
    var s = manual, v = _speed;
    if (_idleFor > _idle) {
      // Back to rest, which is the first frame of the loop.
      s += (th.end - s) * math.min(1.0, dt * 7);
      v = 0;
      if ((th.end - s).abs() < 0.01) {
        manual = th.end;
        _speed = 0;
        _skipping = false;
        loopStart = now;
        touching = false;
        return;
      }
    } else if (_skipping) {
      s += (th.end - s) * math.min(1.0, dt * 9);
      if (th.end - s < 0.01) {
        s = th.end;
        _skipping = false;
      }
    } else {
      s += v * dt;
      v *= math.exp(-dt * 4.5);
      if (s < 0) {
        s += (0 - s) * math.min(1.0, dt * 12);
        v = 0;
      } else if (s > th.end) {
        s += (th.end - s) * math.min(1.0, dt * 12);
        v = 0;
      }
    }
    manual = s;
    _speed = v;
  }

  void _takeOver(
    double now,
    StreamFadeAnswerThread th,
    double viewH, {
    required bool playing,
  }) {
    if (!touching) {
      final t = clock(now);
      final s = playing ? _M.stream(t, th.end) : th.end;
      final shown = th.loopScroll(t, playing: playing, viewH: viewH);
      final start = math.max(0.0, math.min(th.end, s));
      _heldAlpha = playing ? _M.answerAlpha(t) : 1;
      _heldThink = playing ? _M.thinking(t).$1 : 0;
      _heldScroll = shown - th.scroll(start, viewH);
      manual = start;
      _speed = 0;
      touching = true;
    }
    _idleFor = 0;
  }

  /// A drag sample (translation from touch-down). The scrub starts after 8 pt sideways and gives way to a 14 pt
  /// vertical move. Returns true when the scrub crosses the start of a block (a selection tick).
  bool drag(
    double dx,
    double dy,
    double now,
    StreamFadeAnswerThread th,
    double w,
    double viewH, {
    required bool playing,
  }) {
    if (_failed) return false;
    if (!_dragging) {
      if (dy.abs() >= 14) {
        _failed = true;
        return false;
      }
      if (dx.abs() < 8) return false;
      _takeOver(now, th, viewH, playing: playing);
      _dragging = true;
      _skipping = false;
      _dragFrom = math.max(0.0, math.min(th.end, manual));
    }
    final before = th.blockIndex(manual);
    final raw = _dragFrom + (dx / (w * _scrubSpan)) * th.end;
    manual = raw < 0
        ? _M.rubber(raw)
        : (raw > th.end ? th.end + _M.rubber(raw - th.end) : raw);
    _idleFor = 0;
    return th.blockIndex(manual) != before;
  }

  /// The finger lifts. Returns true for a tap, which runs the stream to its end.
  bool release(
    double dx,
    double dy,
    double vx,
    double now,
    StreamFadeAnswerThread th,
    double w,
    double viewH, {
    required bool playing,
  }) {
    try {
      if (_dragging) {
        _dragging = false;
        _idleFor = 0;
        _speed = manual < 0 || manual > th.end
            ? 0
            : (vx / (w * _scrubSpan)) * th.end;
        return false;
      }
      if (_failed || math.sqrt(dx * dx + dy * dy) > 10) return false;
      _takeOver(now, th, viewH, playing: playing);
      _speed = 0;
      _skipping = true;
      return true;
    } finally {
      _failed = false;
    }
  }
}
