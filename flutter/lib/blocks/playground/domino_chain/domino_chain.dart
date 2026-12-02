import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'sim.dart';

/// The felt shader, loaded once.
abstract final class DominoChainResources {
  static ui.FragmentProgram? felt;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    felt = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/domino_chain/felt.frag',
    );
  }();
}

/// A run of ivory dominoes on a green felt table seen from above at an angle. Tap the first (or flick
/// any) and the run topples, each tile turning about its leading edge and striking the next; drag
/// across the table to lay a new run along your finger; sweep across a fallen run to stand it back
/// up, last tile first. With [autoPlay] it lays a spiral, tips it, sweeps it up and clears the
/// table every 12 s; a touch pauses that for 4 s.
class DominoChain extends StatefulWidget {
  const DominoChain({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this loop time (`% loop`): a fresh engine played up to it at 60 Hz.
  final double? previewTime;

  static const double loop = DominoChainTuning.loop;

  @override
  State<DominoChain> createState() => DominoChainState();
}

class DominoChainState extends State<DominoChain>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late DominoChainEngine engine = DominoChainEngine(
    auto: widget.autoPlay,
    reduced: false,
  );
  DominoChainLayout? _layout;
  bool _first = true;

  DominoChainEngine? _preview;
  double? _previewAt;

  // The touch: a pan (6 pt) and a tap (0.3 s, 10 pt) from one pointer, as in Swift.
  int? _pointer;
  Offset _start = Offset.zero;
  Duration _startStamp = Duration.zero;
  bool _panning = false;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  /// The engine the painter shows: the live one, or the preview's.
  DominoChainEngine get shown {
    final t = widget.previewTime;
    final layout = _layout;
    if (t == null || layout == null) return engine;
    final at = t % DominoChain.loop;
    if (_preview == null ||
        _previewAt != at ||
        !_preview!.layout.same(layout)) {
      final e = DominoChainEngine(auto: true, reduced: false)..layout = layout;
      e.frame(0);
      for (var i = 0, n = (at * 60).round(); i < n; i++) {
        e.frame(1 / 60);
      }
      e.events = 0;
      _preview = e;
      _previewAt = at;
    }
    return _preview!;
  }

  bool get _glowWaits {
    final live = engine.liveRun;
    return live.count > 1 &&
        !live.anyFallen &&
        !engine.drawing &&
        live.sink[0] == double.infinity;
  }

  @override
  void initState() {
    super.initState();
    if (DominoChainResources.felt == null) {
      DominoChainResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (engine.busy || (!reducedMotion && _glowWaits));

  @override
  void onReducedMotion(bool reduced) {
    engine = DominoChainEngine(
      auto: widget.autoPlay && !reduced,
      reduced: reduced,
    );
    final layout = _layout;
    if (layout != null) engine.layout = layout;
    _first = true;
    _frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    engine.frame(_first ? .016 : dt);
    _first = false;
    final ev = engine.events;
    if (ev != 0) {
      engine.events = 0;
      if (ev & DominoChainTuning.eventClick != 0) HapticFeedback.lightImpact();
      if (ev & DominoChainTuning.eventTipped != 0)
        HapticFeedback.mediumImpact();
      if (ev & DominoChainTuning.eventRaised != 0) HapticFeedback.heavyImpact();
    }
    _frame.value++;
  }

  @override
  void didUpdateWidget(DominoChain oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay)
      engine.setAuto(widget.autoPlay && !reducedMotion);
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _setLayout(Size size, EdgeInsets padding) {
    final next = DominoChainLayout(
      size.width,
      size.height,
      padding.top + DominoChainTuning.railAt,
    );
    if (next.same(_layout)) return;
    _layout = next;
    engine.layout = next;
    // The engine starts on its first frame with a layout: wake once the layout exists.
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  bool get _ignores => widget.previewTime != null;

  void _onDown(PointerDownEvent e) {
    if (_ignores || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _startStamp = e.timeStamp;
    _panning = false;
    _velocity.addPosition(e.timeStamp, e.localPosition);
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final p = e.localPosition;
    final d = p - _start;
    if (!_panning) {
      if (d.distance >= 6) {
        _panning = true;
        engine.panStart(_start.dx, _start.dy, p.dx, p.dy);
        wake();
      }
    } else {
      engine.panMove(p.dx, p.dy, d.dx, d.dy);
    }
    _frame.value++;
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    if (_panning) {
      final v = _velocity.getVelocity().pixelsPerSecond;
      engine.panEnd(v.dx, v.dy);
    } else if ((e.timeStamp - _startStamp).inMicroseconds <= 300000 &&
        (p - _start).distance <= 10) {
      engine.tap(p.dx, p.dy);
    }
    _panning = false;
    wake();
    _frame.value++;
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) engine.panEnd(0, 0, cancelled: true);
    _panning = false;
    wake();
  }

  void _tipFirst() {
    engine.tipFirst();
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _setLayout(constraints.biggest, padding);
        return Semantics(
          container: true,
          label:
              'A run of dominoes on a felt table. Tap the first tile to topple the run, drag to lay a new run, '
              'sweep across a fallen run to stand it up.',
          onTap: _tipFirst,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onCancel,
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _DominoChainPainter(
                  this,
                  padding,
                  MediaQuery.devicePixelRatioOf(context),
                  _frame,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

typedef _T = DominoChainTuning;
typedef _S = DominoChainSize;

class _DominoChainPainter extends CustomPainter {
  _DominoChainPainter(this.state, this.insets, this.dpr, Listenable frame)
    : super(repaint: frame);
  final DominoChainState state;
  final EdgeInsets insets;
  final double dpr;

  // The light: a lamp above and behind the table, to the left.
  static final double _l = math.sqrt(.42 * .42 + 1 + .25);
  static final double _lx = -.42 / _l, _ly = 1 / _l, _lz = .5 / _l;
  static const _ivory = (.95, .92, .85);
  static const double _pipRadius = 2.1;
  static const List<List<double>> _pipLayouts = [
    [],
    [0, 0],
    [-1, -1, 1, 1],
    [-1, -1, 0, 0, 1, 1],
    [-1, -1, 1, -1, -1, 1, 1, 1],
    [-1, -1, 1, -1, 0, 0, -1, 1, 1, 1],
    [-1, -1, 1, -1, -1, 0, 1, 0, -1, 1, 1, 1],
  ];
  // Faces as corner indices: front, back, top, left, right.
  static const _faces = [
    4,
    5,
    7,
    6,
    0,
    2,
    3,
    1,
    2,
    6,
    7,
    3,
    0,
    4,
    6,
    2,
    1,
    3,
    7,
    5,
  ];

  // The static table (room, felt, rail), baked per layout and pixel ratio.
  static ui.Image? _table;
  static Object? _tableKey;

  // Reused buffers: the frame allocates no lists.
  static final _q = Float64List(24);
  static final _sp = Float64List(24);
  static final _xs = Float64List(8);
  static final _ys = Float64List(8);
  static final _normals = Float64List(15);
  static final _m = Float64List(16)
    ..[10] = 1
    ..[15] = 1;
  static final _orderRun = Int32List(2 * _S.maxDominoes);
  static final _orderI = Int32List(2 * _S.maxDominoes);
  static final _orderDepth = Float64List(2 * _S.maxDominoes);
  static final _idx = Int32List(2 * _S.maxDominoes);

  static final _trace = Path();
  static final _shadows = Path();
  static final _contacts = Path();
  static final _face = Path();

  static final _fill = Paint();
  static final _tracePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4);
  static final _shadowPaint = Paint()
    ..color = const Color.fromRGBO(4, 16, 10, .42)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2);
  static final _contactPaint = Paint()
    ..color = const Color.fromRGBO(2, 10, 6, .5)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
  static final _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .6
    ..strokeJoin = StrokeJoin.round
    ..color = const Color.fromRGBO(70, 58, 40, .55);
  static final _groove = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .9
    ..strokeCap = StrokeCap.round
    ..color = const Color.fromRGBO(40, 36, 30, .75);
  static final _pip = Paint()..color = rgb(0x1c1c1e);
  static final _glow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
  static final _finger = Paint();
  static final _fingerRim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  void _bakeTable(DominoChainLayout layout) {
    final key = (
      layout.width,
      layout.height,
      layout.railY,
      dpr,
      DominoChainResources.felt != null,
    );
    if (_tableKey == key && _table != null) return;
    _table?.dispose();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr);
    _drawTable(canvas, layout);
    final picture = recorder.endRecording();
    _table = picture.toImageSync(
      (layout.width * dpr).ceil(),
      (layout.height * dpr).ceil(),
    );
    picture.dispose();
    _tableKey = key;
  }

  static void _drawTable(Canvas canvas, DominoChainLayout layout) {
    final width = layout.width, height = layout.height, railY = layout.railY;
    final paint = Paint()
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, railY), [
        rgb(0x07090a),
        rgb(0x141a17),
      ]);
    canvas.drawRect(Rect.fromLTWH(0, 0, width, railY + 2), paint);
    final program = DominoChainResources.felt;
    final felt = Rect.fromLTWH(0, railY, width, height - railY);
    layout.project(_T.spiralX - 30, 0, _T.spiralZ + 40);
    if (program != null) {
      final shader = program.fragmentShader()
        ..setFloat(0, width)
        ..setFloat(1, height)
        ..setFloat(2, layout.px)
        ..setFloat(3, layout.py)
        ..setFloat(4, width * .95)
        ..setFloat(5, railY);
      canvas.drawRect(felt, Paint()..shader = shader);
      shader.dispose();
    } else {
      canvas.drawRect(felt, Paint()..color = rgb(0x0f3a29));
    }
    final farZ = layout.farZ;
    layout.project(0, _T.railHeight, farZ);
    final ay = layout.py;
    layout.project(0, _T.railHeight, farZ + _T.railDepth);
    final by = layout.py;
    canvas.drawRect(
      Rect.fromLTWH(0, ay, width, railY - ay + .5),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, ay), Offset(0, railY), [
          rgb(0x6b4426),
          rgb(0x2a170b),
        ]),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, by, width, ay - by),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, by), Offset(0, ay), [
          rgb(0x3d2514),
          rgb(0x8a5a33),
        ]),
    );
    canvas.drawLine(
      Offset(0, ay),
      Offset(width, ay),
      Paint()
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(255, 214, 160, .45),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, railY, width, 22),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, railY), Offset(0, railY + 22), [
          rgb(0x000000, .55),
          rgb(0x000000, 0),
        ]),
    );
  }

  /// The 3D corners of a domino into [_q]; returns its opacity.
  double _corners(DominoChainEngine engine, DominoChainRun c, int i) {
    c.pop(i);
    final sc = engine.reduced ? 1.0 : c.popScale;
    final lift = engine.reduced ? 0.0 : c.popLift;
    final fx = c.hx[i], fz = c.hz[i];
    final lx = -fz, lz = fx;
    final ct = math.cos(c.tilt[i]), st = math.sin(c.tilt[i]);
    final th = _S.t * sc, hh = _S.h * sc, ww = _S.w * sc;
    final px = c.x[i] + fx * (th / 2);
    final pz = c.z[i] + fz * (th / 2);
    for (var a = 0; a < 2; a++) {
      for (var b = 0; b < 2; b++) {
        for (var k = 0; k < 2; k++) {
          final la = a == 0 ? -th : 0.0;
          final lb = b == 0 ? 0.0 : hh;
          final lc = (k == 0 ? -.5 : .5) * ww;
          final ra = la * ct + lb * st;
          final rb = -la * st + lb * ct;
          final n = (a * 4 + b * 2 + k) * 3;
          _q[n] = px + fx * ra + lx * lc;
          _q[n + 1] = rb + lift;
          _q[n + 2] = pz + fz * ra + lz * lc;
        }
      }
    }
    return c.popAlpha;
  }

  void _addShadow(
    DominoChainEngine engine,
    DominoChainLayout layout,
    DominoChainRun c,
    int i,
  ) {
    final alpha = _corners(engine, c, i);
    if (alpha < .3) return;
    for (var k = 0; k < 8; k++) {
      final y = math.max(0.0, _q[k * 3 + 1]);
      final x = _q[k * 3] - (_lx / _ly) * y;
      final z = _q[k * 3 + 2] - (_lz / _ly) * y;
      layout.project(x, 0, z);
      _xs[k] = layout.px;
      _ys[k] = layout.py;
    }
    var start = 0;
    for (var k = 1; k < 8; k++) {
      if (_xs[k] < _xs[start] || (_xs[k] == _xs[start] && _ys[k] < _ys[start]))
        start = k;
    }
    var cur = start;
    var first = true;
    for (var it = 0; it < 9; it++) {
      if (first) {
        _shadows.moveTo(_xs[cur], _ys[cur]);
      } else {
        _shadows.lineTo(_xs[cur], _ys[cur]);
      }
      first = false;
      var next = (cur + 1) % 8;
      for (var k = 0; k < 8; k++) {
        final cross =
            (_xs[next] - _xs[cur]) * (_ys[k] - _ys[cur]) -
            (_ys[next] - _ys[cur]) * (_xs[k] - _xs[cur]);
        if (cross < 0) next = k;
      }
      cur = next;
      if (cur == start) break;
    }
    _shadows.close();
    if (_q[1] < 1.5) {
      layout.project(_q[0], 0, _q[2]);
      _contacts.moveTo(layout.px, layout.py);
      layout.project(_q[3], 0, _q[5]);
      _contacts.lineTo(layout.px, layout.py);
      layout.project(_q[15], 0, _q[17]);
      _contacts.lineTo(layout.px, layout.py);
      layout.project(_q[12], 0, _q[14]);
      _contacts
        ..lineTo(layout.px, layout.py)
        ..close();
    }
  }

  void _drawDomino(
    Canvas canvas,
    DominoChainEngine engine,
    DominoChainLayout layout,
    DominoChainRun c,
    int i,
  ) {
    final alpha = _corners(engine, c, i);
    if (alpha <= .01) return;
    for (var k = 0; k < 8; k++) {
      layout.project(_q[k * 3], _q[k * 3 + 1], _q[k * 3 + 2]);
      _sp[k * 3] = layout.px;
      _sp[k * 3 + 1] = layout.py;
      _sp[k * 3 + 2] = layout.depth;
    }
    final fx = c.hx[i], fz = c.hz[i];
    final lx = -fz, lz = fx;
    final ct = math.cos(c.tilt[i]), st = math.sin(c.tilt[i]);
    _normals
      ..[0] = fx * ct
      ..[1] = -st
      ..[2] = fz * ct
      ..[3] = -fx * ct
      ..[4] = st
      ..[5] = -fz * ct
      ..[6] = fx * st
      ..[7] = ct
      ..[8] = fz * st
      ..[9] = -lx
      ..[10] = 0
      ..[11] = -lz
      ..[12] = lx
      ..[13] = 0
      ..[14] = lz;
    final layer = alpha < 1;
    if (layer) {
      var l = _sp[0], t = _sp[1], r = l, b = t;
      for (var k = 1; k < 8; k++) {
        l = math.min(l, _sp[k * 3]);
        r = math.max(r, _sp[k * 3]);
        t = math.min(t, _sp[k * 3 + 1]);
        b = math.max(b, _sp[k * 3 + 1]);
      }
      canvas.saveLayer(
        Rect.fromLTRB(l - 2, t - 2, r + 2, b + 2),
        Paint()..color = rgb(0xFFFFFF, alpha),
      );
    }
    for (var f = 0; f < 5; f++) {
      final a = _faces[f * 4],
          b = _faces[f * 4 + 1],
          cc = _faces[f * 4 + 2],
          d = _faces[f * 4 + 3];
      final nx = _normals[f * 3],
          ny = _normals[f * 3 + 1],
          nz = _normals[f * 3 + 2];
      final mx = (_q[a * 3] + _q[cc * 3]) / 2;
      final my = (_q[a * 3 + 1] + _q[cc * 3 + 1]) / 2;
      final mz = (_q[a * 3 + 2] + _q[cc * 3 + 2]) / 2;
      if (nx * (0 - mx) + ny * (_T.camY - my) + nz * (_T.camZ - mz) <= 0)
        continue;
      final lit = math.max(0.0, nx * _lx + ny * _ly + nz * _lz);
      final shade = .52 + .5 * lit;
      final r = (math.min(1.0, _ivory.$1 * shade) * 255).round();
      final g = (math.min(1.0, _ivory.$2 * shade) * 255).round();
      final bl = (math.min(1.0, _ivory.$3 * shade * .98) * 255).round();
      _face
        ..reset()
        ..moveTo(_sp[a * 3], _sp[a * 3 + 1])
        ..lineTo(_sp[b * 3], _sp[b * 3 + 1])
        ..lineTo(_sp[cc * 3], _sp[cc * 3 + 1])
        ..lineTo(_sp[d * 3], _sp[d * 3 + 1])
        ..close();
      _fill.color = Color.fromARGB(255, r, g, bl);
      canvas
        ..drawPath(_face, _fill)
        ..drawPath(_face, _edge);
      if (f <= 1) {
        final ox = _sp[a * 3], oy = _sp[a * 3 + 1];
        final bottom = f == 0 ? 5 : 1;
        final top = f == 0 ? 6 : 2;
        _m
          ..[0] = (_sp[bottom * 3] - ox) / _S.w
          ..[1] = (_sp[bottom * 3 + 1] - oy) / _S.w
          ..[4] = (_sp[top * 3] - ox) / _S.h
          ..[5] = (_sp[top * 3 + 1] - oy) / _S.h
          ..[12] = ox
          ..[13] = oy;
        canvas
          ..save()
          ..transform(_m)
          ..drawLine(
            const Offset(3, _S.h / 2),
            const Offset(_S.w - 3, _S.h / 2),
            _groove,
          );
        if (f == 0) {
          for (var h = 0; h < 2; h++) {
            final pips = _pipLayouts[h == 0 ? c.pipsA[i] : c.pipsB[i]];
            final v0 = h == 0 ? _S.h * .25 : _S.h * .75;
            for (var k = 0; k < pips.length; k += 2) {
              canvas.drawCircle(
                Offset(_S.w / 2 + pips[k] * 5.2, v0 + pips[k + 1] * 5.2),
                _pipRadius,
                _pip,
              );
            }
          }
        }
        canvas.restore();
      }
    }
    if (layer) canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x07090a));
    final layout = state._layout;
    if (layout == null) return;
    final engine = state.shown;
    if (engine.started) {
      _bakeTable(layout);
      canvas.drawImageRect(
        _table!,
        Rect.fromLTWH(
          0,
          0,
          _table!.width.toDouble(),
          _table!.height.toDouble(),
        ),
        Rect.fromLTWH(0, 0, _table!.width / dpr, _table!.height / dpr),
        _fill..color = rgb(0xFFFFFF),
      );
      _scene(canvas, engine, layout);
    }
    _text(canvas, size, engine);
  }

  void _scene(
    Canvas canvas,
    DominoChainEngine engine,
    DominoChainLayout layout,
  ) {
    final live = engine.liveRun;
    final time = live.time;
    final traceAlpha = engine.drawing
        ? 1.0
        : math.max(0.0, 1 - (time - engine.traceEnd) / .6);
    if (traceAlpha > 0 && engine.pathX.length > 1) {
      _trace.reset();
      for (var k = 0; k < engine.pathX.length; k++) {
        layout.project(engine.pathX[k], 0, engine.pathZ[k]);
        k == 0
            ? _trace.moveTo(layout.px, layout.py)
            : _trace.lineTo(layout.px, layout.py);
      }
      _tracePaint.color = Color.fromRGBO(235, 245, 225, .32 * traceAlpha);
      canvas.drawPath(_trace, _tracePaint);
    }

    // Every domino of both runs, far to near (stable insertion sort, as in RN).
    var n = 0;
    for (var k = 0; k < 2; k++) {
      final c = engine.chains[k];
      for (var i = 0; i < c.count; i++) {
        final s = math.sin(c.tilt[i]);
        layout.project(
          c.x[i] + c.hx[i] * (_S.h / 2) * s,
          0,
          c.z[i] + c.hz[i] * (_S.h / 2) * s,
        );
        _orderRun[n] = k;
        _orderI[n] = i;
        _orderDepth[n] = layout.depth;
        var j = n;
        while (j > 0 && _orderDepth[_idx[j - 1]] < _orderDepth[n]) {
          _idx[j] = _idx[j - 1];
          j--;
        }
        _idx[j] = n;
        n++;
      }
    }

    _shadows.reset();
    _contacts.reset();
    for (var k = 0; k < n; k++) {
      final o = _idx[k];
      _addShadow(engine, layout, engine.chains[_orderRun[o]], _orderI[o]);
    }
    canvas
      ..drawPath(_shadows, _shadowPaint)
      ..drawPath(_contacts, _contactPaint);
    for (var k = 0; k < n; k++) {
      final o = _idx[k];
      _drawDomino(
        canvas,
        engine,
        layout,
        engine.chains[_orderRun[o]],
        _orderI[o],
      );
    }

    // A soft glow under the first tile while the run waits to be tipped.
    if (live.count > 1 &&
        !live.anyFallen &&
        !engine.drawing &&
        live.sink[0] == double.infinity) {
      final settle = clamp01((live.time - live.born[live.count - 1] - .4) / .5);
      if (settle > 0) {
        final pulse = engine.reduced ? .5 : .5 + .5 * math.sin(live.time * 3.2);
        layout.project(live.x[0], 0, live.z[0]);
        final r = 17 + 4 * pulse;
        _glow.color = Color.fromRGBO(
          250,
          236,
          190,
          ((.22 + .3 * pulse) * settle).clamp(0.0, 1.0),
        );
        canvas.drawOval(
          Rect.fromLTWH(layout.px - r, layout.py - r * .62, r * 2, r * 1.24),
          _glow,
        );
      }
    }

    final g = engine.ghost;
    if (g > .01) {
      final c = Offset(engine.fingerX, engine.fingerY);
      _finger.color = rgb(0xFFFFFF, .16 * g);
      _fingerRim.color = rgb(0xFFFFFF, .5 * g);
      canvas
        ..drawCircle(c, 17, _finger)
        ..drawCircle(c, 17, _fingerRim);
    }
  }

  static final _hintStyle =
      typeStyle(
        13,
        const Color.fromRGBO(243, 234, 216, .82),
        weight: FontWeight.w500,
        kerning: .2,
      ).copyWith(
        shadows: const [
          Shadow(
            color: Color.fromRGBO(0, 0, 0, .5),
            offset: Offset(0, 1),
            blurRadius: 2,
          ),
        ],
      );

  void _text(Canvas canvas, Size size, DominoChainEngine engine) {
    final top = insets.top + 22;
    final eyebrow = textPainter(
      'TABLE NO. 4',
      typeStyle(11, rgb(0xc9a978), weight: FontWeight.w700, kerning: 1.6),
    );
    eyebrow.paint(canvas, Offset(24, top));
    final title = textPainter(
      'Domino Run',
      typeStyle(28, rgb(0xf3ead8), weight: FontWeight.w600, kerning: -.2),
    );
    title.paint(canvas, Offset(24, top + eyebrow.height + 4));
    final hint = textPainter(
      engine.wasFallen
          ? 'Sweep across to stand them back up'
          : 'Tap the first tile · drag to lay a new run',
      _hintStyle,
      width: math.max(0, size.width - 32),
      align: TextAlign.center,
    );
    hint.paint(
      canvas,
      Offset(16, size.height - insets.bottom - 18 - hint.height),
    );
  }

  @override
  bool shouldRepaint(_DominoChainPainter old) =>
      old.insets != insets || old.dpr != dpr;
}
