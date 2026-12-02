import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = WeatherFanDialMetrics;

/// A weather dial sunk into a dark surface. The fan is the part in sight of a wheel of conditions
/// centred on the knob: dragging across it turns the wheel under a fixed pointer, a flick carries it
/// on, and it catches on the nearest segment with a spring. The segment under the pointer lights up
/// and the line below reads it out. Tapping a side segment brings it in; tapping the knob spins its
/// arrow and shakes the wheel.
///
/// [autoPlay] is a 7 s loop: one segment on, a flick of two more, the knob, and the spin back to
/// the first condition; 2 s after a touch it spins back by the shorter way and starts over.
/// Reduce Motion: every turn is a jump and nothing plays by itself.
class WeatherFanDial extends StatefulWidget {
  WeatherFanDial({
    super.key,
    List<WeatherFanDialCondition>? conditions,
    this.initial = 0,
    this.lead = "It's",
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
    this.onRefresh,
  }) : conditions = conditions ?? WeatherFanDialCondition.samples;

  /// The conditions, clockwise round the wheel; the last one is left of the first.
  final List<WeatherFanDialCondition> conditions;

  /// Index of the condition under the pointer at first.
  final int initial;

  /// The small line over the read-out.
  final String lead;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the condition the wheel settles on.
  final ValueChanged<int>? onChange;

  /// Called when the knob is tapped.
  final VoidCallback? onRefresh;

  static const double loop = _K.loop;

  @override
  State<WeatherFanDial> createState() => _WeatherFanDialState();
}

class _WeatherFanDialState extends State<WeatherFanDial>
    with SingleTickerProviderStateMixin, EngineClock {
  late WeatherFanDialModel _model = _make();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  late List<Path> _icons = _iconPaths();
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;
  int _announced = -1;

  /// The model, for tests.
  WeatherFanDialModel get model => _model;

  bool get _preview => widget.previewTime != null;

  List<Path> _iconPaths() => [
    for (final c in widget.conditions) WeatherFanDialCondition.path(c.icon),
  ];

  WeatherFanDialModel _make() {
    final count = math.max(1, widget.conditions.length);
    final preview = widget.previewTime;
    if (preview != null) {
      return WeatherFanDialModel.filmAt(
        preview,
        count: count,
        initial: widget.initial,
      );
    }
    final m = WeatherFanDialModel(
      count: count,
      initial: widget.initial,
      autoPlay: widget.autoPlay,
      reduced: reducedMotion,
    );
    if (m.auto) m.startLoop(0);
    return m;
  }

  @override
  bool get moving => !_preview && _model.moving;

  @override
  void onReducedMotion(bool reduced) {
    if (_preview) return;
    final m = _model..reduced = reduced;
    if (reduced) {
      m
        ..begin = null
        ..reset();
    } else if (m.auto && m.begin == null) {
      m.startLoop(m.clock);
    }
    _present();
  }

  @override
  void onTick(double now, double dt) {
    _model.advance(dt);
    _present();
  }

  void _present() {
    final m = _model;
    if (!_preview) {
      for (var i = 0; i < m.ticks; i++) {
        HapticFeedback.selectionClick();
      }
      final refreshes = m.refreshes;
      m
        ..ticks = 0
        ..refreshes = 0;
      final changes = List.of(m.changes);
      m.changes.clear();
      for (final v in changes) {
        widget.onChange?.call(v);
      }
      for (var i = 0; i < refreshes; i++) {
        widget.onRefresh?.call();
      }
    }
    if (m.target != _announced) {
      _announced = m.target;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks) {
        setState(() {});
      }
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(WeatherFanDial old) {
    super.didUpdateWidget(old);
    if (old.conditions != widget.conditions) _icons = _iconPaths();
    if (old.conditions.length != widget.conditions.length ||
        old.initial != widget.initial ||
        old.previewTime != widget.previewTime) {
      _model = _make();
    } else if (old.autoPlay != widget.autoPlay) {
      _model
        ..autoPlay = widget.autoPlay
        ..begin = null;
      if (_model.auto) _model.startLoop(_model.clock);
    }
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null || widget.conditions.isEmpty) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _model.drag(_start, _start);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    _model.drag(_start, e.localPosition);
    _present();
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _tracker = null;
    _model.end(_start, e.localPosition, v);
    _present();
    wake();
  }

  void _adjust(int by) {
    _model.adjust(by);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model, c = widget.conditions;
    String said(int i) => c.isEmpty ? '' : c[m.wrap(i)].readout;
    return Semantics(
      container: true,
      label: widget.lead,
      hint: 'Drag across the fan to turn the wheel of conditions',
      value: said(m.target),
      increasedValue: said(m.target + 1),
      decreasedValue: said(m.target - 1),
      onIncrease: c.isEmpty ? null : () => _adjust(1),
      onDecrease: c.isEmpty ? null : () => _adjust(-1),
      child: Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: CustomPaint(
          size: const Size(_K.width, _K.height),
          painter: _painter,
        ),
      ),
    );
  }
}

