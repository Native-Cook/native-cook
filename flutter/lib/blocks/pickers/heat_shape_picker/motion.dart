import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart' show Color;

/// One shape of the body of light: superellipse exponent p, lobe cut c, size k, turn phi, heat h (ramp phase).
class HeatShapePickerPose {
  HeatShapePickerPose(this.p, this.c, this.k, this.phi, this.h);
  double p, c, k, phi, h;

  void set(HeatShapePickerPose o) {
    p = o.p;
    c = o.c;
    k = o.k;
    phi = o.phi;
    h = o.h;
  }
}

/// Swift's HeatShapePickerModel: the four modes, the outline function and the colour ramp.
abstract final class HeatShapePickerModel {
  static const double loop = 8;
  static const names = ['Boost', 'Warm', 'Eco', 'Breeze'];
  static const captions = [
    'Full power for ten minutes',
    'Steady 22° through the evening',
    'Holds 18° and saves energy',
    'Fan only, no heat',
  ];
  static final modes = [
    HeatShapePickerPose(.62, 0, 1.16, 0, .50),
    HeatShapePickerPose(2, 0, .96, math.pi / 4, 1.25),
    HeatShapePickerPose(4.6, 0, .92, math.pi / 2, 2),
    HeatShapePickerPose(2.6, .26, 1.04, 3 * math.pi / 4, 2.75),
    HeatShapePickerPose(.62, 0, 1.16, math.pi, 3.50),
  ];

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double mix(double a, double b, double m) => a + (b - a) * m;
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double ease(double x) {
    final u = clamp(x);
    return u < .5 ? 4 * u * u * u : 1 - math.pow(2 - 2 * u, 3) / 2;
  }

  static double out(double x) => 1 - math.pow(1 - clamp(x), 3).toDouble();
  static double back(double x) {
    final u = clamp(x) - 1;
    return 1 + 2.2 * u * u * u + 1.2 * u * u;
  }

  static double spring(double age, double response, double damping) {
    if (age <= 0) return 0;
    final w = 2 * math.pi / response, wd = w * math.sqrt(1 - damping * damping);
    final v =
        1 -
        math.exp(-damping * w * age) *
            (math.cos(wd * age) + damping * w / wd * math.sin(wd * age));
    return mix(v, 1, smooth((age - 1.0) / .2));
  }

  static void interpolate(
    HeatShapePickerPose a,
    HeatShapePickerPose b,
    double m,
    HeatShapePickerPose out,
  ) {
    out
      ..p = math.exp(mix(math.log(a.p), math.log(b.p), m))
      ..c = mix(a.c, b.c, m)
      ..k = mix(a.k, b.k, m)
      ..phi = mix(a.phi, b.phi, m)
      ..h = mix(a.h, b.h, m);
  }

  /// The only outline function. [wobble] false disables the wobble (glyphs and reduced motion).
  static double radius(
    double theta,
    HeatShapePickerPose pose,
    double t, {
    bool wobble = true,
  }) {
    final a = theta - pose.phi;
    final ca = math.cos(a), sa = math.sin(a);
    final ac = math.sqrt(ca * ca + .004), ass = math.sqrt(sa * sa + .004);
    final p = pose.p;
    final rp = math.pow(math.pow(ac, p) + math.pow(ass, p), -1 / p);
    final lobe = 1 - pose.c * math.pow(1 - math.sin(2 * a).abs(), 2.2);
    final tau = 2 * math.pi * t / loop;
    final wob = wobble
        ? 1 +
              .018 * math.sin(3 * theta + 2 * tau) +
              .012 * math.sin(5 * theta - 3 * tau + 1.7)
        : 1.0;
    return 110 * pose.k * rp * lobe * wob;
  }

  static const _rampAt = [0, .12, .25, .38, .50, .62, .78, .90, 1.0];
  static const _rampHex = [
    0x2B2BE8,
    0x14051F,
    0xE3210B,
    0xFF7A1A,
    0xFFD75A,
    0xFFFFFF,
    0xC9C4FF,
    0x6A63FF,
    0x2B2BE8,
  ];

  static Color color(int hex, [double alpha = 1]) =>
      Color((hex & 0xFFFFFF) | ((clamp(alpha) * 255).round() << 24));

  static Color ramp(double value, [double alpha = 1]) {
    final x = value - value.floorToDouble();
    var j = 7;
    for (var i = 0; i < 8; i++) {
      if (x < _rampAt[i + 1]) {
        j = i;
        break;
      }
    }
    final a = _rampAt[j], b = _rampAt[j + 1], m = (x - a) / (b - a);
    final ca = _rampHex[j], cb = _rampHex[j + 1];
    double ch(int shift) =>
        mix(
          ((ca >> shift) & 255).toDouble(),
          ((cb >> shift) & 255).toDouble(),
          m,
        ) /
        255;
    return Color.from(
      alpha: clamp(alpha),
      red: ch(16),
      green: ch(8),
      blue: ch(0),
    );
  }
}

