import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// A colour as three 0…1 channels, mixed per frame.
class GmbRgb {
  const GmbRgb(this.r, this.g, this.b);
  GmbRgb.hex(int hex)
    : r = (hex >> 16 & 255) / 255,
      g = (hex >> 8 & 255) / 255,
      b = (hex & 255) / 255;
  final double r, g, b;

  GmbRgb mix(GmbRgb o, double t) =>
      GmbRgb(r + (o.r - r) * t, g + (o.g - g) * t, b + (o.b - b) * t);
  Color color([double a = 1]) =>
      Color.from(alpha: a.clamp(0.0, 1.0), red: r, green: g, blue: b);

  static const white = GmbRgb(1, 1, 1);
}

/// One of the seven moods: the outline's parameters and its colours (Swift's `Mood`).
class GmbMood {
  GmbMood(
    this.name,
    this.rv,
    this.p,
    this.q,
    this.e,
    this.k,
    this.twist,
    this.size,
    int deep,
    int mid,
    int pale,
    int bgTop,
    int bgBottom,
    int button,
    int label,
  ) : deep = GmbRgb.hex(deep),
      mid = GmbRgb.hex(mid),
      pale = GmbRgb.hex(pale),
      bgTop = GmbRgb.hex(bgTop),
      bgBottom = GmbRgb.hex(bgBottom),
      button = GmbRgb.hex(button),
      label = GmbRgb.hex(label);

  final String name;

  /// Valley radius, petal profile exponent, lobe/polygon mix, side exponent, corner sharpness,
  /// the outer plate's twist in degrees, and the size.
  final double rv, p, q, e, k, twist, size;
  final GmbRgb deep, mid, pale, bgTop, bgBottom, button, label;
}

/// The mood's parameters at one value, interpolated between the two neighbouring moods.
class GmbLook {
  double n = 8, rv = 1, p = 1, q = 0, e = 0, k = .9, twist = 0, size = .95;
  GmbRgb deep = GmbRgb.white,
      mid = GmbRgb.white,
      pale = GmbRgb.white,
      bgTop = GmbRgb.white;
  GmbRgb bgBottom = GmbRgb.white, button = GmbRgb.white, label = GmbRgb.white;
}

/// The numbers (Swift's `GlassMoodBloomModel`).
abstract final class GmbModel {
  static const loop = 10.0;

  static final moods = [
    GmbMood(
      'Very Unpleasant',
      .5,
      1.6,
      .5,
      7,
      .975,
      12,
      1.04,
      0x7B45E6,
      0xAE92F2,
      0xECE6FC,
      0xD6CBEE,
      0xB5A3DE,
      0x2C2382,
      0x2B1F66,
    ),
    GmbMood(
      'Unpleasant',
      .65,
      1.2,
      .6,
      4,
      .94,
      8,
      1.0,
      0x4E6AEE,
      0x95A6F4,
      0xE4E8FC,
      0xD3D6F2,
      0xB7BCE8,
      0x1B3DBE,
      0x1E2A6E,
    ),
    GmbMood(
      'Slightly Unpleasant',
      .87,
      .8,
      0,
      0,
      .9,
      4,
      .97,
      0x3B8EF0,
      0x8CC0F7,
      0xE2EEFC,
      0xD7E0F2,
      0xBCCBEA,
      0x0E58C8,
      0x18346A,
    ),
    GmbMood(
      'Neutral',
      1,
      1,
      0,
      0,
      .9,
      0,
      .95,
      0x47B4E4,
      0x9DD7EF,
      0xE9F6FB,
      0xE1E8EC,
      0xC8D6DD,
      0x3591B8,
      0x22404E,
    ),
    GmbMood(
      'Slightly Pleasant',
      1,
      1,
      1,
      1,
      .88,
      3,
      .98,
      0x5CCB24,
      0xA7E36C,
      0xE8F6D2,
      0xD6E8BE,
      0xB3D595,
      0x2C8A0B,
      0x27461A,
    ),
    GmbMood(
      'Pleasant',
      1,
      1,
      1,
      3.2,
      .85,
      5,
      1.0,
      0xF0BE16,
      0xF8DC66,
      0xFFF4C8,
      0xF1E5B6,
      0xE6CB82,
      0xD08F08,
      0x4C3A0C,
    ),
    GmbMood(
      'Very Pleasant',
      .55,
      .45,
      0,
      0,
      .85,
      10,
      1.04,
      0xFF6A2A,
      0xFFAA6A,
      0xFFE8D2,
      0xFCE3CA,
      0xF6C298,
      0xFA6A2C,
      0x5A2A12,
    ),
  ];

