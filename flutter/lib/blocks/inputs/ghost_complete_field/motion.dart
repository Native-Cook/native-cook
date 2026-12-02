import 'dart:math' as math;
import 'dart:ui';

/// The script and the clock of the demo. The loop is a pure function of the loop time `t`
/// (seconds, 0 ..< loop). It produces the same pose a person's typing produces, so the field never
/// knows which of the two drives it. Positions are glyph counts and caret stops, never points.
abstract final class GhostCompleteFieldMotion {
  static const loop = 10.0;
  static const idle = 2.0;
  static const returnLen = .6;
  static const tFilled = 8.2;

  static const ccTyped = 'theo@';
  static const ccDomain = 'postbox.co';
  static const ccFull = ccTyped + ccDomain;
  static const ccChips = ['postbox.co', 'northmail.com'];
  static const bodyTyped1 = 'Hi Mara, tha';
  static const bodyGhost1 = 'nks for the notes — ';
  static const bodyTyped2 = 'can we ';
  static const bodyGhost2 = 'walk through them Thursday?';
  static const bodyFull = bodyTyped1 + bodyGhost1 + bodyTyped2 + bodyGhost2;

  static const _b1 = bodyTyped1.length;
  static const _b2 = _b1 + bodyGhost1.length;
  static const _b3 = _b2 + bodyTyped2.length;
  static const _b4 = bodyFull.length;
  static const bodyGhosts = [(_b1, _b2), (_b3, _b4)];
  static const ccGhosts = [(ccTyped.length, ccFull.length)];

  static const _keyGap = .07;
  static const ccTap = .55;
  static const _ccType = .75;
  static const _chipsAt = 1.2;
  static const pickAt = 1.85;
  static const _pickLen = .55;
  static const bodyTap = 2.55;
  static const _type1 = 2.75;
  static const _type1End = _type1 + (_b1 - 1) * _keyGap;
  static const _ghost1 = _type1End + .26;
  static const _keycap1 = _ghost1 + .38;
  static const keyTap = 4.8;
  static const _accept1 = 4.85;
  static const _type2 = 5.55;
  static const _type2End = _type2 + (_b3 - _b2 - 1) * _keyGap;
  static const _ghost2 = _type2End + .26;
  static const _keycap2 = _ghost2 + .36;
  static const _swipeIn = 7.05;
  static const _swipeAt = 7.25;
  static const _release = 7.75;
  static const _clearAt = 8.5;
  static const _clearLen = .35;

  static const wordGap = .07;
  static const wordS = .28;
  static const wordBlur = 5.0;
  static const dissolveS = .2;
  static const dissolveBlur = 4.0;
  static const sweepS = .55;
  static const sweepBand = 48.0;
  static const jumpS = .32;
  static const jumpBack = .9;
  static const keycapS = .28;
  static const debounceS = .24;
  static const swipeDist = 180.0;
  static const swipeAccept = .45;
  static const demoSwipe = 150.0;
  static const _demoSwipeShare = .8;
  static const pickS = _pickLen;
  static const chipGap = .07;
  static const chipS = .26;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOutBack(double x, double c) {
    final u = x - 1;
    return 1 + (c + 1) * u * u * u + c * u * u;
  }

  static int _keys(double t, double at, double gap, int most) {
    if (t < at) return 0;
    return math.min(most, ((t - at) / gap + 1e-6).floor() + 1);
  }

  static double _blink(double since) => since < .5
      ? 1
      : clamp01(.5 + 1.6 * math.cos((2 * math.pi * (since - .5)) / 1.06));

  static double _inkAt(double t) => t >= _clearAt + _clearLen
      ? 1
      : 1 - seg(t, _clearAt, _clearAt + _clearLen);

  static int bodyCount(double t) {
    if (t >= _clearAt + _clearLen) return 0;
    if (t >= _release + .2) return _b4;
    if (t >= _accept1 + sweepS)
      return _b2 + _keys(t, _type2, _keyGap, _b3 - _b2);
    return _keys(t, _type1, _keyGap, _b1);
  }

  static int ccCount(double t) {
    if (t >= _clearAt + _clearLen) return 0;
    if (t >= pickAt + _pickLen) return ccFull.length;
    return _keys(t, _ccType, _keyGap, ccTyped.length);
  }

