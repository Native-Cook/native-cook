import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = DateLensStripMetrics;
typedef _Track = DateLensStripTrack;

/// A date picker in a white capsule: a label on the left, and a strip of days that slides under a
/// fixed lens, a tall blue capsule that stands proud of the bar and shows the day beneath it in
/// white. Dragging moves the strip, and it settles on the nearest day; tapping a day brings it under
/// the lens. The lens is soft: it stretches and leans with the strip's speed and wobbles as it stops.
///
/// [autoPlay] slides the strip through four moves in a 7 s loop. A touch takes the strip over; 2 s
/// after the last touch it slides back to Friday 06 and the loop restarts. Reduce Motion: no loop,
/// the strip jumps and the lens stays still.
class DateLensStrip extends StatefulWidget {
  const DateLensStrip({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
    this.label = 'PICK A DATE:',
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the day the strip is settling on.
  final ValueChanged<int>? onSelect;
  final String label;

  static const double loop = DateLensStripMetrics.loop;

  @override
  State<DateLensStrip> createState() => DateLensStripState();
}

/// What the painter draws: the strip, the label's roll and the lens's stretch.
class DateLensStripView {
  final strip = _Track(_K.initial.toDouble());
  final roll = _Track(0);
  String month = '';
  double rollBack = 1e9, stretch = 0, stretchSpeed = 0, seen = _K.initial * 1.0;
  double seenAt = -1e9;
  int nearest = _K.initial;

  void rest() {
    strip.rest(_K.initial.toDouble());
    roll.rest(0);
    rollBack = 1e9;
    stretch = stretchSpeed = 0;
    seen = _K.initial.toDouble();
    seenAt = -1e9;
    nearest = _K.initial;
  }
}

class DateLensStripState extends State<DateLensStrip>
    with SingleTickerProviderStateMixin, EngineClock {
  final _days = DateLensStripDay.samples;
  final _film = DateLensStripView();
  final _live = DateLensStripView();
  final _repaint = ValueNotifier(0);
  late final _painter = _LensPainter(this, _repaint);

  double _t = 0;
  bool _owned = false, _resumed = false, _byHand = false;
  double _lastTouch = -100;

  int? _pointer;
  Offset _start = Offset.zero;
  double? _dragFrom, _dragZero;
  VelocityTracker? _tracker;
  int _shown = _K.initial;

  bool get _filming => widget.previewTime != null || !_owned && _auto;

  /// The state on screen, for the painter and tests.
  DateLensStripView get shown => _filming ? _film : _live;
  double get clock => _filming ? (widget.previewTime ?? _t) % _K.loop : now;
  bool get owned => _owned;
  int get nearest => shown.nearest;

  bool get _auto => widget.autoPlay && !reducedMotion;

  int _bounded(int i) => i.clamp(0, _days.length - 1);

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto && !_owned ||
          _pointer != null ||
          _live.strip.moving(now) ||
          _live.roll.moving(now) ||
          _live.stretch != 0 ||
          _live.rollBack < 1e8 ||
          _owned && _auto);

  @override
  void onReducedMotion(bool reduced) {
    if (reduced && !_owned) {
      _live.rest();
      _owned = true;
    }
    if (!reduced && !_owned) _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_auto && !_owned) {
      _t = (_t + dt) % _K.loop;
      if (_K.loop - _t < 1e-9) _t = 0;
    } else if (_auto &&
        _owned &&
        _pointer == null &&
        now - _lastTouch >= _K.resumeAfter) {
      if (!_resumed) {
        // Quiet for 2 s: bring the first day back, and start over from rest.
        _resumed = true;
        _byHand = false;
        _settle(_K.initial.toDouble(), report: false);
      } else if (!_live.strip.moving(now) &&
          _live.stretch.abs() < 1e-3 &&
          _live.nearest == _K.initial) {
        _owned = false;
        _resumed = false;
        _t = 0;
      }
    }
    _present();
  }

