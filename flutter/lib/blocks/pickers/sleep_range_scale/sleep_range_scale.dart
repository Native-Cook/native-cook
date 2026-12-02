import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = SleepMetrics;

/// A sheet that asks when you slept: a 24-hour scale with two handles and a band between them.
/// Dragging a handle moves the sleep or wake time hour by hour, dragging the band moves both, the
/// read-outs roll like an odometer, and a chip switches between 12 and 24 hours. SF Symbols (bed,
/// alarm, close, upload arrow) are drawn as paths.
class SleepRangeScale extends StatefulWidget {
  const SleepRangeScale({
    super.key,
    this.startHour = 20,
    this.sleep = 23,
    this.wake = 7,
    this.use24Hours = false,
    this.autoPlay = true,
    this.onChange,
    this.onSubmit,
    this.onClose,
    this.previewTime,
  });

  static const loop = SleepMetrics.loop;
  final int startHour, sleep, wake;
  final bool use24Hours, autoPlay;
  final void Function(int sleep, int wake)? onChange, onSubmit;
  final VoidCallback? onClose;
  final double? previewTime;

  @override
  State<SleepRangeScale> createState() => SleepRangeScaleState();
}

enum _Hit { none, scale, close, chip, submit }

class SleepRangeScaleState extends State<SleepRangeScale>
    with SingleTickerProviderStateMixin, EngineClock {
  late SleepModel model = _newModel();
  final frame = ValueNotifier(0);
  bool film = false;
  double loopStart = 0;
  double? resumeAt, loopStartAt;
  double clock = 0;
  int _lastSleep = -1, _lastWake = -1;

  _Hit _hit = _Hit.none;
  int? _pointer;
  Offset _start = Offset.zero;
  Offset _origin = Offset.zero;

  (int, int) get first {
    final s = ((widget.sleep - widget.startHour) % 24 + 24) % 24;
    var w = ((widget.wake - widget.startHour) % 24 + 24) % 24;
    if (w <= s) w = math.min(24, math.max(s + 1, w == 0 ? 24 : w));
    return (s, w);
  }

  int hour(int position) => ((widget.startHour + position) % 24 + 24) % 24;

  SleepModel _newModel() {
    final (s, w) = first;
    return SleepModel(firstSleep: s, firstWake: w, use24: widget.use24Hours)
      ..reset()
      ..onTick = () => HapticFeedback.selectionClick();
  }

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (film ||
          resumeAt != null ||
          loopStartAt != null ||
          model.held != null ||
          model.moving(clock));

  @override
  void initState() {
    super.initState();
    film = widget.autoPlay;
    _show();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduce = reduced;
    if (reduced && film) {
      film = false;
      model.reset();
    } else if (!reduced && widget.autoPlay && !film && model.held == null) {
      film = true;
      loopStart = now;
    }
    _show();
  }

  @override
  void didUpdateWidget(SleepRangeScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startHour != widget.startHour ||
        oldWidget.sleep != widget.sleep ||
        oldWidget.wake != widget.wake ||
        oldWidget.use24Hours != widget.use24Hours) {
      model = _newModel()..reduce = reducedMotion;
    }
    _show();
    wake();
  }

  /// Freezes the film at [previewTime], or replays the playing film up to now.
  void _show() {
    final preview = widget.previewTime;
    if (preview != null) {
      clock = reducedMotion ? 0 : preview % _K.loop;
      if (!reducedMotion) model.replay(0, clock);
    } else {
      clock = now;
      if (film) {
        if (clock - loopStart >= _K.loop)
          loopStart += ((clock - loopStart) / _K.loop).floor() * _K.loop;
        model.replay(loopStart, clock - loopStart);
      }
    }
    frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    clock = now;
    final resume = resumeAt;
    if (!film && resume != null && now >= resume) {
      resumeAt = null;
      if (model.held == null && _auto) {
        final (s, w) = first;
        model.set(s, w, tick: false, at: resume);
        if (model.is24 != widget.use24Hours) model.toggleFormat(resume);
        loopStartAt = resume + _K.settle;
      }
    }
    final startAt = loopStartAt;
    if (!film && startAt != null && now >= startAt) {
      loopStartAt = null;
      film = true;
      loopStart = startAt;
    }
    _show();
    if (model.sleep != _lastSleep || model.wake != _lastWake) {
      _lastSleep = model.sleep;
      _lastWake = model.wake;
      if (!film) widget.onChange?.call(hour(model.sleep), hour(model.wake));
      setState(() {}); // the semantics label
    }
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  // MARK: touch

  /// Each touch stops the film and restarts the 2 s wait before it resumes.
  void _touch() {
    HapticFeedback.lightImpact();
    film = false;
    loopStartAt = null;
    resumeAt = _auto ? now + _K.resumeAfter : null;
    wake();
  }

  _Hit _hitAt(Offset p) {
    if (Rect.fromCenter(
      center: const Offset(_K.width - 31, _K.headerY),
      width: 40,
      height: 40,
    ).contains(p)) {
      return _Hit.close;
    }
    if (Rect.fromCenter(
      center: const Offset(72, _K.footerY),
      width: 104,
      height: 30,
    ).contains(p))
      return _Hit.chip;
    if (Rect.fromCenter(
      center: const Offset(_K.width - 90, _K.footerY),
      width: 140,
      height: 42,
    ).contains(p)) {
      return _Hit.submit;
    }
    if (Rect.fromCenter(
      center: const Offset(_K.width / 2, _K.tickY + 26),
      width: _K.pitch * 24 + 48,
      height: 96,
    ).contains(p)) {
      return _Hit.scale;
    }
    return _Hit.none;
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = e.localPosition - _origin;
    _hit = _hitAt(p);
    if (_hit == _Hit.none) return;
    _pointer = e.pointer;
    _start = p;
    clock = now;
    if (_hit == _Hit.scale) {
      final at = (p.dx - _K.scaleLeft) / _K.pitch;
      if (model.held == null) {
        final toSleep = (at - model.sleep).abs(),
            toWake = (at - model.wake).abs();
        final near = math.min(toSleep, toWake) * _K.pitch <= _K.catchDistance;
        final inside = at > model.sleep && at < model.wake;
        model.moved = false;
        model.hold(
          inside && !near
              ? SleepPart.band
              : (toSleep <= toWake ? SleepPart.sleep : SleepPart.wake),
          now,
        );
        _touch();
      }
      model.shift(0, tick: true, at: now);
    }
    _show();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _hit != _Hit.scale) return;
    final steps = ((e.localPosition - _origin - _start).dx / _K.pitch).round();
    if (steps != 0) model.moved = true;
    model.shift(steps, tick: true, at: now);
    _show();
    wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition - _origin;
    final inside = !cancel && _hitAt(p) == _hit;
    switch (_hit) {
      case _Hit.scale:
        final dx = (p - _start).dx;
        if (!cancel &&
            !model.moved &&
            model.held != SleepPart.band &&
            dx.abs() < 4) {
          final h = ((_start.dx - _K.scaleLeft) / _K.pitch).round();
          model.shift(
            h -
                (model.held == SleepPart.sleep
                    ? model.fromSleep
                    : model.fromWake),
            tick: true,
            at: now,
          );
        }
        model.hold(null, now);
        _touch();
      case _Hit.close:
        if (inside) {
          _touch();
          widget.onClose?.call();
        }
      case _Hit.chip:
        if (inside) toggleFormat();
      case _Hit.submit:
        if (inside) submit();
      case _Hit.none:
        break;
    }
    _hit = _Hit.none;
    _show();
    wake();
  }

  void toggleFormat() {
    _touch();
    model.toggleFormat(now);
    setState(() {});
    _show();
  }

  void submit() {
    _touch();
    model.submitPress.retarget(1, SleepKind.pulse, now);
    widget.onSubmit?.call(hour(model.sleep), hour(model.wake));
    _show();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _origin = Offset(
        (box.maxWidth - _K.width) / 2,
        (box.maxHeight - _K.height) / 2,
      );
      Widget button(
        Offset centre,
        Size size,
        String label,
        VoidCallback onTap,
      ) => Positioned.fromRect(
        rect: Rect.fromCenter(
          center: _origin + centre,
          width: size.width,
          height: size.height,
        ),
        child: Semantics(
          container: true,
          button: true,
          label: label,
          onTap: onTap,
          child: const SizedBox.expand(),
        ),
      );
      return Stack(
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: (e) => _up(e, cancel: true),
              child: CustomPaint(
                painter: _SleepPainter(this),
                size: Size.infinite,
              ),
            ),
          ),
          Positioned.fromRect(
            rect: Rect.fromCenter(
              center: _origin + const Offset(_K.width / 2, _K.tickY + 26),
              width: _K.pitch * 24 + 48,
              height: 96,
            ),
            child: Semantics(
              container: true,
              label:
                  'Sleep time ${sleepTwentyFour(hour(model.sleep))}, Wake time ${sleepTwentyFour(hour(model.wake))}',
              hint: 'Drag a handle or the band to change the times.',
              child: const SizedBox.expand(),
            ),
          ),
          button(
            const Offset(_K.width - 31, _K.headerY),
            const Size(40, 40),
            'Close',
            () {
              _touch();
              widget.onClose?.call();
            },
          ),
          button(
            const Offset(72, _K.footerY),
            const Size(104, 30),
            model.is24 ? 'Switch to 12h' : 'Switch to 24h',
            toggleFormat,
          ),
          button(
            const Offset(_K.width - 90, _K.footerY),
            const Size(140, 42),
            'Update sleep',
            submit,
          ),
        ],
      );
    },
  );
}

