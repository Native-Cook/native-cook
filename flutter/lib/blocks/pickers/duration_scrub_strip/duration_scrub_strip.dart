import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = DurationScrubStripMetrics;
typedef _Sim = DurationScrubStripSim;

/// A compact duration scrubber. A dark strip holds the start time and the end time in two chips and
/// a row of ticks between them; a red marker stands in the ticks at the chosen duration, with the
/// duration in a pill riding above it. Dragging along the strip (or tapping it) moves the marker:
/// the ticks it passes light up behind it like a comet's tail, the pill's digits roll, and the end
/// time follows.
///
/// [autoPlay] scrubs to three durations and back in an 8 s loop. A touch takes over; 2 s after the
/// finger lifts the marker glides back to 0m and the loop restarts. Reduce Motion: no loop, every
/// change is a jump.
class DurationScrubStrip extends StatefulWidget {
  const DurationScrubStrip({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the duration in minutes whenever it changes.
  final ValueChanged<int>? onChange;

  static const double loop = DurationScrubStripMetrics.loop;

  @override
  State<DurationScrubStrip> createState() => DurationScrubStripState();
}

class DurationScrubStripState extends State<DurationScrubStrip>
    with SingleTickerProviderStateMixin, EngineClock {
  final sim = _Sim();
  final _preview = _Sim();
  final _repaint = ValueNotifier(0);
  late final _painter = _StripPainter(this, _repaint);

  double _t = 0, _lastTouch = -100;
  double? _backAt;
  bool _owned = false, holding = false;
  int _notch = 0, _reported = _K.minutes, _said = _K.minutes;
  int? _pointer;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// What the painter draws.
  _Sim get shown => widget.previewTime != null
      ? _Sim.film(widget.previewTime! % _K.loop, _preview)
      : sim;
  bool get owned => _owned;
  int get minutes => shown.minutes;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || holding || sim.busy || _backAt != null);

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      sim.reset(_K.minutes);
      _owned = false;
    }
    _t = 0;
    _repaint.value++;
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    if (_auto && !_owned) {
      final before = _t;
      _t += dt;
      for (var i = 0; i < _K.script.length; i++) {
        final at = _K.script[i].$1;
        if (before < at && at <= _t) sim.fire(i);
      }
      if (_t >= _K.loop) _t -= _K.loop;
    } else if (_auto &&
        _owned &&
        !holding &&
        now - _lastTouch >= _K.resumeAfter) {
      final back = _backAt;
      if (back == null) {
        // A touch took over: wait, go back to the first duration and start over.
        _backAt = now;
        sim.glide(_K.minutes.toDouble(), _K.backTime);
      } else if (now - back >= _K.backTime) {
        _backAt = null;
        _owned = false;
        _t = 0;
      }
    }
    sim.advance(dt, still: reducedMotion);
    if (sim.minutes != _reported) {
      _reported = sim.minutes;
      widget.onChange?.call(_reported);
    }
    // The spoken value follows the duration once it rests.
    if (!holding && !sim.busy && _reported != _said && mounted)
      setState(() => _said = _reported);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(DurationScrubStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _touch() {
    _owned = true;
    _backAt = null;
    _lastTouch = now;
  }

  void _scrubTo(double x) {
    final share = ((x - _K.trackX) / _K.trackW).clamp(0.0, 1.0);
    final target = (share * _K.range).roundToDouble();
    final passed = target ~/ _K.tickEvery;
    if (!holding) {
      holding = true;
      _touch();
      _notch = sim.target ~/ _K.tickEvery;
    }
    if (passed != _notch) {
      _notch = passed;
      HapticFeedback.selectionClick();
    }
    _lastTouch = now;
    sim.scrub(target);
    wake();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _scrubTo(e.localPosition.dx);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer) _scrubTo(e.localPosition.dx);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    holding = false;
    _touch();
    wake();
  }

  void _step(int by) {
    if (widget.previewTime != null) return;
    _touch();
    sim.scrub((sim.target + by * _K.tickEvery).clamp(0, _K.range).toDouble());
    setState(() => _said = sim.target.round());
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Duration',
    value: durationScrubStripLabel(_said),
    increasedValue: _said < _K.range
        ? durationScrubStripLabel(math.min(_K.range, _said + _K.tickEvery))
        : null,
    decreasedValue: _said > 0
        ? durationScrubStripLabel(math.max(0, _said - _K.tickEvery))
        : null,
    onIncrease: _said < _K.range ? () => _step(1) : null,
    onDecrease: _said > 0 ? () => _step(-1) : null,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _painter,
          size: const Size(_K.width, _K.top + _K.height),
        ),
      ),
    ),
  );
}

class _StripPainter extends CustomPainter {
  _StripPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final DurationScrubStripState state;
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final _layer = Paint();