  /// Swift's `notice` on the live view: the lens chases the strip's speed, a new nearest day ticks
  /// and rolls the label when the month changes.
  void _notice() {
    final v = _live, strip = v.strip.value(now);
    final passed = now - v.seenAt;
    if (reducedMotion) {
      v.stretch = v.stretchSpeed = 0;
    } else {
      final next = dateLensStripStretch(
        v.stretch,
        v.stretchSpeed,
        strip - v.seen,
        passed,
      );
      v.stretch = next.$1;
      v.stretchSpeed = next.$2;
    }
    v.seen = strip;
    v.seenAt = now;
    if (v.roll.value(now) > 0 && now >= v.rollBack) {
      v.rollBack = 1e9;
      v.roll.retarget(0, reducedMotion ? _Track.jump : _Track.roll, now);
    }
    final next = _bounded(strip.round());
    if (next == v.nearest) return;
    if (_days[next].month != _days[_bounded(v.nearest)].month) {
      v.month = _days[next].month;
      v.roll.retarget(1, reducedMotion ? _Track.jump : _Track.roll, now);
      v.rollBack = now + _K.monthTime;
    }
    v.nearest = next;
    if (_byHand) HapticFeedback.selectionClick();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null || _auto && !_owned) {
      final t = (preview ?? _t) % _K.loop;
      DateLensStripFilm.strip(t, _film.strip);
      final lens = DateLensStripFilm.stretch(t);
      _film.stretch = lens.$1;
      _film.stretchSpeed = lens.$2;
      _film.nearest = _bounded(_film.strip.value(t).round());
    } else {
      _notice();
    }
    final n = shown.nearest;
    if (n != _shown) {
      _shown = n;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(DateLensStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// A touch: the film hands its state over at this moment, and the wait before it resumes starts again.
  void _touch() {
    if (!_owned) {
      if (_auto) {
        _live.strip.copy(_film.strip, now - _t);
        _live.stretch = _film.stretch;
        _live.stretchSpeed = _film.stretchSpeed;
        _live.seen = _live.strip.value(now);
        _live.seenAt = now;
        _live.nearest = _film.nearest;
      }
      _owned = true;
    }
    _resumed = false;
    _byHand = true;
    _lastTouch = now;
  }

  void _settle(double target, {double velocity = 0, bool report = true}) {
    final day = _bounded(target.round()).toDouble();
    _live.strip.retarget(
      day,
      reducedMotion ? _Track.jump : _Track.strip,
      now,
      velocity: velocity,
    );
    if (report) widget.onSelect?.call(day.toInt());
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _touch();
    _start = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    final held = _live.strip.value(now);
    _live.strip.retarget(held, _Track.jump, now);
    _dragFrom = held;
    _dragZero = null;
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final travel = e.localPosition.dx - _start.dx;
    if (_dragZero == null && travel.abs() > _K.slop) _dragZero = travel;
    final from = _dragFrom, zero = _dragZero;
    if (from == null || zero == null) return;
    // Past either end the strip follows at a third of the finger's speed.
    final free = from - (travel - zero) / _K.pitch;
    final last = (_days.length - 1).toDouble();
    final held = free < 0
        ? free * _K.rubber
        : free > last
        ? last + (free - last) * _K.rubber
        : free;
    _live.strip.retarget(held, _Track.jump, now);
    _touch();
    _present();
    wake();
  }

  void _up(PointerEvent e, Size size) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final strip = _live.strip.value(now);
    if (_dragZero == null) {
      final x = _start.dx - _K.margin;
      final onDays =
          x > _K.fadeFrom &&
          x < size.width - _K.margin * 2 &&
          (_start.dy - size.height / 2).abs() < _K.lensH / 2;
      _settle(
        onDays
            ? (strip + (x - _K.lensX) / _K.pitch).roundToDouble()
            : strip.roundToDouble(),
      );
    } else {
      final vx = e is PointerUpEvent
          ? (_tracker?.getVelocity().pixelsPerSecond.dx ?? 0)
          : 0.0;
      final speed = (-vx / _K.pitch).clamp(-_K.maxSpeed, _K.maxSpeed);
      _settle((strip + speed * _K.glide).roundToDouble(), velocity: speed);
    }
    _dragFrom = _dragZero = null;
    _tracker = null;
    _touch();
    _present();
    wake();
  }

  void _step(int by) {
    if (widget.previewTime != null) return;
    _touch();
    _settle((_live.nearest + by).toDouble());
    _present();
    wake();
  }

  String _say(int i) {
    final d = _days[_bounded(i)];
    return '${d.weekday} ${d.number}';
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _K.height,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final n = _shown;
        return Semantics(
          label: widget.label,
          hint: 'Swipe left or right to pick a day.',
          value: _say(n),
          increasedValue: n < _days.length - 1 ? _say(n + 1) : null,
          decreasedValue: n > 0 ? _say(n - 1) : null,
          onIncrease: n < _days.length - 1 ? () => _step(1) : null,
          onDecrease: n > 0 ? () => _step(-1) : null,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: (e) => _up(e, size),
            onPointerCancel: (e) => _up(e, size),
            child: RepaintBoundary(
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          ),
        );
      },
    ),
  );
}

class _LensPainter extends CustomPainter {
  _LensPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final DateLensStripState state;
  final _fill = Paint();
  final _shadow = Paint()
    ..color = rgb(0, .1)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  final _layer = Paint();

