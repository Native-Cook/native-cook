import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'engine.dart';
import 'motion.dart';

/// A lime splash with a mark in the middle. A dark capsule rises from the bottom edge holding an
/// arrow button, fills with colour and grows into the whole screen, pushing the mark away; then the
/// board settles in: three glazed jars floating in the dark, coins dropping into them, a big
/// headline and a lime button. Drag the capsule up (or tap) to open it, drag the jars, tap a jar for
/// a coin, and press the button to go back to the splash.
///
/// Port of Swift's `PillRiseSplash`: a Reanimated-style engine stepped once a frame (walked in
/// 1/60 s steps), an 11 s autoplay script, and a touch that pauses the script for 4 s. The photos
/// Swift downloads from Unsplash are bundled.
class PillRiseSplash extends StatefulWidget {
  const PillRiseSplash({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onGetStarted,
  });

  final bool autoPlay;

  /// Freezes the autoplay loop at this time (s, taken `% loop`).
  final double? previewTime;
  final VoidCallback? onGetStarted;

  @override
  State<PillRiseSplash> createState() => PillRiseSplashState();
}

class PillRiseSplashState extends State<PillRiseSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final PillRiseEngine _live = PillRiseEngine();
  PillRiseEngine? _preview;
  double? _previewAt;
  late final _painter = _Painter(this, _frame);
  final _tracker = VelocityTracker.withKind(PointerDeviceKind.touch);
  Duration _downStamp = Duration.zero;
  int? _pointer;
  PillRiseLayout _layout = PillRiseLayout(393, 852, 62, 34, 3);

  /// The engine this frame draws.
  PillRiseEngine get engine => _preview ?? _live;

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || _live.busy);

  @override
  void initState() {
    super.initState();
    _live.layout = _layout;
    if (!PillRiseSplashResources.ready) {
      PillRiseSplashResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void didChangeDependencies() {
    // Configured before the clock reads `moving` (the mixin wakes in its own override).
    _live.configure(
      autoPlay: widget.autoPlay,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
    );
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(PillRiseSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      _live.configure(autoPlay: widget.autoPlay, reducedMotion: reducedMotion);
    }
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _live.configure(autoPlay: widget.autoPlay, reducedMotion: reduced);
  }

  @override
  void onTick(double now, double dt) {
    var left = dt > .25 ? 1 / 60 : dt;
    while (left > 1e-9) {
      final step = left > 1 / 60 ? 1 / 60 : left;
      _live.advance(step);
      left -= step;
    }
    if (_live.haptics > 0) {
      _live.haptics = 0;
      HapticFeedback.lightImpact();
    }
    if (_live.getStarted > 0) {
      _live.getStarted = 0;
      final callback = widget.onGetStarted;
      if (callback != null) scheduleMicrotask(callback);
    }
    _frame.value++;
  }

  /// A fresh engine played to loop time [t] at 60 Hz: the same frame every time.
  PillRiseEngine _previewEngine(double t) {
    final at = t % PillRiseMotion.loop;
    final cached = _preview;
    if (cached != null &&
        _previewAt == at &&
        identical(cached.layout, _layout)) {
      return cached;
    }
    final e = PillRiseEngine()..layout = _layout;
    e.configure(autoPlay: true, reducedMotion: false);
    final steps = (at * 60).round();
    for (var i = 0; i < steps; i++) {
      e.advance(1 / 60);
    }
    e.haptics = 0;
    _previewAt = at;
    return _preview = e;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _downStamp = e.timeStamp;
    _tracker.addPosition(e.timeStamp, e.localPosition);
    _live.touchDown(e.localPosition);
    _afterTouch();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker.addPosition(e.timeStamp, e.localPosition);
    _live.touchMove(e.localPosition, _tracker.getVelocity().pixelsPerSecond);
    _afterTouch();
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _tracker.addPosition(e.timeStamp, e.localPosition);
    final held = (e.timeStamp - _downStamp).inMicroseconds / 1e6;
    _live.touchUp(
      e.localPosition,
      _tracker.getVelocity().pixelsPerSecond,
      held,
    );
    _afterTouch();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _live.touchUp(e.localPosition, Offset.zero, 0, lost: true);
    _afterTouch();
  }

  void _afterTouch() {
    if (_live.haptics > 0) {
      _live.haptics = 0;
      HapticFeedback.lightImpact();
    }
    _frame.value++;
    wake();
  }

  /// The accessibility action: opens the board, or presses "Get started" on it.
  void open() {
    if (widget.previewTime != null) return;
    _live.primaryAction();
    _afterTouch();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth, h = constraints.maxHeight;
        if (!_layout.same(w, h, padding.top, padding.bottom, 3)) {
          _layout = PillRiseLayout(w, h, padding.top, padding.bottom, 3);
          _live.layout = _layout;
          _preview = null;
        }
        final preview = widget.previewTime;
        if (preview != null) {
          _previewEngine(preview);
        } else {
          _preview = null;
        }
        return Semantics(
          container: true,
          button: true,
          label: '${PillRiseStyle.headline.join(' ')}. ${PillRiseStyle.cta}',
          hint: 'Opens the wallet tour, or goes back to the start from it.',
          onTap: open,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: RepaintBoundary(
              child: CustomPaint(size: Size(w, h), painter: _painter),
            ),
          ),
        );
      },
    );
  }

  /// The live engine (tests read its phase and values).
  PillRiseEngine get liveEngine => _live;
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint)
    : _art = PillRisePainter(state._live, repaint),
      super(repaint: repaint);
  final PillRiseSplashState state;
  final PillRisePainter _art;

  @override
  void paint(Canvas canvas, Size size) {
    _art.engine = state.engine;
    _art.paint(canvas, size);
  }

  @override
  bool shouldRepaint(covariant _Painter oldDelegate) => false;
}
