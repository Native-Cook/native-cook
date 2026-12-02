import 'dart:math' as math;

/// All the motion of the Dual Range Histogram as pure functions of loop time (Swift's
/// `DualRangeHistogramMotion`). Positions are `u`, 0 ... 1 across the price axis.
abstract final class DualRangeHistogramMotion {
  static const loop = 8.0;
  static const idle = 2.0, returnS = .7;

  static const thumb = 30.0, trackH = 4.0, trackArea = 44.0;
  static const tagW = 72.0, tagH = 30.0, tagGap = 6.0;
  static const grabR = 38.0, tapSlop = 8.0;

  static const barGap = 2.0,
      barRadius = 2.5,
      sink = .58,
      liftPt = 7.0,
      liftSigma = 20.0;
  static const squashX = 1.18, squashY = .86, contactShare = .3, flingS = .12;
  static const morphS = .42, countS = .22, tickPrice = 250.0, tickMinS = .07;

  /// (stiffness, damping coefficient), mass 1.
  static const releaseSpring = (223.8, 20.35), pressSpring = (520.0, 30.0);

  static const _filmResponse = .42, _filmRatio = .62;

  static double clamp(double v, double a, double b) =>
      math.min(math.max(v, a), b);
  static double seg(double t, double a, double b) =>
      clamp((t - a) / (b - a), 0, 1);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double k) => k * k * (3 - 2 * k);
  static double easeInOutCubic(double k) =>
      k < .5 ? 4 * k * k * k : 1 - math.pow(-2 * k + 2, 3) / 2;

  /// cubic-bezier(0.65, 0, 0.35, 1), the morph and count easing.
  static double easeMorph(double x) => bezier(x, .65, 0, .35, 1);

  static double bezier(double x, double x1, double y1, double x2, double y2) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    double bx(double s) =>
        3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s;
    double by(double s) =>
        3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s;
    var lo = 0.0, hi = 1.0, s = x;
    for (var i = 0; i < 30; i++) {
      s = (lo + hi) / 2;
      if (bx(s) < x) {
        lo = s;
      } else {
        hi = s;
      }
    }
    return by(s);
  }

  /// Up over a -> b, held, down over c -> d.
  static double win(double t, double a, double b, double c, double d) =>
      smooth(seg(t, a, b)) * (1 - smooth(seg(t, c, d)));

  /// A damped spring released at rest from [from], [s] seconds ago.
  static double springAt(double s, double from, double to) {
    if (s <= 0) return from;
    const w = 2 * math.pi / _filmResponse;
    const zw = _filmRatio * w;
    final wd = w * math.sqrt(1 - _filmRatio * _filmRatio);
    final a = from - to;
    return to +
        math.exp(-zw * s) *
            (a * math.cos(wd * s) + (zw * a / wd) * math.sin(wd * s));
  }

  /// How far a finger's overshoot [over] (in u) moves a thumb past its limit.
  static double rubber(double over) => over * .55 / (1 + over / .09);

  static double constrain(double u, double lo, double hi) {
    if (u < lo) return lo - rubber(lo - u);
    if (u > hi) return hi + rubber(u - hi);
    return u;
  }

  /// Two thumbs pressed together push each other apart instead of crossing.
  static double shownLow(double low, double high, double gap) =>
      low - contactShare * math.max(0, low + gap - high);
  static double shownHigh(double low, double high, double gap) =>
      high + contactShare * math.max(0, low + gap - high);

  static double filmLow(double t, Film f) {
    if (t < .85) return f.restLow;
    if (t < 1.75)
      return mix(f.restLow, f.lowOver, easeInOutCubic(seg(t, .85, 1.75)));
    if (t < 5.9) return springAt(t - 1.75, f.lowOver, f.lowHold);
    if (t < 6.7)
      return mix(f.lowHold, f.restLow, easeInOutCubic(seg(t, 5.9, 6.7)));
    return f.restLow;
  }

  static double filmHigh(double t, Film f) {
    final held = f.highLimit - rubber(f.highLimit - f.highFinger);
    if (t < 2.3) return f.restHigh;
    if (t < 3.55) {
      final finger = mix(
        f.restHigh,
        f.highFinger,
        easeInOutCubic(seg(t, 2.3, 3.55)),
      );
      return finger < f.highLimit
          ? f.highLimit - rubber(f.highLimit - finger)
          : finger;
    }
    if (t < 3.7) return held;
    if (t < 4.35) return springAt(t - 3.7, held, f.highLimit);
    if (t < 5.4)
      return mix(f.highLimit, f.highOver, easeInOutCubic(seg(t, 4.35, 5.4)));
    if (t < 6.85) return springAt(t - 5.4, f.highOver, f.restHigh);
    return f.restHigh;
  }

  static double filmPressLow(double t) =>
      win(t, .65, .8, 1.75, 1.9) + win(t, 5.75, 5.9, 6.7, 6.85);
  static double filmPressHigh(double t) =>
      win(t, 2.15, 2.3, 3.7, 3.85) + win(t, 4.2, 4.35, 5.4, 5.55);

  static double filmGhost(double t) =>
      win(t, .45, .65, 1.8, 2.0) +
      win(t, 1.98, 2.15, 3.75, 3.95) +
      win(t, 4.02, 4.2, 5.45, 5.62) +
      win(t, 5.6, 5.75, 6.75, 6.95);

  /// 0: the ghost finger is on the low thumb, 1: on the high one.
  static int filmGhostSide(double t) => t >= 1.99 && t < 5.61 ? 1 : 0;

  /// Odometer position of one digit column: the lowest column turns freely, the others only as the
  /// one below wraps.
  static double digitAt(double value, double place, bool lowest) {
    final v = math.max(0.0, value);
    if (lowest) return (v / place) % 10;
    final below = (v % place) / place;
    return (v / place).floorToDouble() % 10 + smooth(seg(below, .88, 1));
  }

  /// Listings between two positions, counting a bin by the share of it inside the range.
  static double rangeCount(List<double> bins, double low, double high) {
    final n = bins.length.toDouble();
    var sum = 0.0;
    for (var i = 0; i < bins.length; i++) {
      final share = clamp(
        math.min(high * n, i + 1.0) - math.max(low * n, i.toDouble()),
        0,
        1,
      );
      if (share > 0) sum += bins[i] * share;
    }
    return sum;
  }
}

