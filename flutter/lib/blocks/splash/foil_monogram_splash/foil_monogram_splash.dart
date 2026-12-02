import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _S = FoilMonogramSplashScript;

/// Foil Monogram Splash: a splash for an invented bakery, Loaven. On espresso, a knot of two
/// gold-foil loops draws on stroke by stroke, woven over and under; a light sweeps across the foil
/// while the wordmark rises through its baseline letter by letter. Then the letters drop away, the
/// knot flies up into the app's header and an arched doorway opens from the middle onto the app.
/// A 9 s loop. A tap on the splash plays the rest of it 3.5x faster; a drag moves the light; on
/// the open app the header mark replays the splash. Without autoPlay (and under Reduce Motion,
/// which starts on the app) the script holds on the app.
class FoilMonogramSplash extends StatefulWidget {
  const FoilMonogramSplash({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onReserve,
  });

  /// Plays the splash, hands off to the app, closes and starts over, every loop.
  final bool autoPlay;

  /// Freezes the script at this time (seconds, taken modulo the loop).
  final double? previewTime;

  final VoidCallback? onReserve;

  static const loop = _S.loop;

  @override
  State<FoilMonogramSplash> createState() => FoilMonogramSplashState();
}

class FoilMonogramSplashState extends State<FoilMonogramSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final clock = FoilMonogramSplashClock();
  late final _painter = FoilMonogramSplashPainter(
    frame: _frame,
    repaint: _repaint,
  );
  EdgeInsets _insets = EdgeInsets.zero;
  Size _size = const Size(393, 852);
  bool _started = false;

  // Pointer.
  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _dragging = false, _onReserve = false;

  // The pill's press (scale 1 -> 0.97), a timing curve per direction.
  bool _pressed = false;
  double _pressFrom = 1, _pressAt = -10;

  /// The script time drawn now.
  double get time {
    final preview = widget.previewTime;
    return preview != null ? preview % _S.loop : clock.t;
  }

  double get _press {
    final target = _pressed ? .97 : 1.0;
    final p = clamp01((now - _pressAt) / (_pressed ? .11 : .16));
    return _pressFrom + (target - _pressFrom) * ease(_S.easeOut, p);
  }

  FoilMonogramSplashFrame _frame() {
    final preview = widget.previewTime != null;
    return FoilMonogramSplashFrame(
      t: time,
      reduced: reducedMotion,
      shineX: preview
          ? _size.width / 2 + (_S.sweep(time) * 2 - 1) * _S.sweepReach
          : clock.shineX(_size.width / 2, now),
      insets: _insets,
      press: preview ? 1 : _press,
    );
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (clock.advancing || clock.followMoving(now) || now - _pressAt < .2);

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime == null) clock.advance(dt);
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _configure(reduced);
    _repaint.value++;
  }

  void _configure(bool reduced) {
    clock.looping = widget.autoPlay && !reduced;
    // Reduce Motion: the final legible state, the app, still.
    if (reduced && !_started) clock.t = _S.appRest;
    _started = true;
  }

  @override
  void didChangeDependencies() {
    _configure(MediaQuery.disableAnimationsOf(context));
    super.didChangeDependencies();
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_bump);
    if (!FoilMonogramSplashResources.ready) {
      FoilMonogramSplashResources.load().then((_) {
        if (mounted) _bump();
      });
    }
  }

  void _bump() => _repaint.value++;

  @override
  void didUpdateWidget(FoilMonogramSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    clock.looping = widget.autoPlay && !reducedMotion;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  bool get _interactive => widget.previewTime == null;

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    _pressFrom = _press;
    _pressed = pressed;
    _pressAt = now;
    wake();
  }

  void _down(PointerDownEvent e) {
    if (!_interactive || _pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _dragging = false;
    final layout = FoilMonogramSplashLayout(_size, _insets);
    _onReserve =
        _S.appLive(clock.t) && layout.reserve.contains(e.localPosition);
    if (_onReserve) _setPressed(true);
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (!_dragging && (e.localPosition - _downAt).distance >= 6) {
      _dragging = true;
      if (_onReserve) _setPressed(false);
      _onReserve = false;
    }
    if (_dragging) {
      clock.dragChanged(e.localPosition.dx, _size.width / 2, now);
      wake();
      _repaint.value++;
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_onReserve) _setPressed(false);
    if (_dragging) {
      clock.dragEnded(now);
    } else if (e is PointerUpEvent) {
      _tap(e.localPosition);
    }
    _onReserve = false;
    _repaint.value++;
    wake();
  }

  void _tap(Offset at) {
    final layout = FoilMonogramSplashLayout(_size, _insets);
    if (_S.appLive(clock.t)) {
      if (layout.replay.contains(at)) return _replay();
      if (layout.reserve.contains(at)) return _reserve();
    }
    if (clock.tap(reduced: reducedMotion)) {
      HapticFeedback.lightImpact();
    } else {
      clock.holdApp();
    }
  }

  void _replay() {
    clock.replay();
    HapticFeedback.lightImpact();
    _repaint.value++;
    wake();
  }

  void _reserve() {
    HapticFeedback.selectionClick();
    widget.onReserve?.call();
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final layout = FoilMonogramSplashLayout(_size, _insets);
        return Semantics(
          label: 'Loaven splash',
          hint:
              'Tap to play the rest faster, drag to move the light across the foil',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _painter)),
                Positioned.fromRect(
                  rect: layout.replay,
                  child: Semantics(
                    button: true,
                    label: 'Replay the splash',
                    onTap: () {
                      if (_S.appLive(clock.t)) _replay();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned.fromRect(
                  rect: layout.reserve,
                  child: Semantics(
                    button: true,
                    label: 'Reserve for pickup',
                    onTap: _reserve,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
