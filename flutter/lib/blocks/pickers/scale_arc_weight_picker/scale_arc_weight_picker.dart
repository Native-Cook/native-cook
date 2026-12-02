import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ScaleArcWeightMetrics;

/// A target-weight picker shaped like the window of a bathroom scale. A card holds a kg / lbs switch,
/// today's weight and the target in two boxes, and at the bottom the top of a large white dial with
/// ticks and numbers under a fixed green needle. Dragging the dial turns it with weight: it coasts,
/// settles on a whole unit, and the needle swings. A wash over the ticks spans from today's weight to
/// the target, green for a gain and amber for a loss.
///
/// [autoPlay] turns the dial up six units, down twelve, on below today's weight and back in an 8 s
/// loop. A touch takes over; 2 s after the last touch it goes back to kilograms and the first target
/// and the loop starts over. Reduce Motion: no loop, every change is a jump.
class ScaleArcWeightPicker extends StatefulWidget {
  const ScaleArcWeightPicker({
    super.key,
    this.title = 'Your Target Weight',
    this.message =
        'Set a target weight to personalize your health\nand progress journey.',
    this.current = 60,
    this.target = 70,
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
  });

  final String title, message;

  /// Today's weight and the first target, in kilograms.
  final int current, target;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the target and whether it is in pounds whenever it changes.
  final void Function(int value, bool pounds)? onChange;

  static const double loop = ScaleArcWeightMetrics.loop;

  @override
  State<ScaleArcWeightPicker> createState() => ScaleArcWeightPickerState();
}

