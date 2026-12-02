import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MistGlassMotion;

/// Mist Glass Splash — the launch screen of the invented wellbeing app Velune. On a lavender mist
/// (four radial fields drifting through one turn) a white ribbon draws itself as a figure eight
/// inside a translucent glass tile, which rises and shrinks to make room for a quiet welcome and
/// a white pill action, then everything erases and the loop starts over (8 s).
///
/// Touch: the finger's x scrubs the film (0...7.4 s across the width); a tap opens the welcome
/// (4.8 s). One light haptic when the finger lands. 2 s after the release the film eases back to
/// rest over 0.6 s and restarts. Reduced motion: the welcome, still.
class MistGlassSplash extends StatefulWidget {
  const MistGlassSplash({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the film by itself.
  final bool autoPlay;

  /// Freezes the film at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  static const loop = MistGlassMotion.loop;

  @override
  State<MistGlassSplash> createState() => MistGlassSplashState();
}

class MistGlassSplashState extends State<MistGlassSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  late final _painter = _MistGlassPainter(this, frame);

  double _epoch = 0;
  double heldTime = 0;
  double? releasedAt;
  bool touching = false;
  int? _pointer;
  double _downX = 0, _lastX = 0, _width = _M.width;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time shown now (Swift `time(_:)`).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (reducedMotion) return _M.welcome;
    if (touching) return heldTime;
    final release = releasedAt;
    if (release != null) {
      final elapsed = now - release;
      if (elapsed < _M.hold) return heldTime;
      if (elapsed < _M.settle) {
        return heldTime *
            (1 - _M.ease((elapsed - _M.hold) / (_M.settle - _M.hold)));
      }
      return widget.autoPlay ? (elapsed - _M.settle) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  @override
  bool get moving {
    if (widget.previewTime != null || reducedMotion) return false;
    if (widget.autoPlay || touching) return true;
    final release = releasedAt;
    return release != null && now - release < _M.settle;
  }

  @override
  void onReducedMotion(bool reduced) {
    touching = false;
    _pointer = null;
    releasedAt = null;
    frame.value++;
  }

  @override
  void didUpdateWidget(covariant MistGlassSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay) {
      frame.value++;
      wake();
    }
  }

  @override
  void onTick(double now, double dt) {
    final release = releasedAt;
    // Without autoplay the block rests at t = 0 once the return has finished.
    if (!widget.autoPlay &&
        !touching &&
        release != null &&
        now - release >= _M.settle) {
      releasedAt = null;
    }
    frame.value++;
  }

  void _scrub(double x) =>
      heldTime = (x / _width * _M.scrubSpan).clamp(0.0, _M.scrubSpan);

  void _down(PointerDownEvent e) {
    if (!_interactive || _pointer != null) return;
    _pointer = e.pointer;
    heldTime = time;
    touching = true;
    HapticFeedback.lightImpact();
    _downX = _lastX = e.localPosition.dx;
    _scrub(_lastX);
    wake();
    frame.value++;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _lastX = e.localPosition.dx;
    _scrub(_lastX);
    frame.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (e is PointerUpEvent && (_lastX - _downX).abs() < _M.tapSlop) {
      heldTime = _M.welcome;
    }
    touching = false;
    releasedAt = now;
    wake();
    frame.value++;
  }

  /// The "Replay splash" action: the film starts over.
  void replay() {
    _epoch = now;
    releasedAt = null;
    wake();
    frame.value++;
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: 'Velune. A calmer kind of everyday. Drag to draw the glass mark.',
    customSemanticsActions: {
      const CustomSemanticsAction(label: 'Replay splash'): replay,
    },
    child: LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth.isFinite ? box.maxWidth : _M.width;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: CustomPaint(painter: _painter, size: Size.infinite),
        );
      },
    ),
  );
}

