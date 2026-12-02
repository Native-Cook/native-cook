import 'dart:math' as math;

/// One card: size, corner, rest position, tilt, landing bump and shadow colour.
class TcrCard {
  const TcrCard(
    this.name,
    this.w,
    this.h,
    this.r,
    this.x,
    this.y,
    this.tilt,
    this.bump,
    this.shadow,
  );
  final String name;
  final double w, h, r, x, y, tilt, bump;
  final int shadow;
}

const tcrCards = [
  TcrCard('Food', 250, 286, 14, 163, 342, -5, 1.8, 0xC2410C),
  TcrCard('Water', 228, 290, 20, 255, 367, 11, 2.2, 0x12302D),
  TcrCard('Weight', 222, 270, 20, 205, 362, -6, 1.8, 0x0B0C0E),
  TcrCard('Activity', 300, 300, 16, 201, 359, 0, 2, 0x2A251B),
];

/// The deck's state at one moment: scripted ([TcrMotion.frame]) or live (the driver).
class TcrDeck {
  double pos = 0,
      peek = 0,
      drop = 0,
      ant = 0,
      bump = 0,
      rate = 0,
      clock = 0,
      spin = 0,
      press = 0,
      nod = 0;
  int bumpIndex = -1;
  bool live = false;
  final reveal = List<double>.filled(4, 0);

  void clear() {
    pos = peek = drop = ant = bump = rate = clock = spin = press = nod = 0;
    bumpIndex = -1;
    live = false;
    reveal.fillRange(0, 4, 0);
  }
}

/// Where one card is drawn this frame.
class TcrPose {
  int role = 0;
  double x = 0,
      y = 0,
      rotation = 0,
      scale = 1,
      alpha = 1,
      blur = 0,
      streak = 0,
      reveal = 0;
  double rx = 0, blurAngle = 0, y0 = 0, lift = 0;
  bool visible = true;
}

