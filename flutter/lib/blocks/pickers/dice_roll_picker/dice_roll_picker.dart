import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'math.dart';
import 'motion.dart';

typedef _D = DiceMath;
typedef _A = DiceRollPickerMotion;

/// Dice Roll Picker — a board-game night screen ("Game Table — Who goes first?"). Two ivory dice,
/// drawn in 3D (projected rounded cubes, lit faces, concave pips, shadows that grow and soften with
/// height) sit on green felt in a walnut tray. Flick on the table to throw: the dice tumble, hop,
/// bounce off the far rim and settle on their faces; their sum picks a player, whose avatar pops
/// and wears a "Starts" tag while the line rolls to "11 · Priya starts". Push a die with a finger
/// to roll it over by hand; let go and it settles flat on the nearest face.
///
/// [autoPlay] picks the dice up, throws them (5 and 6) and slides them home on an 8 s loop. 2 s
/// after the last touch (once the dice are still) they slide home to 3 and 4 (1.6 s) and the loop
/// restarts. Reduce Motion: no loop; a throw places the dice at once.
class DiceRollPicker extends StatefulWidget {
  const DiceRollPicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = DiceRollPickerMotion.loop;

  @override
  State<DiceRollPicker> createState() => DiceRollPickerState();
}

/// What one frame shows.
class DiceShot {
  DiceShot(this.a, this.b, this.k, this.pop, this.chosen, this.sum);
  DicePose a, b;
  double k, pop;
  int chosen, sum;
}

const _still = 0, _thrown = 1, _slide = 2;

/// A die's motion: still at a pose, a throw, or a slide from one pose to another.
class _Die {
  _Die.still(this.pose) : kind = _still;
  _Die.thrown(this.t0, this.th) : kind = _thrown;
  _Die.slide(
    this.t0,
    this.dur,
    this.m0,
    this.m1,
    this.p0x,
    this.p0y,
    this.p1x,
    this.p1y,
  ) : kind = _slide;

  final int kind;
  DicePose? pose;
  DiceThrow? th;
  double t0 = 0, dur = 0, p0x = 0, p0y = 0, p1x = 0, p1y = 0;
  DiceMat? m0, m1;
  bool done = true;

  /// Where the die is at [now]; [done] says whether its motion is over.
  DicePose eval(double now) {
    switch (kind) {
      case _still:
        done = true;
        return pose!;
      case _thrown:
        final s = now - t0;
        done = s >= _D.throwEnd;
        return _D.throwPose(th!, _D.clamp(s, 0, _D.throwEnd));
      default:
        final u = (now - t0) / dur;
        done = u >= 1;
        return _D.slidePose(m0!, m1!, p0x, p0y, p1x, p1y, u);
    }
  }
}

/// The clock, the dice's motions and the finger, stepped once a frame (Swift's
/// `DiceRollPickerEngine`, on the block's clock).
class DiceRollPickerEngine {
  static const _idle = 2.0, _slideTime = 1.6, _flick = 650.0;

  /// 0 loop / rest, 1 a finger is in charge, 2 sliding home.
  int mode = 0;
  double loopT = -1,
      _lastTouch = 0,
      _settledSince = -1,
      _returnAt = -1,
      _now = 0;
  bool? _wasAuto;
  bool _touchStarted = false, _ignored = false, _landed = false;
  bool settled = false;
  int _dragging = -1;
  double _prevX = 0, _prevY = 0;
  List<_Die> _dice = [_Die.still(_A.restPoses[0]), _Die.still(_A.restPoses[1])];
  double _resK = 0, _resPop = 0;
  int _resChosen = 0, _resSum = 7;
  DiceShot shot = DiceShot(_A.restPoses[0], _A.restPoses[1], 0, 0, 3, 7);

  bool get touching => _touchStarted;

