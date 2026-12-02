import 'dart:math' as math;

/// The skeleton's timing, the pull and the 10 s film, as pure functions of two clocks: `sinceHide`,
/// the seconds since the content last turned into its skeleton, and `sinceShow`, the seconds since
/// the new content started to resolve (negative while loading). k = 0 is a bar, k = 1 the content.
abstract final class ScrMotion {
  static const double loop = 10;

  static const stagger = .06;
  static const resolveS = .62;
  static const hideStagger = .02;
  static const hideS = .3;
  static const maxOrder = 11.0;
  static const resolveTotal = maxOrder * stagger + resolveS;
  static const hideTotal = maxOrder * hideStagger + hideS;
  static const settled = resolveTotal + .3;

  static const morphTo = .62;
  static const textFrom = .3;
  static const textTo = .85;
  static const dissolveFrom = .5;
  static const bloom = .22;
  static const wipeFrom = .05;
  static const wipeTo = .92;
  static const wipeSoft = .35;

  static const shimmerS = 1.15;
  static const band = 150.0;
  static const slant = .32;

  static const threshold = 62.0;
  static const hold = 46.0;
  static const pullGain = .55;
  static const pullSoft = 480.0;
  static const loadS = 1.6;
  static const spinS = .9;
  static const ticks = 8;
  static const spinFade = .3;
  static const returnLoadS = .9;
  static const idleS = 2.0;

  static const offsetResponse = .42;
  static const offsetDamping = .8;
  static final double _omega = 2 * math.pi / offsetResponse;
  static final double _omegaD =
      _omega * math.sqrt(1 - offsetDamping * offsetDamping);
  static final double _decay = offsetDamping * _omega;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double smooth(double x) {
    final c = clamp01(x);
    return c * c * (3 - 2 * c);
  }

  static double easeOutCubic(double x) =>
      1 - math.pow(1 - clamp01(x), 3).toDouble();
  static double easeInOutCubic(double x) {
    final c = clamp01(x);
    return c < .5 ? 4 * c * c * c : 1 - math.pow(-2 * c + 2, 3) / 2;
  }

  static double easeInOutQuad(double x) {
    final c = clamp01(x);
    return c < .5 ? 2 * c * c : 1 - math.pow(-2 * c + 2, 2) / 2;
  }

  static const _settleA = 5.2;
  static const _settleB = 7.5;
  static final double _settleEnd =
      1 -
      math.exp(-_settleA) *
          (math.cos(_settleB) + (_settleA / _settleB) * math.sin(_settleB));

  static double settle(double u) {
    final c = clamp01(u);
    final s =
        1 -
        math.exp(-_settleA * c) *
            (math.cos(_settleB * c) +
                (_settleA / _settleB) * math.sin(_settleB * c));
    return s + (1 - _settleEnd) * c;
  }

  static double kAt(double order, double sinceHide, double sinceShow) {
    if (sinceShow >= 0)
      return seg(sinceShow, order * stagger, order * stagger + resolveS);
    if (sinceHide >= 0)
      return 1 -
          seg(sinceHide, order * hideStagger, order * hideStagger + hideS);
    return 1;
  }

  static double barMorph(double k) => settle(k / morphTo);
  static double contentAlpha(double k) => smooth(seg(k, textFrom, textTo));
  static double barAlpha(double k) => 1 - smooth(seg(k, dissolveFrom, 1));
  static double barBloom(double k) =>
      1 + bloom * smooth(seg(k, dissolveFrom, 1));

  static double shimmerAlpha(double k, double sinceHide) {
    if (sinceHide < 0) return 0;
    return smooth(seg(sinceHide, .12, .42)) * (1 - seg(k, 0, .25));
  }

  static double wipe(double k) => easeInOutCubic(seg(k, wipeFrom, wipeTo));

  static double shimmerX(double sinceHide, double span) {
    if (sinceHide < 0) return -band;
    final lap = sinceHide / shimmerS;
    return -band + (lap - lap.floorToDouble()) * (span + 2 * band);
  }

  static double pullFor(double dy) =>
      dy <= 0 ? 0 : (dy * pullGain) / (1 + dy / pullSoft);

  /// The content's spring `s` seconds after leaving `from` with `velocity`, heading for `to`.
  static double offsetSpring(
    double from,
    double to,
    double s, {
    double velocity = 0,
  }) {
    if (s <= 0) return from;
    final a = from - to;
    final b = (velocity + _decay * a) / _omegaD;
    return to +
        math.exp(-_decay * s) *
            (a * math.cos(_omegaD * s) + b * math.sin(_omegaD * s));
  }

  static double tickArming(int index, double reveal) =>
      .85 * smooth(seg(reveal * ticks, index.toDouble(), index + 1.0));

