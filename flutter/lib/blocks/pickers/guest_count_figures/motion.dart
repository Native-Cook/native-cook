import 'dart:math' as math;
import 'dart:typed_data';

/// Adults, children, and whether the counter is folded into two rows.
class GuestCountFiguresState {
  const GuestCountFiguresState(this.adults, this.children, this.rows);
  final int adults, children;
  final bool rows;

  GuestCountFiguresState copyWith({int? adults, int? children, bool? rows}) =>
      GuestCountFiguresState(
        adults ?? this.adults,
        children ?? this.children,
        rows ?? this.rows,
      );

  @override
  bool operator ==(Object other) =>
      other is GuestCountFiguresState &&
      other.adults == adults &&
      other.children == children &&
      other.rows == rows;

  @override
  int get hashCode => Object.hash(adults, children, rows);
}

/// The control a finger pressed: −1 none, 0 adult −, 1 adult +, 2 child −, 3 child +, 4 the pill.
abstract final class GuestCountFiguresControl {
  static const none = -1,
      adultMinus = 0,
      adultPlus = 1,
      childMinus = 2,
      childPlus = 3,
      pill = 4;
}

class GuestCountFiguresEvent {
  const GuestCountFiguresEvent(
    this.t,
    this.s, [
    this.press = GuestCountFiguresControl.none,
  ]);
  final double t;
  final GuestCountFiguresState s;
  final int press;
}

/// Screen geometry in points (Swift's GuestCountFiguresGeo).
class GuestCountFiguresGeo {
  const GuestCountFiguresGeo({
    this.w = 393,
    this.h = 852,
    this.top = 59,
    this.bottom = 34,
  });
  final double w, h, top, bottom;

  double get cx => w / 2;
  double get ground => top + 296;
  double get numY => top + 405;
  double get rowA => top + 385;
  double get rowC => top + 463;
  double get divider => top + 424;
  double get pillY => top + 566;
  double get footY => h - bottom - 40;
  double get progressY => h - bottom - 84;
  double get rowPlusX => w - 42;
  double get rowNumX => w - 80;
  double get rowMinusX => w - 118;
}

/// What one frame shows, filled in place (no allocation per frame).
class GuestCountFiguresFrame {
  /// 0 = the big counter, 1 = the two rows.
  double m = 0, adultsV = 1, childrenV = 0;
  final disabled = Float64List.fromList([1, 0, 1, 0]);
  final press = Float64List(5);

  /// Figures drawn, in figure order: index, x, lift, sx, sy, alpha.
  int count = 0;
  final index = Int32List(7);
  final x = Float64List(7),
      lift = Float64List(7),
      sx = Float64List(7),
      sy = Float64List(7),
      alpha = Float64List(7);
}

/// The model, the springs and the autoPlay script: the screen is a pure function of an event list and the time.
abstract final class GuestCountFiguresMotion {
  static const double loop = 10;
  static const maxPeople = 4;
  static const rest = GuestCountFiguresState(1, 0, false);
  static const peak = GuestCountFiguresState(2, 2, true);
  static const idleBeforeBack = 2.0, settle = 1.6;

  static const script = [
    GuestCountFiguresEvent(0, rest),
    GuestCountFiguresEvent(
      1.2,
      GuestCountFiguresState(2, 0, false),
      GuestCountFiguresControl.adultPlus,
    ),
    GuestCountFiguresEvent(
      2.5,
      GuestCountFiguresState(2, 0, true),
      GuestCountFiguresControl.pill,
    ),
    GuestCountFiguresEvent(
      3.6,
      GuestCountFiguresState(2, 1, true),
      GuestCountFiguresControl.childPlus,
    ),
    GuestCountFiguresEvent(
      4.6,
      GuestCountFiguresState(2, 2, true),
      GuestCountFiguresControl.childPlus,
    ),
    GuestCountFiguresEvent(
      6.2,
      GuestCountFiguresState(2, 1, true),
      GuestCountFiguresControl.childMinus,
    ),
    GuestCountFiguresEvent(
      6.9,
      GuestCountFiguresState(2, 0, true),
      GuestCountFiguresControl.childMinus,
    ),
    GuestCountFiguresEvent(
      7.6,
      GuestCountFiguresState(2, 0, false),
      GuestCountFiguresControl.pill,
    ),
    GuestCountFiguresEvent(8.5, rest, GuestCountFiguresControl.adultMinus),
  ];