  DiceShot step(
    double t1,
    double raw, {
    required bool auto,
    required bool reduced,
  }) {
    _now = t1;
    final dt = raw.clamp(0.0, .05);
    if (_wasAuto != auto) {
      _wasAuto = auto;
      mode = 0;
      loopT = auto ? 0 : -1;
    }
    settled = false;
    if (mode == 0 && loopT >= 0) {
      // A frame that stalls pauses the loop instead of skipping ahead.
      if (raw > 0 && raw <= .25) {
        loopT = (loopT + raw) % _A.loop;
        if (_A.loop - loopT < 1e-9) loopT = 0;
      }
      return shot = autoShot(loopT, shot);
    }
    final a = _dice[0].eval(t1), doneA = _dice[0].done;
    final b = _dice[1].eval(t1), doneB = _dice[1].done;
    final atRest = mode != 2 && _dragging < 0 && doneA && doneB;
    if (atRest) {
      if (_settledSince < 0) {
        _settledSince = t1;
        _resSum = _D.topFace(a.m) + _D.topFace(b.m);
        _resChosen = DicePlayer.forSum(_resSum);
      }
      _resPop = reduced ? 1 : _A.springIn(t1 - _settledSince);
    } else {
      _settledSince = -1;
      _resPop *= math.exp(-dt * 8);
    }
    // Reduce Motion: the line is there at once.
    _resK = reduced
        ? (atRest ? 1 : 0)
        : _resK + ((atRest ? 1 : 0) - _resK) * (1 - math.exp(-dt * 10));
    if (mode == 1 && auto && atRest && t1 - _lastTouch > _idle) {
      // Slide home from wherever the dice lie.
      mode = 2;
      _returnAt = t1;
      final cur = [a, b];
      _dice = [
        for (var i = 0; i < 2; i++)
          _Die.slide(
            t1,
            _slideTime,
            cur[i].m,
            _A.restM[i],
            cur[i].x,
            cur[i].y,
            _A.restPoses[i].x,
            _A.restPoses[i].y,
          ),
      ];
    } else if (mode == 2 && t1 > _returnAt + _slideTime + .2) {
      mode = 0;
      _dice = [_Die.still(_A.restPoses[0]), _Die.still(_A.restPoses[1])];
      loopT = 0;
    }
    // A light tap as the result lands (finger throws only).
    final isLanded = mode == 1 && _resK > .5;
    if (isLanded && !_landed) HapticFeedback.lightImpact();
    _landed = isLanded;
    settled =
        !auto &&
        atRest &&
        !_touchStarted &&
        t1 - _settledSince > 1.4 &&
        (_resK - 1).abs() < .002;
    shot
      ..a = a
      ..b = b
      ..k = _resK
      ..pop = _resPop
      ..chosen = _resChosen
      ..sum = _resSum;
    return shot;
  }

  /// The film at loop time [t], written into [into].
  static DiceShot autoShot(double t, DiceShot into) {
    final (k, pop) = _A.autoResult(t);
    return into
      ..a = _A.autoPose(0, t)
      ..b = _A.autoPose(1, t)
      ..k = k
      ..pop = pop
      ..chosen = 5
      ..sum = _A.autoSum;
  }

  /// Hands control to the finger: freezes whatever plays into still dice.
  void _takeOver() {
    if (mode != 1) _dice = [_Die.still(shot.a), _Die.still(shot.b)];
    mode = 1;
    loopT = -1;
    _lastTouch = _now;
  }

  void _throwAll(double bias, {required bool reduced}) {
    _takeOver();
    final t1 = _now;
    final next = <_Die>[];
    for (var i = 0; i < 2; i++) {
      final cur = _dice[i].eval(t1);
      // A throw's outcome from the moment it was thrown (seeded, so it needs no random source).
      final seed = (t1 * 997).floorToDouble() + i * 131;
      final face = 1 + (_D.hash(seed) * 6).floor();
      final yaw = (_D.hash(seed + 1) - .5) * 1.4;
      final fx =
          (i == 0 ? -40.0 : 42.0) + bias * 30 + (_D.hash(seed + 2) - .5) * 24;
      final fy = 18 + _D.hash(seed + 3) * 40;
      final end = _D.faceUp(face, yaw);
      if (reduced) {
        next.add(_Die.still(DicePose(end, fx, fy, 0)));
        continue;
      }
      final th = _D.makeThrow(
        cur.m,
        end,
        cur.x,
        cur.y,
        fx,
        fy,
        h0: cur.hop,
        k: 2 + (_D.hash(seed + 4) * 2).floorToDouble(),
        rimY: _A.rimY,
      );
      next.add(_Die.thrown(t1 + i * .05, th));
    }
    _dice = next;
  }

  void roll(double now, {required bool reduced}) {
    _now = now;
    _throwAll(0, reduced: reduced);
  }

