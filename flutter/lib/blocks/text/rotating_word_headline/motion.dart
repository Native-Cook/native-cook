import 'dart:math' as math;

/// Rotating Word Headline, the timeline (Swift's `RotatingWordHeadlineMotion`). Every frame comes from one
/// number, the word position `pos` (0 = first word, 1 = second, ...), which only moves during four short
/// transitions. The letters, the width of the word, the underline, the plan card and the ghost tap read it.
abstract final class RotatingWordHeadlineMotion {
  static const loop = 8.0;
  static const words = 4;

  /// When each word change starts (s); each lasts [transition]. The last ends exactly at [loop].
  static const starts = [1.3, 3.3, 5.3, 7.3];
  static const transition = .7;

  /// Delay between neighbouring letters, as a fraction of one transition.
  static const stagger = .07;
  static const maxLetters = 7.0;

  /// How far a letter travels on its wheel (x font size) and how far it turns.
  static const rollRise = .62;
  static const rollDeg = 72.0;
  static const widthLag = .08;
  static const lineLag = .16;
  static const ghostIn = -.42;
  static const ghostPress = -.12;
  static const ghostOut = .34;

  /// Touch: idle before easing back to rest, and the length of that return.
  static const idle = 2.0;
  static const returnLen = .9;

  /// A drag of this many font sizes moves one word.
  static const dragPerWord = 1.15;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double mix(double a, double b, double u) => a + (b - a) * u;
  static int wrapIndex(int i, int n) => ((i % n) + n) % n;

  /// Word position at loop time [t].
  static double posAt(double t) {
    var p = 0.0;
    for (final a in starts) {
      p += seg(t, a, a + transition);
    }
    return p;
  }

  /// Signed distance from word [k] to the position, wrapped into (-words/2, words/2].
  static double wordDistance(double pos, int k) {
    const n = words * 1.0;
    var d = ((pos - k).remainder(n) + n).remainder(n);
    if (d > n / 2) d -= n;
    return d;
  }

  static double letterProgress(double u, int i) {
    const span = 1 - stagger * (maxLetters - 1);
    return easeInOutCubic(clamp01((u - i * stagger) / span));
  }

  /// -1 rolled out above, 0 in place, +1 waiting below.
  static double letterWheel(double pos, int k, int i) {
    final d = wordDistance(pos, k);
    if (d <= -1 || d >= 1) return 1;
    if (d >= 0) return -letterProgress(d, i);
    return 1 - letterProgress(d + 1, i);
  }

  static double morphAmount(double pos, double lag) {
    final u = pos - pos.floorToDouble();
    return easeInOutCubic(clamp01((u - lag) / (1 - lag)));
  }

  /// Ghost finger over the word: (opacity, scale).
  static (double, double) ghostAt(double t) {
    var o = 0.0, s = 1.0;
    for (final a in starts) {
      final show =
          easeOutCubic(seg(t, a + ghostIn, a + ghostIn + .2)) *
          (1 - easeInOutCubic(seg(t, a + ghostOut - .2, a + ghostOut)));
      if (show > o) {
        o = show;
        final press = seg(t, a + ghostPress, a) * (1 - seg(t, a, a + .18));
        s = 1 - .18 * easeInOutCubic(press);
      }
    }
    return (o, s);
  }
}

typedef _M = RotatingWordHeadlineMotion;

/// Drives the word position as a pure function of the block's clock (Swift's
/// `RotatingWordHeadlineDriver`). It is written only at touch events, never per frame.
class RotatingWordHeadlineDriver {
  RotatingWordHeadlineDriver({this.autoPlay = true});

  /// Spring of a tap and a release (damping 20, stiffness 190, mass 1).
  static const _damping = 20.0;
  static const _stiffness = 190.0;

  bool autoPlay;
  bool reducedMotion = false;

  /// Start of the autoplay clock (t = 0).
  double autoStart = 0;