typedef _M = DualRangeHistogramMotion;

class Film {
  Film(this.restLow, this.restHigh, double gap)
    : lowHold = math.max(.02, restLow - .1),
      highOver = math.min(1, restHigh + .02) {
    lowOver = lowHold - .012;
    highLimit = lowHold + gap;
    highFinger = highLimit - .055;
  }
  final double restLow, restHigh, lowHold, highOver;
  late final double lowOver, highLimit, highFinger;
}

/// The listings of Nook, an invented rental search app.
abstract final class DualRangeHistogramData {
  static const priceMin = 1000.0,
      priceMax = 5000.0,
      priceStep = 50.0,
      priceGap = 300.0;
  static const priceDefault = (1800.0, 3600.0);
  static const binCount = 36;

  static const placeTypes = ['Entire home', 'Private room'];
  static const bedrooms = ['Any', '1', '2', '3+'];
  static const amenities = [
    ('Pets allowed', .46),
    ('Furnished', .62),
    ('Balcony or garden', .38),
  ];

  // Where the prices of each kind of listing cluster, as shares of the axis: (peak, wide, total).
  static const _shapes = [
    [(.34, .13, 940.0), (.26, .08, 410.0), (.38, .1, 460.0), (.62, .13, 310.0)],
    [(.13, .08, 520.0), (.11, .06, 340.0), (.2, .07, 130.0), (.29, .07, 50.0)],
  ];

  static double _hash(double i) {
    final x = math.sin(i * 12.9898 + 4.1) * 43758.5453;
    return x - x.floorToDouble();
  }

  /// A believable, slightly ragged price distribution: a main hump, a smaller expensive one and a
  /// seeded jitter.
  static List<double> makeBins({
    required int type,
    required int bedrooms,
    required double share,
  }) {
    final s = _shapes[type][bedrooms];
    final raw = <double>[];
    for (var i = 0; i < binCount; i++) {
      final x = (i + .5) / binCount;
      final main = math.exp(-math.pow((x - s.$1) / s.$2, 2));
      final tail =
          .34 * math.exp(-math.pow((x - (s.$1 + .3)) / (s.$2 * 1.5), 2));
      final jitter =
          .72 + .56 * _hash((i + type * 40 + bedrooms * 7).toDouble());
      raw.add((main + tail + .025) * jitter);
    }
    final sum = raw.fold(0.0, (a, b) => a + b);
    return [for (final r in raw) r / sum * s.$3 * share];
  }
}

