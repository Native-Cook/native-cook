import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = ArcActivityPickerMetrics;
typedef _Track = ArcActivityPickerTrack;

/// A wheel of activities seen from its left flank. The rows ride an arc whose centre is far off the right
/// edge: each is a label and an icon chip, tilted along its spoke and fading towards the ends. Dragging turns
/// the wheel, and the row that reaches the knob on the rim becomes the selection: its chip widens into a
/// tinted pill and its label gets a plate of its own. Ten rows wrap around.
///
/// [autoPlay] turns the wheel through four rows in an 8 s loop. A touch catches the wheel, a drag turns it and
/// lets go with momentum, a tap on a row brings it to the knob; 2 s after the last touch it returns to Cycling
/// and the loop restarts. Reduce Motion: no loop, the wheel and the seat jump.
class ArcActivityPicker extends StatefulWidget {
  const ArcActivityPicker({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the row the wheel is settling on.
  final ValueChanged<int>? onSelect;

  static const double loop = ArcActivityPickerMetrics.loop;

  @override
  State<ArcActivityPicker> createState() => _ArcActivityPickerState();
}

class _ArcActivityPickerState extends State<ArcActivityPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final _film = ArcActivityPickerState();
  final _live = ArcActivityPickerState();
  final _repaint = ValueNotifier(0);
  late final _painter = _ArcPainter(this, _repaint);

  /// Loop time while the film plays.
  double _t = 0;

  /// The finger owns the wheel (from the first touch until the wheel is back at rest).
  bool _owned = false, _resumed = false, _byHand = false;
  double _lastTouch = -100;

  int? _pointer;
  Offset _start = Offset.zero;
  double? _dragFrom, _dragZero;
  VelocityTracker? _tracker;
  int _shown = _K.initial;

  /// The state on screen, for the painter and tests.
  ArcActivityPickerState get shown =>
      widget.previewTime != null || !_owned && _auto ? _film : _live;
  double get clock => widget.previewTime != null || !_owned && _auto
      ? (widget.previewTime ?? _t) % _K.loop
      : now;
  bool get owned => _owned;

  bool get _auto => widget.autoPlay && !reducedMotion;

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
          _live.moving(now) ||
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
    } else {
      if (_auto &&
          _owned &&
          _pointer == null &&
          now - _lastTouch >= _K.resumeAfter) {
        if (!_resumed) {
          // Quiet for 2 s: bring the first row back, and start over from rest.
          _resumed = true;
          _byHand = false;
          _live.select(_K.initial, now);
        } else if (!_live.moving(now) && _live.nearest == _K.initial) {
          _owned = false;
          _resumed = false;
          _t = 0;
        }
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      ArcActivityPickerFilm.at(preview % _K.loop, _film);
    } else if (_auto && !_owned) {
      ArcActivityPickerFilm.at(_t, _film);
    } else if (_live.notice(now, reduced: reducedMotion) && _byHand) {
      HapticFeedback.selectionClick();
    }
    final n = arcActivityPickerWrapped(shown.nearest);
    if (n != _shown) {
      _shown = n;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(ArcActivityPicker oldWidget) {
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
      if (_auto) _live.copy(_film, now - _t);
      _owned = true;
    }
    _resumed = false;
    _byHand = true;
    _lastTouch = now;
  }

  void _settle(double target, {double velocity = 0}) {
    _live.settle(target, now, velocity: velocity, reduced: reducedMotion);
    widget.onSelect?.call(arcActivityPickerWrapped(target.toInt()));
  }

  Offset _center(Size size) => Offset(size.width / 2, size.height / 2);

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _touch();
    _start = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    final held = _live.wheel.value(now);
    _live.wheel.retarget(held, _Track.jump, now);
    _dragFrom = held;
    _dragZero = null;
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final travel = e.localPosition.dy - _start.dy;
    if (_dragZero == null && travel.abs() > _K.slop) _dragZero = travel;
    final from = _dragFrom, zero = _dragZero;
    if (from == null || zero == null) return;
    _live.wheel.retarget(from - (travel - zero) / _K.pitch, _Track.jump, now);
    _present();
    wake();
  }