  /// Last touch event; null while the loop has never been touched.
  double? lastTouch;
  bool dragging = false;
  double dragPos = 0, _dragFrom = 0;
  double _settleFrom = 0, _settleTo = 0, _settleV = 0, _settleAt = -1e9;
  int _lastWord = 0;

  /// The frame's values, set by [frame].
  double pos = 0, ghostOpacity = 0, ghostScale = 1;

  bool get _auto => autoPlay && !reducedMotion;

  /// Whether anything can still move without a new touch.
  bool isMoving(double now) {
    if (_auto) return true;
    if (dragging) return false;
    return now - _settleAt < 2;
  }

  void frame(double now) {
    final last = lastTouch;
    ghostOpacity = 0;
    ghostScale = 1;
    if (last == null) {
      if (!_auto) {
        pos = 0;
        return;
      }
      return autoFrame(now - autoStart);
    }
    if (dragging) {
      pos = dragPos;
      return;
    }
    final since = now - last;
    if (!_auto || since <= _M.idle) {
      pos = _settled(now);
      return;
    }
    // 2 s after the last touch: ease back to the nearest whole cycle (the first word), then the loop restarts.
    final from = _settled(last + _M.idle);
    final to = (from / _M.words).roundToDouble() * _M.words;
    final u = (since - _M.idle) / _M.returnLen;
    if (u < 1) {
      pos = _M.mix(from, to, _M.easeInOutCubic(u));
      return;
    }
    autoFrame(since - _M.idle - _M.returnLen);
  }

  void autoFrame(double elapsed) {
    final t = elapsed.remainder(_M.loop);
    final (o, s) = _M.ghostAt(t);
    pos = _M.posAt(t);
    ghostOpacity = o;
    ghostScale = s;
  }

  /// Position of the settle (spring, or a short tween under Reduce Motion) at [now].
  double _settled(double now) {
    final t = math.max(0.0, now - _settleAt);
    final x0 = _settleFrom - _settleTo;
    if (reducedMotion)
      return _settleTo + x0 * (1 - _M.easeInOutCubic(math.min(1, t / .28)));
    // Underdamped spring, solved in closed form.
    final w0 = math.sqrt(_stiffness);
    final zeta = _damping / (2 * w0);
    final wd = w0 * math.sqrt(1 - zeta * zeta);
    final e = math.exp(-zeta * w0 * t);
    return _settleTo +
        e *
            (x0 * math.cos(wd * t) +
                (_settleV + zeta * w0 * x0) / wd * math.sin(wd * t));
  }

  double _takeOver(double now) {
    frame(now);
    final p = pos;
    lastTouch = now;
    _lastWord = p.round();
    return p;
  }

  /// Returns true when the word changed (a haptic).
  bool tap(double now) {
    final p = _takeOver(now);
    _settleFrom = p;
    _settleTo = p.roundToDouble() + 1;
    _settleV = 0;
    _settleAt = now;
    _lastWord = _settleTo.toInt();
    return true;
  }

  void dragBegan(double now) {
    _dragFrom = _takeOver(now);
    dragPos = _dragFrom;
    dragging = true;
  }

  /// Returns true when the nearest word changed (a haptic).
  bool dragChanged(double now, double translationY, double fontSize) {
    lastTouch = now;
    dragPos = _dragFrom - translationY / (fontSize * _M.dragPerWord);
    final w = dragPos.round();
    if (w == _lastWord) return false;
    _lastWord = w;
    return true;
  }

  /// Returns true when the landing word differs from the last one (a haptic).
  bool dragEnded(double now, double velocityY, double fontSize) {
    final v = -velocityY / (fontSize * _M.dragPerWord);
    _settleFrom = dragPos;
    _settleTo = (dragPos + v * .12).roundToDouble();
    _settleV = reducedMotion ? 0 : v;
    _settleAt = now;
    lastTouch = now;
    dragging = false;
    if (_settleTo.toInt() == _lastWord) return false;
    _lastWord = _settleTo.toInt();
    return true;
  }
}
