import 'dart:math' as math;
import 'dart:ui';

/// A sticker's centre (pt) and tilt (radians).
class FallingWordStickersPose {
  FallingWordStickersPose(this.x, this.y, this.a);
  double x, y, a;

  void set(double nx, double ny, double na) {
    x = nx;
    y = ny;
    a = na;
  }

  void copy(FallingWordStickersPose o) => set(o.x, o.y, o.a);
}

class FallingWordStickersSticker {
  FallingWordStickersSticker({
    required this.word,
    required this.color,
    required this.size,
    required this.width,
    required this.height,
    required this.rest,
    required this.drift,
    required this.spin,
    required this.wobble,
    required this.exitSpin,
  });

  final String word;
  final Color color;
  final double size, width, height;

  /// Where it rests in the pile (centre) and how it tilts there.
  final FallingWordStickersPose rest;

  /// The drop: side offset (pt), spin (rad) and wobble on landing (rad); the exit: spin rate (rad/s).
  final double drift, spin, wobble, exitSpin;
}

enum _Mode { auto, physics, gliding }

/// The stickers: their layout, the self-playing fall (a pure function of loop time), and the
/// physics a touch hands them to (Swift's `FallingWordStickersModel`, with the block's own clock
/// in place of `Date`).
class FallingWordStickersModel {
  static const loop = 6.0;
  static const gravity = 2600.0;
  static const bounce = .3;
  static const idle = 2.0;
  static const glide = .6;

  /// The baseline sits this far (per em) below a sticker's centre: half-way between Inter Tight's
  /// cap height and the descender of "p", read from the font.
  static const baseline = .262;

  static const colors = [
    0xf2655b,
    0xff9a6b,
    0x6fd0f0,
    0xd9a0f4,
    0xb9f0e6,
    0x9be58b,
  ];

  /// Per word: centre x (fraction of W), height of its bottom above the floor (in S), tilt (degrees).
  static const pile = [
    (.165, 0.0, -5.0),
    (.48, 0.0, 3.0),
    (.82, 0.0, -3.0),
    (.36, 1.06, -6.0),
    (.80, 1.52, 5.0),
    (.70, 2.58, -12.0),
  ];
  static const drifts = [-40.0, 30.0, -20.0, 50.0, -30.0, 40.0];
  static const spins = [-35.0, 28.0, -20.0, 40.0, -30.0, 55.0];
  static const exitSpins = [-50.0, 40.0, -30.0, 60.0, -45.0, 70.0];

  List<FallingWordStickersSticker> stickers = const [];
  Object? _key;
  Size screen = Size.zero;

  _Mode _mode = _Mode.auto;
  double _loopT = 0;
  List<FallingWordStickersPose> poses = const [];
  List<FallingWordStickersPose> _velocity = const [];
  List<FallingWordStickersPose> _glideFrom = const [];
  List<bool> _floored = const [];
  List<int> order = const [];
  int? dragged;
  Offset _grab = Offset.zero,
      _finger = Offset.zero,
      _fingerVelocity = Offset.zero;
  double _fingerAt = 0,
      _downAt = 0,
      _travel = 0,
      _released = -100,
      _glideStart = 0;

  /// Haptics the widget plays: a light one on pick-up, a firmer one on a hard landing.
  void Function()? onLift;
  void Function(double intensity)? onLand;

  bool get isDragging => dragged != null;
  bool get playing => _mode == _Mode.auto && dragged == null;
  double get loopTime => _loopT;

  /// Lays the stickers out for the screen; [width] measures a word at a size.
  void prepare(
    List<String> words,
    Size size,
    double bottom,
    double Function(String word, double size) width,
  ) {
    final key = (words.join(' '), size, bottom);
    if (key == _key) return;
    _key = key;
    screen = size;
    final s = .13 * size.width;
    final floor = size.height - bottom - 20;
    final n = math.min(6, words.length);
    stickers = [
      for (var i = 0; i < n; i++)
        () {
          final p = pile[i];
          final fontSize = i == 2 ? 1.4 * s : s;
          final w = width(words[i], fontSize) + .48 * fontSize;
          final h = 1.12 * fontSize;
          final x = math.min(
            math.max(p.$1 * size.width, w / 2 + 8),
            size.width - w / 2 - 8,
          );
          return FallingWordStickersSticker(
            word: words[i],
            color: Color(0xFF000000 | colors[i]),
            size: fontSize,
            width: w,
            height: h,
            rest: FallingWordStickersPose(
              x,
              floor - p.$2 * s - h / 2,
              p.$3 * math.pi / 180,
            ),
            drift: drifts[i],
            spin: spins[i] * math.pi / 180,
            wobble: (spins[i] > 0 ? 7 : -7) * math.pi / 180,
            exitSpin: exitSpins[i] * math.pi / 180,
          );
        }(),
    ];
    order = [for (var i = 0; i < n; i++) i];
    poses = [
      for (final c in stickers)
        FallingWordStickersPose(c.rest.x, c.rest.y, c.rest.a),
    ];
    _velocity = [for (var i = 0; i < n; i++) FallingWordStickersPose(0, 0, 0)];
    _glideFrom = [for (var i = 0; i < n; i++) FallingWordStickersPose(0, 0, 0)];
    _floored = [for (var i = 0; i < n; i++) true];
    _mode = _Mode.auto;
    dragged = null;
  }

