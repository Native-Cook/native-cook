import 'dart:math' as math;

/// TrophyFanCaseMotion: four card bodies on springs integrated at a fixed step, steered by a script
/// of wants (fan out, scrub a focus across the hand, lift the second card and turn it, close).
abstract final class TfcMotion {
  static const loop = 8.0;
  static const count = 4;
  static const width = 150.0;
  static const height = 228.0;
  static const clear = 190.0;
  static const pass = 172.0;
  static const drop = 70.0;
  static const fixedStep = 1.0 / 120;

  static double clamp01(double x) => math.max(0, math.min(1, x));
  static double mix(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double k) {
    final x = clamp01(k);
    return x * x * (3 - 2 * x);
  }

  static void script(double t, TfcWant out) {
    final k = clamp01((t - 1.5) / (2.6 - 1.5));
    final scrubbing = t >= 1.5 - 0.1 && t < 2.6 + 0.25;
    out
      ..spread = t >= 0.45 && t < 6.45 ? 1 : 0
      ..focus = scrubbing ? mix(-0.4, 3.4, smooth(k)) : -9
      ..focusOn = scrubbing ? 1 : 0
      ..sel = t >= 2.85 && t < 5.25 ? 1 : -1;
  }

  /// The resting pose of card [i]; written into [out] (no allocation per frame).
  static void home(
    int i,
    double spread,
    double focus,
    double focusOn,
    TfcLayout l,
    TfcPose out,
  ) {
    final c = i - 1.5;
    final a = c * 11 * spread;
    final rad = a * math.pi / 180;
    final lift = focusOn * math.max(0, 1 - (focus - i).abs() * 1.5);
    out
      ..x = l.cx + mix(c * 5, 520 * math.sin(rad), spread)
      ..y =
          l.fy + mix(c.abs() * 3, 520 * (1 - math.cos(rad)), spread) - 24 * lift
      ..r = mix(c * 1.6, a, spread)
      ..s = mix(0.97, 1, spread) * (1 + 0.04 * lift);
  }

  static double _sp = 0, _sv = 0;

  /// Semi-implicit Euler at 240 Hz, as the source; the result is in [_sp], [_sv].
  static void spring(
    double p,
    double v,
    double target,
    double k,
    double z,
    double dt,
  ) {
    final c = 2 * math.sqrt(k) * z;
    final n = math.max(1, (dt / (1.0 / 240)).ceil());
    final h = dt / n;
    var x = p, vv = v;
    for (var i = 0; i < n; i++) {
      vv += (k * (target - x) - c * vv) * h;
      x += vv * h;
    }
    _sp = x;
    _sv = vv;
  }

  static void settle(TfcHand hd, TfcLayout l, [bool reduced = false]) {
    hd.reset();
    hd.spread = reduced ? 1 : 0;
    for (var i = 0; i < count; i++) {
      home(i, hd.spread, -9, 0, l, _pose);
      hd.cards[i]
        ..reset()
        ..x = _pose.x
        ..y = _pose.y
        ..r = _pose.r
        ..s = _pose.s;
    }
  }

  static final _pose = TfcPose();