  // Figures: 0…3 adults, 4…6 children, in that order along the ground.
  static const figureCount = 7;
  static const adultSlot = 46.0,
      childSlot = 38.0,
      gap = 12.0,
      figureScale = 1.1;

  static bool isChild(int i) => i >= 4;
  static bool present(int i, GuestCountFiguresState s) =>
      i < 4 ? i < s.adults : (i - 4) < s.children;
  static double slot(int i) =>
      (isChild(i) ? childSlot : adultSlot) * figureScale;

  /// Centre x of every figure in [s] (NaN when absent) into [x], its rank along the row into [rank].
  static void layout(
    GuestCountFiguresState s,
    double cx,
    Float64List x, [
    Int32List? rank,
  ]) {
    var total = 0.0;
    var n = 0;
    for (var i = 0; i < figureCount; i++) {
      if (!present(i, s)) continue;
      total += slot(i);
      n++;
    }
    total += gap * math.max(0, n - 1);
    var cursor = cx - total / 2;
    var r = 0;
    for (var i = 0; i < figureCount; i++) {
      if (!present(i, s)) {
        x[i] = double.nan;
        rank?[i] = -1;
        continue;
      }
      x[i] = cursor + slot(i) / 2;
      rank?[i] = r++;
      cursor += slot(i) + gap;
    }
  }

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeIn(double x) => x * x * x;
  static double smooth(double x) {
    final c = clamp01(x);
    return c * c * (3 - 2 * c);
  }

  // Channels: 0…6 figure x, 7 mode, 8 adults value, 9 children value, 10…13 disabled.
  static const channels = 14;
  static const response = [
    .55,
    .55,
    .55,
    .55,
    .55,
    .55,
    .55,
    .5,
    .42,
    .42,
    .3,
    .3,
    .3,
    .3,
  ];
  static const damping = [
    .72,
    .72,
    .72,
    .72,
    .72,
    .72,
    .72,
    .86,
    .72,
    .72,
    .95,
    .95,
    .95,
    .95,
  ];

  static final _x = Float64List(channels),
      _v = Float64List(channels),
      _tg = Float64List(channels);
  static final _nt = Float64List(channels),
      _lay = Float64List(figureCount),
      _rank = Int32List(figureCount);
  static final _changeAt = Float64List(figureCount),
      _welcome = Float64List(figureCount);
  static final _entered = List<bool>.filled(figureCount, false);

  static void _targets(GuestCountFiguresState s, double cx, Float64List out) {
    layout(s, cx, _lay);
    for (var i = 0; i < figureCount; i++) {
      out[i] = _lay[i];
    }
    out[7] = s.rows ? 1 : 0;
    out[8] = s.adults.toDouble();
    out[9] = s.children.toDouble();
    final total = s.adults + s.children;
    out[10] = s.adults <= 1 ? 1 : 0;
    out[11] = total >= maxPeople ? 1 : 0;
    out[12] = s.children <= 0 ? 1 : 0;
    out[13] = total >= maxPeople ? 1 : 0;
  }

  /// Advances every channel's underdamped spring by [dt].
  static void _step(double dt) {
    if (dt <= 0) return;
    for (var c = 0; c < channels; c++) {
      final d = _x[c] - _tg[c], v = _v[c];
      final w0 = 2 * math.pi / response[c];
      final a = damping[c] * w0;
      final b = w0 * math.sqrt(1 - damping[c] * damping[c]);
      final e = math.exp(-a * dt);
      if (e < 1e-9) {
        _x[c] = _tg[c];
        _v[c] = 0;
        continue;
      }
      final cs = math.cos(b * dt), sn = math.sin(b * dt);
      final bb = (v + a * d) / b;
      _x[c] = _tg[c] + e * (d * cs + bb * sn);
      _v[c] = e * (v * cs - (a * v + w0 * w0 * d) / b * sn);
    }
  }

