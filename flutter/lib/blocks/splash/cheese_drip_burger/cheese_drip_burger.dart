import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = CheeseDripMotion;

/// The launch screen of an invented burger kitchen (Copper Bun): a deep red poster with a giant
/// condensed "MELTY" above and below a double cheeseburger whose molten cheese is drawn in code.
///
/// Port of Swift's `CheeseDripBurger`. Loop (8 s): rest → the melt builds (1.6–4.3 s), two drops
/// fall (4.15, 4.6 s) → the drips set back to rest (5–7 s). Hold to melt more (drops keep
/// falling), release and it slowly sets; tap to drop the burger in again. Reduced motion: the rest
/// poster, still.
class CheeseDripBurger extends StatefulWidget {
  const CheeseDripBurger({super.key, this.autoPlay = true, this.previewTime});

  static const loop = CheeseDripMotion.loop;

  final bool autoPlay;

  /// Freezes the poster at this loop time (tests and previews).
  final double? previewTime;

  @override
  State<CheeseDripBurger> createState() => CheeseDripBurgerState();
}

class CheeseDripBurgerState extends State<CheeseDripBurger>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _CheesePainter(this, _frame);
  CheeseDripTouch touch = CheeseDripTouch();

  // One frame of the model, reused.
  final melts = CheeseDripTouch.meltStorage();
  final _events = ActiveEvents();
  final cheese = CheeseFrame();
  final lit = Float64List(_M.rows), slide = Float64List(_M.rows);
  double ambient = 0, tau = -1;
  (double, double, double) drop = (0, 1, 1);

  /// The loop time of the last frame (null while the finger owns the block).
  double? time;

  final _haptics = <double>[];
  double? _pressStamp;
  Offset _pressAt = Offset.zero;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      _interactive &&
      (widget.autoPlay ||
          touch.touching ||
          now < touch.restsAfter ||
          _haptics.isNotEmpty);

  @override
  void initState() {
    super.initState();
    if (!CheeseDripBurgerResources.ready) {
      CheeseDripBurgerResources.load().then((_) {
        if (mounted) _refresh();
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_refresh);
  }

  /// The photo, the grain or fonts arrived: the recorded layers are stale.
  void _refresh() {
    _painter.drop();
    _frame.value++;
  }

  /// Works out the model for the current clock (Swift's `screen(clock:)`).
  void _compute() {
    final preview = widget.previewTime;
    if (reducedMotion && preview == null) {
      time = 0;
      ambient = 0;
      for (final m in melts) {
        m.fillRange(0, m.length, 0);
      }
      _events.count = 0;
      tau = -1;
      for (var i = 0; i < _M.rows; i++) {
        lit[i] = 0;
        slide[i] = _M.rowSlide(0, i);
      }
    } else {
      final clock = preview == null ? now : math.max(0.0, preview) % _M.loop;
      final t = preview == null
          ? touch.loopTime(clock, widget.autoPlay)
          : clock;
      time = t;
      ambient = _M.mod(clock, _M.loop);
      touch.melts(clock, t, melts);
      touch.activeEvents(clock, t, _events);
      tau = clock - touch.dropInClock;
      for (var i = 0; i < _M.rows; i++) {
        lit[i] = touch.rowLit(clock, t, i);
        slide[i] = t == null ? 0 : _M.rowSlide(t, i);
      }
    }
    _M.frame(cheese, melts, _events, ambient, _M.jiggle(tau));
    drop = _M.dropIn(tau);
  }

  @override
  void onTick(double now, double dt) {
    if (touch.update(now)) _haptics.add(now + _M.pinchLead);
    for (var i = _haptics.length - 1; i >= 0; i--) {
      if (now >= _haptics[i]) {
        _haptics.removeAt(i);
        HapticFeedback.lightImpact();
      }
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    touch = CheeseDripTouch();
    _haptics.clear();
    _pressStamp = null;
    _frame.value++;
  }

  @override
  void didUpdateWidget(CheeseDripBurger oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  /// Tap: the burger drops in again (also the accessibility action).
  void dropIn() {
    if (!_interactive) return;
    touch.dropIn(now);
    _haptics.add(now + _M.fallTime);
    wake();
    _frame.value++;
  }

  void _down(PointerDownEvent e) {
    if (!_interactive || _pressStamp != null) return;
    _pressStamp = e.timeStamp.inMicroseconds / 1e6;
    _pressAt = e.localPosition;
    touch.begin(now, widget.autoPlay);
    wake();
    _frame.value++;
  }

  void _up(PointerEvent e) {
    final start = _pressStamp;
    if (start == null) return;
    _pressStamp = null;
    touch.end(now);
    final held = e.timeStamp.inMicroseconds / 1e6 - start;
    final moved = (e.localPosition - _pressAt).distance;
    if (e is PointerUpEvent && held < .25 && moved < 12) {
      dropIn();
    } else {
      wake();
      _frame.value++;
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refresh);
    _painter.drop();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    _painter.insets = padding;
    return Semantics(
      container: true,
      identifier: 'cheese-drip-burger',
      label:
          'Copper Bun. MELTY. A double cheeseburger with molten cheese dripping down every layer. '
          'BURGER. Double Melt, 2 patties, 2 slices, \$8.90',
      child: Semantics(
        button: true,
        label: 'Melt the cheese',
        hint: _interactive
            ? 'Hold to melt more, tap to drop the burger in again'
            : null,
        onTap: _interactive ? dropIn : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _painter),
          ),
        ),
      ),
    );
  }
}

class _CheesePainter extends CustomPainter {
  _CheesePainter(this.state, Listenable frame) : super(repaint: frame);
  final CheeseDripBurgerState state;
  final kit = CheesePainterKit();
  EdgeInsets insets = EdgeInsets.zero;

  CheeseLayout? _layout;
  ui.Picture? _back, _copy;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint()..color = const Color(0xFFAF0002);

  void drop() {
    _back?.dispose();
    _copy?.dispose();
    _back = _copy = null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    state._compute();
    canvas.drawRect(Offset.zero & size, _fill);
    final k = size.width / 393;
    final l = CheeseLayout(
      393,
      size.height / k,
      insets.top / k,
      insets.bottom / k,
    );
    if (_layout == null || !_layout!.same(l)) {
      drop();
      _layout = l;
    }
    canvas
      ..save()
      ..scale(k);
    canvas.drawPicture(_back ??= kit.recordBack(l));
    kit.drawLitRows(canvas, l, state.lit, state.slide);
    final (dy, sx, sy) = state.drop;
    kit.drawFloorShadow(canvas, l, -dy);

    // The burger: squash about the bun's base, then the photo's 372 pt square.
    final o = l.imageOrigin;
    canvas
      ..save()
      ..translate(CheeseArt.center, l.baseY + dy)
      ..scale(sx, sy)
      ..translate(-CheeseArt.center, -l.baseY)
      ..translate(o.dx, o.dy)
      ..scale(CheeseArt.burgerScale);
    final burger = CheeseDripBurgerResources.burger;
    if (burger != null) {
      canvas.drawImageRect(
        burger,
        Rect.fromLTWH(0, 0, burger.width.toDouble(), burger.height.toDouble()),
        const Rect.fromLTWH(0, 0, _M.imageSize, _M.imageSize),
        _image,
      );
    }
    kit.drawCheese(canvas, state.cheese);
    kit.drawSteam(canvas, state.ambient, 1);
    canvas.restore();

    canvas
      ..drawPicture(_copy ??= kit.recordCopy(l))
      ..restore();
  }

  @override
  bool shouldRepaint(_CheesePainter old) => false;
}
