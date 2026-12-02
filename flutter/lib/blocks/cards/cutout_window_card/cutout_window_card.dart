import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = CutoutWindowCardMotion;

/// A photo panel with a cream card standing in its middle. The top of the card is a window onto
/// the same photo, lined up with the one behind. A sideways swipe turns the page: the photos
/// slide, the card turns around its vertical axis with the speed of the slide and straightens as
/// it settles, the picture in the window slides at its own slower rate, and the texts roll over.
/// With [autoPlay] a page turns every three seconds; a swipe takes over and the loop resumes
/// from the page shown 2.5 s after the last touch.
class CutoutWindowCard extends StatefulWidget {
  const CutoutWindowCard({
    super.key,
    this.pages = CutoutWindowCardPage.samples,
    this.autoPlay = true,
    this.onChange,
    this.previewTime,
  });

  static const loop = _M.loop;

  /// The pages, in a ring (the loop is timed for three).
  final List<CutoutWindowCardPage> pages;
  final bool autoPlay;

  /// Called with the index of the page the panel is settling on.
  final ValueChanged<int>? onChange;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<CutoutWindowCard> createState() => _CutoutWindowCardState();
}

/// The finger's pager: the native `Pager` while a touch owns the pages. The settle is a closed
/// spring from the release; the turn follows the speed frame by frame, as natively.
class _Live {
  _Live(this.pos, this.velocity, this.tilt, this.target);
  double pos, velocity, tilt, target;
  bool touching = false;
  double grabbed = 0, previous = 0, hold = _M.userHold;
  double from = 0, fromVelocity = 0, at = 0;

  bool get settled => !touching && pos == target && velocity == 0;

  void release(double now, double next) {
    touching = false;
    target = next;
    from = pos;
    fromVelocity = velocity;
    at = now;
  }

  void step(double now, double dt) {
    if (touching) {
      if (dt > 0)
        velocity += ((pos - previous) / dt - velocity) * math.min(1, dt * 30);
    } else {
      final (p, v) = _M.settle(from, target, now - at, fromVelocity);
      pos = p;
      velocity = v;
    }
    previous = pos;
    tilt = _M.tiltStep(tilt, velocity, dt);
  }
}

