import 'dart:math' as math;

/// Timing, copy, colours and the frame the Inline Pill Reveal draws (Swift's InlinePillRevealModel).
/// Every value is a function of the loop time (autoplay) or of the reveal amount q (touch).
abstract final class InlinePillRevealMotion {
  static const double loop = 8;

  // Copy
  static const line1 = ['Slow', 'mornings,'];
  static const line2 = ['made', 'yours'];
  static const brand = 'slowfield';
  static const skip = 'Skip';
  static const cta = 'Find your stay';

  // Colours
  static const page = 0xB9715A;
  static const cream = 0xFBF3EA;
  static const ink = 0x3A2420;

  // Type and layout (pt)
  static const fontSize = 44.0;
  static const tracking = -.4;
  static const baselineDrop = 15.0; // baseline = cy + 15, so the caps sit on cy
  static const caretW = 2.5;
  static const caretH = 44.0;
  static const pillH = 76.0;
  static const pillMargin = 14.0; // the inline pill's widest: W − 2 · 14
  static const wordGap = 12.0; // words ride the pill's edges at this gap
  static const caretPart = 3.0; // the words part this much around the caret
  static const dragSpan = .75; // a drag of 0.75 W covers the whole reveal

  /// Swift asks for "Outfit-Regular", but several blocks register files under that PostScript name and
  /// the recording shows the Light cut: the video wins (Outfit-Regular.ttf stays bundled, unused).
  static const regular = 'InlinePillRevealOutfitLight';
  static const medium = 'InlinePillRevealOutfitMedium';

  // Curves
  static double seg(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeIn(double x) => x * x * x;
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double lerp(double a, double b, double t) => a + (b - a) * t;

  /// The autoplay timeline (seconds in 0..<loop). Frame 0 and frame `loop` are both the text line at rest.
  static void timeline(double t, InlinePillRevealFrame f) {
    f.clear(t);
    f.part = easeOut(seg(t, .70, .90)) * (1 - easeInOut(seg(t, 7.30, 7.55)));
    // Caret: on, one blink, on, then it becomes the pill; it shows again for a beat as the pill closes.
    final blinkA = seg(t, .70, .78) - seg(t, .98, 1.06);
    final blinkB = seg(t, 1.14, 1.22) * (1 - seg(t, 1.40, 1.47));
    final closing = seg(t, 7.36, 7.40) * (1 - seg(t, 7.46, 7.56));
    f.caret = math.max(blinkA, math.max(blinkB, closing));
    f.open =
        easeInOut(seg(t, 1.40, 2.60)) * (1 - easeInOut(seg(t, 6.40, 7.40)));
    f.full =
        easeInOut(seg(t, 2.60, 3.30)) * (1 - easeInOut(seg(t, 5.70, 6.40)));
    for (var i = 0; i < 2; i++) {
      f.wordIn[i] = easeOut(seg(t, 3.25 + .10 * i, 3.70 + .10 * i));
      f.wordOut[i] = easeIn(seg(t, 5.46 - .06 * i, 5.76 - .06 * i));
    }
    f.ctaIn = easeOut(seg(t, 3.45, 3.90));
    f.ctaOut = easeIn(seg(t, 5.40, 5.70));
    f.dots = f.full;
  }

  /// The same screen driven by the reveal amount q (0 = text line, 1 = full scene) under the finger.
  static void reveal(double q, double t, InlinePillRevealFrame f) {
    f.clear(t);
    f.open = easeInOut(seg(q, 0, .6));
    f.full = easeInOut(seg(q, .6, 1));
    for (var i = 0; i < 2; i++) {
      f.wordIn[i] = easeOut(seg(q, .84 + .05 * i, .95 + .05 * i));
    }
    f.ctaIn = easeOut(seg(q, .9, 1));
    f.dots = f.full;
  }

  /// The reveal amount that shows the same pill as [f] (open and full never move at the same time).
  static double qOf(InlinePillRevealFrame f) => f.full > 0
      ? .6 + .4 * inverseEaseInOut(f.full)
      : .6 * inverseEaseInOut(f.open);

  static double _cbrt(double x) =>
      x < 0 ? -math.pow(-x, 1 / 3).toDouble() : math.pow(x, 1 / 3).toDouble();

  static double inverseEaseInOut(double y) {
    if (y <= 0) return 0;
    if (y >= 1) return 1;
    return y < .5 ? _cbrt(y / 4) : 1 - _cbrt(2 * (1 - y)) / 2;
  }
}

class InlinePillRevealFrame {
  double t = 0; // loop time, for the scene's idle life (birds, mist, sun glow)
  double part = 0; // the words part around the caret
  double caret = 0; // caret opacity
  double open = 0; // inline pill: 0 closed … 1 nearly full width
  double full = 0; // the pill growing to full bleed
  final wordIn = [0.0, 0.0];
  final wordOut = [0.0, 0.0];
  double ctaIn = 0, ctaOut = 0;
  double dots = 0; // active page dot, 0 → 1

