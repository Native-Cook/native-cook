import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = SlinkyStairsMotion;

/// Slinky Stairs — "Desk Toys", a toy-physics playground: a steel slinky on a three-step maple
/// staircase on a walnut desk, under a warm lamp.
///
/// It walks down by itself: the top end tips over and lands on the next step, the coils pour
/// through the arch, the last end flips over onto the new stack (motion.dart has the timeline).
/// Grab the top coil and pull: the slinky stretches from its stack after the finger,
/// rubber-banding past 300 pt; let go and it collapses back on an underdamped spring (16 rad/s,
/// damping 0.32), squashing below its height and ringing. A touch while it walks lets the current
/// step finish at 4x first. 2 s after the last touch it is lifted back to the top step (0.9 s) and
/// the loop starts again. Reduced motion: no loop; the slinky rests on the top step, and a drag
/// still stretches it.
class SlinkyStairs extends StatefulWidget {
  const SlinkyStairs({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the 9 s walk-down-and-lift loop until touched.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = SlinkyStairsMotion.loop;

  static const labels = [
    'Ready',
    'Step 1 of 3',
    'Step 2 of 3',
    'Step 3 of 3',
    'Landed',
    'Ready',
  ];

  @override
  State<SlinkyStairs> createState() => SlinkyStairsState();
}

enum SlinkyStairsMode { auto, touch, back }

/// The loop clock and the finger's spring, stepped once a frame like the RN frame callback.
class SlinkyStairsEngine {
  static const _backFor = .9;
  static const _maxPull = 300.0;

  final pose = SlinkyStairsPose();
  double touchX = 0, touchY = 0, touchOn = 0;

  double clock = 0;
  double _loopStart = 0;
  SlinkyStairsMode mode = SlinkyStairsMode.auto;

  // The finger's model.
  int k = 0;
  double px = 0, py = 0, vx = 0, vy = 0;
  bool grab = false;
  double _offX = 0, _offY = 0;
  double _fingerX = 0, _fingerY = 0;
  double _lastTouch = 0;
  double ff = -1, _ffTo = 0;
  double _backAt = -1;
  bool _snapped = true;
  int _tick = 0;
  bool _ignoring = false;

  /// Called when the loop takes over again without autoplay (the clock may sleep).
  void Function()? onIdle;

  void _resetSim() {
    k = 0;
    px = py = vx = vy = 0;
    grab = false;
    _offX = _offY = _fingerX = _fingerY = 0;
    _lastTouch = 0;
    ff = -1;
    _ffTo = 0;
    _backAt = -1;
    _snapped = true;
    _tick = 0;
  }

  void _backToLoop(double at, bool auto) {
    _resetSim();
    mode = SlinkyStairsMode.auto;
    _loopStart = at;
    if (!auto) onIdle?.call();
  }

  /// One frame of [dt] seconds; fills [pose] and the touch marker.
  void step(double dt, SlinkyStairsGeo g, bool auto) {
    // A stalled frame pauses the clock instead of skipping ahead.
    clock += math.min(math.max(dt, 0), 1 / 20);
    final at = clock;
    if (mode != SlinkyStairsMode.auto) {
      final restX = g.baseX[k], restY = g.restTopY(k);
      if (ff >= 0) {
        // The current step finishes at 4x before the finger takes the top coil.
        ff += dt * 4;
        if (ff >= _ffTo) {
          ff = -1;
          px = restX;
          py = restY;
          vx = vy = 0;
          _offX = restX - _fingerX;
          _offY = restY - _fingerY;
        }
      } else if (!grab) {
        // Underdamped spring back onto the stack, in small steps.
        const w = 16.0, z = .32, n = 4;
        final h = math.min(math.max(dt, 0), 1 / 20) / n;
        final before = py - restY;
        for (var i = 0; i < n; i++) {
          vx += (-w * w * (px - restX) - 2 * z * w * vx) * h;
          vy += (-w * w * (py - restY) - 2 * z * w * vy) * h;
          px += vx * h;
          py += vy * h;
        }
        if (!_snapped && before < 0 && py - restY >= 0) {
          _snapped = true;
          HapticFeedback.lightImpact();
        }
      }
      if (mode == SlinkyStairsMode.touch &&
          !grab &&
          ff < 0 &&
          at - _lastTouch > 2) {
        if (k == 0) {
          _backToLoop(at, auto);
        } else {
          _backAt = at;
          mode = SlinkyStairsMode.back;
        }
      } else if (mode == SlinkyStairsMode.back && at - _backAt >= _backFor) {
        _backToLoop(at, auto);
      }
    }
    touchX = _fingerX;
    touchY = _fingerY;
    touchOn = mode == SlinkyStairsMode.touch && grab ? 1 : 0;
    if (mode == SlinkyStairsMode.auto) {
      final t = auto ? (at - _loopStart) % _M.loop : 0.0;
      _M.loopPose(math.max(0, t), g, pose);
      return;
    }
    if (ff >= 0) {
      _M.loopPose(ff, g, pose);
      return;
    }
    pose.clear();
    if (mode == SlinkyStairsMode.back) {
      final v = math.min(1.0, (at - _backAt) / _backFor);
      _M.liftRings(g, k, v, pose);
      final e = _M.easeInOutCubic(v);
      pose.shadow(g.baseX[k], g.baseY[k], g.r, 1 - math.min(1.0, v * 4));
      pose.shadow(g.baseX[0], g.baseY[0], g.r, math.max(0.0, (v - .7) / .3));
      pose.label = 4 + e;
      return;
    }
    _M.stretchRings(g, k, px, py, pose);
    pose.shadow(g.baseX[k], g.baseY[k], g.r, 1);
    pose.label = k == 3 ? 4 : k.toDouble();
  }

  /// Freezes the loop where it is (finishing a step at 4x if one is under way).
  void _takeOver(double at, SlinkyStairsGeo g, bool auto) {
    _resetSim();
    _lastTouch = at;
    final t = auto ? (at - _loopStart) % _M.loop : 0.0;
    if (t >= _M.walkFrom && t < 6.4) {
      final step = math.min(2, ((t - _M.walkFrom) / _M.stepFor).floor());
      ff = t;
      _ffTo = _M.walkFrom + (step + 1) * _M.stepFor;
      k = step + 1;
    } else if (t >= _M.liftFrom && t < _M.liftFrom + _M.liftFor) {
      ff = t;
      _ffTo = _M.liftFrom + _M.liftFor;
      k = 0;
    } else {
      k = t >= 6.4 && t < _M.liftFrom ? 3 : 0;
    }
    px = g.baseX[k];
    py = g.restTopY(k);
    mode = SlinkyStairsMode.touch;
  }

  /// A finger lands; false when it is ignored (not on the slinky).
  bool begin(Offset e, SlinkyStairsGeo g, bool auto) {
    if (mode == SlinkyStairsMode.back || e.dy > g.panelY || e.dy < g.top + 96) {
      _ignoring = true;
      return false;
    }
    final at = clock;
    if (mode == SlinkyStairsMode.auto) _takeOver(at, g, auto);
    final restY = g.restTopY(k);
    final nearX = (e.dx - g.baseX[k]).abs() < g.r + 40;
    final nearY = e.dy > math.min(restY, py) - 60 && e.dy < g.baseY[k] + 20;
    if (ff < 0 && !(nearX && nearY)) {
      _ignoring = true;
      _lastTouch = at;
      // The loop was frozen by this touch, so the clock must run until it comes back.
      return true;
    }
    _ignoring = false;
    grab = true;
    _snapped = false;
    _tick = 0;
    _lastTouch = at;
    _fingerX = e.dx;
    _fingerY = e.dy;
    _offX = px - e.dx;
    _offY = py - e.dy;
    HapticFeedback.lightImpact();
    return true;
  }

  void move(Offset e, Offset velocity, SlinkyStairsGeo g) {
    if (_ignoring) return;
    _lastTouch = clock;
    _fingerX = e.dx;
    _fingerY = e.dy;
    if (ff >= 0) return;
    final bx = g.baseX[k], by = g.baseY[k];
    var dx = e.dx + _offX - bx;
    var dy = e.dy + _offY - by;
    // It cannot be pushed into the step, nor squashed below half its height.
    dy = math.min(dy, -(_M.n - 1) * g.pitch * .5);
    final l = math.sqrt(dx * dx + dy * dy);
    if (l > _maxPull) {
      final over = l - _maxPull;
      final l2 = _maxPull + over / (1 + over / 100);
      dx *= l2 / l;
      dy *= l2 / l;
    }
    px = bx + dx;
    py = by + dy;
    vx = velocity.dx;
    vy = velocity.dy;
    final step = (math.sqrt(dx * dx + dy * dy) / 60).floor();
    if (step != _tick) {
      _tick = step;
      HapticFeedback.selectionClick();
    }
  }

  void end(Offset velocity) {
    if (_ignoring) {
      _ignoring = false;
      return;
    }
    grab = false;
    _lastTouch = clock;
    if (velocity != Offset.zero) {
      vx = velocity.dx;
      vy = velocity.dy;
    }
    vx = vx.clamp(-1500.0, 1500.0);
    vy = vy.clamp(-1500.0, 1500.0);
  }
}

class SlinkyStairsState extends State<SlinkyStairs>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final engine = SlinkyStairsEngine();
  final _preview = SlinkyStairsPose();
  SlinkyStairsGeo? geo;
  bool _busy = false;
  bool _down = false;
  int? _pointer;
  VelocityTracker? _tracker;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The pose on screen.
  SlinkyStairsPose get shown {
    final preview = widget.previewTime;
    final g = geo;
    if (preview == null || g == null) return engine.pose;
    var t = preview % _M.loop;
    if (t < 0) t += _M.loop;
    _M.loopPose(t, g, _preview);
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    engine.onIdle = () => _busy = false;
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SlinkyStairs oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  /// Before the first layout there is no geometry: count that as moving so the clock starts.
  @override
  bool get moving =>
      widget.previewTime == null && (geo == null || _auto || _busy);

  @override
  void onTick(double now, double dt) {
    final g = geo;
    if (g == null) return;
    engine.step(dt, g, _auto);
    _repaint.value++;
  }

  void _syncRest() {
    final g = geo;
    if (g != null && widget.previewTime == null) engine.step(0, g, _auto);
  }

  void _onDown(PointerDownEvent e) {
    final g = geo;
    if (g == null || widget.previewTime != null || _down) return;
    _down = true;
    _pointer = e.pointer;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    if (engine.begin(e.localPosition, g, _auto)) _busy = true;
    engine.move(e.localPosition, Offset.zero, g);
    _syncRest();
    _repaint.value++;
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    final g = geo;
    if (g == null || e.pointer != _pointer) return;
    final tracker = _tracker!..addPosition(e.timeStamp, e.localPosition);
    final v = tracker.getVelocity().pixelsPerSecond;
    engine.move(e.localPosition, v, g);
    _syncRest();
    _repaint.value++;
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    final v = e is PointerUpEvent
        ? _tracker!.getVelocity().pixelsPerSecond
        : Offset.zero;
    _down = false;
    _pointer = null;
    _tracker = null;
    engine.end(v);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth, h = constraints.maxHeight;
        if (geo == null || !geo!.same(w, h, padding.top, padding.bottom)) {
          final first = geo == null;
          geo = SlinkyStairsGeo(w, h, padding.top, padding.bottom);
          _syncRest();
          if (first) {
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Semantics(
            label:
                'A steel slinky walking down three wooden steps. Drag its top coil to stretch it.',
            child: CustomPaint(
              size: Size(w, h),
              painter: _Painter(this, geo!, reduced, _repaint),
            ),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.geo, this.reduced, Listenable repaint)
    : super(repaint: repaint);

  final SlinkyStairsState state;
  final SlinkyStairsGeo geo;
  final bool reduced;

  static SlinkyStairsArt? _art;

  static const _ink = 0xF1E9DE;
  static const _amber = 0xF0BE7E;
  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    var art = _art;
    if (art == null || art.geo != geo) {
      art?.dispose();
      art = _art = SlinkyStairsArt(geo);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPicture(art.scene);
    final e = state.engine;
    final preview = state.widget.previewTime != null;
    art.frame(canvas, state.shown, e.touchX, e.touchY, preview ? 0 : e.touchOn);
    _label(canvas, state.shown.label);
    _texts(canvas);
    canvas.restore();
  }

  /// The step label, rolling from one line to the next.
  void _label(Canvas canvas, double label) {
    final roll = reduced ? 0.0 : 26.0;
    final x = 36.0, y = geo.panelY + 16;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(x, y, 180, 30));
    final style = typeStyle(
      22,
      rgb(_ink),
      weight: FontWeight.w700,
      tabular: true,
    );
    for (var i = 0; i < SlinkyStairs.labels.length; i++) {
      final d = i - label;
      final opacity = math.max(0.0, 1 - d.abs());
      if (opacity <= 0) continue;
      final painter = textPainter(SlinkyStairs.labels[i], style, maxLines: 1);
      final at = Offset(x, y + 1 + d * roll);
      paintGroup(
        canvas,
        at & painter.size,
        opacity,
        () => painter.paint(canvas, at),
      );
    }
    canvas.restore();
  }

  void _texts(Canvas canvas) {
    final g = geo;
    // Header.
    var y = g.top + 14;
    final eyebrow = textPainter(
      'DESK TOYS',
      typeStyle(12, rgb(_amber), weight: FontWeight.w700, kerning: 3),
    );
    eyebrow.paint(canvas, Offset(24, y));
    y += eyebrow.height + 4;
    final title = textPainter(
      'Slinky',
      typeStyle(34, rgb(_ink), weight: FontWeight.w700, kerning: -.6),
    );
    title.paint(canvas, Offset(24, y));
    y += title.height + 4;
    textPainter(
      'A walk down three maple steps',
      typeStyle(15, rgb(_ink, .62), weight: FontWeight.w500),
    ).paint(canvas, Offset(24, y));

    // Panel.
    final x0 = 16.0 + 20;
    final rowW = g.w - 32 - 40;
    var py = g.panelY + 16;
    final chip = textPainter(
      'Spring steel',
      typeStyle(12, rgb(_amber), weight: FontWeight.w600),
    );
    final chipW = chip.width + 24;
    final chipRect = Rect.fromLTWH(x0 + rowW - chipW, py + 2, chipW, 26);
    canvas.drawRRect(
      RRect.fromRectAndRadius(chipRect, const Radius.circular(13)),
      _fill..color = rgb(0xF0BE7E, .14),
    );
    chip.paint(
      canvas,
      Offset(chipRect.left + 12, chipRect.center.dy - chip.height / 2),
    );
    py += 30 + 6;
    final hint = textPainter(
      'Drag the top coil to stretch it, then let go',
      typeStyle(14, rgb(_ink, .62), weight: FontWeight.w500),
    );
    if (hint.width > rowW) {
      final s = math.max(.8, rowW / hint.width);
      canvas.save();
      canvas.translate(x0, py + hint.height * (1 - s) / 2);
      canvas.scale(s);
      hint.paint(canvas, Offset.zero);
      canvas.restore();
    } else {
      hint.paint(canvas, Offset(x0, py));
    }
    py += hint.height + 6 + 8;
    var x = x0;
    const stats = [('40', 'coils'), ('1.7 s', 'per step'), ('92 g', 'weight')];
    final value = typeStyle(
      13,
      rgb(_ink),
      weight: FontWeight.w600,
      tabular: true,
    );
    final unit = typeStyle(13, rgb(_ink, .42), weight: FontWeight.w500);
    for (final (v, u) in stats) {
      final a = textPainter(v, value), b = textPainter(' $u', unit);
      a.paint(canvas, Offset(x, py));
      b.paint(canvas, Offset(x + a.width, py));
      x += a.width + b.width + 18;
    }
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.geo != geo || old.reduced != reduced || old.state != state;
}
