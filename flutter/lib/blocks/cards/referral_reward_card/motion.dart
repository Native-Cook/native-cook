import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

// Reanimated's timing, spring (duration form), delay and sequence objects as the Swift port keeps
// them: the same onStart/onFrame logic and hand-offs, stepped from the model's clock in ms.

abstract class RrAnim {
  double? current;
  bool finished = false, cancelled = false;
  bool get higherOrder => false;
  double? get carriedVelocity => null;
  void start(double value, double now, RrAnim? previous);
  bool frame(double now);
}

class RrTiming extends RrAnim {
  RrTiming(this.target, this.duration, this.curve) {
    current = target;
  }
  final double target, duration;
  final Curve curve;
  double startTime = 0, startValue = 0;

  @override
  void start(double value, double now, RrAnim? previous) {
    if (previous is RrTiming &&
        previous.target == target &&
        previous.startTime != 0) {
      startTime = previous.startTime;
      startValue = previous.startValue;
    } else {
      startTime = now;
      startValue = value;
    }
    current = value;
  }

  @override
  bool frame(double now) {
    final runtime = now - startTime;
    if (runtime >= duration) {
      startTime = 0;
      current = target;
      return true;
    }
    current =
        startValue +
        (target - startValue) * curve.transform(runtime / duration);
    return false;
  }
}

class RrSpring extends RrAnim {
  RrSpring(
    this.target,
    this.duration,
    this.ratio, {
    this.configVelocity = 0,
    this.clampOvershoot = false,
  }) {
    current = target;
    velocity = configVelocity;
  }
  final double target, duration, ratio, configVelocity;
  final bool clampOvershoot;
  static const _mass = 4.0, _threshold = 6e-9;
  double velocity = 0,
      stiffness = 900,
      lastTimestamp = 0,
      startTimestamp = 0,
      startValue = 0;
  double initialEnergy = 0, _w0 = 0, _zeta = 1;

  @override
  double? get carriedVelocity => velocity;

  static double _energy(double x, double v, double k) =>
      .5 * k * x * x + .5 * _mass * v * v;

  static double _solveStiffness(
    double x0,
    double v0,
    double duration,
    double zeta,
  ) {
    double diff(double k) {
      final settle = duration * 1.5 / 1000;
      final w = math.sqrt(k / _mass) * zeta;
      final e = math.exp(-w * settle);
      final xt = (x0 + (v0 + x0 * w) * settle) * e;
      final vt = (x0 + (v0 + x0 * w) * settle) * e * -w + (v0 + x0 * w) * e;
      return _energy(xt, vt, k) / _energy(x0, v0, k) - _threshold;
    }

    var lo = 2.220446049250313e-16, hi = 8e3;
    final dir = diff(hi) >= diff(lo) ? 1.0 : -1.0;
    var cur = (lo + hi) / 2;
    for (var i = 100; diff(cur).abs() > _threshold * 1e-3 && i > 0; i--) {
      if (diff(cur) * dir < 0) {
        lo = cur;
      } else {
        hi = cur;
      }
      cur = (lo + hi) / 2;
    }
    return cur;
  }

  @override
  void start(double value, double now, RrAnim? previous) {
    current = value;
    final twice =
        previous is RrSpring &&
            previous.lastTimestamp != 0 &&
            previous.startTimestamp != 0 &&
            previous.target == target
        ? previous
        : null;
    final x0 = twice?.startValue ?? value - target;
    startValue = x0;
    if (previous != null) {
      if (twice != null) {
        velocity = twice.velocity;
      } else {
        final sum = (previous.carriedVelocity ?? double.nan) + configVelocity;
        velocity = sum.isNaN || sum == 0 ? 0 : sum;
      }
    } else {
      velocity = configVelocity;
    }
    if ((target > value && velocity < 0) || (target < value && velocity > 0))
      velocity = 0;
    if (twice != null) {
      stiffness = twice.stiffness;
      _w0 = twice._w0;
      _zeta = twice._zeta;
    } else {
      stiffness = _solveStiffness(x0, velocity, duration, ratio);
      _w0 = math.sqrt(stiffness / _mass);
      _zeta = ratio;
    }
    initialEnergy = _energy(x0, configVelocity, stiffness);
    final prevLast = previous is RrSpring ? previous.lastTimestamp : 0.0;
    lastTimestamp = prevLast != 0 ? prevLast : now;
    startTimestamp = twice == null
        ? now
        : (twice.startTimestamp != 0 ? twice.startTimestamp : now);
  }