  void _up(PointerEvent e, Size size) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final wheel = _live.wheel.value(now), c = _center(size);
    if (_dragZero == null) {
      // A tap: find the row at that height, and take it if the touch was on its label or chip.
      final lift = (_start.dy - c.dy) / _K.radiusY;
      final away = lift.abs() < 1
          ? arcActivityPickerRound(math.asin(lift) / _K.step)
          : _K.reach;
      final chip =
          c.dx + _K.chipX + _K.radiusX * (1 - math.cos(away * _K.step));
      final reach = _start.dx - chip;
      final hit =
          away.abs() < _K.reach - .5 &&
          reach > -_K.labelW - _K.chipW &&
          reach < _K.chipW;
      _settle(arcActivityPickerRound(wheel + (hit ? away : 0)));
    } else {
      final vy = e is PointerUpEvent
          ? (_tracker?.getVelocity().pixelsPerSecond.dy ?? 0)
          : 0.0;
      final speed = (-vy / _K.pitch).clamp(-_K.maxSpeed, _K.maxSpeed);
      _settle(
        arcActivityPickerRound(wheel + speed * _K.glide),
        velocity: speed,
      );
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

  @override
  Widget build(BuildContext context) {
    final items = ArcActivityPickerItem.samples;
    String name(int i) => items[arcActivityPickerWrapped(i)].name;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Semantics(
          label: 'Activity',
          hint: 'Swipe up or down to turn the wheel.',
          value: name(_shown),
          increasedValue: name(_shown + 1),
          decreasedValue: name(_shown - 1),
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: (e) => _up(e, size),
            onPointerCancel: (e) => _up(e, size),
            child: ClipRect(
              child: RepaintBoundary(
                child: CustomPaint(painter: _painter, size: Size.infinite),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final _ArcActivityPickerState state;
  static final _icons = [
    for (final item in ArcActivityPickerItem.samples)
      (_path(item.lines, item.rings), _path(item.soft, item.softRings)),
  ];
  final _order = List<int>.generate(_K.count, (i) => i);
  final _seat = List<double>.filled(_K.count, 0);
  final _fill = Paint();
  final _knobShadow = Paint()
    ..color = rgb(0, .2)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final _chipShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
  final _layer = Paint();
  static final _styles = <int, TextStyle>{};
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final s = state.shown, now = state.clock;
    final c = Offset(size.width / 2, size.height / 2);
    final wheel = s.wheel.value(now), knock = s.knock.value(now);

    // The rim: a hairline with a bead where each row's spoke meets it.
    final hub = Offset(c.dx + _K.rimX + _K.rimR, c.dy);
    canvas.drawCircle(
      hub,
      _K.rimR,
      _line
        ..strokeWidth = 1.2
        ..shader = null
        ..color = rgb(0xD9D9D9),
    );
    for (var i = 0; i < _K.count; i++) {
      final away = arcActivityPickerDistance(i, wheel);
      if (away.abs() >= _K.reach) continue;
      final y = _K.radiusY * math.sin(away * _K.step);
      final x = hub.dx - math.sqrt(_K.rimR * _K.rimR - y * y);
      canvas.drawCircle(
        Offset(x, c.dy + y),
        2,
        _fill..color = rgb(0xBDBDBD, arcActivityPickerFade(away.abs())),
      );
    }
    if (knock > 0) {
      canvas.save();
      canvas.clipRect(
        Rect.fromLTWH(0, c.dy - _K.glint, size.width, _K.glint * 2),
      );
      canvas.drawCircle(
        hub,
        _K.rimR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = ui.Gradient.linear(
            Offset(0, c.dy - _K.glint),
            Offset(0, c.dy + _K.glint),
            [rgb(0x4A4D52, 0), rgb(0x4A4D52, .7 * knock), rgb(0x4A4D52, 0)],
            const [0, .5, 1],
          ),
      );
      canvas.restore();
    }

    // The rows, the seated one on top.
    for (var i = 0; i < _K.count; i++) {
      _seat[i] = s.seats[i].value(now);
      _order[i] = i;
    }
    // Insertion sort by seat, then index (SwiftUI's zIndex keeps the declaration order on ties).
    for (var i = 1; i < _K.count; i++) {
      final v = _order[i];
      var j = i - 1;
      while (j >= 0 &&
          (_seat[_order[j]] > _seat[v] ||
              _seat[_order[j]] == _seat[v] && _order[j] > v)) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = v;
    }
    for (final i in _order) {
      final away = arcActivityPickerDistance(i, wheel);
      if (away.abs() >= _K.reach) continue;
      final p = Offset(
        c.dx + _K.chipX + _K.radiusX * (1 - math.cos(away * _K.step)),
        c.dy + _K.radiusY * math.sin(away * _K.step),
      );
      _row(canvas, i, p, away, _seat[i]);
    }

    // The knob rocks like a pawl as rows pass it, and dips when one arrives.
    final k = Offset(c.dx + _K.knobX, c.dy);
    canvas.save();
    canvas.translate(k.dx, k.dy);
    canvas.rotate(
      _K.rock *
          math.sin(2 * math.pi * (wheel - wheel.roundToDouble())) *
          math.pi /
          180,
    );
    canvas.scale(1 - .08 * knock, 1 + .06 * knock);
    final knob = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: _K.knobW, height: _K.knobH),
      const Radius.circular(_K.knobH / 2),
    );
    canvas.drawRRect(knob.shift(const Offset(0, 3)), _knobShadow);
    canvas.drawRRect(knob, _fill..color = rgb(0x4A4D52));
    canvas.restore();
  }

  void _row(Canvas canvas, int i, Offset p, double away, double seat) {
    final item = ArcActivityPickerItem.samples[i];
    final far = away.abs(), seen = clamp01(seat);
    final opacity = arcActivityPickerFade(far);
    if (opacity <= .001) return;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(-_K.tilt * away * math.pi / 180);
    final sc = 1 - _K.shrink * far;
    canvas.scale(sc);
    final layered = opacity < .999;
    if (layered) {
      canvas.saveLayer(
        const Rect.fromLTRB(-_K.labelW - 200, -60, 80, 60),
        _layer..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    {
      // The label, right-aligned 28 pt left of the chip, on a plate once seated.
      final grey = (0x9B + (0x2B - 0x9B) * seen).round();
      final style = _styles[grey] ??= typeStyle(
        18,
        Color.fromARGB(255, grey, grey, grey),
        weight: FontWeight.w500,
      );
      final text = textPainter(item.name, style);
      const right =
          -(_K.chipW / 2 + _K.labelGap - _K.platePad + _K.labelW / 2) +
          _K.labelW / 2;
      final plate = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          right - text.width - 2 * _K.platePad,
          -text.height / 2 - 5,
          right,
          text.height / 2 + 5,
        ),
        const Radius.circular(10),
      );
      if (seen > 0) {
        canvas.drawRRect(plate, _fill..color = rgb(0xF8F8F8, seen));
        canvas.drawRRect(
          plate.deflate(.5),
          _line
            ..strokeWidth = 1
            ..color = rgb(0xE0E0E0, seen),
        );
      }
      text.paint(
        canvas,
        Offset(right - _K.platePad - text.width, -text.height / 2),
      );

      // The chip.
      final w = _K.chipW + (_K.chipSeated - _K.chipW) * seat;
      final r = _K.chipRadius + (_K.chipH / 2 - _K.chipRadius) * seat;
      final chip = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w, height: _K.chipH),
        Radius.circular(math.max(0, r)),
      );
      if (seen > 0) {
        canvas.drawRRect(
          chip.shift(const Offset(0, 5)),
          _chipShadow..color = rgb(item.color, .24 * seen),
        );
      }
      canvas.drawRRect(chip, _fill..color = rgb(0xEBEBEB));
      if (seen > 0) {
        canvas.drawRRect(chip, _fill..color = rgb(0xFDFDFD, seen));
        canvas.drawRRect(chip, _fill..color = rgb(item.color, .17 * seen));
        canvas.drawRRect(
          chip.deflate(.75),
          _line
            ..strokeWidth = 1.5
            ..color = rgb(item.color, .85 * seen),
        );
      }
      canvas.save();
      canvas.scale(_K.glyph * (1 + .1 * seat));
      canvas.translate(-12, -12);
      final (lines, soft) = _icons[i];
      _line.strokeWidth = _K.pen;
      canvas.drawPath(soft, _line..color = rgb(item.color, .45));
      canvas.drawPath(lines, _line..color = rgb(item.color));
      canvas.restore();
    }
    if (layered) canvas.restore();
    canvas.restore();
  }

  static Path _path(String commands, List<(double, double, double)> rings) {
    final path = Path(),
        parts = commands.split(' ').where((p) => p.isNotEmpty).toList();
    var at = 0;
    double n() => double.parse(parts[at++]);
    while (at < parts.length) {
      switch (parts[at++]) {
        case 'M':
          path.moveTo(n(), n());
        case 'L':
          path.lineTo(n(), n());
        case 'Q':
          path.quadraticBezierTo(n(), n(), n(), n());
        case 'C':
          path.cubicTo(n(), n(), n(), n(), n(), n());
        default:
          path.close();
      }
    }
    for (final (x, y, r) in rings) {
      path.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    }
    return path;
  }

  @override
  bool shouldRepaint(_ArcPainter old) => false;
}
