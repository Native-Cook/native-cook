import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = DestinationSwipeStackMotion;

/// A deck of destination cards. A sideways or downward swipe sends the front card away: it tilts,
/// drops below the stack and stays there blurred and dim, while the ghost card behind it turns
/// upright and becomes solid, the other ghosts shuffle their angles and the glow behind the stack
/// takes the new card's colour. The deck is a ring. With [autoPlay] a card goes every two seconds
/// (8 s loop); a touch takes over and the loop resumes 2.5 s after the deck comes to rest.
class DestinationSwipeStack extends StatefulWidget {
  const DestinationSwipeStack({
    super.key,
    this.items = DestinationSwipeStackItem.samples,
    this.autoPlay = true,
    this.canvas = const Color(0xFFF4F4F7),
    this.onChange,
    this.onOpen,
    this.previewTime,
  });

  static const loop = _M.loop;

  /// The cards, front first (the loop is timed for four).
  final List<DestinationSwipeStackItem> items;
  final bool autoPlay;

  /// Colour of the surface the stack sits on: the dropped card fades into it at the bottom.
  final Color canvas;

  /// Called with the index of the card now in front, and of the front card when its arrow is tapped.
  final ValueChanged<int>? onChange, onOpen;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<DestinationSwipeStack> createState() => _DestinationSwipeStackState();
}

