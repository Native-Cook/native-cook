import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = CpfMotion;
typedef _T = CpfTheme;

/// A rewards screen where you choose five of nine cashback categories for the month. Tapping a row ticks
/// its box and flies its round icon in an arc down into one of five slots on the button at the bottom; the
/// button's count rolls up, a panel with a switch slides up under it, and a sixth pick shakes the button.
/// Tapping a picked row sends its icon back. The page scrolls under the header; the points banner
/// sparkles when tapped.
///
/// [autoPlay] picks five rows, tries a sixth, scrolls and puts them all back in a 9 s loop. A touch takes
/// over; 2 s after the last one every pick flies home and the loop starts again. Reduce Motion: no loop,
/// a tap lands at once. The Swift build's sound cues are not played (no audio here); its haptics are.
class CashbackPickFive extends StatefulWidget {
  const CashbackPickFive({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = CpfMotion.loop;

  @override
  State<CashbackPickFive> createState() => CashbackPickFiveState();
}

class CashbackPickFiveState extends State<CashbackPickFive>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = CpfDriver();
  final frame = CpfFrame();
  final _art = CpfArt();
  final _repaint = ValueNotifier(0);

  /// The finger's clock: frame deltas capped at 50 ms, as the Swift clock does.
  double _clock = 0;
  double? _buzzAt;
  int? _pointer;
  double _startY = 0, _lastY = 0, _velocityY = 0, _startScroll = 0;
  Duration _lastTime = Duration.zero;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void didUpdateWidget(CashbackPickFive oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    driver
      ..t = 0
      ..mode = 0
      ..events = []
      ..scroll = 0
      ..v = 0
      ..amb = 0
      ..dragging = 0
      ..homing = 0
      ..sparkleAt = _M.never;
    _buzzAt = null;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion || _pointer != null || driver.v != 0 || _buzzAt != null);

  @override
  void onTick(double now, double dt) {
    final live = EngineClock.liveStep(dt);
    _clock += live;
    _M.stepDriver(driver, dt, live, _clock, _auto, still: reducedMotion);
    final buzz = _buzzAt;
    if (buzz != null && _clock >= buzz) {
      _buzzAt = null;
      HapticFeedback.lightImpact();
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.frameAt(preview % _M.loop, frame);
    } else {
      _M.frameOf(driver, _clock, frame);
    }
    _repaint.value++;
  }

  // MARK: touch (the Swift touch surface: a zero-delay press that becomes a scroll after 10 px)

  double get _scale => context.size!.width / _T.pinW;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _startY = _lastY = e.localPosition.dy;
    _lastTime = e.timeStamp;
    _velocityY = 0;
    _M.takeOver(driver, _clock);
    driver.v = 0;
    if (!driver.scroll.isFinite) driver.scroll = 0;
    _startScroll = driver.scroll;
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final y = e.localPosition.dy;
    final dt = (e.timeStamp - _lastTime).inMicroseconds / 1e6;
    _velocityY = (y - _lastY) / math.max(.001, dt);
    _lastY = y;
    _lastTime = e.timeStamp;
    driver.last = _clock;
    final dy = (y - _startY) / _scale;
    if (driver.dragging == 0 && dy.abs() > 10) driver.dragging = 1;
    final next = _startScroll - dy;
    if (driver.dragging == 1 && next.isFinite) {
      driver.scroll = math.max(0, math.min(_M.maxScroll, next));
    }
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    driver.last = _clock;
    if (driver.dragging == 1) {
      driver.dragging = 0;
      final velocity = -_velocityY / _scale;
      driver.v = velocity.isFinite ? velocity : 0;
    } else if (e is PointerUpEvent) {
      _tap(e.localPosition / _scale);
    }
    _present();
    wake();
  }

  /// A tap in pin pixels: the banner sparkles, a row is picked or put back.
  void _tap(Offset point) {
    final x = point.dx, y = point.dy;
    _M.frameOf(driver, _clock, frame);
    final floor = CpfArt.panelK(frame) > .5 ? _T.panelY : _T.disabledY - 20;
    if (y >= floor || y < 222) return;
    final py = y + driver.scroll;
    if (py > _T.bannerY &&
        py < _T.bannerY + _T.bannerH &&
        x > _T.bannerX &&
        x < _T.bannerX + _T.bannerW) {
      driver.sparkleAt = _clock;
      HapticFeedback.selectionClick();
      return;
    }
    for (var i = 0; i < _T.cats.length; i++) {
      final cy = _T.listTop + i * _T.pitch;
      if ((py - cy).abs() < _T.pitch / 2 &&
          x > _T.listX &&
          x < _T.listX + _T.listW) {
        _M.replay(driver.events, _clock, driver.scratch);
        final picked = driver.scratch.slotOf[i] >= 0;
        final full = driver.scratch.pickCount >= _T.maxPicks;
        final at = reducedMotion ? _clock - _M.fly - .4 : _clock;
        _M.push(driver, CpfEvent(at, picked ? 1 : 0, i));
        if (picked) {
          HapticFeedback.selectionClick();
        } else if (full) {
          HapticFeedback.heavyImpact();
        } else {
          _buzzAt = _clock + _M.fly;
        }
        return;
      }
    }
  }

  /// The accessibility action: picks the next free category.
  void pickNext() {
    if (widget.previewTime != null) return;
    _M.takeOver(driver, _clock);
    _M.replay(driver.events, _clock, driver.scratch);
    for (var i = 0; i < _T.cats.length; i++) {
      if (driver.scratch.slotOf[i] < 0) {
        _M.push(driver, CpfEvent(_clock, 0, i));
        break;
      }
    }
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label:
        'Choose 5 of 9 cashback categories for June. 2% all purchases, 10% cafés, bars and '
        'restaurants, 3% supermarkets, 10% clothes and shoes, 10% taxi.',
    hint: 'Picks the next category.',
    onTap: pickNext,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: SizedBox.expand(
        child: CustomPaint(painter: _Painter(this, _repaint)),
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final CashbackPickFiveState state;

  @override
  void paint(Canvas canvas, Size size) =>
      state._art.drawScene(canvas, size, state.frame);

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
