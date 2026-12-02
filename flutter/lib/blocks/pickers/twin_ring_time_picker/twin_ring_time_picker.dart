import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TwinRingTimePickerMotion;

/// Twin Ring Time Picker: an onboarding question, "When do you usually wake up?", answered on two
/// huge grey rings that peek in from the sides of the screen, hours on the left and minutes on the
/// right, their numerals riding the rims and blurring with distance and speed. A yellow gear between
/// them turns with the time; Continue swings the rings apart into a big "01 : 00 PM" with a sun glow.
///
/// [autoPlay]: a 9 s loop (08:30 → 09:00 → 01:00 PM, Continue, back to 08:30). Drag either half up or
/// down to turn its wheel (18° a step, a detent haptic per step; minutes carry into the hour), a
/// release springs to the nearest step; Continue opens the success state. 2 s after the last touch it
/// drifts home and the loop restarts. Reduce Motion: 08:30, still; touch works with no animation.
class TwinRingTimePicker extends StatefulWidget {
  const TwinRingTimePicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<TwinRingTimePicker> createState() => _TwinRingTimePickerState();
}

class _TwinRingTimePickerState extends State<TwinRingTimePicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = TwinRingTimePickerDriver();
  final _preview = TwinRingFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _TwinRingPainter(this, _repaint);
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;
  String _value = '';
  bool pressed = false;

  int? _pointer;
  bool _onButton = false;
  double _startY = 0;
  VelocityTracker? _velocity;

  TwinRingFrame get frame =>
      widget.previewTime != null ? _preview : driver.frame;

  double get unit => _size.width / 402;
  double get dy => (_size.height / unit - 874) / 2;

  /// The Continue button in design points.
  Rect get button => Rect.fromLTWH(
    27,
    math.min(751 + 2 * dy, _size.height / unit - _insets.bottom / unit - 64),
    349,
    64,
  );

  @override
  void initState() {
    super.initState();
    driver.onHaptic = (kind) {
      switch (kind) {
        case TwinRingHaptic.light:
          HapticFeedback.lightImpact();
        case TwinRingHaptic.selection:
          HapticFeedback.selectionClick();
        case TwinRingHaptic.rigid:
          HapticFeedback.heavyImpact();
        case TwinRingHaptic.success:
          HapticFeedback.mediumImpact();
      }
    };
    driver.configure(widget.autoPlay, false);
    _syncPreview();
  }

  void _syncPreview() {
    final p = widget.previewTime;
    if (p != null) _M.frame(p, _preview);
  }

  @override
  bool get moving => widget.previewTime == null && driver.moving;

  @override
  void didChangeDependencies() {
    driver.configure(widget.autoPlay, MediaQuery.disableAnimationsOf(context));
    super.didChangeDependencies();
    _present();
  }

  @override
  void didUpdateWidget(TwinRingTimePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    driver.configure(widget.autoPlay, reducedMotion);
    _syncPreview();
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    driver.tick(dt);
    _present();
  }

  void _present() {
    final f = frame;
    final h = _M.rounded(f.h).toInt(), m = _M.rounded(f.m).toInt();
    final v =
        '${_M.hourLabel(h)}:${_M.minuteLabel(m)} ${_M.meridiem(f.h) == 1 ? 'PM' : 'AM'}';
    if (v != _value && mounted) setState(() => _value = v);
    _repaint.value++;
  }

  @override
  void dispose() {
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  Offset _design(Offset p) => p / unit;

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = _design(e.localPosition);
    if (button.contains(p)) {
      _pointer = e.pointer;
      _onButton = true;
      pressed = true;
      _present();
      return;
    }
    if (p.dy < 255 + dy || p.dy > 735 + dy) return;
    _pointer = e.pointer;
    _onButton = false;
    _startY = p.dy;
    _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    driver.begin(p.dx < 201);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = _design(e.localPosition);
    if (_onButton) {
      final inside = button.inflate(20).contains(p);
      if (inside != pressed) {
        pressed = inside;
        _present();
      }
      return;
    }
    _velocity?.addPosition(e.timeStamp, p);
    driver.drag(p.dy - _startY);
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_onButton) {
      final go = pressed && e is! PointerCancelEvent;
      pressed = false;
      if (go) driver.confirm();
    } else {
      final v = e is PointerCancelEvent
          ? 0.0
          : _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
      driver.end(v);
    }
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final u = unit;
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _up,
                child: RepaintBoundary(
                  child: CustomPaint(painter: _painter, size: Size.infinite),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: (255 + dy) * u,
              width: _size.width,
              height: 480 * u,
              child: Semantics(
                container: true,
                label:
                    'Wake-up time. Drag left wheel for hours, right wheel for minutes.',
                value: _value,
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: button.left * u,
              top: button.top * u,
              width: button.width * u,
              height: button.height * u,
              child: Semantics(
                container: true,
                button: true,
                label: 'Continue',
                onTap: () {
                  driver.confirm();
                  _present();
                  wake();
                },
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TwinRingPainter extends CustomPainter {
  _TwinRingPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final _TwinRingTimePickerState state;

  static const _onest = 'TwinRingTimePickerOnestExtraBold';
  static const _inter = 'TwinRingTimePickerInterTightSemiBold';
  static const _noKern = [
    ui.FontFeature.disable('kern'),
    ui.FontFeature.disable('liga'),
  ];
  static const _glyphStyle = TextStyle(
    fontFamily: _onest,
    fontSize: 56,
    color: Color(0xFFFFFFFF),
    fontFeatures: _noKern,
  );
  static const _colors = [0x0B0B0B, 0xA8A8A8, 0xC9C9C9, 0xDDDDDD];

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _ticks = Float32List(400);
  final _pinion = Path();
  final _arrow = Path();
  double _pinionOpen = -1;

  void dispose() {}

  static Color _blend(int a, int b, double k) {
    int ch(int s) =>
        _M.mix(((a >> s) & 255) * 1.0, ((b >> s) & 255) * 1.0, k).round();
    return Color.fromARGB(255, ch(16), ch(8), ch(0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final st = state;
    final f = st.frame;
    final s = st.unit, d = st.dy;
    final o = f.open.clamp(0.0, 1.0);
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = _blend(0xEEEDEB, 0xF3ECDF, o),
    );
    canvas.save();
    canvas.scale(s);
    _base(canvas, f, s, d, o);
    _title(canvas, s);
    for (var i = 0; i < 18; i++) {
      _numeral(canvas, i ~/ 9, i % 9 - 4, f, d);
    }
    canvas.save();
    canvas.translate(0, d);
    _foreground(canvas, f, o);
    canvas.restore();
    _meridiem(canvas, f.ampm, o, d, s);
    _button(canvas, f);
    canvas.restore();
  }

  void _base(Canvas c, TwinRingFrame f, double s, double d, double o) {
    final backY = math.max(67.0, state._insets.top / s + 8);
    c.drawOval(Rect.fromLTWH(23, backY, 44, 44), _fill..color = rgb(0xE2E2E2));
    _arrow
      ..reset()
      ..moveTo(36 + 17, backY + 15 + 7)
      ..lineTo(36 + 1.5, backY + 15 + 7)
      ..moveTo(36 + 7, backY + 15 + 1)
      ..lineTo(36 + 1, backY + 15 + 7)
      ..lineTo(36 + 7, backY + 15 + 13);
    c.drawPath(
      _arrow,
      _round
        ..color = rgb(0x0B0B0B)
        ..strokeWidth = 2,
    );
    c.drawRRect(
      RRect.fromLTRBR(
        111,
        backY + 16,
        291,
        backY + 28,
        const Radius.circular(6),
      ),
      _fill..color = rgb(0xD6D6D6),
    );
    c.drawRRect(
      RRect.fromLTRBR(
        111,
        backY + 16,
        111 + 41 + 23 * f.fill,
        backY + 28,
        const Radius.circular(6),
      ),
      _fill..color = rgb(0x0B0B0B),
    );
    c.save();
    c.translate(0, d);
    final spread = 36 * math.max(f.open, 0.0);
    for (var side = 0; side < 2; side++) {
      final cx = side == 0 ? -44.0 - spread : 446.0 + spread;
      c.drawCircle(
        Offset(cx, 495),
        226,
        _stroke
          ..color = rgb(state.driver.held == side + 1 ? 0xCACACA : 0xD4D4D4)
          ..strokeWidth = 38,
      );
      final turn = (side == 0 ? f.h : -f.m) * math.pi / 10;
      for (var i = 0; i < 100; i++) {
        final a = i * math.pi / 50 + turn, len = i % 5 == 0 ? 12.0 : 6.0;
        final ca = math.cos(a), sa = math.sin(a);
        _ticks[i * 4] = cx + ca * 207;
        _ticks[i * 4 + 1] = 495 + sa * 207;
        _ticks[i * 4 + 2] = cx + ca * (207 + len);
        _ticks[i * 4 + 3] = 495 + sa * (207 + len);
      }
      c.drawRawPoints(
        ui.PointMode.lines,
        _ticks,
        _stroke
          ..color = rgb(0xB8B8B8)
          ..strokeWidth = 1.5,
      );
      if (f.flash > .001) {
        final mesh = math.atan2(
          442.0 - 495,
          201.0 - (side == 0 ? -44.0 : 446.0),
        );
        const r = 243.0;
        c.drawArc(
          Rect.fromCircle(center: Offset(cx, 495), radius: r),
          mesh - 7 / r,
          14 / r,
          false,
          _round
            ..color = rgb(0xBEBEBE, f.flash)
            ..strokeWidth = 4,
        );
      }
    }
    if (o < .999) {
      c.drawLine(
        const Offset(201, 487),
        const Offset(201, 503),
        _stroke
          ..color = rgb(0xC6C6C6, 1 - o)
          ..strokeWidth = 1,
      );
    }
    c.restore();
  }

  void _title(Canvas c, double s) {
    final p = textPainter(
      'When do you usually\nwake up?',
      TextStyle(
        fontFamily: _inter,
        fontSize: 29.5,
        color: rgb(0x0B0B0B),
        letterSpacing: -1 / s,
        height: 33 / 29.5,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      width: 402,
      align: TextAlign.center,
    );
    final cy = math.max(156.0, state._insets.top / s + 100) + 33;
    p.paint(c, Offset(0, cy - p.height / 2));
  }

  void _numeral(Canvas c, int side, int slot, TwinRingFrame f, double d) {
    final value = side == 0 ? f.h : f.m;
    final v = _M.rounded(value).toInt() + slot;
    final k = v - value, a = k.abs();
    final scale = a < 1
        ? _M.mix(1, .84, a)
        : a < 2
        ? _M.mix(.84, .74, a - 1)
        : a < 3
        ? _M.mix(.74, .66, a - 2)
        : .66;
    final blur = a < 1
        ? 0.0
        : a < 2
        ? _M.mix(0, 1.5, a - 1)
        : a < 3
        ? _M.mix(1.5, 4, a - 2)
        : 4.0;
    final open = f.open.clamp(0.0, 1.0);
    final double alpha =
        (a < 3.3 ? 1.0 : 1 - _M.seg(a, 3.3, 3.9)) *
        (1 - math.min(a, 1) > .5 ? 1 : 1 - open);
    if (alpha <= .001) return;
    final angle = side == 0
        ? -k * 18 * math.pi / 180
        : math.pi + k * 18 * math.pi / 180;
    final radius = side == 0 ? 155.0 : 150.0;
    final spread = 36 * math.max(f.open, 0.0);
    final cx = side == 0 ? -44.0 - spread : 446.0 + spread;
    final x = cx + math.cos(angle) * radius,
        y = 495 + math.sin(angle) * radius + d;
    final rotation = side == 0 ? angle : angle - math.pi;
    final focus = 1 + .28 * open;
    final total = scale * _M.mix(1, focus, 1 - math.min(a, 1));
    final ci = math.min(a.toInt(), 2);
    final tint = _blend(_colors[ci], _colors[ci + 1], math.min(a, 3.0) - ci);
    final speed = side == 0 ? f.hSpeed : f.mSpeed;
    final sx = blur, sy = blur + math.min(14, speed * 2.4);
    final label = side == 0 ? _M.hourLabel(v) : _M.minuteLabel(v);
    final p = textPainter(label, _glyphStyle);
    final base = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    c.save();
    c.translate(x, y);
    c.rotate(rotation);
    c.scale(total);
    _layer
      ..colorFilter = ColorFilter.mode(
        tint.withValues(alpha: alpha),
        BlendMode.srcIn,
      )
      ..imageFilter = sx > .01 || sy > .01
          ? ui.ImageFilter.blur(
              sigmaX: sx,
              sigmaY: sy,
              tileMode: TileMode.decal,
            )
          : null;
    c.saveLayer(
      Rect.fromLTRB(-90 - 3 * sx, -76 - 3 * sy, 90 + 3 * sx, 76 + 3 * sy),
      _layer,
    );
    p.paint(c, Offset(-p.width / 2, 20 - base));
    c.restore();
    c.restore();
  }

  void _foreground(Canvas c, TwinRingFrame f, double o) {
    _fill.color = rgb(0x0B0B0B);
    c.drawCircle(const Offset(201, 489), 4.5, _fill);
    c.drawCircle(const Offset(201, 506), 4.5, _fill);
    final stalk = 1 - _M.seg(o, 0, .3);
    if (stalk > .001) {
      c.drawLine(
        const Offset(201, 465),
        const Offset(201, 481),
        _stroke
          ..color = rgb(0xF5B400, stalk)
          ..strokeWidth = 1,
      );
    }
    if (o != _pinionOpen) {
      _pinionOpen = o;
      _pinion.reset();
      for (var i = 0; i <= 120; i++) {
        final t = i / 120 * 2 * math.pi;
        final r =
            _M.mix(25, 32, o) *
            (1 - (1 - o) * .26 * (.5 - .5 * math.cos(4 * t)));
        if (i == 0) {
          _pinion.moveTo(math.cos(t) * r, math.sin(t) * r);
        } else {
          _pinion.lineTo(math.cos(t) * r, math.sin(t) * r);
        }
      }
      _pinion.close();
    }
    c.save();
    c.translate(201, 442 - 42 * (1 - math.pow(1 - o, 3)) - 3 * f.kick);
    c.rotate(90 * (f.m - 6 - (f.h - 8)) * math.pi / 180);
    c.scale(1 + .25 * f.kick);
    final glow = .35 * _M.seg(o, .3, 1);
    if (glow > .001) {
      c.drawCircle(
        Offset.zero,
        46,
        _fill
          ..color = rgb(0xF5B400, glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }
    c.save();
    c.translate(0, 1);
    c.drawPath(
      _pinion,
      _fill
        ..color = rgb(0x8A6400, .18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
    );
    c.restore();
    _fill.maskFilter = null;
    final k = _M.seg(f.h, 11.5, 12.5) * (f.h < 20 ? 1 : 0);
    c.drawPath(_pinion, _fill..color = _blend(0xF5B400, 0xF29A1E, k));
    c.drawPath(
      _pinion,
      _stroke
        ..color = rgb(0xFFD24A, .6)
        ..strokeWidth = 1,
    );
    final dot = 1 - _M.seg(o, 0, .4);
    if (dot > .001) {
      c.drawCircle(const Offset(19, 0), 1.5, _fill..color = rgb(0xC98F00, dot));
    }
    c.restore();
  }

  void _meridiem(Canvas c, double k, double open, double d, double s) {
    final opacity = _M.seg(k, .3, .7);
    final a = open < .4 ? 1 - _M.seg(open, 0, .15) : _M.seg(open, .55, .9);
    if (a <= .001) return;
    final x = open > .4 ? 184.0 : 338.0, y = open > .4 ? 535.0 : 483.0;
    final style = TextStyle(
      fontFamily: _onest,
      fontSize: 23,
      color: rgb(0x0B0B0B),
      letterSpacing: -.5 / s,
    );
    void label(String text, double dy, double alpha) {
      if (alpha <= .001) return;
      final p = textPainter(text, style);
      final o = Offset(x, y + d + dy);
      if (alpha < .999) {
        c.saveLayer(
          o & p.size,
          _layer
            ..colorFilter = null
            ..imageFilter = null
            ..color = Color.fromRGBO(255, 255, 255, alpha),
        );
        p.paint(c, o);
        c.restore();
        _layer.color = const Color(0xFFFFFFFF);
      } else {
        p.paint(c, o);
      }
    }

    label('AM', 12 * k, (1 - opacity) * a);
    label('PM', -12 * (1 - k), opacity * a);
  }

  void _button(Canvas c, TwinRingFrame f) {
    final r = state.button;
    c.save();
    if (f.cta != 1) {
      c.translate(r.center.dx, r.center.dy);
      c.scale(f.cta);
      c.translate(-r.center.dx, -r.center.dy);
    }
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(22)),
      _fill..color = rgb(state.pressed ? 0xB23500 : 0xC93C00),
    );
    final p = textPainter(
      'Continue',
      const TextStyle(
        fontFamily: _inter,
        fontSize: 20,
        color: Color(0xFFFFFBF8),
      ),
    );
    p.paint(c, Offset(r.left + 18, r.center.dy - p.height / 2));
    final ax = r.right - 18 - 24, ay = r.center.dy - 7;
    _arrow
      ..reset()
      ..moveTo(ax + 1.5, ay + 7)
      ..lineTo(ax + 22, ay + 7)
      ..moveTo(ax + 16, ay + 1.5)
      ..lineTo(ax + 22, ay + 7)
      ..lineTo(ax + 16, ay + 12.5);
    c.drawPath(
      _arrow,
      _round
        ..color = const Color(0xFFFFFBF8)
        ..strokeWidth = 2.5,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _TwinRingPainter oldDelegate) => false;
}