class ScaleArcWeightPickerState extends State<ScaleArcWeightPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  static final _films = <(int, int), ScaleArcWeightFilm>{};

  late ScaleArcWeightFilm _film;
  final live = ScaleArcWeightSim();
  final _repaint = ValueNotifier(0);
  late final _painter = _ScalePainter(this, _repaint);

  double _acc = 0;
  double? _seeked;

  /// The finger owns the dial, from the first touch until the loop starts over.
  bool owned = false;
  int _stage = 0;
  double _stageEnd = 0, _lastTouch = 0;

  int? _pointer;
  double _downX = 0;
  int _switchSide = -1;
  VelocityTracker? _tracker;

  int _reported = 0;
  bool _pounds = false;

  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get _filming => widget.previewTime != null || _auto && !owned;

  /// The simulation on screen.
  ScaleArcWeightSim get shown => _filming ? _film.sim : live;

  @override
  void initState() {
    super.initState();
    _setUp();
  }

  void _setUp() {
    _film = _films[(widget.current, widget.target)] ??= ScaleArcWeightFilm(
      widget.current,
      widget.target,
    );
    _film.restart();
    _seeked = null;
    live.reset(widget.current, widget.target);
    _present(report: false);
  }

  @override
  void didUpdateWidget(ScaleArcWeightPicker old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current || old.target != widget.target) {
      owned = false;
      _setUp();
    }
    _present();
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto && !owned || _pointer != null || live.active || owned && _auto);

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) live.settle();
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    _acc += math.min(dt, _M.longestFrame);
    if (_auto && !owned) {
      while (_acc >= _M.tick - 1e-9) {
        _film.step();
        _acc -= _M.tick;
      }
    } else {
      while (_acc >= _M.tick - 1e-9) {
        live.move(_M.tick);
        _acc -= _M.tick;
      }
      if (reducedMotion) live.settle();
      if (_auto && owned && _pointer == null) _resume(now);
    }
    _present();
  }

  /// Quiet for 2 s: back to kilograms, back to the first target, then the loop from its start.
  void _resume(double now) {
    if (_stage == 0 && now - _lastTouch >= _M.resumeAfter) {
      if (live.pounds) {
        live.convert(false);
        _stage = 1;
        _stageEnd = now + _M.convertTime;
      } else {
        live.glide(widget.target.toDouble(), _M.backTime);
        _stage = 2;
        _stageEnd = now + _M.backTime + .6;
      }
    } else if (_stage == 1 && now >= _stageEnd) {
      live.glide(widget.target.toDouble(), _M.backTime);
      _stage = 2;
      _stageEnd = now + _M.backTime + .6;
    } else if (_stage == 2 && now >= _stageEnd) {
      owned = false;
      _stage = 0;
      _film.restart();
      _acc = 0;
    }
  }

  void _present({bool report = true}) {
    final preview = widget.previewTime;
    if (preview != null && preview != _seeked) {
      _seeked = preview;
      _film.seek(preview);
    }
    final sim = shown;
    final value = sim.value.round();
    if (value != _reported || sim.pounds != _pounds) {
      if (report && sim.byHand && sim == live) {
        if (value % _M.longEvery == 0) {
          HapticFeedback.mediumImpact();
        } else {
          HapticFeedback.selectionClick();
        }
      }
      _reported = value;
      _pounds = sim.pounds;
      if (report) {
        widget.onChange?.call(value, sim.pounds);
        if (mounted) setState(() {});
      }
    }
    _repaint.value++;
  }

  /// A touch takes the dial over from the film, from the frame on screen.
  void _take() {
    if (widget.previewTime != null) return;
    if (_filming) live.copyFrom(_film.sim);
    owned = true;
    _stage = 0;
    _lastTouch = now;
  }

  void _afterAction() {
    if (reducedMotion) live.settle();
    _present();
    wake();
  }

  /// Turns the dial by one unit (the accessibility action).
  void nudge(int units) {
    _take();
    if (widget.previewTime != null) return;
    live.nudge(units.toDouble());
    _afterAction();
  }

  /// Shows the weights in pounds or kilograms.
  void convert(bool toPounds) {
    _take();
    if (widget.previewTime != null) return;
    HapticFeedback.selectionClick();
    live.convert(toPounds);
    _afterAction();
  }

  static final _switchRect = Rect.fromLTWH(
    _M.width / 2 - _M.switchW / 2,
    _M.switchY - 22,
    _M.switchW,
    44,
  );

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = e.localPosition;
    if (_switchRect.contains(p)) {
      _pointer = e.pointer;
      _switchSide = p.dx < _M.width / 2 ? 0 : 1;
      _take();
      wake();
      return;
    }
    if (p.dy < _M.dialY - 24) return;
    _pointer = e.pointer;
    _switchSide = -1;
    _downX = p.dx;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    _take();
    live.grab();
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _switchSide >= 0) return;
    _tracker?.addPosition(e.timeStamp, e.position);
    live.drag(e.localPosition.dx - _downX);
    _lastTouch = now;
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _lastTouch = now;
    if (_switchSide >= 0) {
      final side = _switchSide;
      _switchSide = -1;
      if (e is PointerUpEvent && _switchRect.contains(e.localPosition)) {
        convert(side == 1);
      }
      return;
    }
    final speed = e is PointerUpEvent
        ? (_tracker?.getVelocity().pixelsPerSecond.dx ?? 0)
        : 0.0;
    _tracker = null;
    live.release(speed);
    _afterAction();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = _pounds ? 'lbs' : 'kg';
    return SizedBox(
      width: _M.width,
      height: _M.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(painter: _painter),
            ),
          ),
          for (final side in const [0, 1])
            Positioned(
              left: _switchRect.left + side * _M.switchW / 2,
              top: _switchRect.top,
              width: _M.switchW / 2,
              height: 44,
              child: Semantics(
                container: true,
                button: true,
                selected: _pounds == (side == 1),
                label: side == 0 ? 'kg' : 'lbs',
                onTap: () => convert(side == 1),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            top: _M.dialY - 24,
            bottom: 0,
            child: Semantics(
              container: true,
              label: widget.title,
              value: '$_reported $unit',
              increasedValue: '${_reported + 1} $unit',
              decreasedValue: '${_reported - 1} $unit',
              onIncrease: () => nudge(1),
              onDecrease: () => nudge(-1),
            ),
          ),
        ],
      ),
    );
  }
}

// MARK: drawing

const _green = (24.0, 182.0, 60.0);
const _amber = (245.0, 166.0, 35.0);

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Green for a gain, amber for a loss.
Color _tone(double loss, double opacity) => Color.fromRGBO(
  _mix(_green.$1, _amber.$1, loss).round(),
  _mix(_green.$2, _amber.$2, loss).round(),
  _mix(_green.$3, _amber.$3, loss).round(),
  opacity,
);

/// An alpha in steps of 1/50, so painted text keeps hitting the painter cache.
double _q(double a) => (clamp01(a) * 50).round() / 50;

class _ScalePainter extends CustomPainter {
  _ScalePainter(this.state, Listenable repaint) : super(repaint: repaint);

  final ScaleArcWeightPickerState state;

  static const _ink = Color(0xFF1E1E1E);
  static const _leaf = Color(0xFF18B63C);
  static const _tickGrey = Color(0xFF9BA1A8);