  static void autoBody(double t, GhostCompleteFieldPose p) {
    p.reset();
    final n = bodyCount(t);
    const accept1End = _accept1 + sweepS;
    const accept2End = _release + .2;
    p.n = n;
    if (t >= _ghost1 && t < accept1End) {
      p
        ..run = 0
        ..appear = t - _ghost1
        ..sweep = easeInOutCubic(seg(t, _accept1, accept1End))
        ..keycap =
            easeOutBack(seg(t, _keycap1, _keycap1 + keycapS), 1.6) *
            (1 - seg(t, _accept1, _accept1 + .14))
        ..keycapPress = math.sin(math.pi * seg(t, keyTap - .04, keyTap + .14));
    } else if (t >= _ghost2 && t < accept2End) {
      final drag = _demoSwipeShare * easeInOutCubic(seg(t, _swipeAt, _release));
      p
        ..run = 1
        ..appear = t - _ghost2
        ..sweep =
            drag +
            (1 - _demoSwipeShare) * easeOutCubic(seg(t, _release, accept2End))
        ..keycap =
            easeOutBack(seg(t, _keycap2, _keycap2 + keycapS), 1.6) *
            (1 - seg(t, _release, _release + .14));
    }
    p
      ..caretFrom = n
      ..caretTo = n
      ..caretMix = 1;
    if (t >= _accept1 && t < accept1End) {
      p
        ..caretFrom = _b1
        ..caretTo = _b2
        ..caretMix = easeOutBack(seg(t, _accept1, _accept1 + jumpS), jumpBack);
    } else if (t >= _release && t < _clearAt + _clearLen) {
      p
        ..caretFrom = _b3
        ..caretTo = _b4
        ..caretMix = easeOutBack(seg(t, _release, _release + jumpS), jumpBack);
    }
    var last = bodyTap;
    if (t >= _type1) last = math.min(t, _type1End);
    if (t >= _accept1) last = math.min(t, _accept1 + jumpS);
    if (t >= _type2) last = math.min(t, _type2End);
    if (t >= _swipeAt) last = math.min(t, _release + jumpS);
    p
      ..caret =
          seg(t, bodyTap, bodyTap + .12) *
          (1 - seg(t, _clearAt - .1, _clearAt)) *
          _blink(t - last)
      ..ink = _inkAt(t)
      ..hint = t < _type1
          ? 1
          : seg(t, _clearAt + _clearLen, _clearAt + _clearLen + .3);
  }

  static void autoCc(double t, GhostCompleteFieldPose p) {
    p.reset();
    final n = ccCount(t);
    const typed = ccTyped.length;
    const pickEnd = pickAt + _pickLen;
    final picking = t >= pickAt && t < pickEnd;
    p
      ..n = n
      ..caretFrom = n
      ..caretTo = n
      ..caretMix = 1;
    if (picking) {
      p
        ..caretFrom = typed
        ..caretTo = ccFull.length
        ..caretMix = easeOutBack(
          seg(t, pickAt + .08, pickAt + .08 + jumpS),
          jumpBack,
        );
    }
    var last = ccTap;
    if (t >= _ccType) last = math.min(t, _ccType + (typed - 1) * _keyGap);
    if (t >= pickAt) last = t;
    p
      ..caret =
          seg(t, ccTap, ccTap + .12) *
          (1 - seg(t, bodyTap - .1, bodyTap)) *
          _blink(t - last)
      ..ink = _inkAt(t)
      ..hint = t < _ccType
          ? 1
          : seg(t, _clearAt + _clearLen, _clearAt + _clearLen + .3)
      ..run = picking ? 0 : -1
      ..appear = 9
      ..sweep = easeInOutCubic(seg(t, pickAt + .08, pickEnd));
  }

  static void autoChips(double t, GhostCompleteFieldChipsPose c) {
    if (t < _chipsAt || t >= pickAt + _pickLen) {
      c
        ..show = 0
        ..pick = -1
        ..take = 0;
      return;
    }
    c
      ..show = t - _chipsAt
      ..pick = t >= pickAt ? 0 : -1
      ..take = seg(t, pickAt, pickAt + _pickLen);
  }

  static double autoSend(double t) =>
      easeOutCubic(seg(t, _type1, _type1 + .3)) *
      (1 - seg(t, _clearAt, _clearAt + _clearLen));