  @override
  bool frame(double now) {
    final cur = current ?? target;
    final dt = math.min(math.max(now - lastTimestamp, 0.0), 64.0);
    lastTimestamp = now;
    final t = dt / 1000;
    final x0 = cur - target, v0 = velocity, w = _w0;
    double x, v;
    if (_zeta >= 1) {
      final e = math.exp(-w * t);
      x = (x0 + (v0 + w * x0) * t) * e;
      v = (v0 - w * (v0 + w * x0) * t) * e;
    } else {
      final wd = w * math.sqrt(1 - _zeta * _zeta), e = math.exp(-_zeta * w * t);
      final b = (v0 + _zeta * w * x0) / wd;
      final c = math.cos(wd * t), s = math.sin(wd * t);
      x = e * (x0 * c + b * s);
      v = -_zeta * w * x + e * (-x0 * wd * s + b * wd * c);
    }
    current = target + x;
    velocity = v;
    var done = false;
    if (clampOvershoot) {
      final left = startValue >= 0 ? target : target + startValue;
      final right = left + startValue.abs();
      if (current! < left || current! > right) done = true;
    }
    if (!done) {
      final e = _energy(target - current!, velocity, stiffness);
      done = initialEnergy == 0 || e / initialEnergy <= _threshold;
    }
    if (done) {
      velocity = 0;
      current = target;
      lastTimestamp = 0;
    }
    return done;
  }
}

class RrDelay extends RrAnim {
  RrDelay(this.ms, this.next) {
    current = next.current;
  }
  final double ms;
  final RrAnim next;
  double startTime = 0;
  bool started = false;
  RrAnim? previousAnimation;

  @override
  bool get higherOrder => true;

  @override
  void start(double value, double now, RrAnim? previous) {
    startTime = now;
    started = false;
    current = value;
    previousAnimation = identical(previous, this)
        ? (previous as RrDelay).previousAnimation
        : previous;
  }

  @override
  bool frame(double now) {
    if (now - startTime >= ms) {
      if (!started) {
        next.start(current ?? 0, now, previousAnimation);
        previousAnimation = null;
        started = true;
      }
      final done = next.frame(now);
      current = next.current;
      return done;
    }
    final previous = previousAnimation;
    if (previous != null) {
      final done = previous.finished || previous.frame(now);
      current = previous.current;
      if (done) previousAnimation = null;
    }
    return false;
  }
}

class RrSequence extends RrAnim {
  RrSequence(this.animations) {
    for (final a in animations) {
      a.finished = false;
    }
    current = animations.first.current;
  }
  final List<RrAnim> animations;
  int index = 0;

  @override
  bool get higherOrder => true;

  @override
  void start(double value, double now, RrAnim? previous) {
    index = 0;
    animations[0].start(value, now, previous ?? animations.last);
  }

  @override
  bool frame(double now) {
    final a = animations[index];
    final done = a.frame(now);
    current = a.current;
    if (!done) return false;
    a.finished = true;
    index++;
    if (index < animations.length) {
      animations[index].start(a.current ?? 0, now, a);
      return false;
    }
    return true;
  }
}

const rrEaseOut = Cubic(.23, 1, .32, 1);
const rrEaseInOut = Cubic(.77, 0, .175, 1);