  static final _label = typeStyle(13, rgb(0x1414C8), weight: FontWeight.w700);
  static final _weekday = typeStyle(
    9.5,
    rgb(0x8C8C8C),
    weight: FontWeight.w500,
    kerning: .3,
  );
  static final _weekdayLit = typeStyle(
    9.5,
    rgb(0xFFFFFF),
    weight: FontWeight.w500,
    kerning: .3,
  );
  static final _number = typeStyle(
    21,
    rgb(0x000000),
    weight: FontWeight.w700,
    tabular: true,
  );
  static final _numberLit = typeStyle(
    21,
    rgb(0xFFFFFF),
    weight: FontWeight.w700,
    tabular: true,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final s = state.shown, now = state.clock;
    final strip = s.strip.value(now), roll = s.roll.value(now);
    final stretch = state.reducedMotion ? 0.0 : s.stretch;
    final bar = Rect.fromLTWH(
      _K.margin,
      (size.height - _K.barH) / 2,
      size.width - _K.margin * 2,
      _K.barH,
    );
    final middle = bar.center.dy;
    final capsule = RRect.fromRectAndRadius(
      bar,
      const Radius.circular(_K.barH / 2),
    );

    canvas.drawRRect(capsule.shift(const Offset(0, 8)), _shadow);
    canvas.drawRRect(capsule, _fill..color = rgb(0xFFFFFF));

    canvas.save();
    canvas.clipRRect(capsule);
    // The label rolls up and a month's name rolls in from below, then back.
    final up = clamp01(roll);
    _text(
      canvas,
      textPainter(state.widget.label, _label),
      bar.left + _K.labelX,
      middle - _K.rollY * roll,
      1 - up,
      0,
    );
    if (roll > 0) {
      _text(
        canvas,
        textPainter('${s.month}:', _label),
        bar.left + _K.labelX,
        middle + _K.rollY * (1 - roll),
        up,
        0,
      );
    }
    _days(canvas, bar, strip, false);
    canvas.restore();

    // The lens stretches sideways with the strip's speed, thins, and leans the way the days travel.
    final pull = stretch.abs() < 1.15 ? stretch.abs() : 1.15;
    final width = _K.lensW + _K.stretchW * pull;
    final height = _K.lensH - _K.squashH * pull;
    final lens = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        bar.left + _K.lensX - _K.lean * stretch - width / 2,
        middle - height / 2,
        width,
        height,
      ),
      Radius.circular(width / 2),
    );
    canvas.drawRRect(lens, _fill..color = rgb(0x0000F5));
    // The same days again in white, cut at the lens's edge: a number half-way in is half white.
    canvas.save();
    canvas.clipRRect(lens);
    _days(canvas, bar, strip, true);
    canvas.restore();
  }

  /// Text centred vertically at [y], its left edge ([anchor] 0) or centre (.5) at [x].
  void _text(
    Canvas canvas,
    TextPainter p,
    double x,
    double y,
    double opacity,
    double anchor,
  ) {
    if (opacity <= .001) return;
    final at = Offset(x - anchor * p.width, y - p.height / 2);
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

  void _days(Canvas canvas, Rect bar, double strip, bool lit) {
    final days = DateLensStripDay.samples;
    for (var i = 0; i < days.length; i++) {
      final away = i - strip;
      if (away.abs() >= _K.reach) continue;
      final x = bar.left + _K.lensX + away * _K.pitch;
      // Days fade as they slide under the label and into the bar's right end.
      final fade = lit
          ? 1.0
          : clamp01((x - bar.left - _K.fadeFrom) / _K.fadeOver) <
                clamp01((bar.right - _K.endFade - x) / _K.endOver)
          ? clamp01((x - bar.left - _K.fadeFrom) / _K.fadeOver)
          : clamp01((bar.right - _K.endFade - x) / _K.endOver);
      if (fade <= 0) continue;
      final day = days[i];
      final grow = 1 + _K.grow * clamp01(1 - away.abs());
      final layered = fade < .999;
      canvas.save();
      canvas.translate(x, bar.center.dy);
      if (layered) {
        canvas.saveLayer(
          const Rect.fromLTRB(-40, -40, 40, 40),
          _layer..color = Color.fromRGBO(255, 255, 255, fade),
        );
      }
      canvas.scale(grow);
      final w = textPainter(day.weekday, lit ? _weekdayLit : _weekday);
      w.paint(canvas, Offset(-w.width / 2, -_K.weekdayY - w.height / 2));
      final n = textPainter(day.number, lit ? _numberLit : _number);
      n.paint(canvas, Offset(-n.width / 2, _K.numberY - n.height / 2));
      if (layered) canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LensPainter old) => false;
}