/// What the view draws: thumb positions as shown (pushed apart when in contact), presses, ghost
/// finger and bars.
class HistogramFrame {
  double low = 0, high = 1, pressLow = 0, pressHigh = 0, ghost = 0;
  int ghostSide = 0;
  List<double> bins = const [];
}

/// The count of homes in the range, rolled to whole numbers over 220 ms.
class HistogramCount {
  double _from = 0, _to = 0, _start = 0, _duration = 0;

  double get target => _to;

  double value(double now) => _duration <= 0
      ? _to
      : _M.mix(_from, _to, _M.easeMorph((now - _start) / _duration));

  bool busy(double now) => _duration > 0 && now < _start + _duration;

  void set(double v, double now, {required bool animated}) {
    final current = value(now);
    _from = animated ? current : v;
    _to = v;
    _start = now;
    _duration = animated ? _M.countS : 0;
  }
}

/// A spring stepped at 480 Hz, as Swift's `Spring1`.
class _Spring1 {
  _Spring1(double v) : value = v, target = v;
  double value, target, velocity = 0;
  (double, double) spring = _M.releaseSpring;

  void set(double v) {
    value = target = v;
    velocity = 0;
  }

  void to(double t, (double, double) s, {double? velocity}) {
    target = t;
    spring = s;
    if (velocity != null) this.velocity = velocity;
  }

  bool get moving => value != target || velocity != 0;

  void step(double dt) {
    if (!moving) return;
    var left = dt;
    while (left > 0) {
      final h = math.min(left, 1 / 480);
      velocity += (-spring.$1 * (value - target) - spring.$2 * velocity) * h;
      value += velocity * h;
      left -= h;
    }
    if ((value - target).abs() < .00002 && velocity.abs() < .0002) {
      value = target;
      velocity = 0;
    }
  }
}

enum _Mode { auto, manual, returning }

/// The histogram's state machine: the film (a pure function of loop time), and under a finger two
/// springs (Swift's `DualRangeHistogramEngine`).
class HistogramEngine {
  HistogramEngine({required List<double> bins})
    : _binsFrom = bins,
      _binsTo = bins {
    const d = DualRangeHistogramData.priceDefault;
    const range =
        DualRangeHistogramData.priceMax - DualRangeHistogramData.priceMin;
    gap = DualRangeHistogramData.priceGap / range;
    stepU = DualRangeHistogramData.priceStep / range;
    restLow = (d.$1 - DualRangeHistogramData.priceMin) / range;
    restHigh = (d.$2 - DualRangeHistogramData.priceMin) / range;
    film = Film(restLow, restHigh, gap);
    _low = _Spring1(restLow);
    _high = _Spring1(restHigh);
  }

  late final double gap, stepU, restLow, restHigh;
  late final Film film;

  bool playing = true;
  double span = 1, inset = _M.thumb / 2;

  final count = HistogramCount();
  void Function()? onTick, onPress;

  _Mode _mode = _Mode.auto;
  double? _loopStart;
  double _clock = 0, _lastTouch = 0, _returnAt = 0;
  bool _holding = false;

  late _Spring1 _low, _high;
  final _pressLow = _Spring1(0), _pressHigh = _Spring1(0);

  int _grabbed = -1, _nearest = 0;
  double _startX = 0, _grabOffset = 0, _lastTick = -1;
  int _tickKey = -1;

  List<double> _binsFrom, _binsTo;
  double _morphStart = 0;
  bool _morphing = false;
  int _countTarget = -1;
  final frame = HistogramFrame();

  bool get holding => _holding;

  /// True when nothing moves and nothing is scheduled.
  bool asleep(double now) {
    if (playing ||
        _mode != _Mode.manual ||
        _holding ||
        _morphing ||
        count.busy(now))
      return false;
    return !(_low.moving ||
        _high.moving ||
        _pressLow.moving ||
        _pressHigh.moving);
  }