RrAnim rrTiming(
  double to,
  double ms, {
  bool linear = false,
  bool inOut = false,
}) => RrTiming(
  to,
  ms,
  linear ? Curves.linear : (inOut ? rrEaseInOut : rrEaseOut),
);
RrAnim rrSpring(
  double to,
  double ms,
  double ratio, {
  double velocity = 0,
  bool clamp = false,
}) => RrSpring(to, ms, ratio, configVelocity: velocity, clampOvershoot: clamp);
RrAnim rrDelay(double ms, RrAnim next) => RrDelay(ms, next);
RrAnim rrSequence(List<RrAnim> a) => RrSequence(a);

/// A retained animation slot, stepped by the model's clock.
class RrValue {
  RrValue(this.value);
  double value;
  RrAnim? _anim;
  bool _dirty = true;

  void set(double v) {
    cancel();
    _dirty = _dirty || value != v;
    value = v;
  }

  void cancel() {
    final a = _anim;
    if (a != null && !a.finished) a.cancelled = true;
    _anim = null;
  }

  void animate(RrAnim next, double now) {
    final previous = _anim;
    previous?.cancelled = true;
    if (next.current == value && !next.higherOrder) {
      _anim = null;
      return;
    }
    next.start(value, now, previous);
    _anim = next;
    _step(now);
  }

  bool get active => _anim != null && !_anim!.finished && !_anim!.cancelled;

  bool tick(double now) {
    _step(now);
    final changed = _dirty;
    _dirty = false;
    return changed;
  }

  void _step(double now) {
    final a = _anim;
    if (a == null || a.finished || a.cancelled) return;
    final old = value;
    final done = a.frame(now);
    value = a.current ?? value;
    if (done) a.finished = true;
    _dirty = _dirty || old != value;
  }
}

// MARK: maths

abstract final class RrMath {
  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.min(math.max(x, lo), hi);
  static double wrap(double x, [double n = 7]) => ((x % n) + n) % n;
  static int index(double x) => wrap((x + .5).floorToDouble()).toInt();
  static double offset(int i, double scroll) => wrap(i - scroll + 3.5) - 3.5;
  static double smooth(double x) {
    final c = clamp(x);
    return c * c * (3 - 2 * c);
  }

  static double ramp(double x, List<double> values) {
    final a = clamp(x, 0, values.length - 1.0);
    final i = math.min(a.toInt(), values.length - 2);
    return values[i] + (values[i + 1] - values[i]) * smooth(a - i);
  }

  static double out(double x) {
    final u = 1 - clamp(x);
    return 1 - u * u * u * u;
  }

  static double inOut(double x) {
    final c = clamp(x);
    return c < .5 ? 4 * c * c * c : 1 - math.pow(-2 * c + 2, 3) / 2;
  }

  static int tier(int count) =>
      (count >= 3 ? 1 : 0) + (count >= 5 ? 1 : 0) + (count >= 7 ? 1 : 0);
  static double arc(int count) => count >= 7
      ? 1
      : (count < 3 ? count / 3 : (count - (count < 5 ? 3 : 5)) / 2);
}

/// The comet's route: from the button up into the lens, once round it, and out over the top.
class RrPath {
  RrPath(Offset origin, Offset centre) {
    final xs = <double>[origin.dx], ys = <double>[origin.dy], ls = <double>[0];
    void add(double x, double y) {
      final l =
          ls.last +
          math.sqrt(
            (x - xs.last) * (x - xs.last) + (y - ys.last) * (y - ys.last),
          );
      xs.add(x);
      ys.add(y);
      ls.add(l);
    }

    void curve(Offset a, Offset c, Offset b) {
      for (var i = 1; i <= 120; i++) {
        final u = i / 120, m = 1 - u;
        add(
          m * m * a.dx + 2 * m * u * c.dx + u * u * b.dx,
          m * m * a.dy + 2 * m * u * c.dy + u * u * b.dy,
        );
      }
    }

    final join = Offset(centre.dx - 42, centre.dy);
    curve(
      origin,
      Offset(join.dx, join.dy + math.max((origin.dy - centre.dy) * .5, 50.4)),
      join,
    );
    launchLength = ls.last;
    for (var i = 1; i <= 120; i++) {
      final a = math.pi + i / 120 * math.pi * 2;
      add(
        i == 120 ? join.dx : centre.dx + 42 * math.cos(a),
        i == 120 ? join.dy : centre.dy + 42 * math.sin(a),
      );
    }
    orbitEnd = ls.last;
    curve(
      join,
      Offset(join.dx, centre.dy - 63),
      Offset(centre.dx, centre.dy - 69),
    );
    length = ls.last;
    launch = 2 * launchLength / 1.75;
    orbit = 2 * (orbitEnd - launchLength) / 1.55;
    sling = 2 * (length - orbitEnd) / 1.1;
    _x = xs;
    _y = ys;
    _l = ls;
  }