typedef _M = HeatShapePickerModel;

/// What one frame shows (Swift's HeatShapePickerFrame), filled in place.
class HeatShapePickerFrame {
  final pose = HeatShapePickerPose(.62, 0, 1.16, 0, .5);

  /// Up to three layers of light (reduced motion crossfades), each a pose and an opacity.
  final layers = [
    HeatShapePickerPose(.62, 0, 1.16, 0, .5),
    HeatShapePickerPose(.62, 0, 1.16, 0, .5),
    HeatShapePickerPose(.62, 0, 1.16, 0, .5),
  ];
  final opacity = Float64List(3);
  int layerCount = 1;
  double time = 0, morph = 0, glow = 1, ring = 0;
  int selected = 0;
  final labels = Float64List(4),
      labelY = Float64List(4),
      chips = Float64List(4);

  void copy(HeatShapePickerFrame o) {
    pose.set(o.pose);
    for (var i = 0; i < 3; i++) {
      layers[i].set(o.layers[i]);
      opacity[i] = o.opacity[i];
    }
    layerCount = o.layerCount;
    time = o.time;
    morph = o.morph;
    glow = o.glow;
    ring = o.ring;
    selected = o.selected;
    for (var i = 0; i < 4; i++) {
      labels[i] = o.labels[i];
      labelY[i] = o.labelY[i];
      chips[i] = o.chips[i];
    }
  }

  /// The autoplay frame at [time] (Swift's `automatic`).
  void automatic(double time, {required bool reduced}) {
    final t = math.max(0.0, time) % _M.loop;
    final i = (t / 2).floor(), next = (i + 1) % 4, s = t - i * 2;
    final u = _M.seg(s, 1.1, 2), m = _M.ease(u);
    this.time = t;
    selected = s < 1.55 ? i : next;
    ring = _M.mix(
      i.toDouble(),
      next.toDouble(),
      reduced ? _M.seg(s, 1.25, 1.75) : _M.back(_M.seg(s, 1.25, 1.75)),
    );
    final chip = _M.seg(s, 1.45, 1.65);
    for (var k = 0; k < 4; k++) {
      chips[k] = labels[k] = labelY[k] = 0;
    }
    chips[i] = 1 - chip;
    chips[next] = chip;
    morph = 0;
    glow = 1;
    if (reduced) {
      final fade = _M.smooth(_M.seg(s, 1.55, 1.85));
      pose.set(_M.modes[selected]);
      layers[0].set(_M.modes[i]);
      layers[1].set(_M.modes[next]);
      opacity[0] = 1 - fade;
      opacity[1] = fade;
      layerCount = 2;
      labels[i] = 1 - fade;
      labels[next] = fade;
      return;
    }
    _M.interpolate(_M.modes[i], _M.modes[i + 1], m, pose);
    if (s < 1.1) {
      pose.k *= 1 + .022 * math.sin(2 * math.pi * s / 1.1);
      pose.h += .045 * math.sin(2 * math.pi * s / 1.1);
    } else {
      final double scale;
      if (u < .28) {
        scale = _M.mix(1, .90, _M.smooth(u / .28));
      } else if (u < .72) {
        scale = _M.mix(.90, 1.07, _M.smooth((u - .28) / .44));
      } else {
        scale = _M.mix(1.07, 1, _M.smooth((u - .72) / .28));
      }
      pose.k *= scale;
    }
    layers[0].set(pose);
    opacity[0] = 1;
    layerCount = 1;
    morph = m;
    glow = s < 1.1
        ? 1 + .08 * math.sin(math.pi * s)
        : 1 + .5 * math.sin(math.pi * m);
    final old = math.pow(_M.seg(s, 1.35, 1.55), 3).toDouble(),
        fresh = _M.out(_M.seg(s, 1.55, 1.85));
    labels[i] = 1 - old;
    labelY[i] = -10 * old;
    labels[next] = fresh;
    labelY[next] = 10 * (1 - fresh);
  }
}

/// A mode change or a released drag settling, from the frame that was on screen (Swift's transition).
class HeatShapePickerTransition {
  final source = HeatShapePickerFrame();
  int target = 0;
  double at = 0;
  bool settling = false;
  final _end = HeatShapePickerPose(0, 0, 0, 0, 0);

  void start(
    HeatShapePickerFrame from,
    int target,
    double at, {
    bool settling = false,
  }) {
    source.copy(from);
    this.target = target;
    this.at = at;
    this.settling = settling;
  }