  double _morph(double now) {
    if (!_morphing) return 1;
    final k = _M.clamp((now - _morphStart) / _M.morphS, 0, 1);
    if (k >= 1) {
      _morphing = false;
      _binsFrom = _binsTo;
      return 1;
    }
    return _M.easeMorph(k);
  }

  List<double> _bins(double now) {
    final k = _morph(now);
    if (k >= 1) return _binsTo;
    return [
      for (var i = 0; i < _binsTo.length; i++)
        _M.mix(_binsFrom[i], _binsTo[i], k),
    ];
  }

  /// A new array morphs the bars over 420 ms.
  void setBins(List<double> next, double now) {
    var same = next.length == _binsTo.length;
    for (var i = 0; same && i < next.length; i++) {
      same = next[i] == _binsTo[i];
    }
    if (same) return;
    _binsFrom = _bins(now);
    _binsTo = next;
    _morphStart = now;
    _morphing = true;
  }

  /// The film at loop time [t], with the count rolled as it would have been playing up to [t].
  HistogramFrame still(double t) {
    final f = frame;
    _film(f, t);
    f.bins = _binsTo;
    _countTarget = -1;
    for (var k = 30; k >= 0; k--) {
      final s = math.max(0.0, t - k / 60);
      final g = HistogramFrame();
      _film(g, s);
      _countTo(_M.rangeCount(_binsTo, g.low, g.high).round(), s);
    }
    return f;
  }

  void _film(HistogramFrame out, double t) {
    final low = _M.filmLow(t, film), high = _M.filmHigh(t, film);
    out
      ..low = _M.shownLow(low, high, gap)
      ..high = _M.shownHigh(low, high, gap)
      ..pressLow = _M.filmPressLow(t)
      ..pressHigh = _M.filmPressHigh(t)
      ..ghost = _M.clamp(_M.filmGhost(t), 0, 1)
      ..ghostSide = _M.filmGhostSide(t);
  }

  void _countTo(int n, double now) {
    if (n == _countTarget) return;
    final first = _countTarget < 0;
    _countTarget = n;
    count.set(n.toDouble(), now, animated: !first);
  }

  HistogramFrame step(double now) {
    final dt = _M.clamp(now - _clock, 1 / 240, .05);
    _clock = now;
    final out = frame
      ..ghost = 0
      ..ghostSide = 0;
    if (_mode == _Mode.auto && !playing) {
      _mode = _Mode.manual;
      _pressLow.set(0);
      _pressHigh.set(0);
      _low.set(restLow);
      _high.set(restHigh);
    }
    if (_mode == _Mode.auto) {
      _loopStart ??= now;
      final t = (now - _loopStart!) % _M.loop;
      _low.set(_M.filmLow(t, film));
      _high.set(_M.filmHigh(t, film));
      _pressLow.set(_M.filmPressLow(t));
      _pressHigh.set(_M.filmPressHigh(t));
      out
        ..ghost = _M.clamp(_M.filmGhost(t), 0, 1)
        ..ghostSide = _M.filmGhostSide(t);
    } else {
      if (_mode == _Mode.manual) {
        if (playing && !_holding && now - _lastTouch > _M.idle) {
          _mode = _Mode.returning;
          _returnAt = now + _M.returnS;
          _low.to(restLow, _M.releaseSpring);
          _high.to(restHigh, _M.releaseSpring);
        }
      } else if (now >= _returnAt) {
        _low.set(restLow);
        _high.set(restHigh);
        _loopStart = now;
        _mode = _Mode.auto;
        return step(now);
      }
      if (!(_holding && _grabbed == 0)) _low.step(dt);
      if (!(_holding && _grabbed == 1)) _high.step(dt);
      _pressLow.step(dt);
      _pressHigh.step(dt);
      _ticks(now);
    }
    out
      ..low = _M.shownLow(_low.value, _high.value, gap)
      ..high = _M.shownHigh(_low.value, _high.value, gap)
      ..pressLow = _pressLow.value
      ..pressHigh = _pressHigh.value
      ..bins = _bins(now);
    _countTo(_M.rangeCount(out.bins, out.low, out.high).round(), now);
    return out;
  }

