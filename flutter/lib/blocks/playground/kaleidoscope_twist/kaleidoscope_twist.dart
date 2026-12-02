import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'sim.dart';

typedef _K = KtConst;
typedef _M = KtMetrics;

/// The block's shader, loaded once.
abstract final class KaleidoscopeTwistResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  /// Whether a load has started (the widget starts it itself; the tests check that).
  static bool get loadStarted => _loading != null;

  static Future<void> load() => _loading ??= () async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/kaleidoscope_twist/kaleidoscope_view.frag',
    );
  }();
}

/// A kaleidoscope seen through its brass eyepiece. Coloured glass beads and shards lie loose in a
/// round chamber and tumble as it turns; mirrors fold one wedge of it into a mandala of 6 to 12
/// segments. Drag around the window to turn the chamber, pinch to change the mirrors, tap to drop
/// another bead in.
///
/// [autoPlay] turns the chamber, shakes it twice and changes the mirrors (8, 12, 6, 8) on a 14 s
/// loop, an iris closing over the seam. After a touch the script waits 4 s and picks up again.
/// Reduce Motion: no script and no shakes, the iris open, the mirrors change at once; the frame
/// holds still until a touch.
class KaleidoscopeTwist extends StatefulWidget {
  const KaleidoscopeTwist({
    super.key,
    this.autoPlay = true,
    this.seed = 20261014,
    this.previewTime,
  });

  final bool autoPlay;

  /// Seed of the pieces in the chamber.
  final int seed;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _K.loop;

  @override
  State<KaleidoscopeTwist> createState() => KaleidoscopeTwistState();
}

enum _Mode { idle, maybe, pan, pinch, done }

