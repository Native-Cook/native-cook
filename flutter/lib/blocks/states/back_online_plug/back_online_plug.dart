import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = BackOnlinePlugMotion;

/// An offline screen with a wall socket and its plug lying beside it: the plug swings over, is
/// pushed in with a spark, the wall turns green and the headline flips from "STILL OFF LINE." to
/// "BACK ON LINE." while a chip counts the drafts that sync; then it is pulled out again.
///
/// A finger drags the plug towards the socket (it seats past 40 pt, or on a tap), pulls it out, or
/// presses "Try again". Two seconds after the last touch the film eases back and starts again.
class BackOnlinePlug extends StatefulWidget {
  const BackOnlinePlug({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [BackOnlinePlugMotion.loop]).
  final double? previewTime;

  @override
  State<BackOnlinePlug> createState() => BackOnlinePlugState();
}

class BackOnlinePlugState extends State<BackOnlinePlug>
    with SingleTickerProviderStateMixin, EngineClock {
  final touch = BackOnlinePlugTouch();
  final frame = BackOnlinePlugFrame();
  final _art = BackOnlinePlugArt();
  final _repaint = ValueNotifier(0);
  bool wasOnline = false;

  // Reduce Motion: a 0.2 s cross-fade between the two still frames.
  double fade = 0, _fadeFrom = 0, _fadeTo = 0, _fadeAt = -1;

  Size _size = Size.zero;
  int? _pointer;
  Offset _press = Offset.zero;
  Duration _pressStamp = Duration.zero;
  double _pressClock = 0, _moved = 0;
  bool _onPlug = false, _onButton = false;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!BackOnlinePlugResources.ready) {
      BackOnlinePlugResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void didUpdateWidget(BackOnlinePlug oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _art.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _fontsChanged() {
    _art.dropText();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _setOnline(
      reduced
          ? _fadeTo >= .5
          : (touch.manual || widget.autoPlay) &&
                touch.online(now) &&
                (!touch.manual || now >= touch.vAt),
    );
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      ((!reducedMotion && (widget.autoPlay || touch.manual)) ||
          (reducedMotion && _fadeAt >= 0));

  @override
  void onTick(double now, double dt) {
    if (reducedMotion) {
      fade =
          _fadeFrom +
          (_fadeTo - _fadeFrom) * _M.seg(now, _fadeAt, _fadeAt + .2);
      if (now >= _fadeAt + .2) {
        fade = _fadeTo;
        _fadeAt = -1;
      }
    } else {
      touch.step(now, math.min(.1, dt), autoPlay: widget.autoPlay);
      final live =
          (touch.manual || widget.autoPlay) &&
          touch.online(now) &&
          (!touch.manual || now >= touch.vAt);
      if (live != wasOnline) {
        _setOnline(live);
        if (live && touch.manual) _seatFeedback();
      }
    }
    _repaint.value++;
  }

  void _setOnline(bool on) {
    if (on == wasOnline) return;
    setState(() => wasOnline = on);
  }

  void _seatFeedback() {
    HapticFeedback.mediumImpact();
    final view = View.maybeOf(context);
    if (view != null) {
      SemanticsService.sendAnnouncement(view, 'Back online', TextDirection.ltr);
    }
  }

  /// The frame to draw now.
  BackOnlinePlugFrame shown() {
    final p = widget.previewTime;
    if (p != null) {
      final t = p % _M.loop;
      _M.frame(frame, t, t, 0);
    } else if (reducedMotion) {
      frame.setOff();
    } else if (touch.manual || widget.autoPlay) {
      touch.frame(frame, now);
    } else {
      frame.setOff();
    }
    return frame;
  }

  /// Reconnects or disconnects, as the button and the plug's tap do.
  void toggle() {
    if (reducedMotion) {
      _fadeFrom = fade;
      _fadeTo = fade < .5 ? 1 : 0;
      _fadeAt = now;
      _setOnline(_fadeTo == 1);
      if (wasOnline) _seatFeedback();
    } else {
      touch
        ..takeOver(now)
        ..toggle(now)
        ..lastTouch = now;
    }
    wake();
    _repaint.value++;
  }

  BackOnlinePlugLayout get _layout => BackOnlinePlugLayout(_size);

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _press = e.localPosition;
    _pressStamp = e.timeStamp;
    _pressClock = now;
    _moved = 0;
    final l = _layout;
    _onButton = l.buttonHit(_press);
    if (reducedMotion) {
      _onPlug = l.plugHit(
        _press,
        fade < .5
            ? (BackOnlinePlugFrame()..setOff())
            : (BackOnlinePlugFrame()..setOn()),
      );
      return;
    }
    touch.takeOver(now);
    touch.frame(frame, now);
    _onPlug = l.plugHit(_press, frame);
    if (_onPlug && touch.canGrab(now)) touch.grab(now);
    touch
      ..touching = true
      ..lastTouch = now;
    wake();
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _press;
    _moved = math.max(_moved, d.distance);
    if (!reducedMotion && _onPlug && touch.pk == 1) {
      touch.drag(d.dx, d.dy, now);
      _repaint.value++;
    }
  }

  void _end(PointerEvent e, {required bool cancelled}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    // Synthetic events in tests carry no time stamp: measure on the block's clock then.
    final held = e.timeStamp == Duration.zero && _pressStamp == Duration.zero
        ? now - _pressClock
        : (e.timeStamp - _pressStamp).inMicroseconds / 1e6;
    final tap = !cancelled && held < .3 && _moved < 10;
    if (reducedMotion) {
      if (tap && (_onPlug || (_onButton && fade < .5))) toggle();
      return;
    }
    if (_onPlug && touch.pk == 1) {
      touch.release(now, tap: tap);
    } else if (tap && _onPlug) {
      touch.toggle(now);
    } else if (tap && _onButton && touch.vk != 1) {
      touch.toggle(now);
    }
    touch
      ..touching = false
      ..lastTouch = now;
    _onPlug = false;
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _size = constraints.biggest;
      final l = _layout;
      final on = wasOnline;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: (e) => _end(e, cancelled: false),
        onPointerCancel: (e) => _end(e, cancelled: true),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _Painter(this),
                isComplex: true,
                willChange: true,
              ),
            ),
            Positioned.fromRect(
              rect: l.heading(),
              child: Semantics(
                container: true,
                header: true,
                label: on
                    ? 'Back online. Your 3 drafts are syncing now.'
                    : 'Still offline. Plug back in to sync 3 drafts.',
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: l.action(on),
              child: Semantics(
                container: true,
                button: true,
                label: on ? 'Disconnect' : 'Reconnect',
                value: on ? 'Online' : 'Offline',
                onTap: toggle,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._repaint);
  final BackOnlinePlugState state;

  @override
  void paint(Canvas canvas, Size size) {
    final dpr = View.of(state.context).devicePixelRatio;
    final art = state._art;
    if (state.reducedMotion && state.widget.previewTime == null) {
      art.draw(canvas, size, state.frame..setOff(), dpr);
      final fade = state.fade;
      if (fade > 0) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()..color = Color.fromRGBO(255, 255, 255, fade),
        );
        art.draw(canvas, size, state.frame..setOn(), dpr);
        canvas.restore();
      }
      return;
    }
    art.draw(canvas, size, state.shown(), dpr);
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