  /// A selection tick each $250 under a held thumb and one at the limit.
  void _ticks(double now) {
    if (!_holding || _mode != _Mode.manual || _grabbed < 0) {
      _tickKey = -1;
      return;
    }
    final lo = _low.value, hi = _high.value;
    final atLimit = _grabbed == 0
        ? (lo < 0 || lo > hi - gap)
        : (hi > 1 || hi < lo + gap);
    final u = _grabbed == 0
        ? _M.shownLow(lo, hi, gap)
        : _M.shownHigh(lo, hi, gap);
    const d = DualRangeHistogramData.priceMax - DualRangeHistogramData.priceMin;
    final price = DualRangeHistogramData.priceMin + _M.clamp(u, 0, 1) * d;
    final key = (price / _M.tickPrice).floor() * 2 + (atLimit ? 1 : 0);
    final fire =
        _tickKey >= 0 && key != _tickKey && now - _lastTick >= _M.tickMinS;
    _tickKey = key;
    if (!fire) return;
    _lastTick = now;
    onTick?.call();
  }

  // MARK: touch (x in the histogram's space)

  void touchBegan(double x, double now) {
    _clock = math.max(_clock, now);
    _mode = _Mode.manual;
    _holding = true;
    _lastTouch = now;
    _low.set(_low.value);
    _high.set(_high.value);
    final lx = inset + _M.shownLow(_low.value, _high.value, gap) * span;
    final hx = inset + _M.shownHigh(_low.value, _high.value, gap) * span;
    final dl = (x - lx).abs(), dh = (x - hx).abs();
    // Thumbs in contact: the side the finger is on decides.
    final side = (dl - dh).abs() < 2
        ? (x > (lx + hx) / 2 ? 1 : 0)
        : (dl < dh ? 0 : 1);
    _nearest = side;
    _startX = x;
    _pressLow.set(0);
    _pressHigh.set(0);
    _tickKey = -1;
    if (math.min(dl, dh) <= _M.grabR) {
      _grab(side);
      _grabOffset = (side == 0 ? lx : hx) - x;
    } else {
      _grabbed = -1;
      _grabOffset = 0;
    }
  }

  void _grab(int side) {
    _grabbed = side;
    (side == 0 ? _pressLow : _pressHigh).to(1, _M.pressSpring);
    onPress?.call();
  }

  void touchMoved(double x, double now) {
    _lastTouch = now;
    if (_grabbed < 0) {
      if ((x - _startX).abs() <= _M.tapSlop) return;
      _grab(_nearest);
    }
    final u = (x + _grabOffset - inset) / span;
    if (_grabbed == 0) {
      _low.set(_M.constrain(u, 0, _high.value - gap));
    } else {
      _high.set(_M.constrain(u, _low.value + gap, 1));
    }
  }

  void touchEnded(double x, double velocityX, int binCount, double now) {
    _holding = false;
    _lastTouch = now;
    _pressLow.to(0, _M.pressSpring);
    _pressHigh.to(0, _M.pressSpring);
    var side = _grabbed;
    double target, velocity = 0;
    if (side < 0) {
      // A tap on the chart: the nearest thumb jumps to the bar under the finger.
      side = _nearest;
      final n = binCount.toDouble();
      final bin = _M.clamp(((x - inset) / span * n).floorToDouble(), 0, n - 1);
      target = (bin + .5) / n;
      onPress?.call();
    } else {
      velocity = velocityX / span;
      target = (side == 0 ? _low.value : _high.value) + velocity * _M.flingS;
    }
    target = (target / stepU).roundToDouble() * stepU;
    final lowNow = _low.value, highNow = _high.value;
    if (side == 0) {
      target = _M.clamp(
        target,
        0,
        ((highNow - gap) / stepU + 1e-6).floorToDouble() * stepU,
      );
      _low.to(target, _M.releaseSpring, velocity: velocity);
    } else {
      target = _M.clamp(
        target,
        ((lowNow + gap) / stepU - 1e-6).ceilToDouble() * stepU,
        1,
      );
      _high.to(target, _M.releaseSpring, velocity: velocity);
    }
    _grabbed = -1;
  }

  /// Back to the default range on a spring (Clear all).
  void reset() {
    if (_mode == _Mode.auto) return;
    _mode = _Mode.manual;
    _lastTouch = _clock;
    _low.to(restLow, _M.releaseSpring);
    _high.to(restHigh, _M.releaseSpring);
  }
}
