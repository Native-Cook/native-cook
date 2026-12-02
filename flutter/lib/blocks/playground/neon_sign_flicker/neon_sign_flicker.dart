import 'dart:math' as math;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'engine.dart';

export 'art.dart' show NeonSignFlickerResources;

typedef _M = NsfMetrics;

/// A hand-bent neon sign, "open late" in rose and ice-blue script beside an amber cocktail glass,
/// hanging on two chains in front of a dark brick wall. The tubes buzz on letter by letter and warm
/// up, one letter never quite works, and the wall takes the colour of whatever is lit. Tap a word
/// to switch it; drag the sign to swing it on its chains.
///
/// [autoPlay] powers the sign on, browns it out, swings it and powers it down on a 12 s loop; a
/// touch pauses it for 4 s, then it starts over. Reduce Motion: no script, no buzz or stutter,
/// words fade in, the sign does not swing.
class NeonSignFlicker extends StatefulWidget {
  const NeonSignFlicker({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = NsfTiming.loop;

  @override
  State<NeonSignFlicker> createState() => NeonSignFlickerState();
}

class NeonSignFlickerState extends State<NeonSignFlicker>
    with SingleTickerProviderStateMixin, EngineClock {
  static NsfScene get _scene => NsfScene.shared;

  late final NsfEngine engine = _newEngine();
  final _painter = NsfPainter();
  final _repaint = ValueNotifier(0);
  NsfBakes? _bakes;
  (Size, double)? _bakeKey;
  NsfLayout? _layout;
  double _layoutTop = 0;

  NsfEngine? _preview;
  double? _previewAt;

  // The finger: a pan after 4 pt of travel, a tap lifted within 0.35 s that never travelled.
  int? _pointer;
  Offset _start = Offset.zero;
  double _downAt = 0;
  bool _panning = false;
  VelocityTracker? _velocity;

  bool get _auto => widget.autoPlay && !reducedMotion;

  static NsfEngine _newEngine({bool looping = false}) => NsfEngine(
    word: [for (final p in _scene.pieces) p.word],
    order: [for (final p in _scene.pieces) p.order],
    faulty: _scene.faulty,
    looping: looping,
  );

  @override
  void initState() {
    super.initState();
    _loadResources();
  }

  /// The block loads its own shader: without this only tests (which preload it) ever draw the art.
  void _loadResources() {
    if (NeonSignFlickerResources.wall != null) return;
    NeonSignFlickerResources.load().then(
      (_) {
        if (mounted) _repaint.value++;
      },
      onError: (Object e, StackTrace s) => FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: s,
          library: 'neon_sign_flicker',
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(NeonSignFlicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) engine.restartScript();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _bakes?.dispose();
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.restartScript();
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (_auto || engine.busy || _pointer != null);

  @override
  void onTick(double now, double dt) {
    engine.step(dt, looping: _auto, reduced: reducedMotion);
    _repaint.value++;
  }

  /// The engine to draw: the live one, or the preview's, replayed when its moment changes.
  NsfEngine engineFor() {
    final t = widget.previewTime;
    if (t == null) return engine;
    final at = t % NsfTiming.loop;
    if (_preview == null || _previewAt != at) {
      _preview = _newEngine(looping: true)..run((at / NsfTiming.tick).round());
      _previewAt = at;
    }
    return _preview!;
  }

  NsfBakes? _bakesFor(Size size, double scale) {
    final key = (size, scale);
    if (_bakeKey != key) {
      _bakes?.dispose();
      _bakes = NsfBakes.make(_scene, size, scale);
      _bakeKey = key;
    }
    return _bakes;
  }

  // MARK: touch

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _downAt = now;
    _panning = false;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    wake();
  }

  void _move(PointerMoveEvent e) {
    final layout = _layout;
    if (e.pointer != _pointer || layout == null) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final p = e.localPosition;
    if (!_panning && (p - _start).distance >= 4) {
      _panning = true;
      if (!reducedMotion && (p - layout.pivot).distance >= 40) {
        engine.grab(layout.angleOf(p), _M.userHold);
      }
    }
    if (_panning) engine.drag(layout.angleOf(p), _M.maxSwing, _M.rubber);
    wake();
  }

  void _up(PointerEvent e) {
    final layout = _layout;
    if (e.pointer != _pointer || layout == null) return;
    _pointer = null;
    final p = e.localPosition;
    if (e is PointerCancelEvent) {
      engine.release(0, _M.maxSpin, _M.userHold);
    } else if (_panning) {
      final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
      final rx = p.dx - layout.pivot.dx, ry = p.dy - layout.pivot.dy;
      final spin = (rx * v.dy - ry * v.dx) / math.max(rx * rx + ry * ry, 900);
      engine.release(spin, _M.maxSpin, _M.userHold);
    } else if (now - _downAt <= .35) {
      _tap(p, layout);
    }
    _velocity = null;
    wake();
  }

  /// Switches the word nearest the finger (within 14 pt of a letter's box), in the sign's frame.
  void _tap(Offset p, NsfLayout layout) {
    final st = engine.sim;
    final dx = p.dx - layout.pivot.dx, dy = p.dy - layout.pivot.dy;
    final c = math.cos(st.theta), s = math.sin(st.theta);
    final lx = layout.pivotLocal.dx + c * dx + s * dy;
    final ly = layout.pivotLocal.dy - s * dx + c * dy;
    var hit = -1;
    var best = double.infinity;
    for (final piece in _scene.pieces) {
      final b = piece.box;
      final ox = math.max(math.max(b.left - lx, 0.0), lx - b.right);
      final oy = math.max(math.max(b.top - ly, 0.0), ly - b.bottom);
      final off = math.sqrt(ox * ox + oy * oy);
      if (off < 14 && off < best) {
        best = off;
        hit = piece.word;
      }
    }
    if (hit < 0) return;
    engine.touched(_M.userHold);
    st.setWord(hit, st.on[hit] == 1 ? 0 : 1);
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final scale = math.min(3.0, MediaQuery.devicePixelRatioOf(context));
    return ColoredBox(
      color: rgb(_M.background),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            label:
                'Neon sign: open, late, cocktail glass. Tap a word to switch it, drag to swing the sign.',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _SignPainter(this, padding.top, scale, _repaint),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: padding.bottom + 22,
            child: IgnorePointer(
              child: Text(
                'Tap a word to switch it · Drag to swing',
                textAlign: TextAlign.center,
                style: typeStyle(
                  13,
                  rgb(0x7d6e66),
                  weight: FontWeight.w500,
                  kerning: .3,
                  family: 'Avenir Next',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SignPainter extends CustomPainter {
  _SignPainter(this.state, this.top, this.scale, Listenable repaint)
    : super(repaint: repaint);
  final NeonSignFlickerState state;
  final double top, scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scene = NsfScene.shared;
    var layout = state._layout;
    if (layout == null || layout.size != size || state._layoutTop != top) {
      layout = state._layout = NsfLayout(size, top, scene.panel);
      state._layoutTop = top;
    }
    final e = state.engineFor();
    state._painter.draw(
      canvas,
      layout,
      scene,
      state._bakesFor(size, scale),
      e.sim.level,
      e.sim.words,
      e.sim.theta,
    );
  }

  @override
  bool shouldRepaint(_SignPainter old) => old.top != top || old.scale != scale;
}
