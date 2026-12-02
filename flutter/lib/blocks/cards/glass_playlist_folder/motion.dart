import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show Matrix4;

typedef _M = GlassPlaylistFolderMotion;

/// The 8 s loop of Glass Playlist Folder (GlassPlaylistFolderMotion.swift): the cursor clicks, the
/// glass front swings open on its hinge, the covers rise and fan on staggered springs, the second
/// cover comes forward, and the folder closes again.
abstract final class GlassPlaylistFolderMotion {
  static const loop = 8.0;
  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double ease(double k) {
    final x = clamp(k);
    return x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  }

  /// The settled pose at loop time [time] (the source's pinned frame).
  static void at(double time, GlassPlaylistFolderFrame f) {
    final t = math.max(0.0, time % loop);
    f.t = t;
    f.s.settle(t >= 2 && t < 5.35 ? 1 : 0);
    f.s.lift = f.s.liftTarget = t >= 3.4 && t < 4.7 ? 1 : 0;
    f.dragging = false;
    f.press = 0;
  }

  // ---- matrices (row-major like the source, applied to column vectors)

  static Matrix4 _rowMajor(List<double> m) => Matrix4(
    m[0],
    m[4],
    m[8],
    m[12], //
    m[1],
    m[5],
    m[9],
    m[13],
    m[2],
    m[6],
    m[10],
    m[14],
    m[3],
    m[7],
    m[11],
    m[15],
  );

  static Matrix4 translate(double x, [double y = 0, double z = 0]) =>
      Matrix4.translationValues(x, y, z);
  static Matrix4 scale(double s) => Matrix4.diagonal3Values(s, s, 1);
  static Matrix4 rotate(int axis, double degrees) {
    final a = degrees * math.pi / 180;
    return axis == 0
        ? Matrix4.rotationX(a)
        : (axis == 1 ? Matrix4.rotationY(a) : Matrix4.rotationZ(a));
  }

  /// The folder's camera: perspective 1/760, turned -20 deg about y and 12 deg about x, x1.14.
  static Matrix4 base(double cx, double cy) {
    final p = _rowMajor([
      1,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      -1 / 760,
      1,
    ]);
    return translate(cx, cy)
      ..multiply(p)
      ..multiply(rotate(1, -20))
      ..multiply(rotate(0, 12))
      ..multiply(scale(1.14));
  }
}

/// The folder's springs, stepped at 240 Hz (GlassPlaylistFolderMotion.Springs).
class GlassPlaylistFolderSprings {
  double open = 0, ov = 0, target = 0, changedAt = -10;
  final covers = Float64List(4), cv = Float64List(4);
  double lift = 0, lv = 0, liftTarget = 0;
  int hovered = 1;

  void settle(double v) {
    open = target = v;
    ov = 0;
    covers.fillRange(0, 4, v);
    cv.fillRange(0, 4, 0);
    changedAt = -10;
    lift = lv = liftTarget = 0;
    hovered = 1;
  }

  void setTarget(double v, double now) {
    if (target == v) return;
    target = v;
    changedAt = now;
  }

  void step(double dt, double now) {
    final n = math.max(1, (dt / (1 / 240)).ceil());
    final h = dt / n;
    for (var s = 0; s < n; s++) {
      ov += ((target - open) * 190 - ov * 19) * h;
      open += ov * h;
      for (var i = 0; i < 4; i++) {
        final order = target == 1 ? i : 3 - i;
        final live = now - changedAt > .05 + order * .06 ? target : 1 - target;
        cv[i] += ((live - covers[i]) * 150 - cv[i] * 13.5) * h;
        covers[i] += cv[i] * h;
      }
      lv += ((liftTarget - lift) * 230 - lv * 20) * h;
      lift += lv * h;
    }
  }

  bool get moving {
    var sum =
        (open - target).abs() + ov.abs() + (lift - liftTarget).abs() + lv.abs();
    for (var i = 0; i < 4; i++) {
      sum += (covers[i] - target).abs() + cv[i].abs();
    }
    return sum > .00001;
  }
}