  // The self-playing loop

  /// Where sticker [i] is [t] seconds into the loop, written into [out].
  void pose(int i, double t, FallingWordStickersPose out) {
    final c = stickers[i];
    const g = gravity;
    final exit = 1.2 + .05 * (stickers.length - 1 - i);
    final drop = 2.0 + .14 * i;
    if (t < exit) return out.copy(c.rest);
    if (t < drop) {
      final tau = t - exit;
      final y = c.rest.y - 250 * tau + .5 * g * tau * tau;
      return out.set(
        c.rest.x + 1.5 * c.drift * tau,
        math.min(y, screen.height + 400),
        c.rest.a + c.exitSpin * tau,
      );
    }
    final tau = t - drop;
    final y0 = -math.max(c.width, c.height) / 2 - 20;
    final fall = math.sqrt(2 * (c.rest.y - y0) / g);
    if (tau < fall) {
      final p = tau / fall;
      return out.set(
        c.rest.x + c.drift * (1 - _easeOutCubic(p)),
        y0 + .5 * g * tau * tau,
        c.rest.a + c.spin * (1 - p),
      );
    }
    final after = tau - fall;
    final v1 = bounce * g * fall;
    final t1 = 2 * v1 / g;
    final v2 = bounce * v1;
    final t2 = 2 * v2 / g;
    var height = 0.0;
    if (after < t1) {
      height = v1 * after - .5 * g * after * after;
    } else if (after < t1 + t2) {
      final u = after - t1;
      height = v2 * u - .5 * g * u * u;
    }
    final wobble =
        c.wobble *
        math.sin(18 * after) *
        math.exp(-5 * after) *
        (1 - _smoothstep(0, 1.6, after));
    out.set(c.rest.x, c.rest.y - height, c.rest.a + wobble);
  }

  /// Shows the loop frozen at [t] (a preview, or Reduce Motion at 0).
  void freeze(double t) {
    _mode = _Mode.auto;
    dragged = null;
    _loopT = t % loop;
    order = [for (var i = 0; i < stickers.length; i++) i];
    for (var i = 0; i < stickers.length; i++) {
      pose(i, _loopT, poses[i]);
    }
  }

  // Frame

  /// One frame of [dt] seconds; [now] is the block's clock.
  void update(double now, double dt, {required bool autoPlay}) {
    if (stickers.isEmpty) return;
    switch (_mode) {
      case _Mode.auto:
        if (autoPlay) {
          _loopT = (_loopT + dt) % loop;
          if (loop - _loopT < 1e-9) _loopT = 0;
        } else {
          _loopT = 0;
        }
        for (var i = 0; i < stickers.length; i++) {
          pose(i, _loopT, poses[i]);
        }
      case _Mode.physics:
        var left = math.min(dt, .05);
        while (left > 0) {
          final step = math.min(left, 1 / 120);
          _simulate(step);
          left -= step;
        }
        if (dragged == null && now - _released >= idle) {
          _mode = _Mode.gliding;
          for (var i = 0; i < stickers.length; i++) {
            _glideFrom[i].copy(poses[i]);
          }
          _glideStart = now;
          order = [for (var i = 0; i < stickers.length; i++) i];
        }
      case _Mode.gliding:
        final k = _easeInOut(math.min((now - _glideStart) / glide, 1));
        for (var i = 0; i < stickers.length; i++) {
          final a = _glideFrom[i], b = stickers[i].rest;
          poses[i].set(
            a.x + (b.x - a.x) * k,
            a.y + (b.y - a.y) * k,
            a.a + (b.a - a.a) * k,
          );
        }
        if (k >= 1) {
          _mode = _Mode.auto;
          _loopT = 0;
        }
    }
  }

