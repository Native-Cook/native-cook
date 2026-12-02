import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'driver.dart';
import 'motion.dart';

export 'art.dart' show EyewearLensTintResources;

/// A product page for round titanium sunglasses over a full-bleed portrait. Drag a tint drop from
/// the column on the right onto a lens and the colour pours through the glass from where it landed;
/// drag sideways anywhere else to sweep a glare across the lenses. The loop carries three tints in by
/// itself (10 s) and ends on a glare. The native versions also play a pour sound; this port keeps
/// only the haptics.
class EyewearLensTint extends StatefulWidget {
  const EyewearLensTint({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [EyewearLensTintMotion.loop]).
  final double? previewTime;

  @override
  State<EyewearLensTint> createState() => EyewearLensTintState();
}

class EyewearLensTintState extends State<EyewearLensTint>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _EyewearLensTintPainter(this, _repaint);
  late EyewearLensTintDriver driver = _makeDriver();
  final _preview = EltFrame();
  EltLayout layout = EltLayout(393, 852, 62, 34);

  int? _pointer;
  int _grabbed = -2;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;

  EyewearLensTintDriver _makeDriver() => EyewearLensTintDriver(
    autoRequested: widget.autoPlay && !reducedMotion,
    reduced: reducedMotion,
  );

  @override
  void initState() {
    super.initState();
    if (!EyewearLensTintResources.ready) {
      EyewearLensTintResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.art.drop();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(EyewearLensTint oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) driver = _makeDriver();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    driver = _makeDriver();
    _repaint.value++;
  }

  @override
  bool get moving => widget.previewTime == null && driver.running;

  @override
  void onTick(double now, double dt) {
    driver.step(dt, layout);
    _repaint.value++;
  }

  /// The frame on screen.
  EltFrame get frame {
    final preview = widget.previewTime;
    if (preview == null) return driver.frame;
    var t = preview % EyewearLensTintMotion.loop;
    if (t < 0) t += EyewearLensTintMotion.loop;
    EyewearLensTintDriver.preview(t, layout, _preview);
    return _preview;
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = event.localPosition, l = layout;
    if (p.dy < l.y(140) || p.dy > l.cardTop - 60) return;
    _pointer = event.pointer;
    _start = p;
    driver.beginDrag();
    _grabbed = -2;
    for (var i = 0; i < 4; i++) {
      if ((p - Offset(l.dropX, l.dropY(i))).distance < 26) _grabbed = i;
    }
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, p);
    if (_grabbed >= 0) {
      driver.setCarry(_grabbed, p.dx, p.dy, begin: true);
      HapticFeedback.selectionClick();
    }
    wake();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final p = event.localPosition;
    _velocity?.addPosition(event.timeStamp, p);
    if (_grabbed >= 0) {
      driver.setCarry(_grabbed, p.dx, p.dy - 28);
    } else {
      driver.setGlare((p.dx - _start.dx) / 140);
    }
    wake();
  }

  void _pointerEnd(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final velocity = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    final l = layout, f = driver.frame;
    driver.endDrag();
    if (_grabbed < 0) {
      driver.springGlare(velocity.dx);
    } else {
      int? target;
      if ((Offset(f.carryX, f.carryY) - Offset(l.lensAX, l.lensAY)).distance <
          l.lensR * 1.25)
        target = 0;
      if ((Offset(f.carryX, f.carryY) - Offset(l.lensBX, l.lensBY)).distance <
          l.lensR * 1.25)
        target = 1;
      driver.releaseCarry(
        _grabbed,
        target,
        l.dropX,
        l.dropY(_grabbed),
        velocity.dx,
        velocity.dy,
      );
      if (target != null) HapticFeedback.lightImpact();
    }
    wake();
  }

  void _choose(int delta) {
    driver.chooseByAccessibility(delta);
    HapticFeedback.lightImpact();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth, h = constraints.maxHeight;
        if (!layout.same(w, h, padding.top, padding.bottom))
          layout = EltLayout(w, h, padding.top, padding.bottom);
        final l = layout;
        Widget target(
          double x,
          double y,
          double width,
          double height,
          String label,
        ) => Positioned(
          left: x,
          top: y,
          width: width,
          height: height,
          child: Semantics(
            button: true,
            label: label,
            onTap: () {},
            child: const SizedBox.expand(),
          ),
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerEnd,
          onPointerCancel: _pointerEnd,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label:
                      'Round titanium sunglasses. Lenses tinted ${eltNames[frame.shown]}.',
                  hint: 'Drag a tint from the right onto a lens.',
                  onIncrease: () => _choose(1),
                  onDecrease: () => _choose(-1),
                  child: CustomPaint(painter: _painter),
                ),
              ),
              target(32 * l.sx - 22, l.y(90) - 22, 44, 44, 'Menu'),
              target(372 * l.sx - 22, l.y(90) - 22, 44, 44, 'Search'),
              target(l.bagX, l.y(748), l.bagW, EltLayout.bagH, 'Add to bag'),
              target(
                l.downX - EltLayout.downR,
                l.downY - EltLayout.downR,
                EltLayout.downR * 2,
                EltLayout.downR * 2,
                'More about these sunglasses',
              ),
              target(
                l.wishRight - 100,
                l.y(768) - 8,
                100,
                28,
                'Add to wishlist',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EyewearLensTintPainter extends CustomPainter {
  _EyewearLensTintPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final EyewearLensTintState state;
  final art = EyewearLensTintArt();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    art.paint(canvas, state.layout, state.frame);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EyewearLensTintPainter oldDelegate) => false;
}