  static void autoDot(double t, GhostCompleteFieldDotPose d) {
    if (t >= _swipeIn - .02) {
      d
        ..target = 4
        ..alpha =
            seg(t, _swipeIn, _swipeIn + .16) *
            (1 - seg(t, _release, _release + .2))
        ..scale =
            1 -
            .16 *
                seg(t, _swipeAt - .08, _swipeAt) *
                (1 - seg(t, _release - .02, _release + .1))
        ..travel = easeInOutCubic(seg(t, _swipeAt, _release));
      return;
    }
    d
      ..target = 0
      ..alpha = 0
      ..scale = 1
      ..travel = 0;
    const ats = [ccTap, pickAt, bodyTap, keyTap];
    for (var k = 0; k < 4; k++) {
      final at = ats[k];
      final a = seg(t, at - .24, at - .06) * (1 - seg(t, at + .12, at + .36));
      if (a > d.alpha) {
        d
          ..alpha = a
          ..target = k
          ..scale = 1 - .22 * math.sin(math.pi * seg(t, at - .06, at + .16));
      }
    }
  }
}

class GhostCompleteFieldPose {
  int n = 0, run = -1, caretFrom = 0, caretTo = 0;
  double appear = 0,
      fade = 1,
      sweep = 0,
      caretMix = 1,
      caret = 0,
      keycap = 0,
      keycapPress = 0,
      ink = 1,
      hint = 1;

  void reset() {
    n = 0;
    run = -1;
    caretFrom = 0;
    caretTo = 0;
    appear = 0;
    fade = 1;
    sweep = 0;
    caretMix = 1;
    caret = 0;
    keycap = 0;
    keycapPress = 0;
    ink = 1;
    hint = 1;
  }
}

class GhostCompleteFieldChipsPose {
  double show = 0, take = 0;
  int pick = -1;
}

class GhostCompleteFieldDotPose {
  int target = 0;
  double alpha = 0, scale = 1, travel = 0;
}

enum GhostCompleteFieldEase { linear, outCubic, inOutCubic, outBack }

/// A value that moves over time and is read at any instant, so no frame writes state.
class GhostCompleteFieldTween {
  GhostCompleteFieldTween([double value = 0]) : _from = value, _target = value;

  double _from, _target, _start = 0, _duration = 0, _back = 0;
  GhostCompleteFieldEase _ease = GhostCompleteFieldEase.linear;
  double? _omega, _zeta, _velocity;

  double get target => _target;

  double _curve(double x) => switch (_ease) {
    GhostCompleteFieldEase.linear => x,
    GhostCompleteFieldEase.outCubic => GhostCompleteFieldMotion.easeOutCubic(x),
    GhostCompleteFieldEase.inOutCubic =>
      GhostCompleteFieldMotion.easeInOutCubic(x),
    GhostCompleteFieldEase.outBack => GhostCompleteFieldMotion.easeOutBack(
      x,
      _back,
    ),
  };

  double value(double now) {
    final omega = _omega;
    if (omega != null) {
      final e = now - _start;
      if (e <= 0) return _from;
      final z = _zeta!;
      final wd = omega * math.sqrt(1 - z * z);
      final a = _from - _target;
      final b = (_velocity! + z * omega * a) / wd;
      return _target +
          math.exp(-z * omega * e) *
              (a * math.cos(wd * e) + b * math.sin(wd * e));
    }
    if (_duration <= 0) return now < _start ? _from : _target;
    if (now <= _start) return _from;
    if (now >= _start + _duration) return _target;
    return _from + (_target - _from) * _curve((now - _start) / _duration);
  }

  void set(double v) {
    _from = v;
    _target = v;
    _duration = 0;
    _start = 0;
    _omega = null;
  }

  void to(
    double v,
    double seconds, {
    required double now,
    GhostCompleteFieldEase curve = GhostCompleteFieldEase.linear,
    double back = 0,
    double delay = 0,
  }) {
    _from = value(now);
    _target = v;
    _start = now + delay;
    _duration = seconds;
    _ease = curve;
    _back = back;
    _omega = null;
  }

  /// An underdamped spring back, with the finger's speed.
  void springTo(
    double v, {
    required double velocity,
    required double stiffness,
    required double damping,
    required double now,
  }) {
    _from = value(now);
    _target = v;
    _start = now;
    _omega = math.sqrt(stiffness);
    _zeta = damping / (2 * _omega!);
    _velocity = velocity;
  }
}

/// Reanimated's interpolateColor mixes in gamma 2.2.
Color ghostCompleteFieldMix(int a, int b, double t) {
  double m(int shift) {
    final x = ((a >> shift) & 255) / 255, y = ((b >> shift) & 255) / 255;
    final px = math.pow(x, 2.2), py = math.pow(y, 2.2);
    return math.pow(px + (py - px) * t, 1 / 2.2).toDouble().clamp(0.0, 1.0);
  }

  return Color.from(alpha: 1, red: m(16), green: m(8), blue: m(0));
}