  void _simulate(double dt) {
    const g = gravity;
    for (var i = 0; i < stickers.length; i++) {
      final c = stickers[i];
      final p = poses[i], v = _velocity[i];
      if (i == dragged) {
        final target =
            c.rest.a +
            math.max(-.45, math.min(.45, _fingerVelocity.dx * .0005));
        p.a += (target - p.a) * math.min(1, dt * 12);
        continue;
      }
      v.y += g * dt;
      p.x += v.x * dt;
      p.y += v.y * dt;
      // A spring pulls the tilt back to the pile's.
      v.a += (-(p.a - c.rest.a) * 30 - v.a * 6) * dt;
      p.a += v.a * dt;
      final half = c.width / 2;
      if (p.x < half) {
        p.x = half;
        v.x = v.x.abs() * .5;
      }
      if (p.x > screen.width - half) {
        p.x = screen.width - half;
        v.x = -v.x.abs() * .5;
      }
      if (_floored[i] && p.y > c.rest.y) {
        p.y = c.rest.y;
        if (v.y > 700) onLand?.call(math.min(1, v.y / 2400));
        v.y = v.y > 60 ? -v.y * bounce : 0;
        v.x *= .8;
      }
      if (_floored[i] && p.y >= c.rest.y - .5 && v.y == 0)
        v.x *= math.exp(-8 * dt);
    }
  }

  // Touch

  /// Picks up the sticker under the finger; false when there is none. [at] is the finger's clock
  /// (the pointer event's time stamp), which [move] and [end] use too.
  bool begin(Offset point, double at) {
    if (stickers.isEmpty) return false;
    int? hit;
    for (var k = order.length - 1; k >= 0; k--) {
      if (_contains(point, order[k])) {
        hit = order[k];
        break;
      }
    }
    if (hit == null) return false;
    if (_mode == _Mode.auto) {
      final a = FallingWordStickersPose(0, 0, 0),
          b = FallingWordStickersPose(0, 0, 0);
      for (var i = 0; i < stickers.length; i++) {
        pose(i, _loopT - 1 / 60, a);
        pose(i, _loopT, b);
        _velocity[i].set((b.x - a.x) * 60, (b.y - a.y) * 60, (b.a - a.a) * 60);
      }
    } else if (_mode == _Mode.gliding) {
      for (final v in _velocity) {
        v.set(0, 0, 0);
      }
    }
    for (var i = 0; i < stickers.length; i++) {
      _floored[i] = poses[i].y <= stickers[i].rest.y + 1;
    }
    _mode = _Mode.physics;
    dragged = hit;
    _floored[hit] = true;
    order = [...order.where((i) => i != hit), hit];
    _grab = Offset(poses[hit].x - point.dx, poses[hit].y - point.dy);
    _finger = point;
    _fingerVelocity = Offset.zero;
    _fingerAt = at;
    _downAt = at;
    _travel = 0;
    onLift?.call();
    return true;
  }

  /// [at] is the pointer event's time in seconds (the block's clock when events carry none).
  void move(Offset point, double at) {
    final i = dragged;
    if (i == null) return;
    final dt = math.max(at - _fingerAt, 1 / 240);
    final v = (point - _finger) / dt;
    _fingerVelocity = _fingerVelocity * .6 + v * .4;
    _travel += (point - _finger).distance;
    _finger = point;
    _fingerAt = at;
    poses[i].x = point.dx + _grab.dx;
    poses[i].y = math.min(point.dy + _grab.dy, stickers[i].rest.y);
  }

  void end(double at, double now) {
    final i = dragged;
    if (i == null) return;
    dragged = null;
    _released = now;
    if (_travel < 8 && at - _downAt < .3) {
      // A tap: the sticker hops.
      _velocity[i].set(0, -900, stickers[i].spin > 0 ? 4 : -4);
    } else {
      final still = at - _fingerAt > .1;
      final vx = still ? 0.0 : _fingerVelocity.dx.clamp(-3000.0, 3000.0);
      final vy = still ? 0.0 : _fingerVelocity.dy.clamp(-3000.0, 3000.0);
      _velocity[i].set(vx, vy, vx * .004);
    }
  }

  bool _contains(Offset point, int i) {
    final c = stickers[i], p = poses[i];
    final dx = point.dx - p.x, dy = point.dy - p.y;
    final x = dx * math.cos(-p.a) - dy * math.sin(-p.a);
    final y = dx * math.sin(-p.a) + dy * math.cos(-p.a);
    return x.abs() <= c.width / 2 + 6 && y.abs() <= c.height / 2 + 6;
  }
}

double _easeOutCubic(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _easeInOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
double _smoothstep(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