  static final _clock = TextStyle(
    fontFamily: '.AppleSystemUIFontMonospaced',
    fontFamilyFallback: const ['Menlo'],
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: rgb(0xFFFFFF),
  );
  static final _digit = typeStyle(
    11,
    rgb(0xFFFFFF),
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _red = rgb(0xff3b1f);

  static RRect _capsule(double x, double y, double w, double h) =>
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(math.min(w, h) / 2),
      );

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.shown;
    const top = _K.top, middle = top + _K.height / 2;

    final strip = RRect.fromRectAndRadius(
      const Rect.fromLTWH(.5, top + .5, _K.width - 1, _K.height - 1),
      const Radius.circular(_K.radius),
    );
    canvas.drawRRect(strip, _fill..color = rgb(0x1b1b1b));
    canvas.drawRRect(strip, _line..color = rgb(0x3a3a3a));

    const chipH = _K.height - _K.pad * 2;
    for (var k = 0; k < 2; k++) {
      final x = k == 0 ? _K.pad : _K.width - _K.pad - _K.chipW;
      final minutes = k == 0 ? _K.start : _K.start + f.minutes;
      final chip = RRect.fromRectAndRadius(
        Rect.fromLTWH(x + .5, top + _K.pad + .5, _K.chipW - 1, chipH - 1),
        const Radius.circular(_K.chipRadius),
      );
      canvas.drawRRect(chip, _fill..color = rgb(0x2a2a2a));
      canvas.drawRRect(chip, _line..color = rgb(0x3f3f3f));
      final p = textPainter(durationScrubStripClock(minutes), _clock);
      p.paint(
        canvas,
        Offset(x + _K.chipW / 2 - p.width / 2, middle - p.height / 2),
      );
    }

    final count = f.count, last = math.max(count - 1, 1);
    final at = f.value / f.range * last;
    for (var i = 0; i < count; i++) {
      final x = _K.trackX + i / last * _K.trackW;
      // Not reached: dim, and dimmer towards the end. Passed: bright just behind the marker, greyer further back.
      final dim = .16 + (.06 - .16) * (i / last);
      final bright = .92 + (.34 - .92) * clamp01((at - i) / _K.tail);
      final glow = dim + (bright - dim) * f.lit[i];
      final opacity = glow + (1 - glow) * f.flash[i] * f.lit[i];
      canvas.drawRRect(
        _capsule(x - _K.tickW / 2, middle - _K.tickH / 2, _K.tickW, _K.tickH),
        _fill..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0)),
      );
    }

    final x = _K.trackX + f.value / f.range * _K.trackW;
    canvas.drawRRect(
      _capsule(
        x - _K.markerW / 2,
        middle - _K.markerH / 2,
        _K.markerW,
        _K.markerH,
      ),
      _fill..color = _red,
    );

    // The pill leans back while it is behind the marker, about the middle of its lower edge.
    canvas.save();
    canvas.translate(f.badge, top + _K.badgeH / 2);
    canvas.rotate(((f.badge - x) * .6).clamp(-8.0, 8.0) * math.pi / 180);
    canvas.translate(0, -_K.badgeH / 2);
    canvas.drawRRect(
      _capsule(-f.badgeWidth / 2, -_K.badgeH / 2, f.badgeWidth, _K.badgeH),
      _fill..color = _red,
    );

    // The characters are laid out by what the pill reads now; one that changed rolls in over the one it replaces.
    var width = 0.0;
    for (var i = 0; i < _Sim.slots; i++) {
      final c = f.now[i];
      if (c != null) width += durationScrubStripAdvance(c);
    }
    var left = -width / 2;
    for (var i = 0; i < _Sim.slots; i++) {
      final now = f.now[i], before = f.before[i];
      final room = durationScrubStripAdvance(now ?? before ?? ' ');
      final center = left + room / 2;
      final eased = 1 - math.pow(1 - f.roll[i], 3).toDouble();
      if (before != null && eased < 1)
        _char(canvas, before, center, -f.way * 9 * eased, 1 - eased);
      if (now != null) {
        _char(canvas, now, center, f.way * 9 * (1 - eased), eased);
        left += room;
      }
    }
    canvas.restore();
  }

  void _char(Canvas canvas, String c, double x, double y, double opacity) {
    if (opacity <= .001) return;
    final p = textPainter(c, _digit);
    final at = Offset(x - p.width / 2, y - p.height / 2);
    if (opacity < .999) {
      canvas.saveLayer(
        at & p.size,
        _layer..color = Color.fromRGBO(255, 255, 255, opacity),
      );
      p.paint(canvas, at);
      canvas.restore();
    } else {
      p.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_StripPainter old) => false;
}