/// TumbleCardRoutineMotion: the 9 s script and the poses.
abstract final class TcrMotion {
  static const loop = 9.0;
  static const rest = [0.35, 2.1, 5.4, 7.45];

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp((t - a) / (b - a));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double out(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double wrap(double x) => ((x % loop) + loop) % loop;

  static double bezier(double x1, double y1, double x2, double y2, double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    final cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
    final cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
    var lo = 0.0, hi = 1.0, u = x;
    for (var i = 0; i < 30; i++) {
      final v = ((ax * u + bx) * u + cx) * u;
      if ((v - x).abs() < 0.000001) break;
      if (v < x) {
        lo = u;
      } else {
        hi = u;
      }
      u = (lo + hi) / 2;
    }
    return ((ay * u + by) * u + cy) * u;
  }

  static double spring(
    double t,
    double from,
    double to,
    double velocity,
    double damping,
    double stiffness,
  ) {
    if (t <= 0) return from;
    final w = math.sqrt(stiffness), z = damping / (2 * w), x = from - to;
    if (z < 1) {
      final wd = w * math.sqrt(1 - z * z);
      return to +
          math.exp(-z * w * t) *
              (x * math.cos(wd * t) +
                  (velocity + z * w * x) / wd * math.sin(wd * t));
    }
    final s = math.sqrt(math.max(0, z * z - 1)),
        r1 = -w * (z - s),
        r2 = -w * (z + s);
    if ((r2 - r1).abs() < 0.000001)
      return to + math.exp(-w * t) * (x + (velocity + w * x) * t);
    final c2 = (velocity - r1 * x) / (r2 - r1);
    return to + (x - c2) * math.exp(r1 * t) + c2 * math.exp(r2 * t);
  }

  static final double pulsePeak = () {
    var m = 0.0;
    for (var i = 0; i < 1000; i++) {
      m = math.max(m, spring(i / 1000, 0, 0, 1, 15.1, 93.4));
    }
    return m;
  }();

  static double _peek = 0;

  /// The scripted deck position; the peek goes to [_peek].
  static double position(double t0) {
    final t = wrap(t0);
    double p;
    if (t < 0.8) {
      p = 0;
    } else if (t < 1.35) {
      p = bezier(0.05, 0.7, 0.1, 1, seg(t, 0.8, 1.35));
    } else if (t < 3.45) {
      p = 1;
    } else if (t < 4.15) {
      p =
          1 +
          mix(0.22, 0.55, 0.5 - 0.5 * math.cos(math.pi * seg(t, 3.45, 4.15)));
    } else if (t < 4.3) {
      p = 1.55;
    } else if (t < 4.58) {
      p = 1 + mix(0.55, 1, bezier(0.55, 0, 0.25, 1, seg(t, 4.3, 4.58)));
    } else if (t < 6.1) {
      p = 2;
    } else if (t < 6.65) {
      p = 2 + bezier(0.05, 0.7, 0.1, 1, seg(t, 6.1, 6.65));
    } else if (t < 7.7) {
      p = 3;
    } else if (t < 8.25) {
      p = 3 + bezier(0.05, 0.7, 0.1, 1, seg(t, 7.7, 8.25));
    } else {
      p = 4;
    }
    _peek = t >= 2.9 && t < 4.58 ? (t < 3.2 ? out(seg(t, 2.9, 3.2)) : 1) : 0;
    return p;
  }

  static const _drops = [1.35, 2.9, 4.58, 6.1, 6.65, 7.7, 8.25, 0.8];
  static const _ants = [0.7, 0.8, 0.8, 6.0, 6.1, 6.1, 7.6, 7.7, 7.7];
  static const _lands = [1.15, 4.45, 6.45, 8.05],
      _reveals = [8.05, 1.25, 4.45, 6.45];
  static const _left = [1.35, 4.58, 6.65, 8.25];

  /// The scripted deck at [t0], written into [d].
  static void frame(double t0, TcrDeck d) {
    final t = wrap(t0);
    d.clear();
    d.pos = position(t);
    d.peek = _peek;
    d.clock = t;
    for (var i = 0; i < _drops.length; i += 2) {
      final tau = wrap(t - _drops[i]);
      if (tau < wrap(_drops[i + 1] - _drops[i])) {
        d.drop = math.max(0, spring(tau, 182, 0, 0, 22.1, 157.9));
        break;
      }
    }
    for (var i = 0; i < _ants.length; i += 3) {
      final a = _ants[i], b = _ants[i + 1], s = _ants[i + 2];
      if (t >= a && t < s + 0.2)
        d.ant = out(seg(t, a, b)) * (1 - out(seg(t, s, s + 0.2)));
    }
    for (var i = 0; i < 4; i++) {
      final tau = wrap(t - _lands[i]);
      if (tau < 1.4) {
        d.bumpIndex = (i + 1) % 4;
        d.bump = spring(tau, 0, 0, 1, 15.1, 93.4) / pulsePeak;
      }
      final age = wrap(t - _reveals[i]);
      if (age <= wrap(_left[i] - _reveals[i])) d.reveal[i] = math.min(age, 0.8);
    }
    var delta = d.pos - position(t - 1 / 240);
    if (delta > 2) delta -= 4;
    if (delta < -2) delta += 4;
    d.rate = delta * 240;
  }

  static double _pow(double a, double b) => math.pow(a, b).toDouble();

  /// Card [i]'s pose in [d], written into [p].
  static void pose(int i, TcrDeck d, double top, double bottom, TcrPose p) {
    final c = tcrCards[i];
    final k = (d.pos + 0.000001).floor(),
        h = math.max(0.0, d.pos - k),
        role = ((i - k) % 4 + 4) % 4;
    final ha = math.max(h, 0.22 * d.peek),
        hf = math.max(0.0, (h - 0.22 * d.peek) / (1 - 0.22 * d.peek));
    final soft = d.peek * (1 - seg(hf, 0, 0.25)), dir = c.tilt < 0 ? -1.0 : 1.0;
    final bump = d.bumpIndex == i ? d.bump : 0.0,
        slot = 520 + bottom + 0.86 * c.h / 2,
        rest = c.y + top;
    p
      ..role = role
      ..x = c.x
      ..y = rest
      ..rotation = c.tilt
      ..scale = 1
      ..alpha = 1
      ..blur = 0
      ..streak = 0
      ..reveal = d.reveal[i]
      ..rx = 0
      ..blurAngle = 0
      ..y0 = 0
      ..lift = 0
      ..visible = true;
    if (role == 0) {
      p.x += dir * 18 * hf;
      p.y = rest - 520 * _pow(hf, 1.6) + 6 * d.ant - 5 * bump;
      p.rotation += dir * (38 * hf + 1.5 * d.ant + c.bump * bump);
      p.scale = (1 - 0.1 * hf) * (1 - 0.03 * soft);
      p.alpha = 1 - seg(hf, 0.7, 1);
      p.blur = 3 * soft;
      p.rx = 55 * _pow(hf, 0.9);
      p.lift = seg(hf, 0, 0.3);
      final idle = 1 - seg(hf, 0, 0.08),
          breath = math.sin(2 * math.pi * d.clock / (loop / 2));
      p.rotation += d.spin * seg(hf, 0.02, 0.25) + d.nod + 0.4 * breath * idle;
      p.y += 2 * math.sin(2 * math.pi * d.clock / (loop / 2) + 1.1) * idle;
      p.scale *= 1 - 0.03 * d.press;
      final rate = h > 0.22 * d.peek ? d.rate / (1 - 0.22 * d.peek) : 0.0;
      final climb = 520 * 1.6 * _pow(math.max(hf, 0.0001), 0.6) * rate;
      final speed = math.sqrt(18 * rate * 18 * rate + climb * climb);
      p.streak = math.min(math.max(0.043 * (speed - 240), 0), 64);
      p.blurAngle = math.atan2(-climb, dir * 18 * rate);
    } else if (role == 1) {
      final ky = _pow(ha, 1.15), ks = _pow(ha, 0.56);
      p.y = mix(slot + d.drop * (1 - ha) - 6 * d.ant, rest, ky) - 5 * bump;
      p.scale = mix(0.86, 1, ks);
      p.rotation = mix(c.tilt * 0.6, c.tilt, ks) + dir * c.bump * bump;
      p.blur = 11 * (1 - seg(ha, 0.2, 0.85));
      p.rx = -18 * (1 - ks);
      p.y0 = c.h * 0.7 * math.min(1, ha / 0.22);
      p.lift = 1 - seg(ha, 0.55, 1);
      p.visible = d.drop * (1 - ha) < 181;
    } else if (role == 2) {
      final drop = d.live ? 182 * (1 - seg(h, 0.4, 1)) : 182.0;
      p.y = slot + drop;
      p.scale = 0.86;
      p.rotation = c.tilt * 0.6;
      p.blur = 11;
      p.rx = -18;
      p.lift = 1;
      p.visible = drop < 181;
    } else {
      p.visible = false;
    }
  }
}