  void frame(double now, bool reduced, HeatShapePickerFrame f) {
    final age = math.max(0.0, now - at), fade = _M.smooth(age / .3);
    f.copy(source);
    final end = _end..set(_M.modes[target]);
    if (settling) {
      end.h += (source.pose.h - end.h).roundToDouble();
      end.phi +=
          ((source.pose.phi - end.phi) / (math.pi / 2)).roundToDouble() *
          (math.pi / 2);
    } else {
      while (end.h < source.pose.h) {
        end.h += 1;
      }
      while (end.phi < source.pose.phi) {
        end.phi += math.pi;
      }
    }
    final m = reduced ? fade : _M.spring(age, .55, .68);
    f.selected = target;
    _M.interpolate(source.pose, end, m, f.pose);
    f.time = _M.mix(source.time, target * 2.0, _M.smooth(age / 1.2));
    f.morph = reduced
        ? 0
        : settling
        ? _M.mix(source.morph, 0, fade)
        : _M.clamp(m);
    f.glow =
        _M.mix(source.glow, 1, fade) +
        (reduced || settling ? 0 : .5 * math.sin(math.pi * f.morph));
    if (reduced) {
      f.pose.set(end);
      // Fade the old layers out and the new pose in; merge it with an old layer of the same shape.
      var n = 0;
      var merged = false;
      for (var i = 0; i < source.layerCount; i++) {
        final o = source.opacity[i] * (1 - fade);
        if (_same(source.layers[i], end)) {
          f.layers[n].set(end);
          f.opacity[n++] = o + fade;
          merged = true;
        } else if (o > .001) {
          f.layers[n].set(source.layers[i]);
          f.opacity[n++] = o;
        }
      }
      if (!merged && n < 3) {
        f.layers[n].set(end);
        f.opacity[n++] = fade;
      }
      f.layerCount = n;
    } else {
      if (!settling) f.pose.k *= 1 + .8 * math.max(0, m - 1);
      final heatTime = math.max(0.0, age - .9);
      f.pose.h += .045 * math.sin(2 * math.pi * heatTime / 1.1);
      f.layers[0].set(f.pose);
      f.opacity[0] = 1;
      f.layerCount = 1;
    }
    final ring = reduced ? fade : _M.spring(age, .4, .72);
    f.ring = _M.mix(source.ring, target.toDouble(), ring);
    for (var i = 0; i < 4; i++) {
      final to = i == target ? 1.0 : 0.0;
      f.chips[i] = _M.mix(source.chips[i], to, _M.clamp(age / .2));
      f.labels[i] = _M.mix(source.labels[i], to, fade);
      f.labelY[i] = reduced
          ? 0
          : i == target
          ? _M.mix(
              source.labels[i] > 0 ? source.labelY[i] : 10,
              0,
              _M.out(age / .3),
            )
          : source.labelY[i] - 10 * fade;
    }
  }

  static bool _same(HeatShapePickerPose p, HeatShapePickerPose q) {
    final dh = p.h - q.h;
    return (p.p - q.p).abs() + (p.c - q.c).abs() + (p.k - q.k).abs() < 1e-5 &&
        math.sin(2 * (p.phi - q.phi)).abs() < 1e-5 &&
        (dh - dh.roundToDouble()).abs() < 1e-5;
  }
}

/// An event-retargeted analytical spring; no position is integrated per frame.
class HeatShapePickerSpring {
  double from = 0,
      target = 0,
      velocity = 0,
      at = 0,
      response = .5,
      damping = .5;

  bool moving(double now) =>
      now - at < 1.4 && (from != target || velocity != 0);

  double value(double now) => _state(now, false);

  double _state(double now, bool speed) {
    final age = math.max(0.0, now - at);
    if (age >= 1.4) return speed ? 0 : target;
    final w = 2 * math.pi / response,
        a = damping * w,
        b = w * math.sqrt(1 - damping * damping);
    final d = from - target, k = (velocity + a * d) / b, e = math.exp(-a * age);
    final tail = 1 - _M.smooth((age - 1.2) / .2);
    if (!speed)
      return target +
          e * (d * math.cos(b * age) + k * math.sin(b * age)) * tail;
    return e *
        ((k * b - a * d) * math.cos(b * age) +
            (-d * b - a * k) * math.sin(b * age)) *
        tail;
  }

  void retarget(double v, double now, {bool releasing = false}) {
    final x = _state(now, false), s = _state(now, true);
    from = x;
    velocity = s;
    target = v;
    at = now;
    response = releasing ? .5 : .35;
    damping = releasing ? .5 : .68;
  }
}

/// Screen layout on the 393 x 852 design (Swift's HeatShapePickerLayout).
class HeatShapePickerLayout {
  const HeatShapePickerLayout(this.width, this.height, this.top, this.bottom);
  final double width, height, top, bottom;
  double get sx => width / 393;
  double get sy => height / 852;
  double get shift => math.max(0, top - 59) - math.max(0, bottom - 34);
  double x(double v) => v * sx;
  double y(double v) => v * sy + shift;
  double get cx => width / 2;
  double get cy => y(372);
}
