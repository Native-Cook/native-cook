import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';

typedef _S = SketchCoffeeMotion;

/// The launch of an invented coffee shop, Inkpot Coffee Co., drawn in white ink on ultramarine.
/// Every line is a hand-drawn ribbon that "boils": redrawn with a slightly different wobble 8 times
/// a second, from four fixed variants. A hand stirs a top-view cup while a percentage counts up,
/// then a tilted paper cup bounces in with coffee splashing out of it under the welcome.
///
/// Port of Swift's `SketchCoffeeSplash`, a pure function of the 10 s loop time. A tap on the welcome
/// plays the loader; while the spoon stirs, dragging round the cup clockwise stirs it by hand (a
/// selection tick every 10 %), and a tap skips to the welcome. Reduce Motion shows the welcome
/// still. Swift holds t = 0 for a few warm-up frames before the loop starts; this port starts at once.
class SketchCoffeeSplash extends StatefulWidget {
  const SketchCoffeeSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (s, taken `% loop`).
  final double? previewTime;

  @override
  State<SketchCoffeeSplash> createState() => SketchCoffeeSplashState();
}

class SketchCoffeeSplashState extends State<SketchCoffeeSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _renderer = SketchCoffeeRenderer();
  late final _painter = _Painter(this, _frame);

  double _origin = 0;
  bool _running = false, _scrubbing = false;
  double? _held, _lastAngle;
  Offset _start = Offset.zero;
  int? _pointer;
  SketchCoffeeLayout _layout = const SketchCoffeeLayout(393, 852, 62, 34);

  /// The script's time.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _S.loop;
    if (reducedMotion) return 0;
    final held = _held;
    if (held != null) return held;
    final e = math.max(0.0, now - _origin);
    if (widget.autoPlay) return e % _S.loop;
    if (_running && e < _S.loop) return e;
    return 0;
  }

  /// The boil's clock: the script's while it loops, so a recorded loop repeats exactly.
  double get _ambient {
    if (widget.previewTime != null) return time;
    if (reducedMotion) return 0;
    return widget.autoPlay || _held != null ? time : now % 1000;
  }

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _frame.value++;

  @override
  void onTick(double now, double dt) => _frame.value++;

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void didUpdateWidget(SketchCoffeeSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  void _jump(double t) {
    _origin = now - t;
    _running = true;
    _held = null;
  }

  bool get _touchable => widget.previewTime == null && !reducedMotion;

  void _down(PointerDownEvent e) {
    if (!_touchable || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    final centre = _layout.cupCentre;
    final t = _held ?? time;
    if (!_scrubbing) {
      final near = (_start - centre).distance < 150;
      if (!near ||
          t < _S.scrubFrom ||
          t >= _S.pctTo ||
          (p - _start).distance <= 6)
        return;
      _scrubbing = true;
      _held = t;
      _lastAngle = math.atan2(p.dy - centre.dy, p.dx - centre.dx);
      return;
    }
    final a = math.atan2(p.dy - centre.dy, p.dx - centre.dx);
    final last = _lastAngle, h = _held;
    _lastAngle = a;
    if (last == null || h == null) return;
    var d = a - last;
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    if (d <= 0) return;
    final next = math.min(_S.pctTo, h + d / _S.omega);
    _held = next;
    if ((_S.percent(next) / 10).floor() != (_S.percent(h) / 10).floor()) {
      HapticFeedback.selectionClick();
    }
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_scrubbing) {
      _scrubbing = false;
      _lastAngle = null;
      _jump(_held ?? _S.scrubFrom);
      return;
    }
    if (e is PointerCancelEvent || (e.localPosition - _start).distance >= 10)
      return;
    if (_tap()) HapticFeedback.lightImpact();
  }

  /// A tap: the welcome plays the loader, the stirring skips to the welcome.
  bool _tap() {
    final t = time;
    if (t < _S.exitAt || t >= _S.restAt) {
      _jump(_S.exitAt);
    } else if (t >= _S.cupInAt && t < _S.skipTo) {
      _jump(_S.skipTo);
    } else {
      return false;
    }
    _frame.value++;
    wake();
    return true;
  }

  /// The accessibility action, the same as a tap.
  void open() {
    if (_touchable) _tap();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _layout = SketchCoffeeLayout(
          constraints.maxWidth,
          constraints.maxHeight,
          padding.top,
          padding.bottom,
        );
        return Semantics(
          container: true,
          button: true,
          label:
              'Inkpot Coffee Co. Welcome to our coffee haven! 12 Linden Row, Old Town. '
              'Open 7 am to 8 pm: coffee, milkshakes, desserts.',
          onTap: _touchable ? open : null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: RepaintBoundary(
              child: CustomPaint(size: Size.infinite, painter: _painter),
            ),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final SketchCoffeeSplashState state;

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    s._renderer.paint(
      canvas,
      s.time,
      s._ambient,
      s.reducedMotion && s.widget.previewTime == null,
      s._layout,
    );
  }

  @override
  bool shouldRepaint(covariant _Painter oldDelegate) => false;
}