class _DestinationSwipeStackState extends State<DestinationSwipeStack>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late DestinationSwipeStackArt _art = DestinationSwipeStackArt(
    widget.items,
    widget.canvas,
  );

  // The native `Deck`.
  double _pos = 0, _target = 0, _base = 0, _clock = 0, _hold = 0;
  bool _fromLoop = false, _touching = false;
  int _requests = 0;

  /// The finger's pull on the front card, and the closed spring that returns it.
  double _dragX = 0, _dragY = 0, _releaseX = 0, _releaseY = 0;
  double? _releasedAt;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _dragging = false;
  Offset _origin = Offset.zero;
  int _front = 0;

  static final double _returnDamping =
      _M.returnDamping / (2 * math.sqrt(_M.returnStiffness));
  static final double _returnSettle = springSettleTime(
    stiffness: _M.returnStiffness,
    damping: _returnDamping,
    epsilon: 1e-4,
  );

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto ||
          _pos < _target ||
          _hold > 0 ||
          _pointer != null ||
          _requests > 0 ||
          _releasedAt != null);

  @override
  void initState() {
    super.initState();
    if (DestinationSwipeStackResources.photos.contains(null)) {
      DestinationSwipeStackResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    _present();
  }

  void _sync() {
    _hold = 0;
    _clock = 0;
    _base = _pos.roundToDouble();
  }

  @override
  void onReducedMotion(bool reduced) {
    _sync();
    _present();
  }

  @override
  void didUpdateWidget(DestinationSwipeStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items || oldWidget.canvas != widget.canvas) {
      _art = DestinationSwipeStackArt(widget.items, widget.canvas);
    }
    if (oldWidget.autoPlay != widget.autoPlay) _sync();
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final step = math.min(dt, _M.maxStep);
    final count = widget.items.length;
    if (_auto && _hold <= 0) {
      _clock += dt;
      if (_clock >= _M.loop) _clock -= _M.loop;
      _pos = _base + _M.script(_clock, count);
      _target = _pos;
      _fromLoop = true;
    } else {
      if (_fromLoop) {
        // A touch took over: the swipe the loop was in the middle of finishes first.
        _target = (_pos - 1e-6).ceilToDouble();
        _fromLoop = false;
      }
      if (_requests > 0) {
        _target = math.min(_target + _requests, _pos.floorToDouble() + 2);
        _requests = 0;
      }
      final swipe = reducedMotion ? _M.swipeReduced : _M.swipe;
      if (_pos < _target) {
        _pos = math.min(_target, _pos + step / swipe);
      } else if (_hold > 0 && !_touching) {
        _hold -= step;
        if (_hold <= 0) {
          _base = _M.wrapIndex(_pos.round(), count).toDouble();
          _pos = _target = _base;
          _clock = 0;
        }
      }
    }
    final released = _releasedAt;
    if (released != null) {
      final s = now - released;
      if (s >= _returnSettle) {
        _dragX = _dragY = 0;
        _releasedAt = null;
      } else {
        _dragX = spring(
          _releaseX,
          0,
          s,
          stiffness: _M.returnStiffness,
          damping: _returnDamping,
        );
        _dragY = spring(
          _releaseY,
          0,
          s,
          stiffness: _M.returnStiffness,
          damping: _returnDamping,
        );
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    final count = widget.items.length;
    final pos = preview != null ? _M.script(preview % _M.loop, count) : _pos;
    final reduced = reducedMotion;
    _art.place(
      pos,
      preview != null ? 0 : _dragX,
      preview != null ? 0 : _dragY,
      reduced,
    );
    _shownPos = pos;
    _frame.value++;
    final front = _M.wrapIndex(pos.round(), count);
    if (front != _front) {
      _front = front;
      final onChange = widget.onChange;
      if (onChange != null && preview == null)
        scheduleMicrotask(() => onChange(front));
      if (mounted) setState(() {});
    }
  }

  double _shownPos = 0;

  /// A touch takes over from the loop, which starts again from rest a little later.
  void _touch() => _hold = _M.userHold;

  void _next() {
    if (widget.previewTime != null) return;
    _touch();
    _requests++;
    HapticFeedback.lightImpact();
    wake();
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition - _origin;
    if (p.dx < 0 || p.dx > _M.width || p.dy < 0 || p.dy > _M.height) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _dragging = false;
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final move = e.localPosition - _down;
    if (!_dragging) {
      if (move.distance < 6) return;
      _dragging = true;
    }
    _touch();
    // A swipe that is still running finishes first.
    if (!_touching && (_pos - _pos.roundToDouble()).abs() >= .001) return;
    _touching = true;
    _releasedAt = null;
    _dragX = move.dx * _M.dragGain;
    _dragY = move.dy * (move.dy > 0 ? _M.dragGain : _M.dragGainUp);
    _present();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final move = e.localPosition - _down;
    if (!_dragging) {
      if (e is PointerUpEvent) _tap(e.localPosition - _origin);
      return;
    }
    _dragging = false;
    if (!_touching) return;
    _touching = false;
    _releaseX = _dragX;
    _releaseY = _dragY;
    _releasedAt = now;
    if (e is PointerUpEvent &&
        (move.dx.abs() > _M.commit || move.dy > _M.commit))
      _next();
    wake();
  }

  /// A tap on the front card's arrow button opens it.
  void _tap(Offset p) {
    final c = Offset(
      _M.width / 2 - _M.cardWidth / 2 + DestinationSwipeStackArt.button.dx,
      _M.centerY - _M.cardHeight / 2 + DestinationSwipeStackArt.button.dy,
    );
    if ((p - c).distance <= DestinationSwipeStackArt.buttonReach &&
        (_shownPos - _shownPos.round()).abs() < .02) {
      widget.onOpen?.call(_front);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.items[_front];
    return ColoredBox(
      color: widget.canvas,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest,
              padding = MediaQuery.paddingOf(context);
          // The component sits in a 620-point box centred in the safe area, as on its native stage.
          _origin = Offset(
            (size.width - _M.width) / 2,
            padding.top +
                (size.height - padding.top - padding.bottom - 620) / 2 +
                (620 - _M.height) / 2,
          );
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _Painter(_frame, _art, () => _shownPos, _origin),
                    ),
                  ),
                ),
                Positioned(
                  left: _origin.dx + (_M.width - _M.cardWidth) / 2,
                  top: _origin.dy + _M.centerY - _M.cardHeight / 2,
                  width: _M.cardWidth,
                  height: _M.cardHeight,
                  child: Semantics(
                    container: true,
                    label:
                        '${item.title}, ${item.subtitle}. ${item.caption} ${item.tag}',
                    customSemanticsActions: {
                      const CustomSemanticsAction(label: 'Next destination'):
                          _next,
                    },
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4, right: 4),
                        child: Semantics(
                          button: true,
                          label: 'Open ${item.title}',
                          onTap: () => widget.onOpen?.call(_front),
                          child: const SizedBox(width: 40, height: 40),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.frame, this.art, this.pos, this.origin) : super(repaint: frame);
  final ValueNotifier<int> frame;
  final DestinationSwipeStackArt art;
  final double Function() pos;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    art.draw(canvas, pos());
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.art != art || old.origin != origin;
}
