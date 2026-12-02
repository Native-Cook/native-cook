import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FlameMotion;

/// Ember's launch: a full-screen orange that shrinks into a flame mascot, which blinks and looks
/// around, rises over an aurora while the welcome page comes in, then sinks and swells back into
/// the orange screen.
///
/// Port of Swift's `FlameMascotSplash`: an 8 s loop drawn on the whole window. A tap makes the
/// flame hop (26 pt over half a second) while the launch clock runs on. Without [autoPlay], and
/// under Reduce Motion, the welcome page holds (t = 4.5 s); Reduce Motion also drops the hop.
/// The checkbox tick is drawn as a path (Swift sets a "✓" glyph).
class FlameMascotSplash extends StatefulWidget {
  const FlameMascotSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (`% 8`) and switches touch off.
  final double? previewTime;

  @override
  State<FlameMascotSplash> createState() => FlameMascotSplashState();
}

class FlameMascotSplashState extends State<FlameMascotSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _FlamePainter(this, _frame);
  double _hopAt = -10;

  bool get _previewing => widget.previewTime != null;

  /// The loop time to draw.
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return _M.time(preview);
    return widget.autoPlay && !reducedMotion ? _M.time(now) : _M.restTime;
  }

  /// How far the flame is lifted by a tap, in points.
  double get hop {
    if (reducedMotion || _previewing) return 0;
    final age = now - _hopAt;
    return age > 0 && age < .5 ? 26 * math.sin(math.pi * age / .5) : 0;
  }

  bool get _hopping => now - _hopAt < .5;

  @override
  bool get moving =>
      !_previewing && !reducedMotion && (widget.autoPlay || _hopping);

  @override
  void onTick(double now, double dt) => _frame.value++;

  @override
  void onReducedMotion(bool reduced) => _frame.value++;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _frame.value++;

  @override
  void didUpdateWidget(FlameMascotSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  /// A tap: the flame hops.
  void sendHop() {
    if (reducedMotion || _previewing) return;
    _hopAt = now;
    HapticFeedback.lightImpact();
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    _painter.safeBottom = insets.bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Semantics(
        container: true,
        button: true,
        identifier: 'flame-mascot-splash',
        label:
            'Ember, a little flame. Welcome to Ember. Your streaks, kept warm. One small habit a day is enough to keep the fire going. I agree to the terms and the privacy notice. Send me a gentle nudge at 8 pm. Continue.',
        hint: 'Tap to make the flame hop.',
        onTap: sendHop,
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Hop'): sendHop,
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: sendHop,
          excludeFromSemantics: true,
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _painter),
          ),
        ),
      ),
    );
  }
}

const _background = Color(0xFFF3F4F8);
const _ink = Color(0xFF1A0E08);
const _copyInk = 0x16141A;

class _Blob {
  _Blob(this.x, this.y, double radius, int hex) {
    final (e, alphas) = _M.auroraProfile(radius);
    extent = e;
    shader = ui.Gradient.radial(
      Offset.zero,
      e,
      [for (final a in alphas) rgb(hex, a)],
      [for (var i = 0; i <= 128; i++) i / 128],
    );
  }

  final double x, y;
  late final double extent;
  late final Shader shader;
}

class _FlamePainter extends CustomPainter {
  _FlamePainter(this.state, Listenable frame) : super(repaint: frame);
  final FlameMascotSplashState state;
  double safeBottom = 0;

  final _stage = FlameStage();
  final _path = Path();
  final _mouth = Path();
  final _mouthMatrix = Float64List(16);
  final _fill = Paint();
  final _shaderPaint = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _tickStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = 2.4
    ..color = const Color(0xFFFFFFFF);

  static List<_Blob>? _aurora;
  static List<_Blob> get aurora => _aurora ??= [
    _Blob(.15, .05, 190, 0xFFBE8C),
    _Blob(.75, .02, 210, 0xD696FF),
    _Blob(.95, .3, 170, 0xA0CDFF),
    _Blob(.1, .35, 140, 0xFFDCB4),
  ];

  static final _body = ui.Gradient.linear(
    const Offset(0, .66),
    const Offset(0, -.82),
    const [Color(0xFFFF9B22), Color(0xFFFF7A12), Color(0xFFFF4E12)],
    const [0, .55, 1],
  );
  static final _core = ui.Gradient.radial(const Offset(0, .32), .42, [
    rgb(0xFFD65A, .75),
    rgb(0xFFD65A, 0),
  ]);
  static final _unitArc = Path()
    ..addArc(
      Rect.fromCircle(center: Offset.zero, radius: 1),
      25 * math.pi / 180,
      130 * math.pi / 180,
    );
  static final _tick = Path()
    ..moveTo(-5, .4)
    ..lineTo(-1.6, 3.8)
    ..lineTo(5, -3.6);