  static double tickSpinning(int index, double sinceHide) {
    const n = ticks * 1.0;
    final head = (math.max(0.0, sinceHide) / spinS) * n;
    final r = (head - index).remainder(n);
    final behind = (r + n).remainder(n);
    return 1 - .78 * (behind / n);
  }

  // MARK: The film

  static const pullS = .9;
  static const fingerDy = 170.0;
  static const release1 = 1.7;
  static const resolve1 = 3.3;
  static const release2 = 6.4;
  static const resolve2 = 7.75;
  static const swapAfter = hideTotal + .04;
  static final double filmPull = pullFor(fingerDy);

  static double filmRelease(double t) =>
      t >= release2 ? release2 : (t >= release1 ? release1 : -1);
  static double filmResolve(double t) => t >= release2 ? resolve2 : resolve1;
  static int filmTarget(double t) =>
      t >= release2 ? 0 : (t >= release1 ? 1 : 0);

  static double filmSinceHide(double t) {
    final r = filmRelease(t);
    return r < 0 ? -1 : t - r;
  }

  static double filmSinceShow(double t) {
    if (filmRelease(t) < 0) return settled;
    final s = filmResolve(t);
    return t >= s ? math.min(settled, t - s) : -1;
  }

  static int filmData(double t) {
    final r = filmRelease(t);
    if (r < 0) return 0;
    final target = filmTarget(t);
    return t - r >= swapAfter ? target : 1 - target;
  }

  static double filmFinger(double t) {
    final a = t < release1 + .5 ? release1 - pullS : release2 - pullS;
    return fingerDy * easeOutCubic(seg(t, a, a + pullS));
  }

  static double filmGhost(double t) {
    const a1 = release1 - pullS;
    const a2 = release2 - pullS;
    final first =
        smooth(seg(t, a1 - .22, a1)) *
        (1 - smooth(seg(t, release1, release1 + .22)));
    final second =
        smooth(seg(t, a2 - .22, a2)) *
        (1 - smooth(seg(t, release2, release2 + .22)));
    return math.max(first, second);
  }

  static double _cycleOffset(double t, double release, double resolve) {
    if (t < release - pullS) return 0;
    if (t < release)
      return pullFor(fingerDy * easeOutCubic(seg(t, release - pullS, release)));
    if (t < resolve) return offsetSpring(filmPull, hold, t - release);
    return offsetSpring(hold, 0, t - resolve) *
        (1 - smooth(seg(t, resolve + .7, resolve + .95)));
  }

  static double filmOffset(double t) => t < release2 - pullS
      ? _cycleOffset(t, release1, resolve1)
      : _cycleOffset(t, release2, resolve2);

  static double filmReveal(double t) {
    final pulling =
        (t >= release1 - pullS && t < release1) ||
        (t >= release2 - pullS && t < release2);
    return pulling ? clamp01(filmOffset(t) / threshold) : 0;
  }
}

typedef _M = ScrMotion;

/// One drawn moment of the screen.
class ScrFrame {
  double sinceHide = -1;
  double sinceShow = ScrMotion.settled;
  double offset = 0;
  double reveal = 0;
  double ghost = 0;
  double fingerDy = 0;
  int data = 0;

  /// The film at loop time [t]: a pure function, used by `previewTime` and the autoplay.
  void film(double t) {
    sinceHide = _M.filmSinceHide(t);
    sinceShow = _M.filmSinceShow(t);
    offset = _M.filmOffset(t);
    reveal = _M.filmReveal(t);
    ghost = _M.filmGhost(t);
    fingerDy = _M.filmFinger(t);
    data = _M.filmData(t);
  }
}

class _Spring {
  double from = 0, to = 0, at = 0;
  void set(double f, double t, double a) {
    from = f;
    to = t;
    at = a;
  }

  double value(double now) => _M.offsetSpring(from, to, now - at);
}

class _Tween {
  double from = 0, to = 0, at = 0, duration = 0;
  void set(double f, double t, double a, double d) {
    from = f;
    to = t;
    at = a;
    duration = d;
  }

  double value(double now) => duration <= 0
      ? to
      : from + (to - from) * _M.easeInOutQuad((now - at) / duration);
}

enum _Mode { auto, manual, returning }

/// The screen's state, advanced from the block's clock (Swift's `SkeletonContentResolveClock`).
class ScrClock {
  bool film = true;
  bool holding = false;
  double lastTouch = -100;
  _Mode _mode = _Mode.auto;
  double _loopStart = -1;
  double tau = 0;
  double _hideAt = -1;
  double _showAt = -1;
  int _target = 0;
  bool _landed = true;
  double _sinceHide = -1;
  double _sinceShow = _M.settled;
  int _data = 0;
  double _fingerDy = 0;
  final _offset = _Spring();
  final _reveal = _Tween();
  final _ghost = _Tween();