  static void step(TfcHand hd, double dt, TfcWant want, TfcLayout l) {
    spring(hd.spread, hd.vspread, want.spread, 90, 0.85, dt);
    hd.spread = _sp;
    hd.vspread = _sv;
    if (want.focusOn > 0 && hd.focusOn < 0.02) {
      hd.focus = want.focus;
      hd.vfocus = 0;
    }
    if (want.focusOn > 0) {
      spring(hd.focus, hd.vfocus, want.focus, 260, 1, dt);
      hd.focus = _sp;
      hd.vfocus = _sv;
    }
    spring(hd.focusOn, hd.vfocusOn, want.focusOn, 220, 0.9, dt);
    hd.focusOn = _sp;
    hd.vfocusOn = _sv;
    hd.sel = want.sel;
    var away = hd.sel >= 0 || hd.held >= 0;
    for (final c in hd.cards) {
      if (c.ph == 1 || c.ph == 2 || c.ph == 3) away = true;
    }
    final p = _pose;
    for (var i = 0; i < count; i++) {
      final b = hd.cards[i];
      home(i, hd.spread, hd.focus, hd.focusOn, l, p);
      if (hd.held == i) {
        if (b.ph != 2) b.ph = b.y < p.y - pass ? 2 : 1;
        if (dt > 0) {
          b.vx = b.vx * 0.5 + ((hd.hx - b.x) / dt) * 0.5;
          b.vy = b.vy * 0.5 + ((hd.hy - b.y) / dt) * 0.5;
        }
        b
          ..x = hd.hx
          ..y = hd.hy;
        spring(
          b.r,
          b.vr,
          math.max(-14, math.min(14, b.vx * 0.012)),
          300,
          0.8,
          dt,
        );
        b
          ..r = _sp
          ..vr = _sv;
        spring(b.s, b.vs, 1.08, 300, 0.8, dt);
        b
          ..s = _sp
          ..vs = _sv;
        continue;
      }
      if (hd.sel == i) {
        if (b.ph == 0 || b.ph == 4) {
          b.ph = 1;
        } else if (b.ph == 3) {
          b.ph = 2;
        }
      } else if (b.ph == 2) {
        b.ph = 3;
      } else if (b.ph == 1) {
        b.ph = 0;
      }
      if (b.ph == 1 && b.y < p.y - pass) b.ph = 2;
      if (b.ph == 3 &&
          (b.x - p.x).abs() < 24 &&
          b.f.abs() < 25 &&
          b.y < p.y - pass)
        b.ph = 4;
      if (b.ph == 4 && _hypot(b.x - p.x, b.y - p.y) < 3) b.ph = 0;

      var tx = p.x, ty = p.y, tr = p.r, ts = p.s, tf = 0.0, k = 150.0;
      if (b.ph == 1 || b.ph == 3) {
        ty = p.y - clear;
        tr = p.r * (b.ph == 1 ? 0.4 : 1);
        ts = 1.04;
        k = 170;
      } else if (b.ph == 2) {
        tx = l.cx;
        ty = l.sy;
        tr = 0;
        ts = l.big;
        k = 120;
        tf = _hypot(b.x - l.cx, b.y - l.sy) < 70 ? 180 : 0;
      } else if (away) {
        ty += drop;
        ts *= 0.92;
      }
      spring(b.x, b.vx, tx, k, 0.82, dt);
      b
        ..x = _sp
        ..vx = _sv;
      spring(b.y, b.vy, ty, k, 0.82, dt);
      b
        ..y = _sp
        ..vy = _sv;
      spring(b.r, b.vr, tr, k, 0.82, dt);
      b
        ..r = _sp
        ..vr = _sv;
      spring(b.s, b.vs, ts, k, 0.82, dt);
      b
        ..s = _sp
        ..vs = _sv;
      spring(b.f, b.vf, tf, 110, 0.86, dt);
      b
        ..f = _sp
        ..vf = _sv;
    }
  }

  static final _want = TfcWant();

  /// The hand at script time [t], replayed from rest at 120 Hz (the source's `at(t)`).
  static void at(double t, TfcLayout l, TfcHand out, [bool reduced = false]) {
    settle(out, l, reduced);
    var st = 0.0;
    while (st < t) {
      final d = math.min(fixedStep, t - st);
      script(st, _want);
      step(out, d, _want, l);
      st += d;
    }
  }

  static int cardAt(TfcHand hd, double x, double y) {
    final top = hd.top;
    for (var n = -1; n < 4; n++) {
      final i = n < 0 ? top : 3 - n;
      if (i < 0) continue;
      final b = hd.cards[i];
      final a = -b.r * math.pi / 180;
      final dx = x - b.x, dy = y - b.y;
      final lx = dx * math.cos(a) - dy * math.sin(a),
          ly = dx * math.sin(a) + dy * math.cos(a);
      if (lx.abs() < width / 2 * b.s && ly.abs() < height / 2 * b.s) return i;
    }
    return -1;
  }

  static double _hypot(double x, double y) => math.sqrt(x * x + y * y);
}

class TfcPose {
  double x = 0, y = 0, r = 0, s = 1;
}

