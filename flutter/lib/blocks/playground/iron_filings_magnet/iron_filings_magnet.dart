import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'engine.dart';
import 'motion.dart';

export 'art.dart' show IronFilingsMagnetResources;

/// Iron Filings Magnet — "Field Notes": 900 iron filings on a sheet of graph paper, a bar magnet
/// under it. The filings line up along the field and crowd at the poles; move the magnet and they
/// turn after it, the far ones later. A second magnet waits at the right edge.
///
/// Touch: drag either magnet (pull B in by its tab on the right); it follows the finger on a
/// spring. Tap a magnet to turn it end for end. 2 s after the last touch both magnets ease home
/// and the loop restarts. Reduced motion: no loop; filings settle at once instead of turning.
class IronFilingsMagnet extends StatefulWidget {
  const IronFilingsMagnet({super.key, this.autoPlay = true, this.previewTime});

  /// Sweeps magnet A in a figure eight, brings magnet B in against it and out again, on a 9 s loop.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = IronFilingsMagnetMotion.loop;

  @override
  State<IronFilingsMagnet> createState() => IronFilingsMagnetState();
}

class IronFilingsMagnetState extends State<IronFilingsMagnet>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  IronFilingsMagnetEngine? engine;
  IronFilingsMagnetEngine? _preview;
  double? _previewAt;
  IronFilingsMagnetArt? _art;

  int? _pointer;
  double _downAt = 0, _downX = 0, _downY = 0;
  bool _moved = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The engine whose frame is on screen.
  IronFilingsMagnetEngine? get shown {
    final e = engine, preview = widget.previewTime;
    if (e == null || preview == null) return e;
    var t = preview % IronFilingsMagnet.loop;
    if (t < 0) t += IronFilingsMagnet.loop;
    var p = _preview;
    if (p == null || p.g != e.g || _previewAt != t) {
      if (p == null || p.g != e.g) p = _preview = IronFilingsMagnetEngine(e.g);
      p.loopAt(t);
      _previewAt = t;
    }
    return p;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    if (!IronFilingsMagnetResources.ready) {
      IronFilingsMagnetResources.load().then((_) {
        if (!mounted) return;
        _art?.fontsChanged();
        _repaint.value++;
      });
    }
  }

  void _fontsChanged() {
    _art?.fontsChanged();
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(IronFilingsMagnet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) engine?.setUp(now, auto: _auto);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    engine?.setUp(now, auto: _auto);
    _repaint.value++;
  }

  @override
  bool get moving {
    final e = engine;
    return widget.previewTime == null && e != null && (_auto || !e.idle);
  }

  @override
  void onTick(double now, double dt) {
    final e = engine;
    if (e == null) return;
    e.step(now, reduced: reducedMotion);
    final h = e.haptics;
    e.haptics = 0;
    if (h & IronFilingsMagnetHaptic.tick != 0) HapticFeedback.selectionClick();
    if (h & IronFilingsMagnetHaptic.light != 0) HapticFeedback.lightImpact();
    _repaint.value++;
  }

  double _seconds(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null || engine == null) {
      return;
    }
    _pointer = e.pointer;
    _downAt = _seconds(e);
    _downX = e.localPosition.dx;
    _downY = e.localPosition.dy;
    _moved = false;
  }

  void _move(PointerMoveEvent e) {
    final eng = engine;
    if (e.pointer != _pointer || eng == null) return;
    final p = e.localPosition;
    if (!_moved && (p - Offset(_downX, _downY)).distance >= 4) {
      _moved = true;
      eng.dragBegan(_downX, _downY, now);
    }
    if (_moved) eng.dragMoved(p.dx, p.dy);
    wake();
  }

  void _up(PointerUpEvent e) {
    final eng = engine;
    if (e.pointer != _pointer || eng == null) return;
    _pointer = null;
    if (_moved) {
      eng.dragEnded(now, auto: _auto);
    } else if (_seconds(e) - _downAt <= .26) {
      eng.tap(e.localPosition.dx, e.localPosition.dy, now, auto: _auto);
    }
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    final eng = engine;
    if (e.pointer != _pointer || eng == null) return;
    _pointer = null;
    if (_moved) eng.dragEnded(now, auto: _auto);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final e = engine;
        if (e == null ||
            !e.g.same(size.width, size.height, padding.top, padding.bottom)) {
          final g = IronFilingsMagnetGeo(
            size.width,
            size.height,
            padding.top,
            padding.bottom,
          );
          engine = IronFilingsMagnetEngine(g)..setUp(now, auto: _auto);
          _preview = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) wake();
          });
        }
        final g = engine!.g;
        if (_art == null || _art!.g != g || _art!.dpr != dpr) {
          _art?.dispose();
          _art = IronFilingsMagnetArt(g, dpr);
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: Semantics(
            label:
                'Iron filings on paper over a bar magnet. Drag a magnet to move the field, tap it to flip its poles.',
            child: CustomPaint(size: size, painter: _Painter(this, _repaint)),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final IronFilingsMagnetState state;

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.shown, art = state._art;
    if (e == null || art == null) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    art.drawPaper(canvas);
    art.drawUnder(canvas, e.mag);
    art.drawFilings(canvas, e.filings, e.ang, e.ox, e.oy, e.stand, e.pow);
    final g = e.g;
    art.drawReadings(
      canvas,
      e.centre,
      e.mag[3] < g.paperX + g.paperW - 10 ? 4 : 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