  late final List<double> _x, _y, _l;
  late final double launchLength, orbitEnd, length, launch, orbit, sling;
  double get total => launch + orbit + sling;
  Offset get origin => Offset(_x[0], _y[0]);

  double distance(double time) {
    final t = RrMath.clamp(time, 0, total);
    if (t < launch) return 1.3 * t - .85 * t * t / (2 * launch);
    if (t < launch + orbit) {
      final u = t - launch;
      return launchLength + .45 * u + .65 * u * u / (2 * orbit);
    }
    final u = t - launch - orbit;
    return orbitEnd + 1.1 * u - 1.1 * u * u / (2 * sling);
  }

  /// The point at progress [u] (0…1), written into [out] as (x, y).
  void at(double u, List<double> out) {
    final d = distance(u * total);
    var lo = 0, hi = _l.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (_l[mid] < d) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final f = (d - _l[lo]) / (_l[hi] - _l[lo]);
    out[0] = _x[lo] + (_x[hi] - _x[lo]) * f;
    out[1] = _y[lo] + (_y[hi] - _y[lo]) * f;
  }
}

// MARK: data

class RrFriend {
  const RrFriend(this.name, this.color, this.lamps);
  final String name;
  final int color;
  final List<int> lamps;

  static const all = [
    RrFriend('Mika', 0xFF8A3D, [0xFF8A3D, 0xFF2E7E, 0x5B2EFF]),
    RrFriend('Juno', 0x7BE0B0, [0x7BE0B0, 0x19B8FF, 0x2E5BFF]),
    RrFriend('Otto', 0x8B9CFF, [0x8B9CFF, 0xB44DFF, 0x1E9BFF]),
    RrFriend('Nori', 0xFF8FC7, [0xFF8FC7, 0xFF6A3D, 0x8A3DFF]),
    RrFriend('Pim', 0x6EC6FF, [0x6EC6FF, 0x5B5BFF, 0x19D9C0]),
    RrFriend('Zuzu', 0xFFD966, [0xFFAE2B, 0xFF7A1F, 0xFF2E7E]),
    RrFriend('Rafa', 0xC7A6FF, [0xC7A6FF, 0xFF5CC8, 0x3D6BFF]),
  ];

  /// The friend colour (or one of its three lamps) blended at a fractional [scroll], 0…1 channels.
  static void blend(double scroll, List<double> out, [int lamp = -1]) {
    final at = RrMath.wrap(scroll);
    final i = at.toInt();
    final t = at - i;
    int hex(int k) {
      final f = all[k % 7];
      return lamp < 0 ? f.color : f.lamps[lamp];
    }

    final a = hex(i), b = hex(i + 1);
    for (var c = 0; c < 3; c++) {
      final s = 16 - 8 * c;
      out[c] = (((a >> s) & 255) * (1 - t) + ((b >> s) & 255) * t) / 255;
    }
  }
}