class TfcBody {
  double x = 0, y = 0, r = 0, s = 1, f = 0;
  double vx = 0, vy = 0, vr = 0, vs = 0, vf = 0;

  /// 0 home; 1 rises behind neighbours; 2 free; 3 returns above; 4 slides behind.
  int ph = 0;

  void reset() {
    x = y = r = f = vx = vy = vr = vs = vf = 0;
    s = 1;
    ph = 0;
  }

  void copyFrom(TfcBody o) {
    x = o.x;
    y = o.y;
    r = o.r;
    s = o.s;
    f = o.f;
    vx = o.vx;
    vy = o.vy;
    vr = o.vr;
    vs = o.vs;
    vf = o.vf;
    ph = o.ph;
  }
}

class TfcHand {
  final cards = List.generate(
    TfcMotion.count,
    (_) => TfcBody(),
    growable: false,
  );
  double spread = 0, vspread = 0;
  double focus = -9, vfocus = 0, focusOn = 0, vfocusOn = 0;
  int sel = -1, held = -1;
  double hx = 0, hy = 0;

  int get top {
    for (var i = cards.length - 1; i >= 0; i--) {
      if (cards[i].ph == 2 || cards[i].ph == 3) return i;
    }
    return -1;
  }

  void reset() {
    for (final c in cards) {
      c.reset();
    }
    spread = vspread = vfocus = focusOn = vfocusOn = hx = hy = 0;
    focus = -9;
    sel = held = -1;
  }

  void copyFrom(TfcHand o) {
    for (var i = 0; i < cards.length; i++) {
      cards[i].copyFrom(o.cards[i]);
    }
    spread = o.spread;
    vspread = o.vspread;
    focus = o.focus;
    vfocus = o.vfocus;
    focusOn = o.focusOn;
    vfocusOn = o.vfocusOn;
    sel = o.sel;
    held = o.held;
    hx = o.hx;
    hy = o.hy;
  }
}

class TfcWant {
  double spread = 0, focus = -9, focusOn = 0;
  int sel = -1;

  void copyFrom(TfcWant o) {
    spread = o.spread;
    focus = o.focus;
    focusOn = o.focusOn;
    sel = o.sel;
  }
}

class TfcLayout {
  const TfcLayout(this.width, this.top);
  final double width, top;
  double get cx => width / 2;
  double get fy => top + 352;
  double get sy => top + 336;
  double get big => math.min(1.55, (width - 56) / TfcMotion.width);

  @override
  bool operator ==(Object other) =>
      other is TfcLayout && other.width == width && other.top == top;

  @override
  int get hashCode => Object.hash(width, top);
}

/// One card's data (TrophyFanCaseTheme.trophies).
class TfcTrophy {
  const TfcTrophy(
    this.badge,
    this.title,
    this.time,
    this.when,
    this.pace,
    this.splits,
    this.best,
    this.delta,
  );
  final String badge, title, time, when, pace, best, delta;
  final List<double> splits;
}

const tfcTrophies = [
  TfcTrophy(
    'pr',
    'Half marathon PR',
    '1:28:14',
    'Apr 12 · Riverside loop',
    '4:11',
    [0.82, 0.86, 0.9, 0.88, 0.95],
    'Previous best 1:31:02',
    '−2:48',
  ),
  TfcTrophy(
    'third',
    '3rd fastest 10 mile',
    '1:17:55',
    'May 3 · Harbour 10',
    '4:50',
    [0.88, 0.84, 0.86, 0.8, 0.9],
    'Your fastest 1:14:20',
    '+3:35',
  ),
  TfcTrophy(
    'streak',
    '2026 longest streak',
    '41 days',
    'Feb 2 – Mar 14',
    '5:24',
    [0.6, 0.72, 0.68, 0.8, 0.76],
    'Previous streak 27 days',
    '+14',
  ),
  TfcTrophy(
    'second',
    '2nd fastest 10K',
    '45:09',
    'Jun 21 · Night 10K',
    '4:30',
    [0.9, 0.92, 0.88, 0.94, 0.97],
    'Your fastest 44:41',
    '+0:28',
  ),
];
