import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'engine.dart';

typedef _T = FractalTreeBloomTuning;

/// A fractal tree on a small mound. It grows from a seed, level by level, sways in a wind that
/// reaches its twigs last, and blossoms; each tap turns the season (summer leaves, autumn colour and
/// falling leaves, winter snow), dragging across bends the wind, and holding draws it back into its
/// seed to grow again. Autoplay grows, blooms and turns it through a year on a 17.4 s loop; a touch
/// holds the loop for 4 s. Reduce Motion stops the sway, the growth and what falls.
class FractalTreeBloom extends StatefulWidget {
  const FractalTreeBloom({
    super.key,
    this.autoPlay = true,
    this.seed = 27,
    this.previewTime,
  });

  static const loop = _T.loop;
  final bool autoPlay;

  /// The seed the tree grows from: the same seed grows the same tree.
  final int seed;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<FractalTreeBloom> createState() => FractalTreeBloomState();
}

class FractalTreeBloomState extends State<FractalTreeBloom>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  FractalTreeBloomEngine? engine;
  (Size, EdgeInsets, bool, int)? _key;
  ({double at, (Size, EdgeInsets, bool, int) key})? _previewKey;
  FractalTreeBloomEngine? _preview;

  // The touch: a pan (past 10 pt across), a long press (0.5 s within 10 pt) and a tap (0.3 s).
  Offset? _start;
  Duration _startStamp = Duration.zero;
  bool _panning = false, _pressed = false;
  double? _pressAt;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  bool get _previewing => widget.previewTime != null;

  /// The engine the painter draws: the frozen preview or the live one.
  FractalTreeBloomEngine? _shown() => _previewing ? _preview : engine;

  @override
  bool get moving =>
      !_previewing &&
      (engine == null || !reducedMotion || engine!.busy || _pressAt != null);

  @override
  void onReducedMotion(bool reduced) => engine = null;

  @override
  void didUpdateWidget(FractalTreeBloom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      engine?.setAuto(widget.autoPlay && !reducedMotion);
    }
    _repaint.value++;
    wake();
  }

  void _configure(Size size, EdgeInsets insets) {
    final key = (size, insets, reducedMotion, widget.seed);
    if (key != _key || engine == null) {
      final first = engine == null;
      _key = key;
      engine = FractalTreeBloomEngine(
        auto: widget.autoPlay && !reducedMotion,
        reduced: reducedMotion,
        seed: widget.seed,
      )..prepare(size.width, size.height, insets.bottom);
      if (first) WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    }
    final preview = widget.previewTime;
    if (preview != null) {
      final at = preview % _T.loop;
      final pk = (at: at, key: key);
      if (_previewKey != pk) {
        _previewKey = pk;
        // A fresh tree played one whole loop and then up to t on its 120 Hz tick: t = 0 is the
        // frame every later loop starts on.
        final e = FractalTreeBloomEngine(
          auto: true,
          reduced: false,
          seed: widget.seed,
        )..prepare(size.width, size.height, insets.bottom);
        final ticks = ((_T.loop + at) / _T.tick).round();
        for (var i = 0; i < ticks; i++) {
          e.step();
        }
        _preview = e;
      }
    }
  }

  @override
  void onTick(double now, double dt) {
    final e = engine;
    if (e == null) return;
    final press = _pressAt;
    if (press != null && now >= press) {
      _pressAt = null;
      if (_start != null && !_panning && !_pressed) {
        _pressed = true;
        e.longPress();
      }
    }
    e.frame(dt);
    _events(e);
    _repaint.value++;
  }

  void _events(FractalTreeBloomEngine e) {
    final ev = e.events;
    if (ev == 0) return;
    e.events = 0;
    if (ev & _T.eventTurned != 0) HapticFeedback.selectionClick();
    if (ev & _T.eventPlanted != 0) HapticFeedback.lightImpact();
  }

  void _down(PointerDownEvent event) {
    if (_previewing || engine == null) return;
    if (_start != null) _cancel();
    _start = event.localPosition;
    _startStamp = event.timeStamp;
    _panning = false;
    _pressed = false;
    _pressAt = now + 0.5;
    _velocity.addPosition(event.timeStamp, event.localPosition);
    wake();
  }

  void _move(PointerMoveEvent event) {
    final e = engine, start = _start;
    if (_previewing || e == null || start == null) return;
    _velocity.addPosition(event.timeStamp, event.localPosition);
    final d = event.localPosition - start;
    // A long press gives up once the finger wanders off.
    if (d.distance > 10) _pressAt = null;
    if (_panning) {
      e.windMove(d.dx);
    } else if (!_pressed && d.dx.abs() > 10) {
      _panning = true;
      _pressAt = null;
      e
        ..windStart()
        ..windMove(d.dx);
    }
    wake();
  }

  void _up(PointerUpEvent event) {
    final e = engine;
    if (_previewing || e == null || _start == null) return;
    _pressAt = null;
    if (_panning) {
      final v = _velocity.getVelocity().pixelsPerSecond.dx;
      e.windEnd(v.isFinite ? v : 0);
    } else if (!_pressed &&
        (event.timeStamp - _startStamp).inMicroseconds <= 300000) {
      e.tap();
      _events(e);
    }
    _start = null;
    _panning = _pressed = false;
    wake();
  }

  void _cancel([PointerCancelEvent? _]) {
    _pressAt = null;
    if (_panning) engine?.windEnd(0, cancelled: true);
    _start = null;
    _panning = _pressed = false;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Semantics(
      label:
          'A fractal tree. Tap for the next season, drag across to bend the wind, hold to grow it again.',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _cancel,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            _configure(size, insets);
            return ClipRect(
              child: CustomPaint(
                size: size,
                painter: FractalTreeBloomPainter(
                  _shown,
                  insets,
                  'SEED NO. ${widget.seed}',
                  _repaint,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
