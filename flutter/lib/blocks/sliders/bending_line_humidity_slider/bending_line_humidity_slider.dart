import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = BendingLineHumiditySliderMetrics;

/// The fixed words beside the slider.
class BendingLineHumiditySliderLabels {
  const BendingLineHumiditySliderLabels({
    this.temperatureTitle = 'RETURN TEMPERATURE',
    this.temperature = '20°C',
    this.humidityTitle = 'CURRENT HUMIDITY',
    this.absoluteTitle = 'ABSOLUTE HUMIDITY',
    this.absolute = '4gr/ft3',
    this.warning =
        '— extreme humidity levels. Use precaution for set-points outside of 20%-55%.',
  });

  final String temperatureTitle,
      temperature,
      humidityTitle,
      absoluteTitle,
      absolute,
      warning;
}

/// A vertical humidity slider drawn as one thin line that swerves around its knob like a string pushed aside
/// by a bead. The line is cyan through the recommended band and turns magenta outside it; a ladder of ticks left
/// of it bends with it, and the labels of an uneven scale stand further left, the one beside the knob replaced by
/// the live set-point. Right of the line three read-outs are stacked; the large one rolls its digits like a counter.
///
/// A vertical drag anywhere moves the knob; a tap on the scale sends it there; on release it settles on a whole
/// percent. [autoPlay] glides 35% → 48% → 28% → 18% → 35% in an 8 s loop; 2 s after a touch the knob glides home
/// and the loop starts again. Reduce Motion: no loop, the knob jumps.
class BendingLineHumiditySlider extends StatefulWidget {
  const BendingLineHumiditySlider({
    super.key,
    this.initial = 35,
    this.stops = const [100, 75, 50, 45, 40, 35, 30, 25, 10, 0],
    this.extremes = const [100, 75, 50, 25, 10, 0],
    this.safeLow = 20,
    this.safeHigh = 55,
    this.labels = const BendingLineHumiditySliderLabels(),
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
  });

  /// The set-point at first, in percent, and the one the self-playing demo rests on.
  final double initial;

  /// The labels of the scale from top to bottom, evenly spaced although the values are not.
  final List<double> stops;

  /// The labels that carry a yellow dot.
  final List<double> extremes;

  /// The recommended band: the line is cyan inside it.
  final double safeLow, safeHigh;
  final BendingLineHumiditySliderLabels labels;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the set-point, in whole percent, each time it changes.
  final ValueChanged<int>? onChange;

  static const double loop = _K.loop;

  @override
  State<BendingLineHumiditySlider> createState() =>
      _BendingLineHumiditySliderState();
}