abstract final class RrCopy {
  static const title = 'Refer friends';
  static const subtitle = 'Invite friends to earn reward points.';
  static const hint = 'Drag the row to look at a friend.';
  static const refer = 'Refer friends now';
  static const reset = 'Start over';
  static const invite = 'Invite';
  static const friends = 'Friends';
  static const unjoined = 'Not invited yet';
  static const shortUnjoined = 'Not invited';
  static const joined = 'Joined · +25 points';
  static String rewardNote(int n) => '$n of 3 rewards';
  static String rewards(int n) => 'Rewards: $n of 3 unlocked';
  static String points(int n) => '$n points';
  static String friend(String name, bool joined, int n) =>
      '$name, ${joined ? 'joined' : 'not invited yet'}, $n of 7';
}

TextStyle rrStyle(
  double size,
  FontWeight weight, {
  Color color = const Color(0xFFFFFFFF),
  double? line,
  double tracking = 0,
  bool tabular = false,
}) => typeStyle(
  size,
  color,
  weight: weight,
  lineHeight: line,
  kerning: tracking,
  tabular: tabular,
);

double _lines(String text, TextStyle style, double width) => math
    .max(
      1,
      textPainter(
        text,
        style,
        width: math.max(width, 1),
      ).computeLineMetrics().length,
    )
    .toDouble();

/// The card's measured layout (Yoga's numbers in the source), for a card [width].
class RrLayout {
  RrLayout(this.width) {
    stacked = width - 48 < 152 + 12 + 126;
    copyWidth = math.min(180, stacked ? width - 48 : width - 48 - 12 - 126);
    titleHeight =
        _lines(
          RrCopy.title,
          rrStyle(26, FontWeight.w700, tracking: -.5),
          copyWidth,
        ) *
        32;
    subtitleHeight =
        _lines(RrCopy.subtitle, rrStyle(16, FontWeight.w400), copyWidth) * 24;
    copyHeight = titleHeight + 4 + subtitleHeight;
    headerHeight = stacked
        ? copyHeight + 12 + 36
        : math.max(copyHeight, 39 + 16);
    railTop = 24 + headerHeight + 20;
    lensY = railTop + 112;
    footerTop = railTop + 212;
    final label = rrStyle(16, FontWeight.w500, tracking: -.2);
    final a = textPainter(RrCopy.refer, label).width,
        b = textPainter(RrCopy.reset, label).width;
    buttonWidth = math.min(
      width - 48,
      2 * ((math.max(a, b) + 48) / 2).ceilToDouble(),
    );
    final h =
        math.max(
          _lines(RrCopy.refer, label, buttonWidth - 48),
          _lines(RrCopy.reset, label, buttonWidth - 48),
        ) *
        22;
    buttonHeight = math.max(48, 2 * ((h + 24) / 2).ceilToDouble());
    height = footerTop + buttonHeight + 24;
    actionWidth = math.max(
      44,
      2 *
          ((textPainter(RrCopy.invite, rrStyle(14, FontWeight.w600)).width +
                      24) /
                  2)
              .ceilToDouble(),
    );
    actionX = width - 44 - actionWidth / 2;
    markX = stacked ? 24 : width - 24 - 126;
    markY = stacked ? 24 + copyHeight + 12 + 18 : 40;
    digitAdvance =
        2 *
        (textPainter('0', rrStyle(30, FontWeight.w700, tabular: true)).width /
                2)
            .ceilToDouble();
  }

  final double width;
  late final bool stacked;
  late final double copyWidth,
      titleHeight,
      subtitleHeight,
      copyHeight,
      headerHeight,
      railTop,
      lensY,
      footerTop;
  late final double buttonWidth,
      buttonHeight,
      height,
      actionWidth,
      actionX,
      markX,
      markY,
      digitAdvance;
  Offset get origin => Offset(width / 2, footerTop + buttonHeight / 2);
  Offset get centre => Offset(width / 2, lensY);

  double textHeight(String text, double size, double line, double w) =>
      _lines(text, rrStyle(size, FontWeight.w400), w) * line;
}
