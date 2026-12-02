import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = CraneMotion;

/// A chrome claw machine full of smiles: the claw rides over, drops, catches the sunglasses
/// smile and delivers it to the prize window, once every [loop] seconds.
///
/// Touch scrubs the film sideways (90 pt a second) and steers the claw with the finger; a tap
/// jumps to the catch. Released, the scrub coasts for 2 s, then eases back over 0.4 s and the
/// loop starts again. Reduce Motion holds the first frame. [previewTime] freezes one moment.
class ChromeSmileCrane extends StatefulWidget {
  const ChromeSmileCrane({super.key, this.autoPlay = true, this.previewTime});

  static const double loop = CraneMotion.loop;

  final bool autoPlay;
  final double? previewTime;

  @override
  State<ChromeSmileCrane> createState() => _ChromeSmileCraneState();
}

class _ChromeSmileCraneState extends State<ChromeSmileCrane>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _scene = CraneFrame();
  late final _painter = ChromeSmileCranePainter(_scene, _frame);

  // Swift's @State, on the block's own clock.
  double _start = 0;
  double? _lastTouch;
  double _phase = 0;
  double? _gestureStart;
  Offset _point = const Offset(_M.restX, _M.restY);
  double _velocity = 0;

  Offset _down = Offset.zero;
  VelocityTracker? _tracker;
  Size _size = const Size(_M.width, _M.height);

  @override
  void initState() {
    super.initState();
    if (ChromeSmileCraneResources.grain == null) {
      ChromeSmileCraneResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    _sync();
  }

  @override
  bool get moving =>
      !reducedMotion &&
      widget.previewTime == null &&
      (widget.autoPlay || _lastTouch != null);

  @override
  void onReducedMotion(bool reduced) => _sync();

  @override
  void didUpdateWidget(ChromeSmileCrane oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final last = _lastTouch;
    // Swift's `.task(id: lastTouch)`: 2.4 s after the last touch the loop starts again.
    if (last != null && _gestureStart == null && now - last >= 2.4) {
      _start = last + 2.4;
      _lastTouch = null;
      _phase = 0;
    }
    _sync();
  }

  double _smooth(double v) => _M.smooth(v);

  double _time(double at) {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _M.loop;
    if (reducedMotion) return 0;
    final last = _lastTouch;
    if (last != null) {
      final age = math.max(0.0, at - last);
      if (_gestureStart != null) return _phase;
      if (age < 2) {
        return math.min(
          _M.loop - .001,
          math.max(0.0, _phase + _velocity * age * math.exp(-8 * age)),
        );
      }
      if (age < 2.4) return _phase * (1 - _smooth((age - 2) / .4));
      return widget.autoPlay ? (age - 2.4) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, at - _start) % _M.loop : 0;
  }

  void _sync() {
    final last = _lastTouch;
    final age = last == null ? 100.0 : math.max(0.0, now - last);
    final strength = reducedMotion || widget.previewTime != null
        ? 0.0
        : (_gestureStart != null ? 1.0 : 1 - _smooth((age - 2) / .4));
    _scene
      ..t = _time(now)
      ..tx = _M.restX + (_point.dx - _M.restX) * strength
      ..ty = _M.restY + (_point.dy - _M.restY) * strength
      ..touching = strength > 0;
    _frame.value++;
  }

  Offset _design(Offset local) {
    final scale = math.min(_size.width / _M.width, _size.height / _M.height);
    final ox = (_size.width - _M.width * scale) / 2,
        oy = (_size.height - _M.height * scale) / 2;
    return Offset((local.dx - ox) / scale, (local.dy - oy) / scale);
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    _down = e.position;
    _gestureStart = _time(now);
    _phase = _gestureStart!;
    _changed(e.localPosition, Offset.zero);
  }

  void _onMove(PointerMoveEvent e) {
    if (_gestureStart == null) return;
    _tracker?.addPosition(e.timeStamp, e.position);
    _changed(e.localPosition, e.position - _down);
  }

  void _changed(Offset local, Offset translation) {
    _point = _design(local);
    _phase = math.min(
      _M.loop - .001,
      math.max(0.0, _gestureStart! + translation.dx / 90),
    );
    _lastTouch = now;
    _sync();
    wake();
  }

  void _onUp(PointerEvent e) {
    if (_gestureStart == null) return;
    final translation = e.position - _down;
    if (translation.dx.abs() + translation.dy.abs() < 5) _phase = 3.8;
    final vx = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    _velocity = math.max(-5.0, math.min(5.0, vx / 90));
    _lastTouch = now;
    _gestureStart = null;
    _tracker = null;
    HapticFeedback.lightImpact();
    _sync();
    wake();
  }

  void _adjust(double step) {
    _phase = math.min(_M.loop - .001, math.max(0.0, _phase + step));
    _lastTouch = now;
    _sync();
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.previewTime;
    const value = 'Interactive motion preview';
    return Semantics(
      container: true,
      label: preview == null
          ? 'Chrome Smile Crane'
          : 'Chrome Smile Crane preview ${(preview * 1000).round()}',
      hint: 'Drag to guide the claw. Tap to catch a smile.',
      value: value,
      increasedValue: value,
      decreasedValue: value,
      onIncrease: () => _adjust(1),
      onDecrease: () => _adjust(-1),
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            _size = constraints.biggest;
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: CustomPaint(painter: _painter, size: Size.infinite),
            );
          },
        ),
      ),
    );
  }
}