class _BendingLineHumiditySliderState extends State<BendingLineHumiditySlider>
    with SingleTickerProviderStateMixin, EngineClock {
  late BendingLineHumiditySliderScale _scale = BendingLineHumiditySliderScale(
    widget.stops,
  );
  late BendingLineHumiditySliderModel _model = _make();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  int? _pointer;
  Offset _start = Offset.zero;
  int _announced = -1;

  /// The model, for tests.
  BendingLineHumiditySliderModel get model => _model;

  bool get _preview => widget.previewTime != null;

  BendingLineHumiditySliderModel _make() => BendingLineHumiditySliderModel(
    scale: _scale,
    initial: widget.initial,
    safeLow: widget.safeLow,
    safeHigh: widget.safeHigh,
    auto: widget.autoPlay,
    reduced: reducedMotion,
  );

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  bool get moving => !_preview && _model.moving;

  @override
  void onReducedMotion(bool reduced) {
    _model.configure(auto: widget.autoPlay, reduced: reduced);
    _present();
  }

  @override
  void onTick(double now, double dt) {
    _model.advance(dt);
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _model = BendingLineHumiditySliderModel.filmAt(
        preview,
        scale: _scale,
        initial: widget.initial,
        safeLow: widget.safeLow,
        safeHigh: widget.safeHigh,
      );
    } else {
      for (var i = 0; i < _model.feltTicks; i++) {
        HapticFeedback.selectionClick();
      }
      _model.feltTicks = 0;
      final onChange = widget.onChange;
      if (onChange != null) {
        for (final v in _model.changes) {
          onChange(v);
        }
      }
      _model.changes.clear();
    }
    if (_model.ticked != _announced) {
      _announced = _model.ticked;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks)
        setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BendingLineHumiditySlider old) {
    super.didUpdateWidget(old);
    if (!_sameStops(old.stops, widget.stops) ||
        old.initial != widget.initial ||
        old.safeLow != widget.safeLow ||
        old.safeHigh != widget.safeHigh) {
      _scale = BendingLineHumiditySliderScale(widget.stops);
      _model = _make();
      _painter.invalidate();
    } else if (old.autoPlay != widget.autoPlay) {
      _model.configure(auto: widget.autoPlay, reduced: reducedMotion);
    }
    _present();
    wake();
  }

  static bool _sameStops(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _model.begin();
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _model.drag(e.localPosition.dy - _start.dy);
    _present();
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _model.end(e.localPosition.dx, e.localPosition.dy);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: widget.labels.humidityTitle,
    value: '${_model.ticked}%',
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: ExcludeSemantics(child: CustomPaint(painter: _painter)),
      ),
    ),
  );
}

const _night = 0x070a26,
    _cyan = 0x1aa9e0,
    _magenta = 0xd4127a,
    _tick = 0x2a2f55,
    _tickLit = 0x5d68b8;
const _noteInk = 0x6a72a8,
    _yellow = 0xf5d21f,
    _dim = 0x4b5390,
    _ring = 0xb9bdcc;