// MARK: painting

Offset _point(double degrees, double radius) {
  final a = degrees * math.pi / 180;
  return Offset(
    _K.knobX + radius * math.sin(a),
    _K.knobY - radius * math.cos(a),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _WeatherFanDialState state;

  static const _mustard = Color(0xFFC9B458);
  static const _knob = Offset(_K.knobX, _K.knobY);

  /// The fan's outline: a sector of the wheel with a round bite for the knob.
  static final Path _fan = () {
    const rad = math.pi / 180;
    return Path()
      ..arcTo(
        Rect.fromCircle(center: _knob, radius: _K.radius),
        (-90 - _K.spread) * rad,
        2 * _K.spread * rad,
        true,
      )
      ..arcTo(
        Rect.fromCircle(center: _knob, radius: _K.bite),
        (-90 + _K.spread) * rad,
        -2 * _K.spread * rad,
        false,
      )
      ..close();
  }();

  static final Path _refresh = WeatherFanDialCondition.path(
    WeatherFanDialCondition.refresh,
  );

  static final Path _tip = Path()
    ..moveTo(_K.knobX - 12, _K.knobY - _K.radius - 6)
    ..lineTo(_K.knobX + 12, _K.knobY - _K.radius - 6)
    ..lineTo(_K.knobX, _K.knobY - _K.radius + 7)
    ..close();

  static final _rimShader = ui.Gradient.linear(
    const Offset(0, _K.knobY - _K.radius * .6),
    const Offset(0, _K.knobY),
    [rgb(0xFFFFFF, 0), rgb(0xFFFFFF, .1)],
  );
  static final _glowShader = ui.Gradient.radial(Offset.zero, _K.glow, [
    _mustard,
    rgb(0xC9B458, 0),
  ]);
  static final _underShader = ui.Gradient.radial(Offset.zero, 1, [
    rgb(0x4B3FD9, .3),
    rgb(0x4B3FD9, 0),
  ]);
  static final _bezelShader = ui.Gradient.linear(
    const Offset(0, _K.knobY - _K.bezel),
    const Offset(0, _K.knobY + _K.bezel),
    [const Color(0xFF17181C), const Color(0xFF222327)],
  );
  static final _knobShader = ui.Gradient.linear(
    const Offset(0, _K.knobY - _K.knob),
    const Offset(0, _K.knobY + _K.knob),
    [const Color(0xFF3A3B42), const Color(0xFF24252A)],
  );
  static final _knobRimShader = ui.Gradient.linear(
    const Offset(0, _K.knobY - _K.knob),
    const Offset(0, _K.knobY),
    [rgb(0xFFFFFF, .14), rgb(0xFFFFFF, 0)],
  );
  static final _leadStyle = typeStyle(
    17,
    const Color(0xFF82848F),
    weight: FontWeight.w100,
  );
  static final _readoutStyle = typeStyle(
    30,
    const Color(0xFFB0B2BC),
    weight: FontWeight.w100,
  );

  final _fill = Paint();
  final _line = Paint()..style = PaintingStyle.stroke;
  final _icon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shade = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10
    ..color = rgb(0x000000, .6)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  final _shadow = Paint()
    ..color = rgb(0x000000, .55)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final _fade = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final m = state._model, at = m.clock;
    if (state.widget.conditions.isEmpty) return;
    final turn = m.turn.value(at);
    final flicker = m.flicker.value(at);
    _drawFan(canvas, m, turn, flicker);
    _drawKnob(canvas, m.arrow.value(at), m.knobPress.value(at));
    _drawReadout(canvas, m, turn);
  }

  void _drawFan(
    Canvas canvas,
    WeatherFanDialModel m,
    double turn,
    double flicker,
  ) {
    canvas.drawPath(_fan, _fill..color = const Color(0xFF1D1F25));
    canvas
      ..save()
      ..clipPath(_fan);

    // The light that falls from the pointer onto the segment under it.
    final top = _point(0, _K.radius - 6);
    final seated = 1 - math.min(1.0, (turn - turn.roundToDouble()).abs() * 2);
    _fill
      ..shader = _glowShader
      ..color = rgb(0xFFFFFF, (.2 + .14 * seated) * (1 + .5 * flicker));
    canvas
      ..save()
      ..translate(top.dx, top.dy)
      ..drawCircle(Offset.zero, _K.glow, _fill)
      ..restore();
    _fill
      ..shader = null
      ..color = const Color(0xFFFFFFFF);

    final icons = state._icons;
    for (var i = 0; i < icons.length; i++) {
      final d = m.away(i, turn);
      if (d.abs() >= 2.2) continue;
      final deg = d * _K.segment;
      // The divider on this segment's clockwise side, with a faint lit edge beside it.
      final side = deg + _K.segment / 2;
      canvas
        ..drawLine(
          _point(side, _K.bite),
          _point(side, _K.radius),
          _line
            ..color = const Color(0xFF15161A)
            ..strokeWidth = 1.5,
        )
        ..drawLine(
          _point(side + .5, _K.bite),
          _point(side + .5, _K.radius),
          _line
            ..color = rgb(0xFFFFFF, .03)
            ..strokeWidth = 1,
        );

      // The icon stands along its radius, and lights as it comes under the pointer.
      final lit = smoothstep(1 - math.min(1.0, d.abs() * 2));
      final c = _point(deg, _K.iconRadius);
      final s = _K.iconScale * (1 + .06 * lit);
      _icon
        ..color = weatherFanDialInk(lit)
        ..strokeWidth = 3.2 + .8 * lit;
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate(deg * math.pi / 180)
        ..scale(s)
        ..drawPath(icons[i], _icon)
        ..restore();
    }

    // The fan is sunk into the surface: its edges cast a shadow inward.
    canvas
      ..drawPath(_fan, _shade)
      ..restore();
    _line
      ..shader = _rimShader
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 1;
    canvas.drawPath(_fan, _line);
    _line.shader = null;

    // The pointer: a line from the triangle's tip down to the knob.
    canvas
      ..drawLine(
        const Offset(_K.knobX, _K.knobY - _K.radius + 4),
        const Offset(_K.knobX, _K.knobY - _K.bite),
        _line
          ..color = _mustard.withValues(alpha: .75 + .25 * flicker)
          ..strokeWidth = 1 + .6 * flicker,
      )
      ..drawPath(_tip, _fill..color = _mustard);
  }

  /// The raised round button the wheel turns about, with its refresh arrow.
  void _drawKnob(Canvas canvas, double arrow, double press) {
    // A faint indigo light under it.
    _fill.shader = _underShader;
    canvas
      ..save()
      ..translate(_K.knobX, _K.knobY + 16)
      ..scale(62, 46)
      ..drawCircle(Offset.zero, 1, _fill)
      ..restore();
    _fill.shader = _bezelShader;
    canvas.drawCircle(_knob, _K.bezel, _fill);
    _fill.shader = null;

    final s = 1 - .04 * press;
    canvas
      ..save()
      ..translate(_K.knobX, _K.knobY)
      ..scale(s)
      ..translate(-_K.knobX, -_K.knobY)
      ..drawCircle(_knob + const Offset(0, 4), _K.knob, _shadow);
    _fill.shader = _knobShader;
    canvas.drawCircle(_knob, _K.knob, _fill);
    _fill.shader = null;
    _line
      ..shader = _knobRimShader
      ..strokeWidth = 1;
    canvas.drawCircle(_knob, _K.knob - .5, _line);
    _line.shader = null;
    _icon
      ..color = const Color(0xFF5A5C66)
      ..strokeWidth = 3;
    canvas
      ..translate(_K.knobX, _K.knobY)
      ..rotate(arrow * math.pi / 180)
      ..drawPath(_refresh, _icon)
      ..restore();
  }

  /// The condition under the pointer in words. The lines ride with the wheel: the one that leaves
  /// slides away and fades as the next one slides in.
  void _drawReadout(Canvas canvas, WeatherFanDialModel m, double turn) {
    final w = state.widget;
    final lead = textPainter(w.lead, _leadStyle);
    lead.paint(
      canvas,
      Offset(_K.width / 2 - lead.width / 2, _K.leadY - lead.height / 2),
    );
    for (var i = 0; i < w.conditions.length; i++) {
      final d = m.away(i, turn);
      final shown = 1.0 - math.min(1.0, d.abs() * 2);
      if (shown <= .01) continue;
      final p = textPainter(w.conditions[i].readout, _readoutStyle);
      final o = Offset(
        _K.width / 2 - p.width / 2,
        _K.readoutY + d * _K.readoutShift - p.height / 2,
      );
      if (shown >= .999) {
        p.paint(canvas, o);
        continue;
      }
      canvas.saveLayer(
        Rect.fromLTWH(o.dx - 2, o.dy - 2, p.width + 4, p.height + 4),
        _fade..color = rgb(0xFFFFFF, shown),
      );
      p.paint(canvas, o);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
