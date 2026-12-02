import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = WalkRadiusDialMetrics;

/// A walking-distance question answered on a round map. A circle of full colour sits on a washed-out
/// street map; a handle on its right edge is pulled outward to give more minutes and pushed inward
/// to give fewer. The map zooms with the circle, so the circle always covers the ground the minutes
/// reach, and the number in the middle rolls from minute to minute. Tapping the map moves the edge
/// there. An invented street grid is drawn in code: there are no map tiles.
///
/// [autoPlay] is an 8 s loop: the handle is pulled out to the most minutes, pushed in to the fewest
/// and brought back to the first value; 2 s after a touch the dial returns to [initial] and the loop
/// starts again 0.9 s later. Reduce Motion: every change is a jump and nothing plays by itself.
class WalkRadiusDial extends StatefulWidget {
  const WalkRadiusDial({
    super.key,
    this.low = 4,
    this.high = 18,
    this.initial = 6,
    this.question = 'How far are you willing\nto walk?',
    this.unit = 'MIN',
    this.nextLabel = 'Next',
    this.autoPlay = true,
    this.previewTime,
    this.onChange,
    this.onNext,
  });

  /// The fewest and the most minutes; the circle is smallest and largest at these.
  final int low, high;

  /// The minutes shown at first.
  final int initial;
  final String question, unit, nextLabel;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with each minute the handle passes, and with the one it is released on.
  final ValueChanged<int>? onChange;

  /// Called with the chosen minutes when the button is tapped.
  final ValueChanged<int>? onNext;

  static const double loop = _K.loop;
  static const Size size = Size(_K.width, _K.height);

  @override
  State<WalkRadiusDial> createState() => _WalkRadiusDialState();
}

enum _Grip { none, handle, map, next }