  void drag(double now, Offset p, DiceGeo g) {
    _now = now;
    if (!_touchStarted) {
      _touchStarted = true;
      if (p.dy > g.resultBase - 30) {
        _ignored = true;
        return;
      }
      _ignored = false;
      _takeOver();
      // A die under the finger? (projected centre, generous radius)
      var hit = -1;
      var best = _D.edge * .85;
      for (var i = 0; i < 2; i++) {
        final q = i == 0 ? shot.a : shot.b;
        final z = q.hop + _D.support(q.m);
        final d = (Offset(g.sx(q.x, q.y, z), g.sy(q.x, q.y, z)) - p).distance;
        if (d < best) {
          best = d;
          hit = i;
        }
      }
      final poses = [shot.a, shot.b];
      if (hit >= 0 && poses[hit].hop < 4) {
        _dragging = hit;
        _dice[hit] = _Die.still(poses[hit]);
        final w = _D.unproject(g.cx, g.cy, p.dx, p.dy, _D.half);
        _prevX = w.$1;
        _prevY = w.$2;
      }
      return;
    }
    if (_ignored) return;
    _lastTouch = now;
    final i = _dragging;
    if (i < 0 || _dice[i].kind != _still) return;
    final pose = _dice[i].pose!;
    final (wx, wy) = _D.unproject(g.cx, g.cy, p.dx, p.dy, _D.half);
    final x = _D.clamp(
      pose.x + (wx - _prevX),
      _D.tableX0 + _D.half + 2,
      _D.tableX1 - _D.half - 2,
    );
    final y = _D.clamp(
      pose.y + (wy - _prevY),
      _D.tableY0 + _D.half + 2,
      _D.tableY1 - _D.half - 2,
    );
    final dx = x - pose.x, dy = y - pose.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    var m = pose.m;
    // Pushed along the felt it tips over: a quarter turn per edge length, about z × direction.
    if (dist > .01)
      m =
          _D.axisAngle(
            -dy / dist,
            dx / dist,
            0,
            dist / _D.edge * (math.pi / 2),
          ) *
          m;
    _dice[i] = _Die.still(DicePose(m, x, y, 0));
    _prevX = wx;
    _prevY = wy;
  }

  /// Returns true when a die was let go (a selection tick).
  bool release(double now, Offset velocity, {required bool reduced}) {
    _now = now;
    try {
      if (_ignored) return false;
      _lastTouch = now;
      final i = _dragging;
      if (i >= 0) {
        _dragging = -1;
        final p = _dice[i].eval(now);
        final flat = _D.snapFlat(p.m);
        _dice[i] = reduced
            ? _Die.still(DicePose(flat, p.x, p.y, 0))
            : _Die.slide(now, .28, p.m, flat, p.x, p.y, p.x, p.y);
        return true;
      } else if (velocity.distance > _flick) {
        _throwAll(_D.clamp(velocity.dx / 2500, -.6, .6), reduced: reduced);
      }
      return false;
    } finally {
      _touchStarted = false;
    }
  }
}