  void clear(double time) {
    t = time;
    part = caret = open = full = ctaIn = ctaOut = dots = 0;
    wordIn[0] = wordIn[1] = wordOut[0] = wordOut[1] = 0;
  }
}

typedef _M = InlinePillRevealMotion;

/// Plays the timeline, hands over to the finger, and eases home 2 s after the last touch (Swift's
/// InlinePillRevealDriver). `now` is the block's clock; the loop time is kept apart as `clock`, which
/// adds the raw frame time.
class InlinePillRevealDriver {
  double clock = 0;
  bool manual = false, dragging = false;
  double _q = 0, _q0 = 0;
  (double, double, double, double)? _anim; // from, to, start, duration
  double _lastTouch = -100;
  bool _returning = false;
  // Reduced motion: 1 shows the scene, 0 the text line; a tap crossfades in 0.25 s.
  double _shown = 1, _fadeFrom = 1, _fadeStart = -100;

  void reset() {
    clock = 0;
    manual = dragging = _returning = false;
    _q = 0;
    _anim = null;
    _shown = _fadeFrom = 1;
    _fadeStart = -100;
  }

  bool get animating => _anim != null;
  bool fading(double now) => now - _fadeStart < .25;

  double _animated(double now) {
    final a = _anim;
    if (a == null) return _q;
    final k = _M.seg(now, a.$3, a.$3 + a.$4);
    final v = a.$1 + (a.$2 - a.$1) * _M.easeInOut(k);
    if (k >= 1) {
      _q = a.$2;
      _anim = null;
    }
    return v;
  }

  void _animate(double target, double from, double now) {
    _q = from;
    _anim = (from, target, now, .3 + 1.2 * (target - from).abs());
  }

  /// The frame for this moment, into [f]. Call once per frame after advancing [clock].
  void frame(
    double now,
    InlinePillRevealFrame f, {
    required bool auto,
    required bool reduced,
  }) {
    final t = clock;
    if (reduced) return _M.reveal(1, 0, f);
    if (manual) {
      final v = _animated(now);
      if (auto && !dragging && now - _lastTouch > 2) {
        if (!_returning) {
          _returning = true;
          _animate(0, v, now);
        } else if (_anim == null) {
          manual = _returning = false;
          clock = 0;
          return _M.timeline(0, f);
        }
      }
      return _M.reveal(v, t, f);
    }
    if (auto) return _M.timeline(t, f);
    _M.reveal(0, t, f);
  }

  /// Reduced motion: how much of the scene shows (the text line shows 1 − this).
  double shownAmount(double now) {
    final k = _M.seg(now, _fadeStart, _fadeStart + .25);
    return _fadeFrom + (_shown - _fadeFrom) * k;
  }

  void toggleReduced(double now) {
    _fadeFrom = shownAmount(now);
    _shown = _shown > .5 ? 0 : 1;
    _fadeStart = now;
  }

  /// Whether a touch at this height may start a reveal drag ([shown] is this moment's frame).
  bool accepts(double y, double cy, InlinePillRevealFrame shown) =>
      _M.qOf(shown) > .02 || (y - cy).abs() < 70;

  void begin(double now, InlinePillRevealFrame shown) {
    _q = manual ? _animated(now) : _M.qOf(shown);
    _q0 = _q;
    _anim = null;
    manual = dragging = true;
    _returning = false;
    _lastTouch = now;
  }

  void drag(double dx, double width, double now) {
    final dir = _q0 < .5 ? 1.0 : -1.0;
    _q = (_q0 + dir * dx.abs() / (_M.dragSpan * width)).clamp(0.0, 1.0);
    _lastTouch = now;
  }

  /// Ends the drag or tap; returns true when the reveal commits to the other state.
  bool end(
    double dx,
    double vx, {
    required bool tap,
    required double width,
    required double now,
  }) {
    dragging = false;
    _lastTouch = now;
    final wasOpen = _q0 >= .5;
    double target;
    if (tap) {
      target = wasOpen ? 0 : 1;
    } else {
      final dir = wasOpen ? -1.0 : 1.0;
      final projected =
          _q0 + dir * (dx + .25 * vx).abs() / (_M.dragSpan * width);
      target = projected > .5 ? 1 : 0;
    }
    _animate(target, _q, now);
    return (target > .5) != wasOpen;
  }
}