class GlassPlaylistFolderFrame {
  double t = 0, press = 0;
  final s = GlassPlaylistFolderSprings();
  bool dragging = false;
}

/// Reanimated 4's duration spring for the Play button's press, value and velocity in closed form.
class GlassPlaylistFolderPress {
  double value = 0, velocity = 0;
  double _at = 0, _start = 0, _aim = 0, _k = 0, _z = 1, _v0 = 0, _e0 = 0;
  bool inFlight = false;

  void to(double aim, double duration, double damping, double now) {
    _start = value;
    _aim = aim;
    _at = now;
    _z = damping;
    _v0 = velocity;
    final x = _start - aim, v = _v0, settling = duration * 1.5;
    double fraction(double k) {
      final w = math.sqrt(k / 4) * damping;
      final e = math.exp(-w * settling);
      final position = (x + (v + x * w) * settling) * e;
      final vel = -w * position + (v + x * w) * e;
      final initial = .5 * k * x * x + 2 * v * v;
      return initial == 0
          ? 0
          : (.5 * k * position * position + 2 * vel * vel) / initial - 6e-9;
    }

    var low = 2.220446049250313e-16, high = 8000.0;
    final direction = fraction(high) >= fraction(low) ? 1.0 : -1.0;
    var mid = (low + high) / 2;
    for (var count = 100; fraction(mid).abs() > 6e-12 && count > 0; count--) {
      if (fraction(mid) * direction < 0) {
        low = mid;
      } else {
        high = mid;
      }
      mid = (low + high) / 2;
    }
    _k = mid;
    _e0 = .5 * mid * x * x;
    inFlight = true;
  }

  void step(double now) {
    if (!inFlight) return;
    final z = _z, w = math.sqrt(_k / 4), t = math.max(0.0, now - _at);
    final x = _start - _aim;
    if (z < 1) {
      final wd = w * math.sqrt(1 - z * z);
      final b = (_v0 + z * w * x) / wd, e = math.exp(-z * w * t);
      value = _aim + e * (x * math.cos(wd * t) + b * math.sin(wd * t));
      velocity =
          e *
          ((-z * w * x + b * wd) * math.cos(wd * t) +
              (-z * w * b - x * wd) * math.sin(wd * t));
    } else {
      final b = _v0 + w * x, e = math.exp(-w * t);
      value = _aim + (x + b * t) * e;
      velocity = (b - w * (x + b * t)) * e;
    }
    final energy =
        .5 * _k * math.pow(value - _aim, 2) + 2 * velocity * velocity;
    if (_e0 == 0 || energy / _e0 <= 6e-9) {
      value = _aim;
      velocity = 0;
      inFlight = false;
    }
  }

  void set(double v) {
    value = v;
    velocity = 0;
    inFlight = false;
  }
}

/// The cursor's path over the loop: (x, y, press).
(double, double, double) glassPlaylistFolderCursor(
  double t,
  double cx,
  double cy,
) {
  final a = _M.ease(_M.seg(t, 1.1, 2));
  final hover = _M.ease(_M.seg(t, 2.9, 3.4));
  final leave = _M.ease(_M.seg(t, 5, 5.7));
  final home = _M.ease(_M.seg(t, 5.7, 6.8));
  var x = _M.mix(cx + 112, cx + 40, a), y = _M.mix(cy + 196, cy + 50, a);
  x = _M.mix(x, cx - 4, hover);
  y = _M.mix(y, cy - 140, hover);
  x = _M.mix(x, cx + 150, leave);
  y = _M.mix(y, cy + 90, leave);
  x = _M.mix(x, cx + 112, home);
  y = _M.mix(y, cy + 196, home);
  final press = t >= 1.92 && t < 2.22
      ? math.sin(_M.seg(t, 1.92, 2.22) * math.pi)
      : 0.0;
  return (x, y, press);
}