class _WalkRadiusDialState extends State<WalkRadiusDial>
    with SingleTickerProviderStateMixin, EngineClock {
  late WalkRadiusDialModel _model = _make();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  int? _pointer;
  _Grip _grip = _Grip.none;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;
  int _announced = -1;

  /// The model, for tests.
  WalkRadiusDialModel get model => _model;

  bool get _preview => widget.previewTime != null;

  WalkRadiusDialModel _make() {
    final preview = widget.previewTime;
    if (preview != null) {
      return WalkRadiusDialModel.filmAt(
        preview,
        low: widget.low,
        high: widget.high,
        initial: widget.initial,
      );
    }
    final m = WalkRadiusDialModel(
      low: widget.low,
      high: widget.high,
      initial: widget.initial,
      reduced: reducedMotion,
    )..autoPlay = widget.autoPlay;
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
    _model.advanceTo(_model.clock + dt);
    _present();
  }

  void _present() {
    final m = _model;
    if (!_preview) {
      for (var i = 0; i < m.ticks; i++) {
        HapticFeedback.selectionClick();
      }
      for (var i = 0; i < m.impacts; i++) {
        HapticFeedback.lightImpact();
      }
      m
        ..ticks = 0
        ..impacts = 0;
      final changes = List.of(m.changes);
      m.changes.clear();
      for (final v in changes) {
        widget.onChange?.call(v);
      }
    }
    if (m.minutes != _announced) {
      _announced = m.minutes;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks) {
        setState(() {});
      }
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(WalkRadiusDial old) {
    super.didUpdateWidget(old);
    if (old.low != widget.low ||
        old.high != widget.high ||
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

  Offset get _center => const Offset(_K.width / 2, _K.dialY);

  Offset get _edge => _center + Offset(_model.radius.value(_model.clock), 0);

  static final Rect _nextRect = Rect.fromLTWH(
    0,
    _K.height - _K.buttonHeight,
    _K.width,
    _K.buttonHeight,
  );

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    final p = e.localPosition;
    final edge = _edge;
    if ((p.dx - edge.dx).abs() <= 32 && (p.dy - edge.dy).abs() <= 32) {
      _grip = _Grip.handle;
      _model.grab(_model.clock);
    } else if ((p - _center).distance <= _K.dial) {
      _grip = _Grip.map;
    } else if (_nextRect.contains(p)) {
      _grip = _Grip.next;
    } else {
      return;
    }
    _pointer = e.pointer;
    _start = p;
    _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    if (_grip == _Grip.handle) {
      _model.dragBy(e.localPosition.dx - _start.dx, _model.clock);
      _present();
      wake();
    }
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    final m = _model;
    switch (_grip) {
      case _Grip.handle:
        final v = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
        m.release(v, m.clock);
      case _Grip.map:
        if (!cancelled && (p - _start).distance < 10) {
          m.tapMap((p - _center).distance, m.clock);
        }
      case _Grip.next:
        if (!cancelled && _nextRect.contains(p)) _tapNext();
      case _Grip.none:
        break;
    }
    _grip = _Grip.none;
    _tracker = null;
    _present();
    wake();
  }

  void _tapNext() {
    _model.tapNext(_model.clock);
    widget.onNext?.call(_model.minutes);
  }

  void _adjust(int by) {
    _model.adjust(by, _model.clock);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model;
    final up = m.minutes < m.high, down = m.minutes > m.low;
    return Semantics(
      container: true,
      label: widget.question.replaceAll('\n', ' '),
      hint: 'Drag the handle on the circle to change the walking time',
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: (e) => _up(e, cancelled: true),
                child: CustomPaint(painter: _painter),
              ),
            ),
            Positioned(
              left: _K.width / 2 - _K.dial,
              top: _K.dialY - _K.dial,
              width: _K.dial * 2,
              height: _K.dial * 2,
              child: Semantics(
                label: 'Walking time',
                value: '${m.minutes} minutes',
                increasedValue: up ? '${m.minutes + 1} minutes' : null,
                decreasedValue: down ? '${m.minutes - 1} minutes' : null,
                onIncrease: up ? () => _adjust(1) : null,
                onDecrease: down ? () => _adjust(-1) : null,
              ),
            ),
            Positioned.fromRect(
              rect: _nextRect,
              child: Semantics(
                button: true,
                label: widget.nextLabel,
                onTap: () {
                  _tapNext();
                  _present();
                  wake();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// MARK: the map

/// The invented neighbourhood, in map units with the dial's centre at the origin: at zoom 1 the dial
/// shows 150 units to each side. Drawn tilted: avenues, streets, one boulevard, parks, a route, pins.
abstract final class _Map {
  static const double tilt = -24 * math.pi / 180;
  static const land = Color(0xFFF1EFE9);
  static const park = Color(0xFFA8D08D);
  static const plaza = Color(0xFFF3E7B8);
  static const route = Color(0xFFF29E4C);
  static const transit = Color(0xFF3B82F6);
  static const food = Color(0xFFF08A3C);
  static const veil = Color(0xA6AEB6C2);

  static const parks = [
    Rect.fromLTWH(-42.5, 10, 25, 28),
    Rect.fromLTWH(77.5, -38, 25, 28),
    Rect.fromLTWH(-102.5, -70, 25, 28),
    Rect.fromLTWH(17.5, 58, 55, 28),
    Rect.fromLTWH(-162.5, 90, 25, 28),
    Rect.fromLTWH(107.5, -134, 25, 28),
  ];
  static const plazas = [
    Rect.fromLTWH(17.5, -86, 25, 12),
    Rect.fromLTWH(-72.5, 74, 25, 12),
    Rect.fromLTWH(107.5, 26, 25, 12),
  ];
  static const route_ = [
    Offset(-190, 72),
    Offset(-45, 72),
    Offset(-45, 24),
    Offset(15, 24),
    Offset(15, -8),
    Offset(75, -8),
    Offset(75, -72),
    Offset(190, -72),
  ];
  static const transitPins = [
    Offset(-15, -24),
    Offset(45, 40),
    Offset(-75, 56),
    Offset(75, -56),
    Offset(15, -88),
    Offset(-45, -72),
    Offset(135, 8),
    Offset(-135, -8),
  ];
  static const foodPins = [
    Offset(-30, -16),
    Offset(30, 16),
    Offset(60, 48),
    Offset(-60, -48),
    Offset(90, 16),
    Offset(0, 80),
    Offset(30, -48),
    Offset(-120, 32),
    Offset(120, -88),
    Offset(-90, 96),
  ];

  static ui.Picture? _picture;

  /// The map at zoom 1, untilted, recorded once.
  static ui.Picture get picture => _picture ??= _record();

  static ui.Picture _record() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawRect(
      const Rect.fromLTWH(-260, -260, 520, 520),
      Paint()..color = land,
    );
    final narrow = Path(), wide = Path(), avenues = Path();
    for (var k = 0; k < 22; k++) {
      final y = -168.0 + 16.0 * k;
      final p = k % 4 == 1 ? wide : narrow;
      p
        ..moveTo(-190, y)
        ..lineTo(190, y);
    }
    for (var k = 0; k < 12; k++) {
      final x = -165.0 + 30.0 * k;
      avenues
        ..moveTo(x, -190)
        ..lineTo(x, 190);
    }
    Paint stroke(Color color, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = width;
    const white = Color(0xFFFFFFFF);
    c
      ..drawPath(narrow, stroke(white, 1.8))
      ..drawPath(wide, stroke(white, 3.4))
      ..drawPath(avenues, stroke(white, 3));
    for (final b in parks) {
      c.drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(2.5)),
        Paint()..color = park,
      );
    }
    for (final b in plazas) {
      c.drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(2.5)),
        Paint()..color = plaza,
      );
    }
    c.drawLine(
      const Offset(-190, 62),
      const Offset(190, -98),
      stroke(white, 5),
    );
    final r = Path()..addPolygon(route_, false);
    c.drawPath(
      r,
      stroke(route, 2)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final p in transitPins) {
      c
        ..drawCircle(p, 2.6, Paint()..color = transit)
        ..drawCircle(p, 1, Paint()..color = white);
    }
    for (final p in foodPins) {
      c.drawCircle(p, 2.1, Paint()..color = food);
    }
    return recorder.endRecording();
  }
}

// MARK: painting

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _WalkRadiusDialState state;

  static const _ink = Color(0xFF1E1E1E);
  static const _nextBar = Rect.fromLTWH(
    0,
    _K.height - _K.buttonHeight,
    _K.width,
    _K.buttonHeight,
  );
  static final _titleStyle = typeStyle(24, _ink, lineHeight: 24 * 1.193 + 3);
  static final _labelStyle = typeStyle(16, _white, weight: FontWeight.w700);
  static final _digitStyle = typeStyle(
    20,
    _white,
    weight: FontWeight.w700,
    tabular: true,
  );
  static final _unitStyle = typeStyle(
    10,
    rgb(0xFFFFFF, .9),
    weight: FontWeight.w600,
    kerning: 1.6,
  );
  static final _haloShader = ui.Gradient.radial(
    Offset.zero,
    _K.halo,
    [rgb(0x2E8FD0, .45), rgb(0x2E8FD0, 0)],
    [12 / _K.halo, 1],
  );
  final _clip = Path();
  static const _black = Color(0xFF1C1C1C);
  static const _white = Color(0xFFFFFFFF);
  final _fill = Paint();
  final _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..color = _white;
  final _ripple = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  final _chevron = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _chevronPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final w = state.widget, m = state._model, at = m.clock;
    final radius = m.radius.value(at);
    final press = clamp01(m.press.value(at));
    final ripple = m.ripple.value(at);
    const center = Offset(_K.width / 2, _K.dialY);
    final edge = center + Offset(radius, 0);

    // The question: 24 pt, centred in the top 68 pt, 3 pt between the lines.
    final title = textPainter(
      w.question,
      _titleStyle,
      width: _K.width,
      align: TextAlign.center,
      maxLines: 2,
    );
    title.paint(canvas, Offset(0, (_K.titleHeight - title.height) / 2));

    // The dial: the whole map under a veil, the same map in colour inside the circle, its edge.
    final zoom = m.zoomAt(radius);
    _clip
      ..reset()
      ..addOval(Rect.fromCircle(center: center, radius: _K.dial));
    canvas
      ..save()
      ..clipPath(_clip);
    _map(canvas, center, zoom);
    _clip
      ..reset()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas
      ..drawCircle(center, _K.dial, _fill..color = _Map.veil)
      ..restore()
      ..save()
      ..clipPath(_clip);
    _map(canvas, center, zoom);
    canvas
      ..restore()
      ..drawCircle(center, radius, _edge);

    _badge(canvas, center, m, radius, press);

    // The halo and the ripple at the handle.
    if (press > 0) {
      _fill
        ..shader = _haloShader
        ..color = rgb(0xFFFFFF, press);
      canvas
        ..save()
        ..translate(edge.dx, edge.dy)
        ..drawCircle(Offset.zero, _K.halo, _fill)
        ..restore();
      _fill
        ..shader = null
        ..color = _white;
    }
    if (ripple < 1) {
      _ripple.color = rgb(0x2E8FD0, .5 * (1 - ripple));
      canvas.drawCircle(edge, 18 + (_K.halo - 18) * ripple, _ripple);
    }

    // The handle: a capsule with two chevrons, blue and a little larger while held.
    final grow = 1 + .06 * press;
    canvas
      ..save()
      ..translate(edge.dx, edge.dy)
      ..scale(grow)
      ..translate(-edge.dx, -edge.dy)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: edge,
            width: _K.handleWidth,
            height: _K.handleHeight,
          ),
          const Radius.circular(_K.handleHeight / 2),
        ),
        _fill..color = Color.lerp(const Color(0xFF1F2A2E), _K.blue, press)!,
      );
    _chevron.color = Color.lerp(const Color(0xFF3EC6C0), _white, press)!;
    _chevronPath.reset();
    for (var side = -1.0; side <= 1; side += 2) {
      _chevronPath
        ..moveTo(edge.dx + side * 5, edge.dy - 4.5)
        ..lineTo(edge.dx + side * 9.5, edge.dy)
        ..lineTo(edge.dx + side * 5, edge.dy + 4.5);
    }
    canvas
      ..drawPath(_chevronPath, _chevron)
      ..restore();

    // Next: a dark bar that dips by 3 % when tapped.
    final pulse = m.nextPress.value(at);
    const bar = _nextBar;
    final dip = 1 - .03 * pulse, mid = bar.center;
    canvas
      ..save()
      ..translate(mid.dx, mid.dy)
      ..scale(dip)
      ..translate(-mid.dx, -mid.dy)
      ..drawRRect(
        RRect.fromRectAndRadius(bar, const Radius.circular(6)),
        _fill..color = _black,
      );
    final label = textPainter(w.nextLabel, _labelStyle);
    label.paint(canvas, mid - Offset(label.width / 2, label.height / 2));
    canvas.restore();
  }

  void _map(Canvas canvas, Offset center, double zoom) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(zoom)
      ..rotate(_Map.tilt)
      ..drawPicture(_Map.picture)
      ..restore();
  }

  /// The black disc in the middle. The number is a drum: half-way between two minutes the lower one
  /// has slid up and out while the higher one arrives from below.
  void _badge(
    Canvas canvas,
    Offset center,
    WalkRadiusDialModel m,
    double radius,
    double press,
  ) {
    final w = state.widget;
    final value = m
        .minutesAt(radius)
        .clamp(m.low.toDouble(), m.high.toDouble());
    final lower = value.floorToDouble();
    final turn = clamp01(
      (value - lower - (.5 - _K.rollWindow)) / (2 * _K.rollWindow),
    );
    _clip
      ..reset()
      ..addOval(Rect.fromCircle(center: center, radius: _K.badge / 2));
    canvas
      ..save()
      ..clipPath(_clip)
      ..drawCircle(center, _K.badge / 2, _fill..color = _black);
    canvas
      ..save()
      ..translate(center.dx, center.dy - 7 - 2 * press)
      ..scale(1 + .3 * press);
    _number(canvas, lower.toInt(), -turn * _K.rollTravel, 1 - turn);
    _number(canvas, lower.toInt() + 1, (1 - turn) * _K.rollTravel, turn);
    canvas.restore();
    final unit = textPainter(w.unit, _unitStyle);
    unit.paint(canvas, center + Offset(-unit.width / 2, 13 - unit.height / 2));
    canvas.restore();
  }

  final _fade = Paint();

  void _number(Canvas canvas, int n, double dy, double opacity) {
    if (opacity <= 0) return;
    final p = textPainter('$n', _digitStyle);
    final at = Offset(-p.width / 2, dy - p.height / 2);
    if (opacity >= .999) {
      p.paint(canvas, at);
      return;
    }
    canvas.saveLayer(
      Rect.fromLTWH(at.dx - 2, at.dy - 2, p.width + 4, p.height + 4),
      _fade..color = rgb(0xFFFFFF, opacity),
    );
    p.paint(canvas, at);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