  /// The frame at time [t] of an event list (sorted by time, the first one is the base), into [f].
  static void frame(
    List<GuestCountFiguresEvent> ev,
    double t,
    double cx,
    GuestCountFiguresFrame f,
  ) {
    f.count = 0;
    if (ev.isEmpty) return;
    _targets(ev.first.s, cx, _tg);
    for (var c = 0; c < channels; c++) {
      _x[c] = _tg[c].isNaN ? cx : _tg[c];
      _v[c] = 0;
    }
    var last = ev.first.t;
    var k = 1;
    while (k < ev.length && ev[k].t <= t) {
      _step(ev[k].t - last);
      _targets(ev[k].s, cx, _nt);
      for (var c = 0; c < channels; c++) {
        if (_nt[c].isNaN) continue; // an absent figure keeps where it was
        if (c < figureCount && !present(c, ev[k - 1].s)) {
          _x[c] = _nt[c]; // an arriving figure starts at its slot
          _v[c] = 0;
        }
        _tg[c] = _nt[c];
      }
      last = ev[k].t;
      k++;
    }
    _step(t - last);
    final applied = k;
    final now = ev[applied - 1].s;

    f.m = _x[7];
    f.adultsV = _x[8];
    f.childrenV = _x[9];
    for (var i = 0; i < 4; i++) {
      f.disabled[i] = _x[10 + i];
    }

    for (var i = 0; i < 5; i++) {
      f.press[i] = 0;
    }
    for (final e in ev) {
      if (e.press == GuestCountFiguresControl.none) continue;
      final d = t - e.t;
      if (!(d > -.1 && d < .18)) continue;
      final amount = d < 0 ? smooth((d + .1) / .1) : 1 - smooth(d / .18);
      f.press[e.press] = math.max(f.press[e.press], amount);
    }

    // Figures: the last time each one arrived or left.
    for (var i = 0; i < figureCount; i++) {
      _changeAt[i] = double.negativeInfinity;
      _entered[i] = false;
      _welcome[i] = 0;
    }
    for (var j = 1; j < applied; j++) {
      for (var i = 0; i < figureCount; i++) {
        final was = present(i, ev[j - 1].s), isIn = present(i, ev[j].s);
        if (was != isIn) {
          _changeAt[i] = ev[j].t;
          _entered[i] = isIn;
        }
      }
    }

    // Welcome hops: when someone arrives, the others bounce, nearest first.
    var j = applied - 1;
    while (j >= 1 && t - ev[j].t < 1.2) {
      layout(ev[j].s, cx, _lay, _rank);
      for (var n = 0; n < figureCount; n++) {
        if (!(present(n, ev[j].s) && !present(n, ev[j - 1].s))) continue;
        for (var i = 0; i < figureCount; i++) {
          if (i == n || !present(i, ev[j].s) || !present(i, now)) continue;
          final dist = (_rank[i] - _rank[n]).abs().toDouble();
          final u = (t - ev[j].t - .30 - .05 * dist) / .30;
          if (u > 0 && u < 1)
            _welcome[i] = math.max(_welcome[i], 7 * math.sin(math.pi * u));
        }
      }
      j--;
    }

    for (var i = 0; i < figureCount; i++) {
      final isIn = present(i, now);
      final tau = t - _changeAt[i];
      double lift = 0, scale = 1, sx = 1, sy = 1, alpha = 1;
      if (isIn) {
        if (_changeAt[i].isFinite && _entered[i]) {
          // A figure hopping in.
          alpha = clamp01(tau / .12);
          scale = .55 + .45 * easeOut(clamp01(tau / .30));
          if (tau < .44) {
            lift = 36 * math.sin(math.pi * math.max(0, tau) / .44);
          } else {
            final t2 = tau - .44;
            final s =
                .12 * math.exp(-7 * t2) * math.cos(2 * math.pi * t2 / .26);
            sy = 1 - s;
            sx = 1 + .6 * s;
          }
        }
      } else {
        if (!(_changeAt[i].isFinite && !_entered[i] && tau < exitTime))
          continue;
        // A figure leaving.
        if (tau < .08) {
          final q = tau / .08;
          sx = 1 + .03 * q;
          sy = 1 - .06 * q;
        } else {
          final u = clamp01((tau - .08) / .26);
          lift = 22 * easeOut(u);
          scale = 1 - .45 * easeIn(u);
          sx = 1.03 - .03 * u;
          sy = .94 + .06 * u;
          alpha = 1 - easeIn(u);
        }
      }
      final n = f.count++;
      f.index[n] = i;
      f.x[n] = _x[i];
      f.lift[n] = lift + _welcome[i];
      f.sx[n] = scale * sx;
      f.sy[n] = scale * sy;
      f.alpha[n] = alpha;
    }
  }

  static const exitTime = .34;