class DiceRollPickerState extends State<DiceRollPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = DiceRollPickerEngine();
  final _repaint = ValueNotifier(0);
  late final _painter = _DicePainter(this, _repaint);
  final _preview = DiceShot(_A.restPoses[0], _A.restPoses[1], 0, 0, 5, 11);

  DiceGeo? geo;
  ui.Picture? _room;
  List<ui.Picture> _avatars = const [];
  bool _roomTiles = false;

  int? _pointer;
  bool _onButton = false;
  VelocityTracker? _tracker;

  // The button's press scale: a spring (response 0.25 s, damping 0.8) from where it was.
  double _pressFrom = 1, _pressTo = 1, _pressAt = -1e9, _pressV = 0;
  static final _pressK = springStiffness(.25);

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// What the painter draws.
  DiceShot get shot => widget.previewTime != null
      ? DiceRollPickerEngine.autoShot(widget.previewTime! % _A.loop, _preview)
      : engine.shot;

  double pressScale(double now) => spring(
    _pressFrom,
    _pressTo,
    now - _pressAt,
    velocity: _pressV,
    stiffness: _pressK,
    damping: .8,
  );

  bool get _pressMoving =>
      now - _pressAt < springSettleTime(stiffness: _pressK, damping: .8);

  @override
  void initState() {
    super.initState();
    DiceRollPickerArt.load().then((_) {
      if (!mounted) return;
      _dropArt();
      _repaint.value++;
    });
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _dropArt();
    _repaint.value++;
  }

  void _dropArt() {
    _room?.dispose();
    _room = null;
    for (final p in _avatars) {
      p.dispose();
    }
    _avatars = const [];
  }

  /// The baked room and avatars for [g] (recorded again when the layout, the tiles or fonts change).
  (ui.Picture, List<ui.Picture>) art(DiceGeo g) {
    final tiles = DiceRollPickerArt.grain != null;
    if (_room == null || g != geo || tiles != _roomTiles) {
      _dropArt();
      geo = g;
      _roomTiles = tiles;
      _room = DiceRollPickerArt.room(g);
      _avatars = [
        for (var i = 0; i < DicePlayer.all.length; i++)
          DiceRollPickerArt.avatar(i, g.avatarR),
      ];
    }
    return (_room!, _avatars);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto ||
          !engine.settled ||
          _pointer != null ||
          engine.touching ||
          _pressMoving);

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime == null)
      engine.step(now, dt, auto: _auto, reduced: reducedMotion);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(DiceRollPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropArt();
    _repaint.dispose();
    super.dispose();
  }

  Rect _button(DiceGeo g) => Rect.fromLTWH(16, g.ctaTop, g.w - 32, 56);

  void _press(bool down) {
    final v = pressScale(now);
    const h = 1e-3;
    _pressV = (pressScale(now + h) - v) / h;
    _pressFrom = v;
    _pressTo = down ? .97 : 1;
    _pressAt = now;
  }

  void _down(PointerDownEvent e) {
    final g = geo;
    if (widget.previewTime != null || _pointer != null || g == null) return;
    _pointer = e.pointer;
    _onButton = RRect.fromRectAndRadius(
      _button(g),
      const Radius.circular(28),
    ).contains(e.localPosition);
    if (_onButton) {
      _press(true);
    } else {
      _tracker = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
      engine.drag(now, e.localPosition, g);
    }
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final g = geo;
    if (e.pointer != _pointer || g == null || _onButton) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    engine.drag(now, e.localPosition, g);
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    final g = geo;
    if (e.pointer != _pointer || g == null) return;
    _pointer = null;
    if (_onButton) {
      _press(false);
      if (e is PointerUpEvent &&
          _button(g).inflate(8).contains(e.localPosition)) {
        engine.roll(now, reduced: reducedMotion);
      }
    } else {
      final v = e is PointerUpEvent
          ? (_tracker?.getVelocity().pixelsPerSecond ?? Offset.zero)
          : Offset.zero;
      if (engine.release(now, v, reduced: reducedMotion))
        HapticFeedback.selectionClick();
    }
    _tracker = null;
    _onButton = false;
    _repaint.value++;
    wake();
  }

  void _rollFromSemantics() {
    if (widget.previewTime != null) return;
    engine.roll(now, reduced: reducedMotion);
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x1A1512),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          geo = DiceGeo(size.width, size.height, pad.top, pad.bottom);
          final g = geo!;
          return Stack(
            children: [
              Semantics(
                label:
                    'Two dice on a felt table. Flick to throw them, or push a die to turn it by hand.',
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _painter, size: Size.infinite),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: _button(g),
                child: Semantics(
                  button: true,
                  label: 'Roll the dice',
                  onTap: _rollFromSemantics,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DicePainter extends CustomPainter {
  _DicePainter(this.state, Listenable repaint) : super(repaint: repaint);

  final DiceRollPickerState state;

  static const _pips = <List<(double, double)>>[
    [],
    [(0, 0)],
    [(-1, -1), (1, 1)],
    [(-1, -1), (0, 0), (1, 1)],
    [(-1, -1), (1, -1), (-1, 1), (1, 1)],
    [(-1, -1), (1, -1), (-1, 1), (1, 1), (0, 0)],
    [(-1, -1), (-1, 0), (-1, 1), (1, -1), (1, 0), (1, 1)],
  ];
  static const _facePos = [3, 2, 1], _faceNeg = [4, 5, 6];
  static const _ivR = .965, _ivG = .935, _ivB = .86;

  final _pts = Float64List(16);
  final _order = Int32List(8);
  final _hull = Int32List(18);
  final _path = Path();
  final _face = Path();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _affine = Float64List(16);
  final _rgb = Float64List(3);
  final _blurPaint = Paint();

  static final _tag = typeStyle(9, rgb(0x3A2610), weight: FontWeight.w800);
  static final _nameBright = typeStyle(
    13,
    rgb(0xF3EADB),
    weight: FontWeight.w600,
  );
  static final _prompt = typeStyle(13, rgb(0xF3EADB), weight: FontWeight.w600);
  static final _result = typeStyle(20, rgb(0xFFF4DC), weight: FontWeight.w700);
  static final _eyebrow = typeStyle(
    11,
    rgb(0xF3EADB, .5),
    weight: FontWeight.w700,
    kerning: 1.8,
  );
  static final _title = typeStyle(
    30,
    rgb(0xF7EEDF),
    weight: FontWeight.w700,
    kerning: -.4,
  );
  static final _sub = typeStyle(15, rgb(0xF3EADB, .6));
  static final _cta = typeStyle(17, rgb(0x3A2610), weight: FontWeight.w700);

  @override
  void paint(Canvas canvas, Size size) {
    final g = state.geo;
    if (g == null) return;
    final (room, avatars) = state.art(g);
    canvas.drawPicture(room);
    final f = state.shot;
    _shadow(canvas, g, f.a);
    _shadow(canvas, g, f.b);
    // The die farther away (larger y) first.
    if (f.a.y > f.b.y) {
      _die(canvas, g, f.a);
      _die(canvas, g, f.b);
    } else {
      _die(canvas, g, f.b);
      _die(canvas, g, f.a);
    }
    _avatarRow(canvas, g, avatars, f.pop, f.chosen);
    _resultLine(
      canvas,
      g,
      '${f.sum} · ${DicePlayer.all[f.chosen].name} starts',
      f.k,
    );
    _header(canvas, g);
    _button(canvas, g, state.pressScale(state.now));
  }

  /// Writes the 8 projected corners of the inner cube (or their shadow on the felt) into [_pts].
  void _corners(DiceGeo g, DicePose pose, double zc, bool shadow) {
    final e = pose.m.e;
    for (var i = 0; i < 8; i++) {
      final ax = i & 1 != 0 ? _D.inner : -_D.inner;
      final ay = i & 2 != 0 ? _D.inner : -_D.inner;
      final az = i & 4 != 0 ? _D.inner : -_D.inner;
      final rx = e[0] * ax + e[1] * ay + e[2] * az;
      final ry = e[3] * ax + e[4] * ay + e[5] * az;
      final rz = e[6] * ax + e[7] * ay + e[8] * az;
      double x, y, z;
      if (shadow) {
        final h = zc + rz;
        x = pose.x + rx - _D.lx / _D.lz * h;
        y = pose.y + ry - _D.ly / _D.lz * h;
        z = 0;
      } else {
        x = pose.x + rx;
        y = pose.y + ry;
        z = zc + rz;
      }
      _pts[i * 2] = g.sx(x, y, z);
      _pts[i * 2 + 1] = g.sy(x, y, z);
    }
  }

  double _cross(int o, int a, int b) =>
      (_pts[a * 2] - _pts[o * 2]) * (_pts[b * 2 + 1] - _pts[o * 2 + 1]) -
      (_pts[a * 2 + 1] - _pts[o * 2 + 1]) * (_pts[b * 2] - _pts[o * 2]);

  bool _after(int a, int b) =>
      _pts[a * 2] > _pts[b * 2] ||
      _pts[a * 2] == _pts[b * 2] && _pts[a * 2 + 1] > _pts[b * 2 + 1];

  /// The convex hull of [_pts] into [_path] (Andrew's monotone chain).
  void _hullPath() {
    for (var i = 0; i < 8; i++) {
      _order[i] = i;
    }
    for (var i = 1; i < 8; i++) {
      final v = _order[i];
      var j = i - 1;

      while (j >= 0 && _after(_order[j], v)) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = v;
    }
    var n = 0;
    for (var i = 0; i < 8; i++) {
      final q = _order[i];
      while (n >= 2 && _cross(_hull[n - 2], _hull[n - 1], q) <= 0) {
        n--;
      }
      _hull[n++] = q;
    }
    final lower = n;
    for (var i = 6; i >= 0; i--) {
      final q = _order[i];
      while (n >= lower + 1 && _cross(_hull[n - 2], _hull[n - 1], q) <= 0) {
        n--;
      }
      _hull[n++] = q;
    }
    n--;
    _path.reset();
    for (var i = 0; i < n; i++) {
      final q = _hull[i];
      if (i == 0) {
        _path.moveTo(_pts[q * 2], _pts[q * 2 + 1]);
      } else {
        _path.lineTo(_pts[q * 2], _pts[q * 2 + 1]);
      }
    }
    _path.close();
  }

  /// The die's shadow on the felt.
  void _shadow(Canvas canvas, DiceGeo g, DicePose pose) {
    final zc = pose.hop + _D.support(pose.m);
    final lift = _D.clamp(pose.hop / 90, 0, 1);
    _corners(g, pose, zc, true);
    _hullPath();
    final sigma = 6 + lift * 10;
    canvas.saveLayer(
      _path.getBounds().inflate(_D.round + 3 * sigma),
      _layer
        ..color = const Color(0xFFFFFFFF)
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.decal,
        ),
    );
    canvas.drawPath(
      _path,
      _stroke
        ..strokeWidth = _D.round * 2
        ..color = rgb(0x02100A, .5 - .3 * lift),
    );
    canvas.drawPath(_path, _fill..color = rgb(0x02100A, .55 - .35 * lift));
    canvas.restore();
    _layer.imageFilter = null;
  }

  /// Lambert plus a Blinn highlight on the ivory, into [_rgb].
  void _shade(
    double nx,
    double ny,
    double nz,
    double ax,
    double ay,
    double az,
    double k,
  ) {
    const lx = _D.lx, ly = _D.ly, lz = _D.lz;
    final diff = math.max(0.0, nx * lx + ny * ly + nz * lz);
    // Direction toward the camera.
    var vx = -ax, vy = -_D.camD * _D.cosE - ay, vz = _D.camD * _D.sinE - az;
    final vl = math.sqrt(vx * vx + vy * vy + vz * vz);
    vx /= vl;
    vy /= vl;
    vz /= vl;
    final hx = lx + vx, hy = ly + vy, hz = lz + vz;
    final hl = math.sqrt(hx * hx + hy * hy + hz * hz);
    final spec =
        math.pow(math.max(0.0, (nx * hx + ny * hy + nz * hz) / hl), 36) * .28;
    final lit = (.5 + .55 * diff) * k;
    _rgb[0] = math.min(1, _ivR * lit + spec);
    _rgb[1] = math.min(1, _ivG * lit + spec);
    _rgb[2] = math.min(1, _ivB * lit + spec * .95);
  }

  Color _color([double a = 1]) =>
      Color.from(alpha: a, red: _rgb[0], green: _rgb[1], blue: _rgb[2]);

  void _die(Canvas canvas, DiceGeo g, DicePose pose) {
    final m = pose.m.e;
    final zc = pose.hop + _D.support(pose.m);
    final cx = pose.x, cy = pose.y, cz = zc;
    final ps = _D.ps(cy, cz);
    // Rounded silhouette: the inner cube's outline, stroked round by the corner radius.
    _corners(g, pose, zc, false);
    _hullPath();
    _shade(0, -.35, .94, cx, cy, cz, .82);
    final edge = _color();
    canvas.drawPath(_path, _fill..color = edge);
    canvas.drawPath(
      _path,
      _stroke
        ..strokeWidth = _D.round * 2 * ps
        ..color = edge,
    );
    for (var k = 0; k < 3; k++) {
      for (var side = 0; side < 2; side++) {
        final sgn = side == 0 ? -1.0 : 1.0;
        final nx = m[k] * sgn, ny = m[3 + k] * sgn, nz = m[6 + k] * sgn;
        final fx = cx + nx * _D.half,
            fy = cy + ny * _D.half,
            fz = cz + nz * _D.half;
        var vx = -fx, vy = -_D.camD * _D.cosE - fy, vz = _D.camD * _D.sinE - fz;
        final vl = math.sqrt(vx * vx + vy * vy + vz * vz);
        vx /= vl;
        vy /= vl;
        vz /= vl;
        final facing = nx * vx + ny * vy + nz * vz;
        if (facing <= .01) continue;
        final k1 = (k + 1) % 3, k2 = (k + 2) % 3;
        final ux = m[k1], uy = m[3 + k1], uz = m[6 + k1];
        final wx = m[k2], wy = m[3 + k2], wz = m[6 + k2];
        _face.reset();
        for (var c = 0; c < 4; c++) {
          final a = c == 0 || c == 3 ? -1.0 : 1.0, b = c < 2 ? -1.0 : 1.0;
          final x = fx + (ux * a + wx * b) * _D.inner;
          final y = fy + (uy * a + wy * b) * _D.inner;
          final z = fz + (uz * a + wz * b) * _D.inner;
          if (c == 0) {
            _face.moveTo(g.sx(x, y, z), g.sy(x, y, z));
          } else {
            _face.lineTo(g.sx(x, y, z), g.sy(x, y, z));
          }
        }
        _face.close();
        _shade(nx, ny, nz, fx, fy, fz, 1);
        canvas.drawPath(_face, _fill..color = _color());
        // The flat face blends into the rounded edge: a soft band in the face's own colour.
        final w = _D.round * .9 * ps;
        const sigma = _D.round * .35;
        _stroke.color = _color(.181);
        for (final o in const [2.4, .8, -.8, -2.4]) {
          canvas.drawPath(
            _face,
            _stroke..strokeWidth = math.max(.5, w + o * sigma),
          );
        }
        // Pips: a projected circle each, darker floor offset away from the light (concave).
        final value = sgn > 0 ? _facePos[k] : _faceNeg[k];
        const spread = _D.edge * .245;
        final pr = _D.edge * (value == 1 ? .13 : .082);
        final lu = _D.lx * ux + _D.ly * uy + _D.lz * uz;
        final lv = _D.lx * wx + _D.ly * wy + _D.lz * wz;
        final alpha = _D.clamp((facing - .01) / .25, 0, 1);
        final red = value == 1;
        final base = rgb(red ? 0x9E1F1A : 0x2B1D17, alpha);
        final floor = rgb(red ? 0x6E100C : 0x140C09, alpha);
        final glint = rgb(red ? 0xD65A4C : 0x6B5A4C, alpha * .35);
        for (final (pa, pb) in _pips[value]) {
          final ox = fx + ux * (pa * spread) + wx * (pb * spread);
          final oy = fy + uy * (pa * spread) + wy * (pb * spread);
          final oz = fz + uz * (pa * spread) + wz * (pb * spread);
          final p0x = g.sx(ox, oy, oz), p0y = g.sy(ox, oy, oz);
          final pux = ox + ux * pr, puy = oy + uy * pr, puz = oz + uz * pr;
          final pvx = ox + wx * pr, pvy = oy + wy * pr, pvz = oz + wz * pr;
          _affine
            ..[0] = g.sx(pux, puy, puz) - p0x
            ..[1] = g.sy(pux, puy, puz) - p0y
            ..[4] = g.sx(pvx, pvy, pvz) - p0x
            ..[5] = g.sy(pvx, pvy, pvz) - p0y
            ..[10] = 1
            ..[12] = p0x
            ..[13] = p0y
            ..[15] = 1;
          canvas.save();
          canvas.transform(_affine);
          canvas.drawOval(
            const Rect.fromLTWH(-1, -1, 2, 2),
            _fill..color = base,
          );
          canvas.drawOval(
            Rect.fromLTWH(-lu * .28 - .78, -lv * .28 - .78, 1.56, 1.56),
            _fill..color = floor,
          );
          canvas.drawOval(
            Rect.fromLTWH(lu * .42 - .45, lv * .42 - .45, .9, .9),
            _fill..color = glint,
          );
          canvas.restore();
        }
      }
    }
    // A thin bright rim on the lit side of the silhouette.
    canvas.save();
    canvas.translate(-.6, -.8);
    canvas.drawPath(
      _path,
      _stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFAF0, .22),
    );
    canvas.restore();
  }

  void _faded(Canvas canvas, Rect bounds, double a, void Function() draw) {
    if (a <= .001) return;
    if (a >= .999) {
      draw();
      return;
    }
    canvas.saveLayer(bounds, _layer..color = Color.fromRGBO(255, 255, 255, a));
    draw();
    canvas.restore();
  }

  /// Avatars; the chosen one pops (0 … 1.3), wears a ring and the tag.
  void _avatarRow(
    Canvas canvas,
    DiceGeo g,
    List<ui.Picture> sprites,
    double pop,
    int chosen,
  ) {
    final r = g.avatarR, cy = g.avatarY;
    for (var i = 0; i < sprites.length; i++) {
      final x = 16 + g.cell * (i + .5);
      final k = i == chosen ? pop : 0.0;
      final s = 1 + .16 * k;
      final lift = 6 * k;
      canvas.save();
      canvas.translate(x, cy - lift);
      canvas.scale(s);
      if (k > .01) {
        // The lifted avatar's shadow grows and softens.
        canvas.drawOval(
          Rect.fromLTWH(-r, 3 + lift * .6 - r, r * 2, r * 2),
          _blurPaint
            ..color = rgb(0x000000, .12 * math.min(k, 1.3))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 + 6 * k),
        );
      }
      canvas.drawPicture(sprites[i]);
      if (k > .01) {
        canvas.drawCircle(
          Offset.zero,
          r + 3.5,
          _stroke
            ..strokeWidth = 2.2
            ..color = rgb(0xF2C46B, math.min(k, 1)),
        );
      }
      canvas.restore();
      if (i == chosen && pop > .02) {
        final p = DicePlayer.all[i];
        final al = _D.clamp(pop, 0, 1);
        // The name brightens from 0.6 (baked) to 1.
        final name = textPainter(p.name, _nameBright);
        _faded(
          canvas,
          Rect.fromLTWH(x - name.width / 2 - 2, cy + r, name.width + 4, 30),
          al,
          () {
            paintBaseline(canvas, name, x, cy + r + 20, anchor: .5);
          },
        );
        final tag = textPainter('STARTS', _tag);
        final tw = tag.width + 14;
        final ty = cy - r * s - lift - 26 + (1 - al) * 8;
        final pill = Rect.fromLTWH(x - tw / 2, ty, tw, 18);
        _faded(canvas, pill.inflate(2), al, () {
          canvas.drawRRect(
            RRect.fromRectAndRadius(pill, const Radius.circular(9)),
            _fill..color = rgb(0xF2C46B),
          );
          paintBaseline(canvas, tag, x - tw / 2 + 7, ty + 12.5);
        });
      }
    }
  }

  /// The result line: rolls from the prompt (k = 0) to "11 · Priya starts" (k = 1).
  void _resultLine(Canvas canvas, DiceGeo g, String line, double k) {
    const travel = 22.0;
    final clip = Rect.fromLTWH(0, g.resultBase - 26, g.w, 34);
    canvas.save();
    canvas.clipRect(clip);
    for (var j = 0; j < 2; j++) {
      final a = 1.0 - math.min(1.0, (j - k).abs());
      if (a <= .01) continue;
      final p = j == 0
          ? textPainter('Flick the dice to pick who starts', _prompt)
          : textPainter(line, _result);
      _faded(canvas, clip, j == 0 ? a * .6 : a, () {
        paintBaseline(
          canvas,
          p,
          g.cx,
          g.resultBase + (j - k) * travel,
          anchor: .5,
        );
      });
    }
    canvas.restore();
  }

  void _header(Canvas canvas, DiceGeo g) {
    var y = g.top + 16;
    for (final (text, style) in [
      ('GAME TABLE · THURSDAY', _eyebrow),
      ('Who goes first?', _title),
      ('Harbor Lights · round 2 of 3', _sub),
    ]) {
      final p = textPainter(text, style);
      p.paint(canvas, Offset(24, y));
      y += p.height + 6;
    }
  }

  void _button(Canvas canvas, DiceGeo g, double scale) {
    final rect = Rect.fromLTWH(16, g.ctaTop, g.w - 32, 56);
    final pill = RRect.fromRectAndRadius(rect, const Radius.circular(28));
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.scale(scale);
    canvas.translate(-rect.center.dx, -rect.center.dy);
    canvas.drawRRect(
      pill.shift(const Offset(0, 10)),
      _blurPaint
        ..color = rgb(0xF2C46B, .22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawRRect(
      pill.shift(const Offset(0, 1)),
      _blurPaint
        ..color = rgb(0x000000, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawRRect(pill, _fill..color = rgb(0xF2C46B));
    // The icon (a die face, 20 pt) and the label, 10 pt apart, centred.
    final label = textPainter('Roll the dice', _cta);
    final left = rect.center.dx - (20 + 10 + label.width) / 2;
    final top = rect.center.dy - 10;
    final ink = rgb(0x3A2610);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(left + .75, top + .75, 18.5, 18.5),
        const Radius.circular(4.25),
      ),
      _stroke
        ..strokeWidth = 1.5
        ..color = ink,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(left + 5.5 + 4.5 * i, top + 5.5 + 4.5 * i),
        1.5,
        _fill..color = ink,
      );
    }
    label.paint(canvas, Offset(left + 30, rect.center.dy - label.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DicePainter old) => false;
}