  static void look(double v, GmbLook into) {
    final x = (v.clamp(-1.0, 1.0) + 1) * 3;
    final i = math.min(x.floor(), 5);
    final f = x - i;
    final a = moods[i], b = moods[i + 1];
    double l(double p, double q) => p + (q - p) * f;
    into
      ..n = v > 0 ? 5 : 8
      ..rv = l(a.rv, b.rv)
      ..p = l(a.p, b.p)
      ..q = l(a.q, b.q)
      ..e = l(a.e, b.e)
      ..k = l(a.k, b.k)
      ..twist = l(a.twist, b.twist)
      ..size = l(a.size, b.size)
      ..deep = a.deep.mix(b.deep, f)
      ..mid = a.mid.mix(b.mid, f)
      ..pale = a.pale.mix(b.pale, f)
      ..bgTop = a.bgTop.mix(b.bgTop, f)
      ..bgBottom = a.bgBottom.mix(b.bgBottom, f)
      ..button = a.button.mix(b.button, f)
      ..label = a.label.mix(b.label, f);
  }

  /// 0 … 6 into [moods].
  static int bucket(double v) => (v.clamp(-1.0, 1.0) * 3).round() + 3;

  static const layerScale = [1.00, .91, .64, .52, .40, .27];
  static const layerAlpha = [.16, .22, .42, .55, .68, .80];
  static const layerLag = .045;

  static double smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static GmbRgb layerColor(GmbLook look, double k) => look.pale
      .mix(look.mid, smooth(0, .5, k))
      .mix(look.deep, smooth(.4, 1, k));

  /// Radius (tip = 1) at angle [a] from a petal tip: a lobed outline mixed with a rounded polygon or star.
  static double radius(double a, GmbLook l) {
    final c = math.cos(l.n * a);
    final lobe = l.rv + (1 - l.rv) * math.pow((1 + c) / 2, l.p);
    final psiT = math.acos(-l.k) / l.n;
    final psi = math.acos(-l.k * c) / l.n;
    final poly = math.pow(math.cos(psiT) / math.cos(psi), l.e);
    return lobe + (poly - lobe) * l.q;
  }

  /// The smallest radius of the outline (tip = 1): how deep its valleys are.
  static double valley(GmbLook l) {
    final poly = math.pow(math.cos(math.acos(-l.k) / l.n), l.e);
    return l.rv + (poly - l.rv) * l.q;
  }

  /// The closed outline of one plate about the origin, written into [out].
  static void shape(
    Path out,
    double r,
    GmbLook look,
    double rot, {
    int samples = 240,
  }) {
    out.reset();
    for (var s = 0; s < samples; s++) {
      final th = s / samples * 2 * math.pi;
      final rr = r * radius(th - rot, look);
      final x = rr * math.cos(th), y = rr * math.sin(th);
      if (s == 0) {
        out.moveTo(x, y);
      } else {
        out.lineTo(x, y);
      }
    }
    out.close();
  }

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOut(double x) =>
      1 - math.pow(1 - x.clamp(0.0, 1.0), 3).toDouble();

  /// (start, end, from, to) moves; between them the value holds.
  static const moves = <(double, double, double, double)>[
    (1.20, 1.75, 0, 1 / 3),
    (2.15, 2.70, 1 / 3, 2 / 3),
    (3.10, 3.65, 2 / 3, 1),
    (4.50, 5.30, 1, 0),
    (5.50, 6.00, 0, -1 / 3),
    (6.30, 6.80, -1 / 3, -2 / 3),
    (7.10, 7.60, -2 / 3, -1),
    (8.40, 9.30, -1, 0),
  ];

  /// The loop's mood value at loop time [time] (any real time, wrapped).
  static double loopValue(double time) {
    final t = (time % loop + loop) % loop;
    var v = 0.0;
    for (final (start, end, from, to) in moves) {
      if (t < start) return v;
      if (t < end)
        return from + (to - from) * easeInOut((t - start) / (end - start));
      v = to;
    }
    return v;
  }