class _CutoutWindowCardState extends State<CutoutWindowCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _view = CutoutWindowCardFrame();
  late CutoutWindowCardArt _art = CutoutWindowCardArt(widget.pages);
  double _clock = 0;
  int _base = 0;
  _Live? _live;
  int _current = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  double _target = 0;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving => widget.previewTime == null && (_live != null || _auto);

  @override
  void initState() {
    super.initState();
    if (CutoutWindowCardResources.photos.contains(null)) {
      CutoutWindowCardResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    _present();
  }

  @override
  void onReducedMotion(bool reduced) {
    _clock = 0;
    _present();
  }

  @override
  void didUpdateWidget(CutoutWindowCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pages != widget.pages)
      _art = CutoutWindowCardArt(widget.pages);
    if (oldWidget.autoPlay != widget.autoPlay) _clock = 0;
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final live = _live;
    if (live != null) {
      final step = math.min(dt, _M.maxStep);
      live.step(now, step);
      if (!live.touching) {
        live.hold -= step;
        if (live.hold <= 0) {
          if (live.settled) {
            // The loop starts again from rest on the page in view.
            _base = _M.wrapIndex(live.pos.round(), widget.pages.length);
            _clock = 0;
            _live = null;
          } else {
            live.hold = .01;
          }
        }
      }
    } else if (_auto) {
      _clock += dt;
      if (_clock >= _M.loop) _clock -= _M.loop;
    }
    _present();
  }

  /// Works out the frame and publishes it.
  void _present() {
    final live = _live, preview = widget.previewTime;
    _view.reduced = reducedMotion;
    if (preview != null) {
      final f = _M.loopFrame(preview % _M.loop);
      _view
        ..pos = f.$1
        ..tilt = f.$3;
      _target = f.$4;
    } else if (live != null) {
      _view
        ..pos = live.pos
        ..tilt = live.tilt;
      _target = live.target;
    } else if (_auto) {
      final f = _M.loopFrame(_clock);
      _view
        ..pos = _base + f.$1
        ..tilt = f.$3;
      _target = _base + f.$4;
    } else {
      _view
        ..pos = _base.toDouble()
        ..tilt = 0;
      _target = _base.toDouble();
    }
    _frame.value++;
    final current = _M.wrapIndex(_target.round(), widget.pages.length);
    if (current != _current) {
      _current = current;
      final onChange = widget.onChange;
      if (onChange != null) scheduleMicrotask(() => onChange(current));
      if (mounted) setState(() {});
    }
  }

  /// A touch or a semantic action takes the pages from the loop.
  _Live _take() =>
      _live ??= _Live(_view.pos, _velocityNow(), _view.tilt, _target);

  double _velocityNow() {
    if (_live != null || !_auto) return 0;
    final f = _M.loopFrame(_clock);
    return f.$2;
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final dx = e.localPosition.dx - _down.dx;
    var live = _live;
    if (live == null || !live.touching) {
      if ((e.localPosition - _down).distance < 6) return;
      live = _take()
        ..touching = true
        ..grabbed = _view.pos;
      live.previous = live.pos;
    }
    live.hold = _M.userHold;
    // One page at most per swipe.
    final home = live.grabbed.roundToDouble();
    live.pos = (live.grabbed - dx / _M.dragSpan).clamp(home - 1, home + 1);
    _present();
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final live = _live;
    if (live == null || !live.touching) return;
    final home = live.grabbed.roundToDouble();
    final landing = (live.pos + live.velocity * _M.throwTime).roundToDouble();
    final next = landing.clamp(home - 1, home + 1);
    if (next != live.target.roundToDouble()) HapticFeedback.selectionClick();
    live.release(now, next);
    _present();
    wake();
  }

  void _turn(int pages) {
    if (widget.previewTime != null) return;
    final live = _take()..hold = _M.userHold;
    live.release(now, live.target.roundToDouble() + pages);
    HapticFeedback.selectionClick();
    _present();
    wake();
  }

  String _title(int i) => widget.pages[i].title.replaceAll('\n', ' ');

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages, n = pages.length;
    final page = pages[_current];
    return ColoredBox(
      color: const Color(0xFF0E1411),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest,
              padding = MediaQuery.paddingOf(context);
          final panel = Offset(
            (size.width - _M.width) / 2,
            padding.top +
                (size.height - padding.top - padding.bottom - _M.height) / 2,
          );
          return Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _Painter(_frame, _art, _view, panel),
                  ),
                ),
              ),
              Positioned(
                left: panel.dx,
                top: panel.dy,
                width: _M.width,
                height: _M.height,
                child: Semantics(
                  label: _title(_current),
                  value: page.details.map((d) => '${d.$1} ${d.$2}').join(', '),
                  increasedValue: _title(_M.wrapIndex(_current + 1, n)),
                  decreasedValue: _title(_M.wrapIndex(_current - 1, n)),
                  hint: 'Swipe sideways to turn the page.',
                  onIncrease: () => _turn(1),
                  onDecrease: () => _turn(-1),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _onDown,
                    onPointerMove: _onMove,
                    onPointerUp: _onUp,
                    onPointerCancel: _onUp,
                  ),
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
    _frame.dispose();
    super.dispose();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.frame, this.art, this.view, this.panel) : super(repaint: frame);
  final ValueNotifier<int> frame;
  final CutoutWindowCardArt art;
  final CutoutWindowCardFrame view;
  final Offset panel;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(panel.dx, panel.dy);
    art.draw(canvas, view);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.art != art || old.panel != panel;
}