  /// Light impacts owed (one each time new content lands).
  int landings = 0;

  bool get auto => _mode == _Mode.auto;

  void frame(double now, ScrFrame out) {
    if (_mode == _Mode.auto && !film) _mode = _Mode.manual;
    if (_mode == _Mode.auto) {
      if (_loopStart < 0) _loopStart = now;
      final t = math.max(0.0, now - _loopStart) % _M.loop;
      tau = t;
      _sinceHide = _M.filmSinceHide(t);
      _sinceShow = _M.filmSinceShow(t);
      final o = _M.filmOffset(t);
      _offset.set(o, o, now);
      _reveal.set(0, _M.filmReveal(t), 0, 0);
      _ghost.set(0, _M.filmGhost(t), 0, 0);
      _fingerDy = _M.filmFinger(t);
      _data = _M.filmData(t);
    } else {
      _advanceManual(now);
    }
    out
      ..sinceHide = _sinceHide
      ..sinceShow = _sinceShow
      ..offset = _offset.value(now)
      ..reveal = _reveal.value(now)
      ..ghost = _ghost.value(now)
      ..fingerDy = _fingerDy
      ..data = _data;
  }

  void _advanceManual(double now) {
    final ss = now >= _showAt ? math.min(_M.settled, now - _showAt) : -1.0;
    if (ss < 0 && _hideAt >= 0) _sinceHide = now - _hideAt;
    _sinceShow = ss;
    if (_hideAt >= 0 && now - _hideAt >= _M.swapAfter) _data = _target;
    if (ss >= 0 && !_landed) {
      _landed = true;
      _springOffset(0, now);
      landings++;
    }
    if (!film || holding) return;
    final idle = ss >= _M.settled;
    if (_mode == _Mode.manual && idle && now - lastTouch > _M.idleS) {
      _mode = _Mode.returning;
      _springOffset(0, now);
      _reveal.set(_reveal.value(now), 0, now, .16);
      if (_target != 0) _begin(now, 0, _M.returnLoadS);
    } else if (_mode == _Mode.returning && idle && _target == 0 && _data == 0) {
      _loopStart = now;
      tau = 0;
      _mode = _Mode.auto;
    }
  }

  void _springOffset(double to, double now) =>
      _offset.set(_offset.value(now), to, now);

  void _begin(double now, int next, double load) {
    _hideAt = now;
    _showAt = now + load;
    _target = next;
    _landed = false;
    _sinceHide = 0;
    _sinceShow = -1;
  }

  /// A finger anywhere: the film stops, and whatever it was loading goes on loading.
  void take(double now) {
    lastTouch = now;
    if (_mode == _Mode.manual) return;
    if (_mode == _Mode.auto) {
      final t = tau;
      final r = _M.filmRelease(t);
      if (r < 0) {
        _hideAt = -1;
        _showAt = -1;
        _target = 0;
        _landed = true;
        _springOffset(0, now);
      } else {
        final s = _M.filmResolve(t);
        _hideAt = now - (t - r);
        _showAt = now + (s - t);
        _target = _M.filmTarget(t);
        _landed = t >= s;
        _springOffset(t < s ? _M.hold : 0, now);
      }
      _reveal.set(_reveal.value(now), 0, now, .16);
      _ghost.set(_ghost.value(now), 0, now, .16);
    }
    _mode = _Mode.manual;
  }

  void startPull() => holding = true;

  /// Returns true on the frame the pull arms the refresh.
  bool pull(double dy, double now) {
    lastTouch = now;
    if (_sinceShow < _M.resolveTotal) return false;
    final wasArmed = _reveal.value(now) >= 1;
    final o = _M.pullFor(dy);
    _offset.set(o, o, now);
    final r = _M.clamp01(o / _M.threshold);
    _reveal.set(0, r, 0, 0);
    return r >= 1 && !wasArmed;
  }

  void endPull(double now) {
    if (!holding) return;
    holding = false;
    lastTouch = now;
    if (_sinceShow < _M.resolveTotal) return;
    if (_offset.value(now) >= _M.threshold) {
      _begin(now, 1 - _target, _M.loadS);
      _springOffset(_M.hold, now);
    } else {
      _springOffset(0, now);
      _reveal.set(_reveal.value(now), 0, now, .18);
    }
  }

  /// The accessibility action.
  void refresh(double now) {
    take(now);
    if (_sinceShow < _M.resolveTotal) return;
    _begin(now, 1 - _target, _M.loadS);
    _springOffset(_M.hold, now);
  }
}
