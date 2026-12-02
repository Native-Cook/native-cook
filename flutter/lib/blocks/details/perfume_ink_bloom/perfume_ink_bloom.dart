import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'driver.dart';
import 'motion.dart';

typedef _M = PerfumeInkBloomMotion;

/// The detail page of an invented perfume: a round blue bottle under a chrome atomiser (one ray-traced
/// fragment shader), sprayed by the loop into a mist that condenses into its notes and lifts away, then
/// tipped so the liquid sloshes. Tap the bottle to spray, drag sideways to tilt it.
/// The Swift build's spray and slosh sounds are left out.
class PerfumeInkBloom extends StatefulWidget {
  const PerfumeInkBloom({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [PerfumeInkBloomMotion.loop]).
  final double? previewTime;

  @override
  State<PerfumeInkBloom> createState() => _PerfumeInkBloomState();
}

class _PerfumeInkBloomState extends State<PerfumeInkBloom>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = PerfumeInkBloomDriver();
  final _art = PerfumeInkBloomArt();
  final _frame = ValueNotifier(0);
  final _preview = PerfumeInkBloomFrame();
  PerfumeInkBloomLayout? layout;

  int? _pointer;
  int _target = -1;
  bool _controlDown = false, _dragging = false;
  Offset _start = Offset.zero, _origin = Offset.zero, _last = Offset.zero;
  VelocityTracker? _velocity;

  @override
  void initState() {
    super.initState();
    driver.onSpray = HapticFeedback.mediumImpact;
    if (!PerfumeInkBloomResources.ready) {
      PerfumeInkBloomResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _art.drop();
    _frame.value++;
  }

  bool _configured = false;

  @override
  void didChangeDependencies() {
    if (!_configured) {
      _configured = true;
      driver.reset(widget.autoPlay, MediaQuery.disableAnimationsOf(context));
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(PerfumeInkBloom old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) {
      driver.reset(widget.autoPlay, reducedMotion);
      wake();
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => driver.reset(widget.autoPlay, reduced);

  @override
  bool get moving => widget.previewTime == null && driver.moving;

  @override
  void onTick(double now, double dt) {
    driver.step(math.min(.5, dt));
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art.dispose();
    _frame.dispose();
    super.dispose();
  }

  PerfumeInkBloomFrame get _shown {
    final t = widget.previewTime;
    return t == null ? driver.frame : _M.frameAt(t % _M.loop, _preview);
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    final boxes = l.boxes;
    _target = boxes.indexWhere((b) => b.contains(e.localPosition));
    if (_target < 0) return;
    _pointer = e.pointer;
    _start = _last = e.localPosition;
    _dragging = false;
    if (_target == 4) {
      driver.takeOver();
      _velocity = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
    } else {
      _controlDown = true;
      driver.setControl(_target, true);
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    final p = e.localPosition;
    _last = p;
    if (_target < 4) {
      final down = l.boxes[_target].inflate(16).contains(p);
      if (down != _controlDown) {
        _controlDown = down;
        driver.setControl(_target, down);
        wake();
      }
      return;
    }
    _velocity?.addPosition(e.timeStamp, p);
    if (!_dragging) {
      if ((p - _start).distance >= 6) {
        _dragging = true;
        _origin =
            p; // the pan's translation starts at zero where it crosses its 6 pt
        driver.beginDrag();
      }
    } else {
      driver.drag(p.dx - _origin.dx, l.sx);
    }
    wake();
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _pointer = null;
    if (_target == 4) {
      if (_dragging) {
        final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
        driver.release(_last.dx - _origin.dx, v, l.sx);
      } else if (e is PointerUpEvent &&
          (e.localPosition - _start).distance <= 10) {
        driver.spray();
      } else {
        driver.release(0, 0, l.sx);
      }
    } else if (_target >= 0) {
      driver.setControl(_target, false);
    }
    _target = -1;
    _velocity = null;
    wake();
  }

  void _sprayAction() {
    if (widget.previewTime != null) return;
    driver.spray();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: LayoutBuilder(
        builder: (context, box) {
          final next = PerfumeInkBloomLayout(
            box.maxWidth,
            box.maxHeight,
            media.padding.top,
            media.padding.bottom,
          );
          final l = layout != null && layout!.same(next)
              ? layout!
              : (layout = next);
          final boxes = l.boxes;
          Widget target(
            Rect r,
            String label, {
            String? hint,
            VoidCallback? onTap,
            bool button = true,
          }) => Positioned.fromRect(
            rect: r,
            child: Semantics(
              container: true,
              button: button,
              label: label,
              hint: hint,
              onTap: onTap,
              child: const SizedBox.expand(),
            ),
          );
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _PerfumeInkBloomPainter(this, _frame),
                  ),
                ),
                target(
                  boxes[4],
                  'Azure Tide Bloom. Tap to spray it',
                  hint: 'Drag sideways to tilt the bottle',
                  onTap: _sprayAction,
                ),
                target(boxes[0], 'Back', onTap: () {}),
                target(boxes[1], 'Bag, 1 item', onTap: () {}),
                target(
                  Rect.fromLTWH(32 * l.sx, l.y(568) - 12, 140, 70),
                  'Reviews, 4 out of 5 stars. Price, \$148',
                  button: false,
                ),
                target(boxes[2], 'Save', onTap: () {}),
                target(boxes[3], 'Buy now', onTap: () {}),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PerfumeInkBloomPainter extends CustomPainter {
  _PerfumeInkBloomPainter(this.state, Listenable frame) : super(repaint: frame);
  final _PerfumeInkBloomState state;

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final preview = state.widget.previewTime != null;
    state._art.paint(canvas, l, state._shown, preview ? null : state.driver);
  }

  @override
  bool shouldRepaint(_PerfumeInkBloomPainter old) => false;
}
