import 'dart:math' as math;
import 'dart:ui';

import 'motion.dart';
import 'notes.dart';

typedef _M = BentoMetrics;

/// The page's frame between its tile (p = 0) and the screen (p = 1), shrunk by a drag down.
class BentoFrame {
  const BentoFrame(this.rect, this.radius, this.scale);
  final Rect rect;
  final double radius, scale;
}

class BentoPush {
  const BentoPush(this.x, this.y, this.delay);
  final double x, y, delay;
}

enum _PageTouch { none, scroll, dismiss }

/// The grid's and the page's state, stepped once a frame like the RN frame callback (Swift's
/// `BentoExpandGridEngine`, line by line). Haptics are queued in [haptics] for the widget.
class BentoEngine {
  List<BentoNote> notes = const [];
  double width = 0, height = 0, top = 0, bottom = 0;
  List<Rect> rects = const [];
  List<List<BentoPush>> plan = const [];
  final open = BentoDriven(0);
  int? active;
  bool closing = false;
  final dragX = BentoDriven(0), dragY = BentoDriven(0);
  bool dragging = false;
  double scrollY = 0, _scrollSpeed = 0, _maxScroll = 0;
  final _autoScroll = BentoDriven(0);
  final pressed = <int, BentoDriven>{};
  double elapsed = 0;
  double clock = 0;
  bool _looping = false;
  double _hold = 0;
  bool? _auto;
  bool reduced = false;
  _PageTouch _pageTouch = _PageTouch.none;
  bool _dismissFailed = false;
  double _lastTranslation = 0;

  /// Light impacts asked for since the widget last looked.
  int haptics = 0;

  void configure(List<BentoNote> notes, bool autoPlay, bool reducedMotion) {
    if (this.notes.isEmpty) this.notes = notes;
    reduced = reducedMotion;
    final next = autoPlay && !reducedMotion;
    if (_auto != next) {
      _auto = next;
      _looping = next;
      clock = 0;
      _hold = 0;
    }
  }

  void layout(double width, double height, double top, double bottom) {
    if (width == this.width &&
        height == this.height &&
        top == this.top &&
        bottom == this.bottom) {
      return;
    }
    this.width = width;
    this.height = height;
    this.top = top;
    this.bottom = bottom;
    final gridTop = top + _M.titleBlock;
    final gridBottom = height - bottom - _M.margin;
    const columns = BentoNote.columns * 1.0, rows = BentoNote.gridRows * 1.0;
    final colW = (width - _M.margin * 2 - _M.gap * (columns - 1)) / columns;
    final rowH = (gridBottom - gridTop - _M.gap * (rows - 1)) / rows;
    rects = [
      for (final n in notes)
        Rect.fromLTWH(
          _M.margin + n.col * (colW + _M.gap),
          gridTop + n.row * (rowH + _M.gap),
          n.cols * colW + (n.cols - 1) * _M.gap,
          n.rows * rowH + (n.rows - 1) * _M.gap,
        ),
    ];
    plan = [
      for (final from in rects)
        () {
          final away = [
            for (final to in rects)
              () {
                final dx = to.center.dx - from.center.dx;
                final dy = to.center.dy - from.center.dy;
                final h = math.sqrt(dx * dx + dy * dy);
                final d = h == 0 ? 1.0 : h;
                return (dx / d, dy / d, d);
              }(),
          ];
          final order = List.generate(away.length, (i) => i)
            ..sort((a, b) => away[a].$3.compareTo(away[b].$3));
          final delay = List.filled(rects.length, 0.0);
          for (var rank = 0; rank < order.length; rank++) {
            delay[order[rank]] = math.max(0, rank - 1) * _M.stagger;
          }
          return [
            for (var i = 0; i < away.length; i++)
              BentoPush(away[i].$1, away[i].$2, delay[i]),
          ];
        }(),
    ];
  }

  double get headerHeight => (height * _M.headerShare).roundToDouble();

  // MARK: frame

