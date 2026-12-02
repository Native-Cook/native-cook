import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

typedef PaintLoopFrame =
    void Function(Canvas canvas, double time, Offset touch, bool touching);

const _reference = Size(393, 852);

double smootherStep(double progress) {
  final t = progress.clamp(0, 1).toDouble();
  return t * t * t * (10 + t * (-15 + 6 * t));
}

double loopSegment(double time, double start, double end) =>
    smootherStep((time - start) / (end - start));

/// The reference canvas is letterboxed rather than stretched. Gestures use
/// the same design-space coordinates as the drawing.
class LoopCanvas extends StatefulWidget {
  const LoopCanvas({
    super.key,
    required this.label,
    required this.hint,
    required this.background,
    required this.loop,
    required this.tapTime,
    required this.draw,
    this.scrubAxis = Axis.vertical,
    this.reducedTime = 0,
    this.autoPlay = false,
    this.previewTime,
  });

  final String label;
  final String hint;
  final Color background;
  final double loop;
  final double tapTime;
  final PaintLoopFrame draw;
  final Axis scrubAxis;
  final double reducedTime;
  final bool autoPlay;
  final double? previewTime;

  @override
  State<LoopCanvas> createState() => _LoopCanvasState();
}

class _LoopCanvasState extends State<LoopCanvas>
    with SingleTickerProviderStateMixin {
  static const _center = Offset(196.5, 426);
  static const _settleDelay = 2.0;
  static const _settleDuration = .4;
  final _clock = Stopwatch();
  final _frame = ValueNotifier<_LoopFrame>(const _LoopFrame(0, _center, false));
  late final Ticker _ticker;
  late final AppLifecycleListener _lifecycle;
  bool _active = true;
  bool _reduced = false;
  bool _dragging = false;
  double _epoch = 0;
  double? _released;
  double _position = 0;
  double _dragStart = 0;
  double _dragTravel = 0;
  double _velocity = 0;
  Offset _touch = _center;

  double get _now =>
      _clock.elapsedMicroseconds / Duration.microsecondsPerSecond;
  bool get _interactive => !_reduced && widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    _clock.start();
    _ticker = createTicker((_) => _update());
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final active = state == AppLifecycleState.resumed;
        if (_active == active) return;
        _active = active;
        if (active) _resetGesture();
        _update();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != _reduced) _resetGesture();
    _reduced = reduced;
    _update();
  }

  @override
  void didUpdateWidget(covariant LoopCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime ||
        oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.loop != widget.loop) {
      _resetGesture();
    }
    _update();
  }

  void _resetGesture() {
    _epoch = _now;
    _released = null;
    _dragging = false;
    _velocity = 0;
    _touch = _center;
  }

  double _clampTime(double time) =>
      time.clamp(0, widget.loop - .001).toDouble();

  void _update() {
    final time = _now;
    final preview = widget.previewTime;
    double seconds;
    double strength = 0;
    if (preview != null) {
      seconds = math.max(0.0, preview) % widget.loop;
    } else if (_reduced) {
      seconds = widget.reducedTime;
    } else if (_dragging) {
      seconds = _position;
      strength = 1;
    } else if (_released case final release?) {
      final age = time - release;
      if (age < _settleDelay) {
        seconds = _clampTime(_position + _velocity * age * math.exp(-8 * age));
        strength = 1;
      } else if (age < _settleDelay + _settleDuration) {
        strength = 1 - smootherStep((age - _settleDelay) / _settleDuration);
        seconds = _position * strength;
      } else {
        _epoch = release + _settleDelay + _settleDuration;
        _released = null;
        seconds = widget.autoPlay ? (time - _epoch) % widget.loop : 0;
      }
    } else {
      seconds = widget.autoPlay ? (time - _epoch) % widget.loop : 0;
    }
    _frame.value = _LoopFrame(
      seconds,
      Offset.lerp(_center, _touch, strength)!,
      strength > 0,
    );
    final shouldTick =
        _active && _interactive && (widget.autoPlay || _released != null);
    if (shouldTick && !_ticker.isActive) _ticker.start();
    if (!shouldTick && _ticker.isActive) _ticker.stop();
  }

  void _preview(double time, [Offset? point]) {
    _position = _clampTime(time);
    _touch = point ?? _center;
    _velocity = 0;
    _released = _now;
    _update();
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: widget.background,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final scale = math.min(
          size.width / _reference.width,
          size.height / _reference.height,
        );
        final origin = Offset(
          (size.width - _reference.width * scale) / 2,
          (size.height - _reference.height * scale) / 2,
        );
        Offset designPosition(Offset p) => (p - origin) / scale;
        double scrub(Offset movement) =>
            (widget.scrubAxis == Axis.horizontal ? movement.dx : -movement.dy) /
            scale /
            90;
        return Semantics(
          label: widget.label,
          hint: widget.hint,
          onTap: _interactive ? () => _preview(widget.tapTime) : null,
          onIncrease: _interactive
              ? () => _preview(_frame.value.time + 1)
              : null,
          onDecrease: _interactive
              ? () => _preview(_frame.value.time - 1)
              : null,
          child: GestureDetector(
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: _interactive
                ? (details) => _preview(
                    widget.tapTime,
                    designPosition(details.localPosition),
                  )
                : null,
            onPanStart: _interactive
                ? (details) {
                    _dragStart = _frame.value.time;
                    _position = _dragStart;
                    _dragTravel = 0;
                    _touch = designPosition(details.localPosition);
                    _released = null;
                    _dragging = true;
                    _update();
                  }
                : null,
            onPanUpdate: _interactive
                ? (details) {
                    _dragTravel += scrub(details.delta);
                    _position = _clampTime(_dragStart + _dragTravel);
                    _touch = designPosition(details.localPosition);
                    _update();
                  }
                : null,
            onPanEnd: _interactive
                ? (details) {
                    _dragging = false;
                    _velocity = scrub(
                      details.velocity.pixelsPerSecond,
                    ).clamp(-5, 5).toDouble();
                    _released = _now;
                    _update();
                    HapticFeedback.lightImpact();
                  }
                : null,
            onPanCancel: _interactive
                ? () {
                    _dragging = false;
                    _velocity = 0;
                    _released = _now;
                    _update();
                  }
                : null,
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _LoopPainter(_frame, widget.draw, scale, origin),
              ),
            ),
          ),
        );
      },
    ),
  );

  @override
  void dispose() {
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }
}

class _LoopFrame {
  const _LoopFrame(this.time, this.touch, this.touching);
  final double time;
  final Offset touch;
  final bool touching;
}

class _LoopPainter extends CustomPainter {
  _LoopPainter(this.frame, this.draw, this.scale, this.origin)
    : super(repaint: frame);
  final ValueNotifier<_LoopFrame> frame;
  final PaintLoopFrame draw;
  final double scale;
  final Offset origin;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(scale);
    canvas.clipRect(Offset.zero & _reference);
    final value = frame.value;
    draw(canvas, value.time, value.touch, value.touching);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LoopPainter oldDelegate) =>
      oldDelegate.draw != draw ||
      oldDelegate.scale != scale ||
      oldDelegate.origin != origin;
}