  @override
  void paint(Canvas canvas, Size size) {
    final t = state.time;
    final st = _stage;
    _M.stage(t, st);
    canvas.drawRect(Offset.zero & size, _fill..color = _background);
    final w = size.width, h = size.height;
    final cx = w / 2, fy = h * st.y - state.hop;

    if (st.page > 0) {
      _shaderPaint.color = Color.fromRGBO(255, 255, 255, st.page * .8);
      for (final blob in aurora) {
        _shaderPaint.shader = blob.shader;
        canvas
          ..save()
          ..translate(w * blob.x, h * blob.y)
          ..drawCircle(Offset.zero, blob.extent, _shaderPaint)
          ..restore();
      }
    }

    // The flame in its unit space.
    _M.flamePath(t, _path);
    _shaderPaint.color = const Color(0xFFFFFFFF);
    canvas
      ..save()
      ..translate(cx, fy)
      ..scale(st.size)
      ..translate(0, -.12)
      ..drawPath(_path, _shaderPaint..shader = _body)
      ..clipPath(_path)
      ..drawCircle(const Offset(0, .32), .42, _shaderPaint..shader = _core)
      ..restore();

    // The face, in screen points.
    final k =
        math.min(1.0, st.size / 150) * (st.page > 0 ? 1 + .2 * st.page : 1);
    final eyeR = 9 * k, gx = st.gaze * 3 * k;
    for (final side in const [-1.0, 1.0]) {
      final ex = cx + side * 22 * k, ey = fy - 3 * k;
      final eh = eyeR * (1 - .9 * st.blink);
      canvas.drawOval(
        Rect.fromLTRB(ex - eyeR, ey - eh, ex + eyeR, ey + eh),
        _fill..color = const Color(0xFFFFFFFF),
      );
      if (st.blink < .6) {
        canvas.drawCircle(
          Offset(ex + gx + side * 1.2 * k, ey + .5 * k),
          5.2 * k * (1 - st.blink),
          _fill..color = _ink,
        );
      }
    }
    _mouthMatrix
      ..fillRange(0, 16, 0)
      ..[0] = 9 * k
      ..[5] = 7 * k
      ..[10] = 1
      ..[15] = 1
      ..[12] = cx
      ..[13] = fy + 5 * k;
    _mouth
      ..reset()
      ..addPath(_unitArc, Offset.zero, matrix4: _mouthMatrix);
    canvas.drawPath(
      _mouth,
      _stroke
        ..color = _ink
        ..strokeWidth = 3.2 * k,
    );

    _copy(canvas, size, st.page);
  }

  static double _amount(double page, double delay) =>
      clamp01((page - delay) / (1 - delay));

  void _copy(Canvas canvas, Size size, double page) {
    final w = size.width, h = size.height;
    final header = _amount(page, 0);
    if (header > 0) {
      final top = h * .54 + 18 * (1 - header);
      final heading = textPainter(
        'Welcome to Ember',
        typeStyle(30, rgb(_copyInk), weight: FontWeight.w900, kerning: -.8),
        width: w - 64,
        align: TextAlign.center,
      );
      final sub = textPainter(
        'Your streaks, kept warm. One small habit a day is enough to keep the fire going.',
        typeStyle(16, rgb(_copyInk, .6), lineHeight: 22),
        width: w - 64,
        align: TextAlign.center,
      );
      paintGroup(
        canvas,
        Rect.fromLTWH(0, top - 10, w, heading.height + sub.height + 30),
        header,
        () {
          heading.paint(canvas, Offset(32, top));
          sub.paint(canvas, Offset(32, top + heading.height + 10));
        },
      );
    }

    final rowStyle = typeStyle(15, rgb(_copyInk, .75));
    final terms = textPainter(
      'I agree to the terms and the privacy notice',
      rowStyle,
      width: w - 84,
    );
    final nudge = textPainter(
      'Send me a gentle nudge at 8 pm',
      rowStyle,
      width: w - 84,
    );
    final row1H = math.max(24.0, terms.height);
    final row2H = math.max(24.0, nudge.height);
    final buttonTop = h - safeBottom - 14 - 58;
    final row2Top = buttonTop - 8 - 12 - row2H;
    final row1Top = row2Top - 12 - row1H;
    _row(canvas, w, terms, row1Top, row1H, _amount(page, .13));
    _row(canvas, w, nudge, row2Top, row2H, _amount(page, .26));

    final button = _amount(page, .39);
    if (button > 0) {
      final top = buttonTop + 18 * (1 - button);
      final rect = Rect.fromLTWH(24, top, w - 48, 58);
      paintGroup(canvas, rect.inflate(4), button, () {
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(rect, const Radius.circular(29)),
          _fill..color = rgb(_copyInk),
        );
        final label = textPainter(
          'Continue',
          typeStyle(17, const Color(0xFFFFFFFF), weight: FontWeight.w700),
          width: w - 48,
          align: TextAlign.center,
        );
        label.paint(canvas, Offset(24, top + (58 - label.height) / 2));
      });
    }
  }

  void _row(
    Canvas canvas,
    double w,
    TextPainter label,
    double top,
    double height,
    double amount,
  ) {
    if (amount <= 0) return;
    final y = top + 18 * (1 - amount);
    final boxTop = y + (height - 24) / 2;
    paintGroup(
      canvas,
      Rect.fromLTWH(20, y - 4, w - 40, height + 8),
      amount,
      () {
        final box = Rect.fromLTWH(24, boxTop, 24, 24);
        canvas
          ..drawRSuperellipse(
            RSuperellipse.fromRectAndRadius(box, const Radius.circular(7)),
            _fill..color = rgb(0xFF7A12),
          )
          ..save()
          ..translate(box.center.dx, box.center.dy)
          ..drawPath(_tick, _tickStroke)
          ..restore();
        label.paint(canvas, Offset(60, y + (height - label.height) / 2));
      },
    );
  }

  @override
  bool shouldRepaint(_FlamePainter old) => false;
}