  void step(double raw) {
    final dt = math.min(raw, .064);
    if (dt <= 0 || width == 0) return;
    elapsed += dt;
    _loop(dt);

    if (open.step(dt) && closing && open.value == 0) _finishClose();
    dragX.step(dt);
    dragY.step(dt);
    for (final value in pressed.values) {
      value.step(dt);
    }
    if (_autoScroll.isMoving) {
      _autoScroll.step(dt);
      if (_hold <= 0 && active != null) {
        scrollY = math.min(math.max(_autoScroll.value, 0), _maxScroll);
        _scrollSpeed = 0;
      }
    }
    if (_pageTouch != _PageTouch.scroll && _scrollSpeed != 0) {
      scrollY += _scrollSpeed * dt;
      _scrollSpeed *= math.pow(_M.deceleration, dt * 1000);
      if (scrollY <= 0 || scrollY >= _maxScroll) {
        scrollY = math.min(math.max(scrollY, 0), _maxScroll);
        _scrollSpeed = 0;
      }
      if (_scrollSpeed.abs() < 4) _scrollSpeed = 0;
    }
  }

  /// Whether anything will change on the next step.
  bool get moving =>
      _looping ||
      _hold > 0 ||
      open.isMoving ||
      dragX.isMoving ||
      dragY.isMoving ||
      _autoScroll.isMoving ||
      _scrollSpeed != 0 ||
      _pageTouch != _PageTouch.none ||
      pressed.values.any((v) => v.isMoving);

  void _loop(double dt) {
    if (_hold > 0) {
      if (!dragging) _hold -= dt;
      if (_hold <= 0) {
        clock = 0;
        if (_looping) _closeNote(false, 0);
      }
      return;
    }
    if (!_looping) return;
    final before = clock;
    final t = (before + dt) % _M.loop;
    clock = t;
    bool passed(double at) =>
        (before < at && t >= at) || (t < before && (at > before || at <= t));
    double curve(double x) => _M.easeInOut.transform(bentoClamp(x));
    if (passed(_M.openA)) openNote(_M.noteA, false);
    if (passed(_M.openB)) openNote(_M.noteB, false);
    if (passed(_M.scrollA) || passed(_M.scrollB)) {
      _autoScroll.timing(_M.scrollDepth, _M.scrollTime, curve);
    }
    if (passed(_M.backA) || passed(_M.backB)) {
      _autoScroll.timing(0, _M.backTime, curve);
    }
    if (passed(_M.dragA) && active != null) {
      dragY.timing(_M.dragPull, .46, curve);
      dragX.timing(-14, .46, curve);
    }
    if (passed(_M.closeA)) _closeNote(false, 1.2);
    if (passed(_M.closeB)) _closeNote(false, 0);
  }

  // MARK: page

  void openNote(int index, bool user) {
    if (active != null || index < 0 || index >= notes.length) return;
    active = index;
    closing = false;
    open.set(0);
    dragX.set(0);
    dragY.set(0);
    scrollY = 0;
    _scrollSpeed = 0;
    _autoScroll.set(0);
    if (user) {
      _hold = _M.pageHold;
      haptics++;
    }
    if (reduced) {
      open.timing(1, _M.fadeTime);
    } else {
      open.spring(1, _M.openDuration, _M.openDamping);
    }
  }

  void _closeNote(bool user, double velocity) {
    if (active == null || closing) return;
    closing = true;
    if (reduced) {
      open.timing(0, _M.fadeTime);
    } else {
      open.spring(0, _M.closeDuration, _M.closeDamping, -velocity);
    }
    if (user) haptics++;
  }

  void _finishClose() {
    active = null;
    closing = false;
    dragX.set(0);
    dragY.set(0);
  }

  void _touched() => _hold = active != null ? _M.pageHold : _M.userHold;

  void close() {
    _touched();
    _closeNote(true, 0);
  }

  void tapTile(int index) {
    _touched();
    openNote(index, true);
  }

  void press(int index, bool down) {
    final value = pressed[index] ??= BentoDriven(1);
    value.timing(
      down ? _M.pressScale : 1,
      down ? _M.pressTime : _M.pressTime * 1.6,
    );
  }

  double pressScale(int index) => pressed[index]?.value ?? 1;

  void sheetMeasured(double sheetHeight) {
    _maxScroll = math.max(0, headerHeight - _M.overlap + sheetHeight - height);
    scrollY = math.min(scrollY, _maxScroll);
  }

