import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = IronFilingsMagnetMotion;

/// Haptics the engine asks for, read and cleared by the view.
abstract final class IronFilingsMagnetHaptic {
  static const tick = 1;
  static const light = 2;
}

/// The clock, the script and the hand-driven field, stepped once a frame (the Swift
/// `IronFilingsMagnetEngine`). [now] is the block's clock in seconds.
class IronFilingsMagnetEngine {
  IronFilingsMagnetEngine(this.g) : filings = _M.scatter(g) {
    final n = filings.length;
    ang = Float64List(n);
    vel = Float64List(n);
    ox = Float64List(n);
    oy = Float64List(n);
    stand = Float64List(n);
    pow = Float64List(n);
  }

  static const _buckets = 16;
  static const _magK = 300.0;
  static final _magC = 2 * .8 * math.sqrt(_magK);

  final IronFilingsMagnetGeo g;
  final IronFilingsMagnetFilings filings;
  late final Float64List ang, vel, ox, oy, stand, pow;

  /// Magnets now, their velocities, and where the finger wants them.
  final mag = Float64List.fromList([0, 0, 0, 0, 0, math.pi]);
  final _magV = Float64List(6);
  final _target = Float64List.fromList([0, 0, 0, 0, 0, math.pi]);
  final _past = List.generate(_buckets, (_) => Float64List(6));

  double? _prev;
  double? start;
  double? resumeAt;
  int held = -1;
  double _grabX = 0, _grabY = 0;
  bool _near = false;
  double _tension = 0;

  /// The field at the centre in "mT", and whether nothing moves.
  double centre = 0;
  bool idle = true;
  int haptics = 0;

  // Results of [_aim].
  double _a = 0, _ox = 0, _oy = 0, _st = 0, _pw = 0;

  /// Angle, pull and tuft of filing i in a field of magnets m.
  void _aim(int i, Float64List m) {
    final x = filings.x[i], y = filings.y[i];
    final soft = 64 * g.u * g.u;
    final (bx, by) = _M.fieldAt(x, y, m, g.half, soft);
    final strength = math.sqrt(bx * bx + by * by) * g.half * g.half;
    final k = _M.clamp01((strength - .003) / .03);
    final align = k * k * (3 - 2 * k);
    final a0 = filings.a0[i];
    _a = a0 + _M.axial(math.atan2(by, bx) - a0) * align;
    // Tufts: filings within ~160 pt of a pole are drawn in towards it, so the ends crowd.
    final (dx, dy, d) = _M.nearestPole(x, y, m, g.half);
    final reach = math.max(0.0, 1 - d / (160 * g.u));
    final move = math.min(
      26 * g.u * math.pow(reach, 1.6) * math.min(1.0, strength * 4),
      d * .82,
    );
    final pull = move / math.max(d, 1);
    final nr = math.max(0.0, 1 - (d - move) / (44 * g.u));
    _ox = dx * pull;
    _oy = dy * pull;
    _st = nr * nr * align;
    _pw = align;
  }

  void _store(int i) {
    ang[i] = _a;
    ox[i] = _ox;
    oy[i] = _oy;
    stand[i] = _st;
    pow[i] = _pw;
  }

  void _centreField() {
    final (bx, by) = _M.fieldAt(g.cx, g.cy, mag, g.half, 64 * g.u * g.u);
    centre = math.sqrt(bx * bx + by * by) * g.half * g.half * 19;
  }

  /// Rest: magnets home, filings aimed at them. The loop starts at [now] when [auto].
  void setUp(double now, {required bool auto}) {
    _M.magnetsAt(g, 0, mag);
    _target.setAll(0, mag);
    _magV.fillRange(0, 6, 0);
    held = -1;
    _near = false;
    _tension = 0;
    for (var i = 0; i < filings.length; i++) {
      _aim(i, mag);
      _store(i);
      vel[i] = 0;
    }
    start = auto ? now : null;
    resumeAt = null;
    _prev = null;
    _centreField();
    idle = !auto;
  }

  /// The loop's frame at loop time [t]: each filing reads the magnets as they were a moment ago.
  void loopAt(double t) {
    _M.magnetsAt(g, t, mag);
    for (var b = 0; b < _buckets; b++) {
      var tb = (t - .03 - b * .0327).remainder(_M.loop);
      if (tb < 0) tb += _M.loop;
      _M.magnetsAt(g, tb, _past[b]);
    }
    for (var i = 0; i < filings.length; i++) {
      final dx = filings.x[i] - mag[0], dy = filings.y[i] - mag[1];
      final d = math.sqrt(dx * dx + dy * dy);
      final b = math.min(_buckets - 1, (d / (520 * g.u) * _buckets).floor());
      _aim(i, _past[b]);
      _store(i);
      vel[i] = 0;
    }
    _target.setAll(0, mag);
    _magV.fillRange(0, 6, 0);
    _centreField();
    idle = false;
  }