class _MistGlassPainter extends CustomPainter {
  _MistGlassPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final MistGlassSplashState state;
  final _paint = Paint();
  final _tileStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .8;
  final _ribbonPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFFFFFFFF);
  final _ribbon = Path();

  static const _white = Color(0xFFFFFFFF);

  /// The mist fields' gradients, centred on the origin (radius 260, solid to 15).
  static final _mist = [
    for (final hex in const [0xE6AAEF, 0x707AFF])
      ui.Gradient.radial(
        Offset.zero,
        260,
        [rgb(hex, .85), rgb(hex, .85), rgb(hex, 0)],
        const [0, 15 / 260, 1],
      ),
  ];

  /// The shade under the tile, centred on the origin (radius 90, solid to 5).
  static final _halo = ui.Gradient.radial(
    Offset.zero,
    90,
    [rgb(0x282392, .3), rgb(0x282392, .3), rgb(0x282392, 0)],
    const [0, 5 / 90, 1],
  );

  /// The tile's glass and rim, relative to the tile's centre y.
  static final _glass = ui.Gradient.linear(
    const Offset(140, -60),
    const Offset(250, 60),
    [rgb(0xFFFFFF, .17), rgb(0xFFFFFF, .04)],
  );
  static final _rim = ui.Gradient.linear(
    const Offset(140, -60),
    const Offset(250, 60),
    [rgb(0xFFFFFF, .45), rgb(0xFFFFFF, .08)],
  );
  static final _tip = ui.Gradient.radial(Offset.zero, 7, [
    rgb(0xFFFFFF, .8),
    rgb(0xFFFFFF, 0),
  ]);
  static final _pill = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(28, 700, 337, 54),
    const Radius.circular(27),
  );

  static double _q(double a) => (clamp01(a) * 50).roundToDouble() / 50;

  void _label(
    Canvas canvas,
    String text,
    double y,
    double size,
    int hex,
    double alpha, {
    FontWeight? weight,
  }) {
    final a = _q(alpha);
    if (a <= 0) return;
    final p = textPainter(text, typeStyle(size, rgb(hex, a), weight: weight));
    p.paint(canvas, Offset(196.5 - p.width / 2, y - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      _paint
        ..shader = null
        ..color = rgb(0x454FDC),
    );
    final scale = math.min(size.width / _M.width, size.height / _M.height);
    canvas.save();
    canvas.translate(
      (size.width - _M.width * scale) / 2,
      (size.height - _M.height * scale) / 2,
    );
    canvas.scale(scale);
    final p = _M.pose(state.time);

    _paint.color = _white;
    for (var i = 0; i < 4; i++) {
      final x = 196.5 + 145 * math.sin(p.phase + i * 1.8);
      final y = 130 + i * 190 + 90 * math.cos(p.phase + i);
      canvas.save();
      canvas.translate(x, y);
      canvas.drawCircle(Offset.zero, 260, _paint..shader = _mist[i % 2]);
      canvas.restore();
    }

    final cy = p.cy, side = p.side;
    canvas.save();
    canvas.translate(196.5, cy + 30);
    canvas.drawCircle(Offset.zero, 90, _paint..shader = _halo);
    canvas.restore();

    canvas.save();
    canvas.translate(0, cy);
    final tile = RSuperellipse.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(196.5, 0),
        width: side,
        height: side,
      ),
      const Radius.circular(32),
    );
    canvas.drawRSuperellipse(tile, _paint..shader = _glass);
    canvas.drawRSuperellipse(tile, _tileStroke..shader = _rim);
    canvas.restore();
    _paint.shader = null;

    final count = (_M.ribbonSteps * p.trace).toInt();
    _ribbon.reset();
    _ribbon.moveTo(_M.ribbonX(0, p.lift), _M.ribbonY(0, cy, p.lift));
    for (var i = 1; i <= count; i++) {
      _ribbon.lineTo(_M.ribbonX(i, p.lift), _M.ribbonY(i, cy, p.lift));
    }
    if (count > 0) canvas.drawPath(_ribbon, _ribbonPaint);

    final tipX = _M.ribbonX(count, p.lift),
        tipY = _M.ribbonY(count, cy, p.lift);
    final tip = math.sin(math.pi * p.trace);
    if (tip > 0) {
      canvas.save();
      canvas.translate(tipX, tipY);
      canvas.drawCircle(
        Offset.zero,
        7,
        // The paint's alpha scales the gradient.
        _paint
          ..color = rgb(0xFFFFFF, tip)
          ..shader = _tip,
      );
      _paint.shader = null;
      canvas.drawCircle(Offset.zero, 2.5, _paint..color = rgb(0xFFFFFF, tip));
      canvas.restore();
    }

    _label(
      canvas,
      'velune',
      cy + side / 2 + 35,
      24,
      0xFFFFFF,
      p.brand,
      weight: FontWeight.w600,
    );
    final reveal = p.reveal;
    if (reveal > 0) {
      final rise = 16 * (1 - reveal);
      _label(
        canvas,
        'A calmer kind',
        568 + rise,
        30,
        0xFFFFFF,
        reveal,
        weight: FontWeight.bold,
      );
      _label(
        canvas,
        'of everyday.',
        605 + rise,
        30,
        0xFFFFFF,
        reveal,
        weight: FontWeight.bold,
      );
      _label(
        canvas,
        'A moment for you, every day.',
        649,
        14,
        0xFFFFFF,
        .85 * reveal,
      );
      canvas.drawRSuperellipse(_pill, _paint..color = rgb(0xFFFFFF, reveal));
      _label(
        canvas,
        'Take a breath',
        727,
        15,
        0x454FDC,
        reveal,
        weight: FontWeight.w600,
      );
      _label(
        canvas,
        'Make room for a little calm',
        783,
        11,
        0xFFFFFF,
        .8 * reveal,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MistGlassPainter oldDelegate) => true;
}