  /// Plate [i]'s breathing and sway: periodic in the loop and 0 at loop time 0.
  static double breathe(double t, int i) =>
      math.sin(2 * math.pi * 3 * t / loop + .7 * i) - math.sin(.7 * i);
  static double wobble(double t, int i) =>
      math.sin(2 * math.pi * t / loop + .9 * i) - math.sin(.9 * i);

  static const springOmega = 2 * math.pi / .42, springZeta = .8;

  static double spring(double dt, double x0, double v0, double target) {
    final a = x0 - target;
    final wd = springOmega * math.sqrt(1 - springZeta * springZeta);
    final b = (v0 + springZeta * springOmega * a) / wd;
    return target +
        math.exp(-springZeta * springOmega * dt) *
            (a * math.cos(wd * dt) + b * math.sin(wd * dt));
  }

  static const returnDelay = 2.0, returnTime = .9;
}

typedef _M = GmbModel;

/// Holds what a touch changed; every value is still read as a function of time (Swift's driver).
class GmbDriver {
  double? _epoch;
  final _st = <double>[], _sv = <double>[];
  bool touching = false;
  double _touchStart = double.infinity;
  (double t, double x0, double vel, double target)? _release;
  double _rest = 0;
  bool auto = true, reduced = false;

  /// Starts over with the loop's time 0 at [epoch] (a preview pins it to 0).
  void pin(double epoch) {
    reset();
    _epoch = epoch;
  }

  void reset() {
    _epoch = null;
    _st.clear();
    _sv.clear();
    touching = false;
    _touchStart = double.infinity;
    _release = null;
    _rest = 0;
  }

  /// Once per frame, before reading values.
  void begin(double now) {
    _epoch ??= now;
    final r = _release;
    if (auto &&
        !touching &&
        r != null &&
        now > r.$1 + _M.returnDelay + _M.returnTime + .5) {
      _epoch = r.$1 + _M.returnDelay + _M.returnTime;
      _release = null;
      _st.clear();
      _sv.clear();
      _touchStart = double.infinity;
    }
  }

  /// The loop time used for breathing and sway (it keeps running through a touch).
  double loopTime(double t) {
    final r = _release;
    if (auto && r != null && t >= r.$1 + _M.returnDelay + _M.returnTime) {
      return t - (r.$1 + _M.returnDelay + _M.returnTime);
    }
    return t - (_epoch ?? t);
  }

  /// 1 while the loop's breathing shows, fading to 0 during the ease back after a touch.
  double breatheWeight(double t) {
    if (!auto || reduced) return 0;
    final r = _release;
    if (r != null && !touching) {
      final dt = t - r.$1 - _M.returnDelay;
      if (dt >= 0 && dt < _M.returnTime)
        return 1 - _M.easeInOut(dt / _M.returnTime);
    }
    return 1;
  }

  double value(double t) {
    if (t < _touchStart || _st.isEmpty) {
      if (!auto || reduced) return _rest;
      return _M.loopValue(t - (_epoch ?? t));
    }
    final r = _release;
    if (touching || r == null || t < r.$1) {
      if (t <= _st[0]) return _sv[0];
      for (var k = _st.length - 1; k >= 0; k--) {
        if (_st[k] > t) continue;
        if (k == _st.length - 1) return _sv[k];
        final f = (t - _st[k]) / math.max(_st[k + 1] - _st[k], 1e-6);
        return _sv[k] + (_sv[k + 1] - _sv[k]) * f;
      }
      return _sv[0];
    }
    final dt = t - r.$1;
    if (reduced) return r.$4;
    if (!auto || dt < _M.returnDelay) return _M.spring(dt, r.$2, r.$3, r.$4);
    if (dt < _M.returnDelay + _M.returnTime) {
      final a = _M.spring(_M.returnDelay, r.$2, r.$3, r.$4);
      return a * (1 - _M.easeInOut((dt - _M.returnDelay) / _M.returnTime));
    }
    return _M.loopValue(dt - _M.returnDelay - _M.returnTime);
  }