class KaleidoscopeTwistState extends State<KaleidoscopeTwist>
    with SingleTickerProviderStateMixin, EngineClock {
  late KtSim sim = _fresh();
  final _art = KtArt();
  final _repaint = ValueNotifier(0);
  KtLayout? layout;
  double _acc = 0, _stillUntil = -1;
  int _stepped = 0, _drawn = -1;
  double? _previewBuilt;

  // Touch: the race of pan (one finger after 4 pt), pinch (two fingers before the pan) and tap.
  _Mode _mode = _Mode.idle;
  final _pointers = <int, Offset>{};
  final _order = <int>[];
  Offset _start = Offset.zero;
  double _began = 0,
      _pinchDistance = 1,
      _fingerLast = 0,
      _pinchFrom = _K.segStart,
      _shownEven = _K.segStart;
  final _samples = <(double, Offset)>[];

  bool get _auto => widget.autoPlay && !reducedMotion;

  KtSim _fresh() =>
      KtSim(widget.seed, looping: _auto, reduced: reducedMotion)
        ..iris = reducedMotion ? 1 : 0;

  @override
  void initState() {
    super.initState();
    _preview();
    // The mirrors are the shader: without it the window stays dark. Tests preload it; the app
    // must load it here.
    if (KaleidoscopeTwistResources.program == null) {
      KaleidoscopeTwistResources.load().then(
        (_) {
          if (mounted) _repaint.value++;
        },
        onError: (Object error, StackTrace stack) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'kaleidoscope_twist',
            context: ErrorDescription('loading the mirror shader'),
          ),
        ),
      );
    }
  }

  @override
  void didUpdateWidget(KaleidoscopeTwist oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seed != widget.seed) sim = _fresh();
    if (oldWidget.autoPlay != widget.autoPlay) sim.hold = 0;
    _preview();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    sim
      ..reduced = reduced
      ..looping = _auto
      ..hold = 0;
    if (reduced) sim.iris = 1;
    _repaint.value++;
  }

  /// A preview is a fresh chamber stepped to the moment at 60 Hz.
  void _preview() {
    final t = widget.previewTime;
    if (t == null || t == _previewBuilt) return;
    _previewBuilt = t;
    sim = KtSim(widget.seed, looping: true, reduced: false);
    final steps = ((t % _K.loop) / _K.tick).round();
    for (var i = 0; i < steps; i++) {
      sim.step();
    }
    _stepped++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion || _pointers.isNotEmpty || now < _stillUntil);

  @override
  void onTick(double now, double dt) {
    sim
      ..looping = _auto
      ..reduced = reducedMotion;
    final elapsed = math.min(dt, _K.maxTicks * _K.tick);
    var pending = _acc + elapsed;
    var ticks = 0;
    while (pending >= _K.tick - 1e-9 && ticks < _K.maxTicks) {
      sim.step();
      pending -= _K.tick;
      ticks++;
    }
    _acc = math.max(0, math.min(pending, _K.tick));
    if (ticks > 0) {
      _stepped++;
      _repaint.value++;
    }
  }

  // MARK: touch

  void _touched() {
    sim.hold = _M.userHold;
    if (reducedMotion) _stillUntil = now + 1.5;
  }

  double _pinchSpread() {
    if (_order.length < 2) return 1;
    return math.max(
      1,
      (_pointers[_order[0]]! - _pointers[_order[1]]!).distance,
    );
  }

  double _stamp(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _pointers[e.pointer] = e.localPosition;
    _order.add(e.pointer);
    if (_mode == _Mode.idle) {
      _mode = _Mode.maybe;
      _start = e.localPosition;
      _began = _stamp(e);
      _samples
        ..clear()
        ..add((_began, _start));
    }
    if (_mode == _Mode.maybe && _order.length >= 2) {
      _mode = _Mode.pinch;
      _pinchDistance = _pinchSpread();
      _pinchBegan();
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (e.pointer != _order.first) {
      if (_mode == _Mode.pinch) _pinchChanged(_pinchSpread() / _pinchDistance);
      return;
    }
    final p = e.localPosition;
    switch (_mode) {
      case _Mode.maybe:
        if ((p - _start).distance >= _M.panSlop) {
          _mode = _Mode.pan;
          _panBegan(p);
          _record(_stamp(e), p);
        }
      case _Mode.pan:
        _record(_stamp(e), p);
        _panMoved(p);
      case _Mode.pinch:
        _pinchChanged(_pinchSpread() / _pinchDistance);
      default:
    }
    _repaint.value++;
  }

  void _record(double t, Offset p) {
    _samples.add((t, p));
    if (_samples.length > 8) _samples.removeAt(0);
  }

  Offset _velocity() {
    if (_samples.isEmpty) return Offset.zero;
    final last = _samples.last;
    final from = _samples.firstWhere(
      (s) => last.$1 - s.$1 <= .1,
      orElse: () => last,
    );
    final dt = last.$1 - from.$1;
    if (dt <= 0) return Offset.zero;
    return (last.$2 - from.$2) / dt;
  }

  void _up(PointerEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    final cancelled = e is PointerCancelEvent;
    final lifted = _order.first == e.pointer;
    final p = e.localPosition;
    _pointers.remove(e.pointer);
    _order.remove(e.pointer);
    switch (_mode) {
      case _Mode.maybe:
        if (!cancelled && lifted && _stamp(e) - _began <= _M.tapTime)
          _tapped(p);
        _mode = _Mode.done;
      case _Mode.pan:
        if (lifted) {
          if (cancelled) {
            sim.dragging = false;
          } else {
            _record(_stamp(e), p);
            _panEnded(p, _velocity());
          }
          _mode = _Mode.done;
        }
      case _Mode.pinch:
        _pinchEnded();
        _mode = _Mode.done;
      default:
    }
    if (_order.isEmpty) _mode = _Mode.idle;
    _repaint.value++;
    wake();
  }

  void _panBegan(Offset p) {
    final l = layout;
    if (l == null || (p - Offset(l.cx, l.cy)).distance < _M.grabMin) return;
    _touched();
    sim
      ..dragging = true
      ..angVel = 0;
    _fingerLast = math.atan2(p.dy - l.cy, p.dx - l.cx);
  }

  void _panMoved(Offset p) {
    final l = layout;
    if (l == null || !sim.dragging) return;
    final a = math.atan2(p.dy - l.cy, p.dx - l.cx);
    var d = a - _fingerLast;
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    _fingerLast = a;
    sim.angle += d;
  }

  void _panEnded(Offset p, Offset velocity) {
    final l = layout;
    if (l == null || !sim.dragging) return;
    final rx = p.dx - l.cx, ry = p.dy - l.cy;
    final spin =
        (rx * velocity.dy - ry * velocity.dx) /
        math.max(rx * rx + ry * ry, 900);
    sim
      ..angVel = reducedMotion
          ? 0
          : math.max(-_M.maxSpin, math.min(_M.maxSpin, spin))
      ..dragging = false;
    _touched();
  }

  void _pinchBegan() {
    _touched();
    sim.pinching = true;
    _pinchFrom = sim.seg;
    _shownEven = sim.segTarget;
  }

  void _pinchChanged(double scale) {
    if (!sim.pinching) return;
    final raw = _pinchFrom / math.pow(math.max(.05, scale), _M.pinchPower);
    var seg = raw;
    if (raw < _K.segMin) seg = _K.segMin - (_K.segMin - raw) * _M.rubber;
    if (raw > _K.segMax) seg = _K.segMax + (raw - _K.segMax) * _M.rubber;
    sim
      ..seg = seg
      ..segVel = 0;
    final even = math.max(
      _K.segMin,
      math.min(_K.segMax, KtSim.jsRound(seg / 2) * 2),
    );
    if (even != _shownEven) {
      _shownEven = even;
      HapticFeedback.selectionClick();
    }
  }

  void _pinchEnded() {
    if (!sim.pinching) return;
    sim
      ..setSegments(sim.seg)
      ..pinching = false;
    _touched();
  }

  void _tapped(Offset p) {
    final l = layout;
    if (l == null) return;
    final dx = (p.dx - l.cx) / l.viewR, dy = (p.dy - l.cy) / l.viewR;
    final r = math.sqrt(dx * dx + dy * dy);
    if (r > 1) return;
    _touched();
    // The same fold the mirrors use, so the bead lands under the finger (and in every mirror).
    final w = 2 * math.pi / math.max(2, KtSim.jsRound(sim.seg));
    final period = 2 * w;
    final a = math.atan2(dy, dx);
    var m = a - period * (a / period).floorToDouble();
    if (m > w) m = period - m;
    m += math.pi / 2 - w / 2;
    final vx = _M.apexX + math.cos(m) * r * _M.span;
    final vy = _M.apexY + math.sin(m) * r * _M.span;
    final c = math.cos(sim.angle), s = math.sin(sim.angle);
    sim.addPiece(c * vx + s * vy, -s * vx + c * vy);
    _stepped++;
    HapticFeedback.lightImpact();
  }

  /// The accessibility action: drops a bead in the middle of the window.
  void dropBead() {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    _tapped(Offset(l.cx, l.cy - l.viewR * .3));
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Semantics(
      label:
          'Kaleidoscope with ${sim.facets} mirror segments. Drag around it to turn, pinch to change the mirrors, '
          'tap to drop a bead.',
      onTap: dropBead,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox.expand(
          child: CustomPaint(
            painter: _Painter(this, padding.top, padding.bottom, _repaint),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.top, this.bottom, Listenable repaint)
    : super(repaint: repaint);
  final KaleidoscopeTwistState state;
  final double top, bottom;
  ui.FragmentShader? _shader;
  static final _window = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    var layout = state.layout;
    if (layout == null || !layout.same(size, top, bottom))
      layout = state.layout = KtLayout(size, top, bottom);
    final sim = state.sim;
    final art = state._art;
    final scale = math.min(
      3.0,
      math.max(
        2.0,
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio,
      ),
    );
    art.paint(canvas, layout, sim, () {
      final program = KaleidoscopeTwistResources.program;
      if (program == null) return;
      if (state._drawn != state._stepped || art.cell == null) {
        art.keepCell(art.cellImage(sim, scale));
        state._drawn = state._stepped;
      }
      final (lower, mix, swirl) = ktSegments(sim, state.reducedMotion);
      final shader = _shader ??= program.fragmentShader();
      final l = layout!;
      shader
        ..setFloat(0, l.cx)
        ..setFloat(1, l.cy)
        ..setFloat(2, l.viewR)
        ..setFloat(3, _M.apexX)
        ..setFloat(4, _M.apexY)
        ..setFloat(5, _M.span)
        ..setFloat(6, lower)
        ..setFloat(7, lower + 2)
        ..setFloat(8, mix)
        ..setFloat(9, swirl)
        ..setFloat(10, math.cos(sim.angle))
        ..setFloat(11, math.sin(sim.angle))
        ..setFloat(12, _M.cellHalf)
        ..setImageSampler(0, art.cell!, filterQuality: FilterQuality.low);
      canvas.drawRect(
        Rect.fromCircle(center: Offset(l.cx, l.cy), radius: l.viewR + 1),
        _window..shader = shader,
      );
    });
  }

  @override
  bool shouldRepaint(_Painter old) => old.top != top || old.bottom != bottom;
}