  void step(double n, {required bool reduced}) {
    final p = _prev;
    final dt = p == null ? 0.0 : math.min(math.max(0.0, n - p), 1 / 30);
    _prev = n;
    final st = start;
    if (st != null && n >= st) {
      loopAt((n - st).remainder(_M.loop));
      return;
    }

    // Under the finger: magnets on springs, each filing on its own spring.
    var moving = 0.0;
    for (var k = 0; k < 6; k++) {
      final a = _magK * (_target[k] - mag[k]) - _magC * _magV[k];
      _magV[k] += a * dt;
      mag[k] += _magV[k] * dt;
      moving += _magV[k].abs() + (_target[k] - mag[k]).abs();
    }
    if (reduced) mag.setAll(0, _target);
    final busy = moving > .05 || _tension > .002 || held >= 0;
    if (busy || dt == 0) {
      var total = 0.0;
      final f = 1 - math.exp(-dt / .12);
      for (var i = 0; i < filings.length; i++) {
        _aim(i, mag);
        if (reduced) {
          _store(i);
          continue;
        }
        final dx = filings.x[i] - mag[0], dy = filings.y[i] - mag[1];
        final d = math.sqrt(dx * dx + dy * dy);
        final q = 1 + d / (110 * g.u);
        final k = 340 / (q * q);
        final c = 2 * .7 * math.sqrt(k);
        final err = _M.axial(_a - ang[i]);
        vel[i] += (k * err - c * vel[i]) * dt;
        ang[i] += vel[i] * dt;
        ox[i] += (_ox - ox[i]) * f;
        oy[i] += (_oy - oy[i]) * f;
        stand[i] += (_st - stand[i]) * f;
        pow[i] += (_pw - pow[i]) * f;
        total += err.abs() + vel[i].abs() * .05;
      }
      _tension = total / math.max(1, filings.length);
    }
    // Two poles meeting: one light tap.
    final nx =
        mag[0] +
        math.cos(mag[2]) * g.half -
        (mag[3] + math.cos(mag[5]) * g.half);
    final ny =
        mag[1] +
        math.sin(mag[2]) * g.half -
        (mag[4] + math.sin(mag[5]) * g.half);
    final close = math.sqrt(nx * nx + ny * ny) < 70 * g.u;
    if (close != _near) {
      _near = close;
      if (close && held >= 0) haptics |= IronFilingsMagnetHaptic.light;
    }
    final r = resumeAt;
    if (r != null && n >= r && held < 0) {
      resumeAt = null;
      _M.magnetsAt(g, 0, _target);
      start = n + .9;
    }
    _centreField();
    idle = !busy && resumeAt == null && start == null;
  }

  void _takeOver(double now) {
    final st = start;
    if (st != null && now >= st) {
      _target.setAll(0, mag);
      _magV.fillRange(0, 6, 0);
    }
    start = null;
    resumeAt = null;
  }

  /// The magnet under (x, y): 0, 1 (B also by its tab at the right edge), or −1.
  int pick(double x, double y) {
    for (var k = 0; k < 2; k++) {
      final dx = x - mag[k * 3], dy = y - mag[k * 3 + 1];
      final a = mag[k * 3 + 2];
      final along = (dx * math.cos(a) + dy * math.sin(a)).abs();
      final across = (-dx * math.sin(a) + dy * math.cos(a)).abs();
      if (along < g.half + 26 * g.u && across < g.thick + 22 * g.u) return k;
    }
    if (x > g.w - 56 && (y - mag[4]).abs() < 44) return 1;
    return -1;
  }

  void dragBegan(double x, double y, double now) {
    _takeOver(now);
    final k = pick(x, y);
    held = k;
    idle = false;
    if (k < 0) return;
    _grabX = mag[k * 3] - x;
    _grabY = mag[k * 3 + 1] - y;
    if (k == 1 && mag[3] > g.w - 20) {
      _grabX = -16;
      _grabY = 0;
    }
    haptics |= IronFilingsMagnetHaptic.tick;
  }

  void dragMoved(double x, double y) {
    if (held < 0) return;
    final k = held;
    final minY = g.fieldTop + 10, maxY = g.fieldBottom - 10;
    _target[k * 3] = (x + _grabX).clamp(g.paperX - 20, g.w + 30 * g.u);
    _target[k * 3 + 1] = (y + _grabY).clamp(minY, maxY);
  }

  void dragEnded(double now, {required bool auto}) {
    held = -1;
    if (auto) resumeAt = now + 2;
  }

  void tap(double x, double y, double now, {required bool auto}) {
    _takeOver(now);
    idle = false;
    final k = pick(x, y);
    if (k >= 0) {
      _target[k * 3 + 2] += math.pi;
      haptics |= IronFilingsMagnetHaptic.tick;
    }
    if (auto) resumeAt = now + 2;
  }
}