  void pageDragChanged(double tx, double ty) {
    if (active == null || closing) return;
    if (_pageTouch == _PageTouch.none) {
      _pageTouch = _PageTouch.scroll;
      _dismissFailed = false;
      _lastTranslation = 0;
      _scrollSpeed = 0;
      _touched();
    }
    if (tx.abs() > _M.dismissFailX && _pageTouch == _PageTouch.scroll) {
      _dismissFailed = true;
    }
    if (_pageTouch == _PageTouch.scroll) {
      if (!_dismissFailed && ty >= _M.dismissSlop && scrollY <= 2) {
        _pageTouch = _PageTouch.dismiss;
        dragging = true;
        _touched();
      } else {
        scrollY = math.min(
          math.max(scrollY - (ty - _lastTranslation), 0),
          _maxScroll,
        );
        _lastTranslation = ty;
        return;
      }
    }
    if (reduced) return;
    dragX.set(tx);
    dragY.set(math.max(0, ty));
  }

  void pageDragEnded(double ty, double vx, double vy) {
    try {
      if (active == null || closing) return;
      if (_pageTouch == _PageTouch.scroll) {
        _scrollSpeed = -vy;
        return;
      }
      if (_pageTouch != _PageTouch.dismiss) return;
      if (ty > _M.dismissDistance || vy > _M.dismissSpeed) {
        _closeNote(true, math.max(0, vy) / (height * .6));
      } else {
        dragX.spring(0, _M.dragBackDuration, _M.dragBackDamping, vx);
        dragY.spring(0, _M.dragBackDuration, _M.dragBackDamping, vy);
      }
    } finally {
      _pageTouch = _PageTouch.none;
      dragging = false;
    }
  }

  void pageDragCancelled() {
    if (_pageTouch == _PageTouch.none) return;
    if (_pageTouch == _PageTouch.dismiss && active != null && !closing) {
      dragX.spring(0, _M.dragBackDuration, _M.dragBackDamping);
      dragY.spring(0, _M.dragBackDuration, _M.dragBackDamping);
    }
    _pageTouch = _PageTouch.none;
    dragging = false;
  }

  // MARK: geometry

  double pull() => bentoClamp(dragY.value / (height * _M.dismissSpan));
  double peek() => bentoClamp(dragY.value / (height * _M.peekSpan));

  BentoFrame frame(int index) {
    final full = Rect.fromLTWH(0, 0, width, height);
    final tile = reduced ? full : rects[index];
    final p = math.min(1.0, open.value);
    final s = 1 - _M.dismissShrink * pull();
    final fw = width * s, fh = height * s;
    final fx = (width - fw) / 2 + dragX.value * _M.followX;
    final fy = math.max(0, dragY.value) * _M.followY;
    final fr = _M.dismissRadius * bentoClamp(pull() * 4);
    return BentoFrame(
      Rect.fromLTWH(
        bentoMix(tile.left, fx, p),
        bentoMix(tile.top, fy, p),
        math.max(1, bentoMix(tile.width, fw, p)),
        math.max(1, bentoMix(tile.height, fh, p)),
      ),
      math.max(0, bentoMix(_M.tileRadius, fr, p)),
      s,
    );
  }

  double grow(int index) => math.min(_M.faceGrow, width / rects[index].width);

  /// A tile's push while another is open: opacity, offset and scale.
  (double, double, double, double) tileState(int index) {
    final k = active;
    if (k == null) return (1, 0, 0, 1);
    if (k == index) return (0, 0, 0, 1);
    final move = plan[k][index];
    final p = bentoClamp(open.value) * (1 - _M.peek * peek());
    final maxDelay = _M.stagger * (plan.length - 2);
    final q = bentoSmooth(move.delay, move.delay + 1 - maxDelay, p);
    final push = reduced ? 0.0 : _M.push * q;
    return (
      1 - q,
      move.x * push,
      move.y * push,
      reduced ? 1 : 1 - _M.shrink * q,
    );
  }

  double get titleAlpha =>
      active == null ? 1 : 1 - bentoClamp(open.value) * (1 - _M.peek * peek());
}
