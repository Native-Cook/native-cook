import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PetalBurstMotion;

/// A six-petal aperture that turns a quiet mark into a welcoming colour field.
///
/// Port of Swift's `PetalBurstSplash`: an 8 s film on a 393×852 design canvas, letterboxed. A
/// drag scrubs the film by the finger's x (0...7.4 s) and a tap selects 4.8 s, with one light
/// haptic at touch-down; 2 s after the release it eases back to rest over 0.6 s and the loop
/// starts again. Reduce Motion holds the open welcome at 4.8 s.
class PetalBurstSplash extends StatefulWidget {
  const PetalBurstSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;
  final double? previewTime;

  @override
  State<PetalBurstSplash> createState() => PetalBurstSplashState();
}

class PetalBurstSplashState extends State<PetalBurstSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _PetalBurstPainter(this, _frame);

  double _epoch = 0;
  bool _touching = false;
  double _heldTime = 0;
  double? _releasedAt;
  double _downX = 0;
  double _width = 393;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time to draw (Swift's `time(_:)`).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _M.loop;
    if (reducedMotion) return _M.reducedTime;
    if (_touching) return _heldTime;
    final release = _releasedAt;
    if (release != null) {
      final elapsed = math.max(0.0, now - release);
      if (elapsed < _M.hold + _M.settle) return _M.released(_heldTime, elapsed);
      return widget.autoPlay ? (elapsed - _M.hold - _M.settle) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  @override
  bool get moving =>
      _interactive && (widget.autoPlay || _touching || _releasedAt != null);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_refresh);
  }

  /// Fonts arrived: repaint with the new measures.
  void _refresh() => _frame.value++;

  @override
  void onTick(double now, double dt) {
    final release = _releasedAt;
    if (release != null && now - release >= _M.hold + _M.settle) {
      _epoch = release + _M.hold + _M.settle;
      _releasedAt = null;
      _heldTime = 0;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touching = false;
    _releasedAt = null;
    _frame.value++;
  }

  @override
  void didUpdateWidget(PetalBurstSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  double _scrub(double x) =>
      (x / _width * _M.scrubSpan).clamp(0.0, _M.scrubSpan);

  void _down(PointerDownEvent e) {
    if (!_interactive || _touching) return;
    _touching = true;
    _releasedAt = null;
    _downX = e.localPosition.dx;
    _heldTime = _scrub(_downX);
    HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_interactive || !_touching) return;
    _heldTime = _scrub(e.localPosition.dx);
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (!_interactive || !_touching) return;
    if ((e.localPosition.dx - _downX).abs() < _M.tapSlop) {
      _heldTime = _M.reducedTime;
    }
    _touching = false;
    _releasedAt = now;
    _frame.value++;
    wake();
  }

  /// The accessibility action "Replay splash".
  void replay() {
    if (!_interactive) return;
    _touching = false;
    _releasedAt = null;
    _epoch = now;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refresh);
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      return Semantics(
        container: true,
        identifier: 'petal-burst-splash',
        label: 'Flori. Good things start with hello. Drag to open the petals.',
        customSemanticsActions: _interactive
            ? {const CustomSemanticsAction(label: 'Replay splash'): replay}
            : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _painter),
          ),
        ),
      );
    },
  );
}

class _PetalBurstPainter extends CustomPainter {
  _PetalBurstPainter(this.state, Listenable frame) : super(repaint: frame);
  final PetalBurstSplashState state;

  static final _pink = rgb(0xFF526B), _orange = rgb(0xFF885E);
  static final _gradient = ui.Gradient.linear(
    const Offset(80, 0),
    const Offset(313, 852),
    [_orange, _pink],
  );

  final _fill = Paint();
  final _petalPaint = Paint()..shader = _gradient;
  final _dotPaint = Paint()..strokeCap = StrokeCap.round;
  final _dot = Float32List(2);
  final _petals = Path();
  final _emblem = Path();

