import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = DonutFlavourPickerMotion;

/// A doughnut shop's flavour carousel: the doughnut in front sits large on a tint of its own
/// colour, its neighbours peek in small at the sides, and rolling to the next one turns all three
/// like wheels while the tint, the big italic word behind them and the name and price below
/// cross-fade. A swipe rolls 215 points per flavour with a tick per step and snaps in 0.4 s.
/// With [autoPlay] each flavour holds 1.6 s and rolls in 0.8 s (7.2 s loop); after a swipe the
/// loop waits 2 s and goes on from the flavour shown. Reduce Motion keeps the first flavour still.
class DonutFlavourPicker extends StatefulWidget {
  const DonutFlavourPicker({
    super.key,
    this.flavours = DonutFlavour.samples,
    this.brand = 'Glaze & Co.',
    this.action = 'Add to box',
    this.autoPlay = false,
    this.previewTime,
  });

  static const loop = _M.loop;

  /// Three flavours (the loop and the colours are made for three).
  final List<DonutFlavour> flavours;
  final String brand, action;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;

  @override
  State<DonutFlavourPicker> createState() => _DonutFlavourPickerState();
}

class _DonutFlavourPickerState extends State<DonutFlavourPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  late DonutFlavourPickerArt _art = DonutFlavourPickerArt(
    widget.flavours,
    widget.brand,
    widget.action,
  );
  final _frame = DonutFlavourPickerFrame();
  final _paused = DonutFlavourPickerFrame();
  final _repaint = ValueNotifier(0);
  double? _pausedAt;

  // The native state: where the loop started, the swipe and the snap after it.
  double _origin = 0,
      _grabbed = 0,
      _dragged = 0,
      _snapFrom = 0,
      _snapTo = 0,
      _resting = 0;
  double? _released;
  bool _touching = false, _activated = false, _manual = false;
  int _lastStep = 0, _shown = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  double _footerTop = 0;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      !_touching &&
      (widget.autoPlay || _manual);

  @override
  void initState() {
    super.initState();
    if (DonutFlavourPickerResources.images.length < 3) {
      DonutFlavourPickerResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _present();
  }

  @override
  void didUpdateWidget(DonutFlavourPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flavours != widget.flavours ||
        oldWidget.brand != widget.brand ||
        oldWidget.action != widget.action) {
      _art = DonutFlavourPickerArt(
        widget.flavours,
        widget.brand,
        widget.action,
      );
    }
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _live(_paused);
      _pausedAt = now;
      _touching = false;
      _pointer = null;
    } else if (_pausedAt != null) {
      // Go on where it stopped: the loop's start and the snap move by the time spent still.
      final pause = now - _pausedAt!;
      _origin += pause;
      if (_released != null) _released = _released! + pause;
      _pausedAt = null;
    }
    _present();
  }

  double _carouselTime() => math.max(0, now - _origin);

  @override
  void onTick(double now, double dt) {
    final released = _released;
    if (_manual &&
        released != null &&
        !_touching &&
        now - released >= _M.snap + _M.hold) {
      // The hold is over: the loop goes on from the flavour shown, 1 s into its stop.
      _resting = _snapTo;
      _origin = released + _M.snap + _M.hold - _M.mod(_snapTo, 3) * _M.stop - 1;
      _manual = false;
    }
    _present();
  }

  void _live(DonutFlavourPickerFrame out) {
    if (_touching) return out.set(_dragged, 1);
    final released = _released;
    if (_manual && released != null) {
      final since = math.max(0.0, now - released);
      if (since < _M.snap)
        return out.set(
          _snapFrom + (_snapTo - _snapFrom) * _M.ease(since / _M.snap),
          1,
        );
      if (since <= _M.snap + _M.hold || !widget.autoPlay)
        return out.set(_snapTo, since - _M.snap);
      return _M.carousel(
        _M.mod(_snapTo, 3) * _M.stop + 1 + since - _M.snap - _M.hold,
        out,
      );
    }
    if (widget.autoPlay) return _M.carousel(_carouselTime(), out);
    out.set(_resting, 1);
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.carousel(preview, _frame);
    } else if (reducedMotion) {
      _frame.set(_paused.index, _paused.landed);
    } else {
      _live(_frame);
    }
    _repaint.value++;
    final shown = _M.wrap(_M.round(_frame.index));
    if (shown != _shown) {
      _shown = shown;
      if (mounted) setState(() {});
    }
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || reducedMotion || _pointer != null) return;
    if (e.localPosition.dy >= _footerTop) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _live(_frame);
    _touching = true;
    _manual = true;
    _grabbed = _dragged = _frame.index;
    _activated = false;
    _lastStep = _M.round(_frame.index);
    _released = null;
    _present();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final move = e.localPosition - _down;
    if (!_activated) {
      if (move.distance < _M.activate) return;
      _activated = true;
    }
    _dragged = _grabbed - move.dx / _M.gap;
    final step = _M.round(_dragged);
    if (step != _lastStep) {
      _lastStep = step;
      HapticFeedback.selectionClick();
    }
    _present();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _release(_dragged, _M.round(_dragged).toDouble());
  }

  void _release(double from, double to) {
    _touching = false;
    _manual = true;
    _snapFrom = from;
    _snapTo = to;
    _released = now;
    _present();
    wake();
  }

  /// The accessibility actions roll one flavour, like a short swipe.
  void _step(int by) {
    if (widget.previewTime != null || reducedMotion) return;
    _live(_frame);
    _release(_frame.index, (_M.round(_frame.index) + by).toDouble());
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: Color(0xFF000000 | widget.flavours[0].tint),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          _footerTop = size.height - safe.bottom - 14 - 58 - 12 - 96;
          return Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Doughnut flavours. Swipe to roll to the next one.',
                  value: widget.flavours[_shown].name,
                  increasedValue: widget.flavours[_M.wrap(_shown + 1)].name,
                  decreasedValue: widget.flavours[_M.wrap(_shown - 1)].name,
                  onIncrease: () => _step(1),
                  onDecrease: () => _step(-1),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _onDown,
                    onPointerMove: _onMove,
                    onPointerUp: _onUp,
                    onPointerCancel: _onUp,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _Painter(_repaint, _art, _frame, safe),
                        size: size,
                      ),
                    ),
                  ),
                ),
              ),
              // The action is display-only, as in the native version, but is named for VoiceOver.
              Positioned(
                left: 164,
                right: 24,
                bottom: safe.bottom + 14,
                height: 58,
                child: Semantics(
                  button: true,
                  label: widget.action,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.repaint, this.art, this.frame, this.safe)
    : super(repaint: repaint);
  final ValueNotifier<int> repaint;
  final DonutFlavourPickerArt art;
  final DonutFlavourPickerFrame frame;
  final EdgeInsets safe;

  @override
  void paint(Canvas canvas, Size size) =>
      art.draw(canvas, size, safe, frame.index, frame.landed);

  @override
  bool shouldRepaint(_Painter old) => old.art != art || old.safe != safe;
}