  final _card = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.width, _M.height),
    const Radius.circular(_M.radius),
  );
  final _cardShadow = Paint()
    ..color = rgb(0x7a6fb0, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
  final _white = Paint()..color = const Color(0xFFFFFFFF);
  final _wash1 = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(_M.width, 0), [
      rgb(0xd9c4f4),
      rgb(0xbfeaf0),
    ]);
  final _wash2 = Paint()
    ..shader = ui.Gradient.linear(const Offset(0, 20), const Offset(0, 210), [
      const Color(0xFFFFFFFF),
      const Color(0x00FFFFFF),
    ]);
  final _fill = Paint();
  final _outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = _leaf;
  final _chevron = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _tickGrey;
  final _triangleStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeJoin = StrokeJoin.round
    ..color = _leaf;
  final _bandShadow = Paint()
    ..color = rgb(0x6a5fa8, .2)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  final _inner = Paint()..color = rgb(0xf1eefa);
  final _washFill = Paint();
  final _tick = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round;
  final _needle = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeCap = StrokeCap.round
    ..color = _leaf;
  final _path = Path();
  final _digitStyles = <int, TextStyle>{};
  final _numberStyles = <int, TextStyle>{};

  static const _center = Offset(_M.width / 2, _M.dialY + _M.dialR);

  /// The point [radius] from the dial's centre, [degrees] clockwise from straight up.
  static Offset _at(double degrees, double radius) {
    final a = degrees * math.pi / 180;
    return Offset(
      _center.dx + math.sin(a) * radius,
      _center.dy - math.cos(a) * radius,
    );
  }

  static void _paintCentered(
    Canvas canvas,
    TextPainter p,
    double x,
    double y,
  ) => p.paint(canvas, Offset(x - p.width / 2, y - p.height / 2));

  TextStyle _digit(double alpha) =>
      _digitStyles[(_q(alpha) * 50).round()] ??= typeStyle(
        18,
        _ink.withValues(alpha: _q(alpha)),
        weight: FontWeight.w600,
        tabular: true,
      );

  TextStyle _number(double alpha) => _numberStyles[(_q(alpha) * 50).round()] ??=
      typeStyle(13, rgb(0x6f757d, _q(alpha)));

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.shown;
    const width = _M.width, middle = width / 2;
    final unit = f.pounds ? 'lbs' : 'kg';
    // 0 when the target is above today's weight, 1 when it is below.
    final loss = clamp01((f.current - f.value) / .6 + .5);

    canvas
      ..save()
      ..translate(0, 14)
      ..drawRSuperellipse(_card, _cardShadow)
      ..restore()
      ..drawRSuperellipse(_card, _white)
      ..save()
      ..clipRSuperellipse(_card)
      ..drawRSuperellipse(_card, _wash1)
      ..drawRSuperellipse(_card, _wash2);

    _paintCentered(
      canvas,
      textPainter(
        state.widget.title,
        typeStyle(17, _ink, weight: FontWeight.w600),
      ),
      middle,
      _M.titleY,
    );
    final lines = state.widget.message.split('\n');
    final messageStyle = typeStyle(11, rgb(0x7a7f87));
    for (var n = 0; n < lines.length; n++) {
      _paintCentered(
        canvas,
        textPainter(lines[n], messageStyle),
        middle,
        _M.messageY + (n - (lines.length - 1) / 2) * 15,
      );
    }

    // The unit switch: a white capsule with a grey knob under the chosen unit.
    const half = _M.switchW / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(
          middle - half,
          _M.switchY - _M.switchH / 2,
          _M.switchW,
          _M.switchH,
        ),
        const Radius.circular(_M.switchH / 2),
      ),
      _white,
    );
    _fill.color = rgb(0xeef0f2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          middle - half + 3 + f.knob * (half - 3),
          _M.switchY - _M.switchH / 2 + 3,
          half - 3,
          _M.switchH - 6,
        ),
        const Radius.circular((_M.switchH - 6) / 2),
      ),
      _fill,
    );
    _paintCentered(
      canvas,
      textPainter(
        'kg',
        typeStyle(
          11,
          _ink.withValues(alpha: _q(_mix(.45, 1, clamp01(1 - f.knob)))),
          weight: FontWeight.w500,
        ),
      ),
      middle - half / 2 + 1.5,
      _M.switchY,
    );
    _paintCentered(
      canvas,
      textPainter(
        'lbs',
        typeStyle(
          11,
          _ink.withValues(alpha: _q(_mix(.45, 1, clamp01(f.knob)))),
          weight: FontWeight.w500,
        ),
      ),
      middle + half / 2 - 1.5,
      _M.switchY,
    );

    // The boxes: today's weight, a chevron, and the target, outlined, over the needle.
    _box(canvas, middle - _M.boxGap, f.current, false, 0);
    _box(canvas, middle, f.value, true, f.pulse);
    const cx = middle - _M.boxGap / 2;
    _path
      ..reset()
      ..moveTo(cx - 2.5, _M.boxY - 5)
      ..lineTo(cx + 2.5, _M.boxY)
      ..lineTo(cx - 2.5, _M.boxY + 5);
    canvas.drawPath(_path, _chevron);

    // How far the target is from today's weight.
    final gap = f.value.round() - f.current.round();
    final gapText =
        '${gap > 0
            ? '+'
            : gap < 0
            ? '−'
            : ''}${gap.abs()} $unit';
    final gapPainter = textPainter(
      gapText,
      typeStyle(13, _tone(loss, 1), weight: FontWeight.w600, tabular: true),
    );
    gapPainter.paint(
      canvas,
      Offset(middle + _M.boxW / 2 + 12, _M.boxY - gapPainter.height / 2),
    );

    final tip = _M.triangleY - 5 + f.bob;
    _path
      ..reset()
      ..moveTo(middle, tip)
      ..lineTo(middle + 6.5, tip + 10)
      ..lineTo(middle - 6.5, tip + 10)
      ..close();
    _fill.color = _leaf;
    canvas
      ..drawPath(_path, _fill)
      ..drawPath(_path, _triangleStroke);

    // The dial: a white band with a paler disc inside it, both far larger than the card.
    canvas
      ..drawCircle(_center.translate(0, -2), _M.dialR, _bandShadow)
      ..drawCircle(_center, _M.dialR, _white)
      ..drawCircle(_center, _M.dialR - _M.band, _inner);

    // The wash from today's weight to the needle, over the ticks.
    final start = math.min(
      math.max((f.current - f.value) * _M.pitch, -32.0),
      32.0,
    );
    if (start.abs() > .05) {
      const r1 = _M.dialR - 8, r2 = _M.dialR - 46;
      final a = (start - 90) * math.pi / 180;
      final sweep = -start * math.pi / 180;
      _path
        ..reset()
        ..moveTo(_at(start, r1).dx, _at(start, r1).dy)
        ..arcTo(Rect.fromCircle(center: _center, radius: r1), a, sweep, false)
        ..lineTo(_center.dx, _center.dy - r2)
        ..arcTo(
          Rect.fromCircle(center: _center, radius: r2),
          -math.pi / 2,
          -sweep,
          false,
        )
        ..close();
      _washFill.color = _tone(loss, .25);
      canvas.drawPath(_path, _washFill);
    }

    // Ticks and numbers turn round the dial's centre and fade out towards the card's sides.
    final first = (f.value - 12).ceil();
    for (var mark = first; mark <= first + 24; mark++) {
      final degrees = (mark - f.value) * _M.pitch;
      final opacity = clamp01((27 - degrees.abs()) / 5);
      if (opacity <= 0) continue;
      final long = mark % _M.longEvery == 0;
      _tick.color = _tickGrey.withValues(alpha: opacity);
      canvas.drawLine(
        _at(degrees, _M.dialR - 14),
        _at(degrees, _M.dialR - (long ? 40 : 30)),
        _tick,
      );
      if (long) {
        final place = _at(degrees, _M.dialR - 58);
        final p = textPainter('$mark', _number(opacity));
        canvas
          ..save()
          ..translate(place.dx, place.dy)
          ..rotate(degrees * math.pi / 180);
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        canvas.restore();
      }
    }

    canvas
      ..drawLine(_at(f.needle, _M.dialR), _at(f.needle, _M.dialR - 46), _needle)
      ..restore();
  }

  void _box(
    Canvas canvas,
    double x,
    double weight,
    bool outlined,
    double pulse,
  ) {
    canvas.save();
    if (outlined && pulse != 0) {
      canvas
        ..translate(x, _M.boxY)
        ..scale(1 + pulse)
        ..translate(-x, -_M.boxY);
    }
    final rect = Rect.fromCenter(
      center: Offset(x, _M.boxY),
      width: _M.boxW,
      height: _M.boxH,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(rect, const Radius.circular(11)),
      _white,
    );
    if (outlined) {
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          rect.deflate(.75),
          const Radius.circular(10.25),
        ),
        _outline,
      );
    }
    // The number rolls like a counter's wheel: most of the way through a unit it stands still.
    canvas.clipRect(
      Rect.fromLTRB(
        rect.left + 2,
        rect.top + 6,
        rect.right - 2,
        rect.bottom - 6,
      ),
    );
    final below = weight.floorToDouble();
    final rolled = smoothstep((weight - below - .2) / .6);
    for (var step = 0; step <= 1; step++) {
      final alpha = step == 0 ? 1 - rolled : rolled;
      if (_q(alpha) <= 0) continue;
      final p = textPainter('${below.toInt() + step}', _digit(alpha));
      _paintCentered(canvas, p, x, _M.boxY + (step - rolled) * 26);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScalePainter old) => old.state != state;
}