  /// The emblem's outline about its centre (Swift's 121-point flower of radius 14).
  static final _emblemShape = () {
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final a = i / 120 * math.pi * 2;
      final r = 14 * (1 + .24 * math.cos(6 * a));
      if (i == 0) {
        path.moveTo(r * math.cos(a), r * math.sin(a));
      } else {
        path.lineTo(r * math.cos(a), r * math.sin(a));
      }
    }
    return path..close();
  }();

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  /// SwiftUI's `context.draw(Text, at:)`: the line box centred on (x, y).
  static void _label(
    Canvas c,
    String text,
    double x,
    double y,
    double size,
    Color ink, [
    FontWeight weight = FontWeight.w400,
  ]) {
    final painter = textPainter(text, typeStyle(size, ink, weight: weight));
    painter.paint(c, Offset(x - painter.width / 2, y - painter.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = state.time;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xFFF9F7));
    final scale = math.min(size.width / 393, size.height / 852);
    canvas
      ..save()
      ..translate(
        (size.width - 393 * scale) / 2,
        (size.height - 852 * scale) / 2,
      )
      ..scale(scale);

    final bloom = _M.bloom(t), open = _M.open(t);
    final reveal = _M.reveal(t);
    final radius = _M.radius(t);
    final rotation = bloom * math.pi / 3;
    _petals.reset();
    for (var i = 0; i <= 240; i++) {
      final a = i / 240 * math.pi * 2;
      final r = radius * (1 + .24 * math.cos(6 * a));
      final x = _M.cx + r * math.cos(a + rotation);
      final y = _M.cy + r * math.sin(a + rotation);
      if (i == 0) {
        _petals.moveTo(x, y);
      } else {
        _petals.lineTo(x, y);
      }
    }
    _petals.close();
    canvas.drawPath(_petals, _petalPaint);

    final dots = bloom * (1 - open);
    if (dots > 0) {
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6 + bloom * .65;
        final distance = 52 + 54 * bloom;
        _dot[0] = _M.cx + math.cos(a) * distance;
        _dot[1] = _M.cy + math.sin(a) * distance;
        _dotPaint
          ..strokeWidth = 2 * (1.5 + i % 3)
          ..color = (i.isEven ? _pink : _orange).withValues(alpha: dots);
        canvas.drawRawPoints(ui.PointMode.points, _dot, _dotPaint);
      }
    }

    // The welcome: every draw at the reveal's opacity, as SwiftUI's `context.opacity`.
    if (reveal > 0) {
      final white = rgb(0xFFFFFF, _q(reveal));
      final lift = 20 * reveal, drop = 16 * (1 - reveal);
      _emblem
        ..reset()
        ..addPath(_emblemShape, Offset(140, _M.cy - lift));
      canvas.drawPath(_emblem, _fill..color = rgb(0xFFFFFF, reveal));
      _label(canvas, 'flori', 220, _M.cy - lift, 46, white, FontWeight.w700);
      _label(
        canvas,
        'Good things start',
        196.5,
        568 + drop,
        30,
        white,
        FontWeight.w700,
      );
      _label(
        canvas,
        'with hello.',
        196.5,
        605 + drop,
        30,
        white,
        FontWeight.w700,
      );
      _label(
        canvas,
        'A little spark. A new connection.',
        196.5,
        649,
        14,
        rgb(0xFFFFFF, _q(.88 * reveal)),
      );
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(28, 700, 337, 54),
          const Radius.circular(27),
        ),
        _fill..color = rgb(0xFFFFFF, reveal),
      );
      _label(
        canvas,
        'Make a connection',
        196.5,
        727,
        15,
        rgb(0xFF526B, _q(reveal)),
        FontWeight.w600,
      );
      _label(
        canvas,
        'Your next chapter starts here',
        196.5,
        783,
        11,
        rgb(0xFFFFFF, _q(.8 * reveal)),
      );
    }

    final caption = _M.caption(t);
    if (caption > 0) {
      _label(
        canvas,
        'FLORI',
        196.5,
        494,
        12,
        rgb(0xFF526B, _q(caption)),
        FontWeight.w600,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PetalBurstPainter old) => false;
}