  /// The finger went down: keeps the last 0.3 s of the value as history so the lagging plates
  /// stay continuous. Returns the value at [now].
  double touchDown(double now) {
    final current = value(now);
    final pt = Float64List(9), pv = Float64List(9);
    for (var k = 0; k <= 8; k++) {
      pt[k] = now - .3 + k * .0375;
      pv[k] = value(pt[k]);
    }
    _st
      ..clear()
      ..addAll(pt);
    _sv
      ..clear()
      ..addAll(pv);
    _touchStart = pt[0];
    touching = true;
    _release = null;
    return current;
  }

  void touchMove(double now, double v) {
    _st.add(now);
    _sv.add(v.clamp(-1.0, 1.0));
    if (_st.length > 240) {
      _st.removeRange(0, _st.length - 240);
      _sv.removeRange(0, _sv.length - 240);
    }
  }

  void touchUp(double now) {
    touching = false;
    final last = _sv.isEmpty ? 0.0 : _sv.last;
    var vel = 0.0;
    for (var k = _st.length - 1; k >= 0; k--) {
      if (_st[k] <= now - .06) {
        if (_st.last > _st[k])
          vel = (_sv.last - _sv[k]) / math.max(now - _st[k], .016);
        break;
      }
    }
    vel = vel.clamp(-6.0, 6.0);
    final target = (_M.bucket(last) - 3) / 3;
    _st.add(now);
    _sv.add(last);
    _release = (now, last, reduced ? 0.0 : vel, target);
    if (!auto) _rest = target;
  }
}

/// Everything a frame draws, from time (Swift's `GlassMoodBloomFrame`), written in place.
class GmbFrame {
  double v = 0, loopT = 0, breath = 0;
  final layerV = Float64List(6), swell = Float64List(6);
  int label = 3, labelPrev = 3;
  double nowAlpha = 1, nowDy = 0, prevAlpha = 0, prevDy = 0;

  void read(GmbDriver d, double now, bool reduced) {
    d.begin(now);
    v = d.value(now);
    for (var i = 0; i < 6; i++) {
      final t = now - (5 - i) * _M.layerLag;
      layerV[i] = reduced ? v : d.value(t);
      // Plates swell a little while they change and settle when they arrive.
      swell[i] = reduced
          ? 0
          : math.min(.06, .5 * (d.value(t) - d.value(t - .1)).abs());
    }
    loopT = d.loopTime(now);
    breath = d.breatheWeight(now);
    final b = _M.bucket(v);
    label = b;
    double? change;
    var prev = b;
    if (!reduced) {
      for (var k = 1; k <= 18; k++) {
        final t = now - k / 60;
        final bb = _M.bucket(d.value(t));
        if (bb != b) {
          change = t + 1 / 120;
          prev = bb;
          break;
        }
      }
    }
    labelPrev = prev;
    if (change != null) {
      final e = now - change;
      final out = (e / .14).clamp(0.0, 1.0);
      prevAlpha = 1 - out * out;
      prevDy = -10 * out * out;
      final inn = _M.easeOut((e - .06) / .24);
      nowAlpha = inn;
      nowDy = 10 * (1 - inn);
    } else {
      prevAlpha = 0;
      prevDy = 0;
      nowAlpha = 1;
      nowDy = 0;
    }
  }
}

/// Where everything sits on a screen of [w] × [h] with the given safe-area insets.
class GmbLayout {
  GmbLayout(this.w, this.h, double top, double bottom)
    : navY = top + 29,
      titleY = top + 129,
      nextY = h - bottom - 32,
      sliderY = h - bottom - 32 - 101,
      cx = w / 2,
      trackX0 = 32,
      trackX1 = w - 32 {
    captionY = sliderY + 35;
    labelY = sliderY - 71;
    final titleBottom = top + 163, labelTop = labelY - 18;
    cy = (titleBottom + labelTop) / 2;
    radius = math.max(
      60,
      math.min(148, math.min((labelTop - titleBottom) / 2 - 40, (w - 48) / 2)),
    );
  }

  final double w, h, navY, titleY, nextY, sliderY, cx, trackX0, trackX1;
  late final double captionY, labelY, cy, radius;

  double get knobX0 => trackX0 + 19;
  double get knobX1 => trackX1 - 19;
  double knobX(double v) =>
      knobX0 + (knobX1 - knobX0) * ((v.clamp(-1.0, 1.0) + 1) / 2);
  double valueAt(double x) =>
      (x - knobX0) / math.max(knobX1 - knobX0, 1) * 2 - 1;
}