Color _blend(int a, int b, double t, [double alpha = 1]) => Color.fromRGBO(
  ((a >> 16 & 255) + ((b >> 16 & 255) - (a >> 16 & 255)) * t).round(),
  ((a >> 8 & 255) + ((b >> 8 & 255) - (a >> 8 & 255)) * t).round(),
  ((a & 255) + ((b & 255) - (a & 255)) * t).round(),
  alpha,
);

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _BendingLineHumiditySliderState state;
  final _line = Path(), _chevrons = Path(), _triangle = Path();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _fill = Paint(), _layer = Paint();
  final _shadow = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 30, [
      const Color(0x73000000),
      const Color(0x00000000),
    ]);
  Paint? _linePaint;
  TextPainter? _note;
  double _noteWarn = -1;

  void invalidate() {
    _linePaint = null;
    _note = null;
  }

  double get _x => _K.readX;

  Color _tone(double value) {
    final w = state.widget;
    final over = math.max(
      (value - w.safeHigh) / _K.blendAbove,
      (w.safeLow - value) / _K.blendBelow,
    );
    return _blend(_cyan, _magenta, clamp01(over));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = state._model,
        w = state.widget,
        scale = state._scale,
        stops = scale.stops;
    final y = m.y,
        value = scale.valueAt(y),
        press = m.press.value(m.now),
        knobSize = m.size.value(m.now);
    final lean = math.min(math.max(m.lag - y, -_K.maxLean), _K.maxLean);
    double bend(double at) {
      final s = at < y
          ? (y - at) / (_K.span - lean)
          : (at - y) / (_K.span + lean);
      return s >= 1 ? 0 : (1 + math.cos(math.pi * s)) / 2;
    }

    // Ticks every tenth of a step, a longer one every fifth; those beside the bump are pushed left with it.
    _stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.butt;
    for (var n = 0; n <= (stops.length - 1) * 10; n++) {
      final at = scale.top + n * scale.gap / 10, push = bend(at);
      final right = _K.axis - _K.tickInset - push * _K.bump;
      _stroke.color = _blend(_tick, _tickLit, push);
      canvas.drawLine(
        Offset(right - (n % 5 == 0 ? 12 : 6), at),
        Offset(right, at),
        _stroke,
      );
    }
    _fill.color = rgb(_yellow);
    for (var k = 0; k < stops.length; k++) {
      if (w.extremes.contains(stops[k]))
        canvas.drawCircle(
          Offset(_K.dotX, scale.top + k * scale.gap),
          1.5,
          _fill,
        );
    }

    // The line, coloured by height (so the bump takes the colour of where it is), both ends fading out.
    _line
      ..reset()
      ..moveTo(_K.axis - bend(0) * _K.bump, 0);
    for (var at = 0.0; at < size.height;) {
      at = math.min(at + 2, size.height);
      _line.lineTo(_K.axis - bend(at) * _K.bump, at);
    }
    canvas.drawPath(_line, _linePaint ??= _gradient(size.height));

    // The knob: a white bead with a pair of chevrons; held, it shows a grey ring and the chevrons dim.
    canvas
      ..save()
      ..translate(_K.axis + _K.knobOut, y)
      ..scale(knobSize)
      ..drawCircle(Offset.zero, 30, _shadow);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawCircle(Offset.zero, 17, _fill);
    if (press > .001) {
      _stroke
        ..strokeWidth = 2
        ..color = rgb(_ring, press);
      canvas.drawCircle(Offset.zero, 12.5, _stroke);
    }
    if (_chevrons.getBounds().isEmpty) {
      _chevrons
        ..moveTo(-3.5, -2.5)
        ..lineTo(0, -6)
        ..lineTo(3.5, -2.5)
        ..moveTo(-3.5, 2.5)
        ..lineTo(0, 6)
        ..lineTo(3.5, 2.5);
    }
    _stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = rgb(_night, 1 - .6 * press);
    canvas
      ..drawPath(_chevrons, _stroke)
      ..restore();

    // The scale's labels; one the knob comes close to makes room for the live one.
    final label = typeStyle(
      13,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w700,
      tabular: true,
    );
    for (var k = 0; k < stops.length; k++) {
      final at = scale.top + k * scale.gap,
          alpha = clamp01(((at - y).abs() - _K.hideWithin) / _K.hideFade);
      if (alpha <= .001) continue;
      final p = textPainter('${stops[k].toInt()}%', label);
      _text(canvas, p, _K.labelX, at - 10, 20, alpha);
    }
    final live = textPainter(
      '${value.round()}%',
      typeStyle(18, _tone(value), weight: FontWeight.w700, tabular: true),
    );
    _text(canvas, live, _K.labelX - 2, y - 12, 24, 1);

    _readouts(canvas, m.shown, m.warn);
  }

  Paint _gradient(double height) {
    const count = 48;
    final colors = <Color>[], stops = <double>[];
    for (var n = 0; n <= count; n++) {
      final u = n / count,
          end = clamp01(math.min(u, 1 - u) * height / _K.endFade);
      final c = _tone(state._scale.valueAt(u * height));
      colors.add(c.withValues(alpha: end));
      stops.add(u);
    }
    return Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, height),
        colors,
        stops,
      );
  }

  /// SwiftUI's `.place(x:y:width:height:.leading)`: left-aligned, centred in the box's height.
  void _text(
    Canvas canvas,
    TextPainter p,
    double x,
    double top,
    double height,
    double alpha,
  ) {
    final at = Offset(x, top + (height - p.height) / 2);
    if (alpha >= .999) {
      p.paint(canvas, at);
    } else {
      _layer.color = Color.fromRGBO(0, 0, 0, alpha);
      canvas.saveLayer(at & p.size, _layer);
      p.paint(canvas, at);
      canvas.restore();
    }
  }

  void _readouts(Canvas canvas, double shown, double warn) {
    final l = state.widget.labels, x = _x;
    final title = typeStyle(
      10,
      rgb(_dim),
      weight: FontWeight.w500,
      kerning: .4,
    );
    final big = typeStyle(
      20,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w700,
      tabular: true,
    );
    _text(canvas, textPainter(l.temperatureTitle, title), x, 158, 14, 1);
    _text(canvas, textPainter(l.temperature, big), x, 176, 26, 1);
    _text(canvas, textPainter(l.humidityTitle, title), x, 238, 14, 1);
    _counter(canvas, shown, x - 2, 254);
    _text(canvas, textPainter(l.absoluteTitle, title), x, 338, 14, 1);
    _text(canvas, textPainter(l.absolute, big), x, 356, 26, 1);

    // The warning triangle (SF Symbols' exclamationmark.triangle), swelling while the warning pulses.
    canvas
      ..save()
      ..translate(x - 2 + 11, 410 + 11)
      ..scale(1 + .25 * warn);
    if (_triangle.getBounds().isEmpty) {
      const r = 1.6;
      _triangle
        ..moveTo(-r, -6.4)
        ..quadraticBezierTo(0, -7.3, r, -6.4)
        ..lineTo(7.6, 4.4)
        ..quadraticBezierTo(8.2, 6.3, 6.2, 6.4)
        ..lineTo(-6.2, 6.4)
        ..quadraticBezierTo(-8.2, 6.3, -7.6, 4.4)
        ..close();
    }
    _stroke
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..color = rgb(_yellow);
    canvas
      ..drawPath(_triangle, _stroke)
      ..drawLine(const Offset(0, -2.4), const Offset(0, 1.6), _stroke);
    _fill.color = rgb(_yellow);
    canvas
      ..drawCircle(const Offset(0, 3.9), .95, _fill)
      ..restore();

    // The note: a yellow bullet, then the warning, which turns yellow while it pulses.
    if (_note == null || _noteWarn != warn) {
      _noteWarn = warn;
      _note?.dispose();
      _note = TextPainter(
        text: TextSpan(
          style: typeStyle(10, _blend(_noteInk, _yellow, warn), lineHeight: 15),
          children: [
            TextSpan(
              text: '• ',
              style: TextStyle(color: rgb(_yellow)),
            ),
            TextSpan(text: l.warning),
          ],
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
        maxLines: 3,
        ellipsis: '…',
      )..layout(maxWidth: 148);
    }
    _note!.paint(canvas, Offset(x, 438));
  }

  /// The large figure as a counter: each digit a strip of numerals behind a window; a strip turns only while
  /// the one to its right goes from 9 to 0. Columns that would show a leading zero are left out.
  void _counter(Canvas canvas, double shown, double x, double top) {
    final units = shown % 10;
    final tens = (shown / 10).floorToDouble() + math.max(0, units - 9);
    final hundreds =
        (shown / 100).floorToDouble() + math.max(0, shown % 100 - 99);
    final columns = shown > 99 ? 3 : (shown > 9 ? 2 : 1);
    final style = typeStyle(
      52,
      const Color(0xFFFFFFFF),
      weight: FontWeight.w800,
      tabular: true,
    );
    var at = x;
    if (columns > 2) at = _strip(canvas, hundreds, at, top, style);
    if (columns > 1) at = _strip(canvas, tens, at, top, style);
    at = _strip(canvas, units, at, top, style);
    _text(canvas, textPainter('%', style), at + 1, top, _K.digitH, 1);
  }

  double _strip(
    Canvas canvas,
    double position,
    double x,
    double top,
    TextStyle style,
  ) {
    final turn = position % 10, first = turn.floor();
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(x, top, _K.digitW, _K.digitH));
    for (var d = first; d <= first + 1; d++) {
      final p = textPainter('${d % 10}', style);
      p.paint(
        canvas,
        Offset(
          x + (_K.digitW - p.width) / 2,
          top + (d - turn) * _K.digitH + (_K.digitH - p.height) / 2,
        ),
      );
    }
    canvas.restore();
    return x + _K.digitW;
  }

  @override
  bool shouldRepaint(covariant _Painter old) => false;
}