  static void scriptFrame(double t, double cx, GuestCountFiguresFrame f) =>
      frame(script, t, cx, f);
}

/// The live model: the autoPlay clock, and the session a touch starts.
class GuestCountFiguresSim {
  static const _peakBase = [
    GuestCountFiguresEvent(0, GuestCountFiguresMotion.peak),
  ];
  static const _restBase = [
    GuestCountFiguresEvent(0, GuestCountFiguresMotion.rest),
  ];

  double? loopStart;
  List<GuestCountFiguresEvent>? session;
  bool touching = false;
  double _lastTouch = 0;
  bool _restQueued = false;

  bool get live => session != null;

  void frame(
    double now,
    double cx,
    bool auto,
    bool reduced,
    GuestCountFiguresFrame f,
  ) {
    const m = GuestCountFiguresMotion.loop;
    if (reduced)
      return GuestCountFiguresMotion.frame(
        session ?? _peakBase,
        now + 100,
        cx,
        f,
      );
    final ev = session;
    if (ev != null) {
      if (auto && !touching) {
        final back = _lastTouch + GuestCountFiguresMotion.idleBeforeBack;
        if (!_restQueued && now >= back) {
          ev.add(GuestCountFiguresEvent(back, GuestCountFiguresMotion.rest));
          _restQueued = true;
        }
        if (_restQueued && now >= back + GuestCountFiguresMotion.settle) {
          session = null;
          loopStart = back + GuestCountFiguresMotion.settle;
          return GuestCountFiguresMotion.scriptFrame(_loopTime(now), cx, f);
        }
      }
      return GuestCountFiguresMotion.frame(ev, now, cx, f);
    }
    if (!auto) return GuestCountFiguresMotion.frame(_restBase, 100, cx, f);
    loopStart ??= now;
    GuestCountFiguresMotion.scriptFrame(_loopTime(now) % m, cx, f);
  }

  double _loopTime(double now) {
    final t = (now - (loopStart ?? now)) % GuestCountFiguresMotion.loop;
    return t < 0 ? t + GuestCountFiguresMotion.loop : t;
  }

  /// The state the screen is heading to now.
  GuestCountFiguresState state(double now, bool auto, bool reduced) {
    final ev = session;
    if (ev != null) return ev.last.s;
    if (reduced) return GuestCountFiguresMotion.peak;
    if (!auto || loopStart == null) return GuestCountFiguresMotion.rest;
    final t = _loopTime(now);
    var s = GuestCountFiguresMotion.rest;
    for (final e in GuestCountFiguresMotion.script) {
      if (e.t <= t) s = e.s;
    }
    return s;
  }

  /// Starts a session that carries on from what the screen shows.
  void _begin(double now, bool auto, bool reduced) {
    if (session != null) return;
    const script = GuestCountFiguresMotion.script,
        loop = GuestCountFiguresMotion.loop;
    final start = loopStart;
    if (reduced) {
      session = [
        GuestCountFiguresEvent(now - 10, GuestCountFiguresMotion.peak),
      ];
    } else if (auto && start != null) {
      final cycle = ((now - start) / loop).floorToDouble();
      final base = start + cycle * loop;
      session = [
        for (final e in script)
          GuestCountFiguresEvent(base - loop + e.t, e.s, e.press),
        for (final e in script)
          if (base + e.t <= now)
            GuestCountFiguresEvent(base + e.t, e.s, e.press),
      ];
    } else {
      session = [
        GuestCountFiguresEvent(now - 10, GuestCountFiguresMotion.rest),
      ];
    }
  }

  void touch(double now, bool auto, bool reduced) {
    _begin(now, auto, reduced);
    _lastTouch = now;
    _restQueued = false;
  }

  /// Applies a new state from a finger. Returns true when something changed.
  bool apply(
    GuestCountFiguresState s,
    int press,
    double now,
    bool auto,
    bool reduced,
  ) {
    touch(now, auto, reduced);
    final ev = session!;
    if (ev.last.s == s) return false;
    ev.add(GuestCountFiguresEvent(now, s, press));
    // Everything older than 3 s has settled: keep the last such event as the base.
    final j = ev.lastIndexWhere((e) => e.t < now - 3);
    if (j > 0) ev.removeRange(0, j);
    return true;
  }

  void reset() {
    session = null;
    loopStart = null;
    _restQueued = false;
    touching = false;
  }
}