class _SleepPainter extends CustomPainter {
  _SleepPainter(this.state) : super(repaint: state.frame);
  final SleepRangeScaleState state;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shadow = Paint()
    ..color = rgb(0x1C1B33, .18)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
  static final _path = Path();
  static final _card = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _K.width, _K.height),
    const Radius.circular(_K.corner),
  );
  static final _cardPaint = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(_K.width, _K.height),
      [rgb(0xF1EDFB), rgb(0xFBFBFE), rgb(0xE9F2FB), rgb(0xF7EAF2)],
      [0, .35, .7, 1],
    );
  static final _band = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(1, 0), [
      rgb(0xA9B8FF),
      rgb(0xC9A5F5),
    ]);
  static const ink = Color(0xFF2B2F36);
  static const hairline = Color(0x1A2B2F36);

  static Color _a(int hex, double alpha) => rgb(hex, (alpha * 50).round() / 50);

  void _text(Canvas canvas, String text, TextStyle style, Offset centre) {
    final p = textPainter(text, style);
    p.paint(canvas, centre - Offset(p.width / 2, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.model, t = state.clock;
    canvas.save();
    canvas.translate(state._origin.dx, state._origin.dy);
    canvas.save();
    canvas.translate(0, 12);
    canvas.drawRSuperellipse(_card, _shadow);
    canvas.restore();
    canvas.drawRSuperellipse(_card, _cardPaint);

    final sleepAt = m.sleepAt.value(t),
        wakeAt = m.wakeAt.value(t),
        format = m.format.value(t);
    final hours = m.wake - m.sleep;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(_K.width / 2, 11),
          width: 36,
          height: 4,
        ),
        const Radius.circular(2),
      ),
      _fill..color = rgb(0xB9BCC6),
    );
    _header(canvas);
    _readout(
      canvas,
      'bed',
      'Sleep time',
      m.sleepShown.value(t),
      format,
      _K.width / 2 - _K.column,
    );
    _readout(
      canvas,
      'alarm',
      'Wake time',
      m.wakeShown.value(t),
      format,
      _K.width / 2 + _K.column,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: const Offset(_K.width / 2, _K.readoutY + 8),
        width: 1,
        height: 44,
      ),
      _fill..color = hairline,
    );
    _text(
      canvas,
      '~$hours ${hours == 1 ? 'hour' : 'hours'} of sleep',
      typeStyle(11, rgb(0x8A8F98), weight: FontWeight.w500, tabular: true),
      const Offset(_K.width / 2, _K.readoutY + 57),
    );
    _scale(canvas, sleepAt, wakeAt, m.sleepHeld.value(t), m.wakeHeld.value(t));
    for (var mark = 0; mark < 7; mark++) {
      final h = (state.widget.startHour + mark * 4) % 24;
      final centre = Offset(_K.scaleLeft + mark * 4 * _K.pitch, _K.tickY + 74);
      if (format < 1) {
        _text(
          canvas,
          sleepTwelve(h).join(' '),
          _labelStyle(1 - format),
          centre,
        );
      }
      if (format > 0)
        _text(canvas, sleepTwentyFour(h), _labelStyle(format), centre);
    }
    canvas.drawRect(
      Rect.fromCenter(
        center: const Offset(_K.width / 2, _K.footerY - 34),
        width: _K.width - 40,
        height: 1,
      ),
      _fill..color = hairline,
    );
    // The format chip.
    paintAbout(
      canvas,
      const Offset(72, _K.footerY),
      scale: 1 - .05 * m.chipPress.value(t),
      () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: const Offset(72, _K.footerY),
              width: 104,
              height: 30,
            ),
            const Radius.circular(8),
          ),
          _fill..color = rgb(0xECEDEF),
        );
        _text(
          canvas,
          m.is24 ? 'Switch to 12h' : 'Switch to 24h',
          typeStyle(11, rgb(0x3A4048), weight: FontWeight.w600),
          const Offset(72, _K.footerY),
        );
      },
    );
    // The submit button.
    const submit = Offset(_K.width - 90, _K.footerY);
    paintAbout(canvas, submit, scale: 1 - .04 * m.submitPress.value(t), () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: submit, width: 140, height: 42),
          const Radius.circular(10),
        ),
        _fill..color = rgb(0x3A4048),
      );
      final label = textPainter(
        'Update sleep',
        typeStyle(12, rgb(0xFFFFFF), weight: FontWeight.w700),
      );
      const icon = 19.0;
      final total = icon + 8 + label.width;
      final left = submit.dx - total / 2;
      _arrowCircle(
        canvas,
        Offset(left + icon / 2, submit.dy),
        icon,
        rgb(0xFFFFFF),
      );
      label.paint(
        canvas,
        Offset(left + icon + 8, submit.dy - label.height / 2),
      );
    });
    canvas.restore();
  }

  TextStyle _labelStyle(double alpha) =>
      typeStyle(9, _a(0x9A9FA8, alpha), weight: FontWeight.w500, tabular: true);

  void _header(Canvas canvas) {
    final title = textPainter(
      'sleep',
      typeStyle(20, ink, weight: FontWeight.w700),
    );
    final sub = textPainter('timings', typeStyle(9, rgb(0x8A8F98)));
    final total = title.height - 1 + sub.height;
    final top = _K.headerY - total / 2;
    title.paint(canvas, Offset(20, top));
    sub.paint(canvas, Offset(27, top + title.height - 1));
    canvas.drawRect(
      Rect.fromCenter(
        center: const Offset(84, _K.headerY),
        width: 1,
        height: 22,
      ),
      _fill..color = rgb(0x2B2F36, .45),
    );
    final q = textPainter(
      'when did you sleep last night?',
      typeStyle(11, rgb(0x6B7078), weight: FontWeight.w600),
      maxLines: 1,
      width: 190,
    );
    q.paint(canvas, Offset(98, _K.headerY - q.height / 2));
    // xmark.circle, medium, 21 pt.
    const c = Offset(_K.width - 31, _K.headerY);
    _stroke
      ..color = ink
      ..strokeWidth = 1.9;
    canvas.drawCircle(c, 9.2, _stroke);
    canvas.drawLine(
      c + const Offset(-3.6, -3.6),
      c + const Offset(3.6, 3.6),
      _stroke,
    );
    canvas.drawLine(
      c + const Offset(3.6, -3.6),
      c + const Offset(-3.6, 3.6),
      _stroke,
    );
  }

  void _arrowCircle(Canvas canvas, Offset c, double size, Color color) {
    final r = size * .45;
    _stroke
      ..color = color
      ..strokeWidth = 1.7;
    canvas.drawCircle(c, r, _stroke);
    canvas.drawLine(c + Offset(0, r * .52), c + Offset(0, -r * .5), _stroke);
    _path
      ..reset()
      ..moveTo(c.dx - r * .4, c.dy - r * .1)
      ..lineTo(c.dx, c.dy - r * .52)
      ..lineTo(c.dx + r * .4, c.dy - r * .1);
    canvas.drawPath(_path, _stroke);
  }

  void _readout(
    Canvas canvas,
    String icon,
    String label,
    double value,
    double format,
    double cx,
  ) {
    const cy = _K.readoutY;
    final grey = rgb(0x9A9FA8);
    if (icon == 'bed') {
      _bed(canvas, Offset(cx, cy - 40), grey);
    } else {
      _alarm(canvas, Offset(cx, cy - 40), grey);
    }
    _text(
      canvas,
      label,
      typeStyle(9, rgb(0x8A8F98), weight: FontWeight.w500),
      Offset(cx, cy - 20),
    );
    final lower = value.floorToDouble();
    final turn = value - lower;
    for (var row = 0; row < 2; row++) {
      final opacity = row == 0 ? 1 - turn : turn;
      if (opacity <= .001) continue;
      final shown = state.hour(math.min(24, math.max(0, lower.toInt() + row)));
      final y = cy + 10 + (row == 0 ? -turn : 1 - turn) * _K.roll;
      final twelve = (1 - format) * opacity, twentyFour = format * opacity;
      if (twelve > .001) {
        final parts = sleepTwelve(shown);
        final number = textPainter(
          parts[0],
          typeStyle(
            34,
            _a(0x2B2F36, twelve),
            weight: FontWeight.w800,
            tabular: true,
          ),
        );
        final suffix = textPainter(
          parts[1],
          typeStyle(
            14,
            _a(0x2B2F36, twelve),
            weight: FontWeight.w500,
            tabular: true,
          ),
        );
        final a1 = number.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        final a2 = suffix.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        final ascent = math.max(a1, a2),
            descent = math.max(number.height - a1, suffix.height - a2);
        final baseline = y - (ascent + descent) / 2 + ascent;
        final left = cx - (number.width + 4 + suffix.width) / 2;
        number.paint(canvas, Offset(left, baseline - a1));
        suffix.paint(canvas, Offset(left + number.width + 4, baseline - a2));
      }
      if (twentyFour > .001) {
        _text(
          canvas,
          sleepTwentyFour(shown),
          typeStyle(
            30,
            _a(0x2B2F36, twentyFour),
            weight: FontWeight.w800,
            tabular: true,
          ),
          Offset(cx, y),
        );
      }
    }
  }

  /// bed.double.fill at 19 pt: a headboard with two pillows over the mattress, two legs.
  void _bed(Canvas canvas, Offset c, Color color) {
    canvas.save();
    canvas.translate(c.dx - 12, c.dy - 8);
    _fill.color = color;
    _path
      ..reset()
      ..addRRect(RRect.fromLTRBR(1.5, 0, 22.5, 8.5, const Radius.circular(3)))
      ..addRRect(
        RRect.fromLTRBR(3.4, 2.4, 11.2, 7.6, const Radius.circular(1.6)),
      )
      ..addRRect(
        RRect.fromLTRBR(12.8, 2.4, 20.6, 7.6, const Radius.circular(1.6)),
      )
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(_path, _fill);
    _path.fillType = PathFillType.nonZero;
    canvas.drawRRect(
      RRect.fromLTRBR(3.9, 2.9, 10.7, 7.1, const Radius.circular(1.3)),
      _fill,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(13.3, 2.9, 20.1, 7.1, const Radius.circular(1.3)),
      _fill,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0, 8.5, 24, 14, const Radius.circular(1.6)),
      _fill,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(.6, 13, 2.6, 16, const Radius.circular(.8)),
      _fill,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(21.4, 13, 23.4, 16, const Radius.circular(.8)),
      _fill,
    );
    canvas.restore();
  }

  /// alarm.fill at 19 pt: a filled clock face with two bells and two feet, hands cut out.
  void _alarm(Canvas canvas, Offset c, Color color) {
    canvas.save();
    canvas.translate(c.dx, c.dy + 1);
    _fill.color = color;
    canvas.drawCircle(Offset.zero, 8, _fill);
    _path
      ..reset()
      ..moveTo(-10.2, -5.2)
      ..arcToPoint(const Offset(-5.2, -10.2), radius: const Radius.circular(5))
      ..close()
      ..moveTo(10.2, -5.2)
      ..arcToPoint(
        const Offset(5.2, -10.2),
        radius: const Radius.circular(5),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(_path, _fill);
    _stroke
      ..color = color
      ..strokeWidth = 1.8;
    canvas.drawLine(const Offset(-5.4, 6), const Offset(-7.2, 8.6), _stroke);
    canvas.drawLine(const Offset(5.4, 6), const Offset(7.2, 8.6), _stroke);
    _stroke
      ..color = rgb(0xF6F5FB)
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset.zero, const Offset(0, -5), _stroke);
    canvas.drawLine(Offset.zero, const Offset(3.4, 2), _stroke);
    canvas.restore();
  }

  void _scale(
    Canvas canvas,
    double sleep,
    double wake,
    double sleepHeld,
    double wakeHeld,
  ) {
    _fill.color = rgb(0xB8BCC6);
    for (var h = 0; h <= 24; h++) {
      final x = _K.scaleLeft + h * _K.pitch;
      final half = h % 4 == 0 ? _K.majorTick / 2 : _K.minorTick / 2;
      canvas.drawRect(
        Rect.fromLTWH(x - .5, _K.tickY - half, 1, half * 2),
        _fill,
      );
    }
    final left = _K.scaleLeft + sleep * _K.pitch,
        right = _K.scaleLeft + wake * _K.pitch;
    final band = Rect.fromLTWH(
      left,
      _K.tickY + _K.bandTop,
      math.max(0, right - left),
      _K.bandHeight,
    );
    if (band.width > 0) {
      // One unit gradient stretched over the band: no shader per frame.
      canvas.save();
      canvas.translate(band.left, band.top);
      canvas.scale(band.width, 1);
      canvas.drawRect(Rect.fromLTWH(0, 0, 1, band.height), _band);
      canvas.restore();
    }
    _fill.color = ink;
    for (var i = 0; i < 2; i++) {
      final x = i == 0 ? left : right, held = i == 0 ? sleepHeld : wakeHeld;
      final width = _K.handleWidth + 2 * held, grow = 3 * held;
      final bar = Rect.fromLTWH(
        x - width / 2,
        _K.tickY + _K.handleTop - grow,
        width,
        _K.handleHeight + grow * 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bar, Radius.circular(width / 2)),
        _fill,
      );
    }
  }

  @override
  bool shouldRepaint(_SleepPainter old) => false;
}
