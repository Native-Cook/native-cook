import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show MoodCharacterDialMood, MoodCharacterDialFigure;

typedef _K = MoodCharacterDialMetrics;

/// A mood picker in two halves. On top, a pastel panel holds one large flat character per mood, laid out
/// as a carousel. Below, on a near-black panel, a title, a row of thin bars under a bell-shaped envelope
/// with a gradient needle in the middle, and a row of outlined chips.
///
/// A horizontal drag anywhere moves the chips 1:1, the bars (five a mood) under the fixed envelope and the
/// characters 340 pt a mood, while the panel's colour and the needle cross-fade (0.35 of the travel past
/// the ends). Release coasts 0.2 s of the finger's speed and snaps on a spring (220 / distance^0.75,
/// damping 0.74); a tap on a chip sends the dial there. The chip empties in 120 ms, fills in 200 ms on
/// landing, and the character dips 4 % and rings out. Characters breathe; the sleeper's z's rise.
/// [autoPlay]: an 8 s script (step, flick of three, step, glide home); after a touch it waits 2 s, goes
/// home and starts over. Reduce Motion: the dial jumps, the chip still fades, nothing breathes or plays.
class MoodCharacterDial extends StatefulWidget {
  const MoodCharacterDial({
    super.key,
    this.title = 'Select your\nweekend mood',
    this.moods = MoodCharacterDialMood.samples,
    this.initial = 1,
    this.autoPlay = true,
    this.onSelect,
    this.previewTime,
  });

  final String title;
  final List<MoodCharacterDialMood> moods;

  /// The mood selected at first, and the one the self-playing demo rests on.
  final int initial;
  final bool autoPlay;

  /// Called with the index of the mood the dial is sent to.
  final void Function(int index)? onSelect;

  /// Freezes the script at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _K.loop;

  @override
  State<MoodCharacterDial> createState() => _MoodCharacterDialState();
}

class _MoodCharacterDialState extends State<MoodCharacterDial>
    with SingleTickerProviderStateMixin, EngineClock {
  late MoodCharacterDialModel model;
  final script = MoodCharacterDialScript();
  final _repaint = ValueNotifier(0);
  late final _painter = _MoodCharacterDialPainter(this, _repaint);

  /// What the painter draws: the dial, the chip's fill, the clock of breathing and the landing's squash.
  double p = 0, fillValue = 1, seconds = 0, squash = 0;
  double _began = 0;
  int _shown = -1;

  double _width = _K.design;
  Offset _origin = Offset.zero;
  int? _pointer;
  Offset _down = Offset.zero;
  VelocityTracker? _velocity;

  int get _home => widget.moods.isEmpty
      ? 0
      : widget.initial.clamp(0, widget.moods.length - 1);
  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.moods.length > 1;
  bool get _pinned => widget.previewTime != null;

  @override
  bool get moving =>
      !_pinned &&
      (!reducedMotion ||
          script.running ||
          model.dragging ||
          model.pos.active(now) ||
          model.fill.active(now) ||
          model.moving);

  @override
  void initState() {
    super.initState();
    _reset();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    model.measure(_textWidths());
    _frame();
  }

  static final _chipMeasure = typeStyle(
    _K.chipFont,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w300,
  );

  List<double> _textWidths() => [
    for (final m in widget.moods) textPainter(m.name, _chipMeasure).width,
  ];

  void _reset() {
    model = MoodCharacterDialModel(widget.moods.length, _home)
      ..onSelect = widget.onSelect
      ..measure(_textWidths())
      ..reset();
    _began = now;
    script.stop();
    if (_auto) script.start(now);
    _frame();
  }

  @override
  void didUpdateWidget(MoodCharacterDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moods != widget.moods ||
        oldWidget.initial != widget.initial) {
      _reset();
    } else {
      model.onSelect = widget.onSelect;
      if (_auto && !script.running) script.start(now);
      if (!_auto) script.stop();
      _frame();
    }
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (_auto && !script.running) script.start(now);
    if (!_auto) script.stop();
    _frame();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    script.advance(now, model);
    model.step(now);
    if (model.tick) HapticFeedback.selectionClick();
    _frame();
  }

  void _frame() {
    final t = widget.previewTime;
    if (t != null) {
      _film(t % _K.loop);
    } else {
      final n = now;
      p = model.pos.value(n);
      fillValue = model.fill.value(n);
      seconds = reducedMotion ? 0 : n - _began;
      squash = reducedMotion ? 0 : _squashAt(n - model.landed);
    }
    if (model.target != _shown && mounted)
      setState(() => _shown = model.target);
    _repaint.value++;
  }

  /// The script replayed from its start at 120 steps a second: the same model, no wall clock.
  void _film(double t) {
    final m = MoodCharacterDialModel(widget.moods.length, _home)
      ..widths = model.widths
      ..centres = model.centres
      ..reset();
    final s = MoodCharacterDialScript()..start(0);
    final steps = (t * 120).floor();
    for (var i = 0; i <= steps; i++) {
      final at = i / 120;
      s.advance(at, m);
      m.step(at);
    }
    s.advance(t, m);
    m.step(t);
    model = m..onSelect = widget.onSelect;
    p = m.pos.value(t);
    fillValue = m.fill.value(t);
    seconds = t;
    squash = _squashAt(t - m.landed);
  }

  /// The landing: a 4 % dip within 80 ms that rings out in about half a second.
  static double _squashAt(double t) => t <= 0 || t >= .6
      ? 0
      : .04 / .524 * math.exp(-7 * t) * math.sin(14.5 * t);

  // MARK: touch

  void _pointerDown(PointerDownEvent e) {
    if (_pinned || _pointer != null || widget.moods.isEmpty) return;
    final local = e.localPosition - _origin;
    if (local.dx < 0 ||
        local.dy < 0 ||
        local.dx > _width ||
        local.dy > _K.height)
      return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    model.touchDown(now);
    script.touched(now);
    _frame();
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    model.touchMove(now, e.localPosition.dx - _down.dx);
    _frame();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = e is PointerCancelEvent
        ? 0.0
        : _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
    final local = e.localPosition - _origin;
    final chip = model.dragged
        ? null
        : model.chipAt(now, local.dx, local.dy, _width);
    model.touchUp(now, v, chip, reduced: reducedMotion);
    script.touched(now);
    _velocity = null;
    _frame();
    wake();
  }

  void _select(int i) {
    if (_pinned) return;
    model.select(now, i, reduced: reducedMotion);
    script.touched(now);
    _frame();
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      _width = math.min(size.width, _K.maxWidth);
      _origin = Offset(
        (size.width - _width) / 2,
        (size.height - _K.height) / 2,
      );
      final moods = widget.moods;
      final shown = moods.isEmpty
          ? ''
          : moods[_shown.clamp(0, moods.length - 1)].name;
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: _pointerUp,
        onPointerCancel: _pointerUp,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
            Positioned(
              left: _origin.dx,
              top: _origin.dy + _K.titleY - 40,
              width: _width,
              height: 80,
              child: Semantics(
                header: true,
                label: widget.title.replaceAll('\n', ' '),
                child: const SizedBox(),
              ),
            ),
            Positioned(
              left: _origin.dx,
              top: _origin.dy + _K.chipsY - _K.chipH / 2,
              width: _width,
              height: _K.chipH,
              child: Semantics(
                slider: true,
                label: 'Mood',
                value: shown,
                increasedValue: moods.isEmpty
                    ? ''
                    : moods[math.min(moods.length - 1, _shown + 1)].name,
                decreasedValue: moods.isEmpty
                    ? ''
                    : moods[math.max(0, _shown - 1)].name,
                onIncrease: () =>
                    _select(math.min(moods.length - 1, _shown + 1)),
                onDecrease: () => _select(math.max(0, _shown - 1)),
                child: const SizedBox.expand(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _MoodCharacterDialPainter extends CustomPainter {
  _MoodCharacterDialPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final _MoodCharacterDialState state;

  static const _ink = Color(0xFF2b1b17);
  static const _blush = Color(0x99ff8fa0);
  static const _rose = Color(0xFFe8384f);

  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _z = Path();
  final _needle = <(int, int), Shader>{};
  final _chips = <int, Shader>{};

  static final _title = TextStyle(
    fontFamily: '.AppleSystemUIFontSerif',
    fontFamilyFallback: const ['New York', 'Georgia', 'serif'],
    fontSize: 30,
    fontWeight: FontWeight.w700,
    color: const Color(0xFFFFFFFF),
  );
  static final _chipStyles = <int, TextStyle>{};

  static Color _blend(int a, int b, double t) {
    double ch(int shift) =>
        (((a >> shift) & 255) +
            ((((b >> shift) & 255) - ((a >> shift) & 255)) * t)) /
        255;
    return Color.from(alpha: 1, red: ch(16), green: ch(8), blue: ch(0));
  }

  Color _tone(int Function(MoodCharacterDialMood) key, double p) {
    final moods = state.widget.moods;
    if (moods.length < 2)
      return Color(0xFF000000 | (moods.isEmpty ? 0 : key(moods.first)));
    final i = p.floor().clamp(0, moods.length - 2);
    return _blend(key(moods[i]), key(moods[i + 1]), clamp01(p - i));
  }

  // The characters' shapes, made once.
  static Path _lumps(double count, double depth, double turn) {
    final path = Path();
    for (var step = 0; step < 96; step++) {
      final angle = step / 96 * 2 * math.pi;
      final r = 165 * (1 + depth * math.sin(count * angle + turn));
      final x = math.cos(angle) * r, y = math.sin(angle) * r;
      step == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path..close();
  }

  static RRect _block(double w, double h, double r) =>
      RRect.fromLTRBR(-w / 2, -165, w / 2, -165 + h, Radius.circular(r));

  static Path _sparkle(double x, double y, double s) => Path()
    ..moveTo(x, y - s)
    ..quadraticBezierTo(x, y, x + s, y)
    ..quadraticBezierTo(x, y, x, y + s)
    ..quadraticBezierTo(x, y, x - s, y)
    ..quadraticBezierTo(x, y, x, y - s);

  static Path _heart(double x, double y, double s) => Path()
    ..moveTo(x, y + s * .9)
    ..cubicTo(x - s * .5, y + s * .55, x - s, y + s * .15, x - s, y - s * .2)
    ..cubicTo(x - s, y - s * .75, x - s * .3, y - s * .9, x, y - s * .45)
    ..cubicTo(x + s * .3, y - s * .9, x + s, y - s * .75, x + s, y - s * .2)
    ..cubicTo(x + s, y + s * .15, x + s * .5, y + s * .55, x, y + s * .9);

  static final _joyful = _lumps(6, .045, 0),
      _sleepy = _lumps(1, 0, 0),
      _recovery = _lumps(4, .06, .6);
  static final _foodie = _lumps(3, .07, 0),
      _nostalgic = _lumps(5, .05, .3),
      _scrolling = _lumps(8, .04, 0);
  static final _sparkles = Path()
    ..addPath(_sparkle(92, -118, 15), Offset.zero)
    ..addPath(_sparkle(116, -88, 8), Offset.zero);
  static final _bagHeart = _heart(0, 30, 26);
  static final _grin = Path()
    ..moveTo(-28, -36)
    ..lineTo(28, -36)
    ..quadraticBezierTo(0, 14, -28, -36)
    ..close();
  static final _lidAsleep = Path()
    ..moveTo(-19, -80)
    ..quadraticBezierTo(0, -60, 19, -80);
  static final _lidSmiling = Path()
    ..moveTo(-19, -70)
    ..quadraticBezierTo(0, -98, 19, -70);
  static final _smile = Path()
    ..moveTo(-22, -32)
    ..quadraticBezierTo(0, -8, 22, -32);
  static final _smirk = Path()
    ..moveTo(-14, -30)
    ..quadraticBezierTo(6, -14, 18, -34);

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    final moods = s.widget.moods;
    _fill.color = rgb(_K.panel);
    canvas.drawRect(Offset.zero & size, _fill);
    if (moods.isEmpty || s.model.widths.length != moods.length) return;
    final w = s._width, p = s.p;
    canvas.save();
    canvas.translate(s._origin.dx, s._origin.dy);
    canvas.clipRect(Rect.fromLTWH(0, 0, w, _K.height));
    _stage(canvas, w, p);
    final title = textPainter(s.widget.title, _title, align: TextAlign.center);
    title.paint(
      canvas,
      Offset(w / 2 - title.width / 2, _K.titleY - title.height / 2),
    );
    canvas.save();
    canvas.translate(0, _K.barsY - _K.barsH / 2);
    _bars(canvas, w, p);
    canvas.restore();
    _chipRow(canvas, w, p);
    canvas.restore();
  }

  void _stage(Canvas canvas, double w, double p) {
    final s = state, moods = s.widget.moods;
    final card = RRect.fromLTRBR(
      _K.cardInset,
      0,
      w - _K.cardInset,
      _K.cardH,
      const Radius.circular(_K.cardRadius),
    );
    canvas.save();
    canvas.clipRRect(card);
    _fill.color = _tone((m) => m.stage, p);
    canvas.drawRect(card.outerRect, _fill);
    final scale = w / _K.design;
    final breath = .012 * math.sin(2 * math.pi * s.seconds / _K.breathTime);
    for (var i = 0; i < moods.length; i++) {
      if ((i - p).abs() >= 1.7) continue;
      final press = (i == s.model.target ? s.squash : 0) - breath;
      canvas.save();
      canvas.translate(w / 2 + (i - p) * _K.figureStep * scale, _K.cardH);
      canvas.scale(scale * (1 + press), scale * (1 - press));
      canvas.translate(0, -_K.figureRise);
      _character(canvas, moods[i], s.seconds, clamp01(1 - (i - p).abs() * 1.5));
      canvas.restore();
    }
    canvas.restore();
  }

  void _bars(Canvas canvas, double w, double p) {
    final middle = w / 2, base = _K.barsH - _K.needleDrop;
    final shift = p * _K.barsPerMood;
    final part = shift - shift.floorToDouble();
    for (var k = -_K.barsAside - 1; k <= _K.barsAside + 1; k++) {
      final x = (k - part) * _K.barGap;
      if (x.abs() > _K.barsAside * _K.barGap + .5) continue;
      final bell = math.exp(-math.pow(x / _K.bellWidth, 2));
      final h = _K.barLow + (_K.barHigh - _K.barLow) * bell;
      _fill.color = rgb(0xFFFFFF, .05 + .4 * bell);
      canvas.drawRRect(
        RRect.fromLTRBR(
          middle + x - 1,
          base - h,
          middle + x + 1,
          base,
          const Radius.circular(1),
        ),
        _fill,
      );
    }
    // The needle's gradient, cached on colours quantised to 1/64 of the way between two moods.
    final q = (p * 64).round();
    final from = _tone((m) => m.from, q / 64), to = _tone((m) => m.to, q / 64);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = _needle[(q, w.round())] ??= ui.Gradient.linear(
        Offset(middle, 0),
        Offset(middle, _K.barsH),
        [from, to],
      );
    if (_needle.length > 400) _needle.clear();
    canvas.drawRRect(
      RRect.fromLTRBR(
        middle - 1.5,
        0,
        middle + 1.5,
        _K.barsH,
        const Radius.circular(1.5),
      ),
      _fill,
    );
    _fill.shader = null;
  }

  void _chipRow(Canvas canvas, double w, double p) {
    final s = state, m = s.model, moods = s.widget.moods;
    final row = m.offset(p);
    for (var i = 0; i < moods.length; i++) {
      final cw = m.widths[i];
      final cx = w / 2 + m.centres[i] - row;
      if (cx + cw / 2 < 0 || cx - cw / 2 > w) continue;
      final fill = i == m.filled ? clamp01(s.fillValue) : 0.0;
      final rect = RRect.fromLTRBR(
        cx - cw / 2,
        _K.chipsY - _K.chipH / 2,
        cx + cw / 2,
        _K.chipsY + _K.chipH / 2,
        const Radius.circular(_K.chipH / 2),
      );
      if (fill > 0) {
        canvas.save();
        canvas.translate(rect.left, 0);
        _fill
          ..color = Color.fromRGBO(255, 255, 255, fill)
          ..shader = _chips[i * 10000 + cw.round()] ??= ui.Gradient.linear(
            Offset.zero,
            Offset(cw, 0),
            [
              Color(0xFF000000 | moods[i].from),
              Color(0xFF000000 | moods[i].to),
            ],
          );
        canvas.drawRRect(rect.shift(Offset(-rect.left, 0)), _fill);
        _fill.shader = null;
        canvas.restore();
      }
      if (fill < 1) {
        _line
          ..strokeWidth = 1
          ..color = rgb(0x5a6264, 1 - fill);
        canvas.drawRRect(rect.deflate(.5), _line);
        _line.strokeWidth = 5.5;
      }
      final k = (fill * 32).round();
      final style = _chipStyles[k] ??= typeStyle(
        _K.chipFont,
        _blend(0xffffff, _K.panel, k / 32),
        weight: FontWeight.w300,
      );
      final label = textPainter(moods[i].name, style, maxLines: 1);
      label.paint(
        canvas,
        Offset(cx - label.width / 2, _K.chipsY - label.height / 2),
      );
    }
  }

  // MARK: the characters, about the centre of their 330 pt body

  void _character(
    Canvas c,
    MoodCharacterDialMood mood,
    double seconds,
    double near,
  ) {
    _fill.color = Color(0xFF000000 | mood.body);
    switch (mood.figure) {
      case MoodCharacterDialFigure.joyful:
        c.drawPath(_joyful, _fill);
        _cheeks(c);
        _eyesClosed(c, _lidSmiling);
        _fill.color = _ink;
        c.drawPath(_grin, _fill);
        _line
          ..strokeWidth = 4
          ..color = _ink;
        c.drawPath(_grin, _line);
        _line.strokeWidth = 5.5;
        _fill.color = const Color(0xFFf26a5e);
        c.drawOval(const Rect.fromLTWH(-11, -24, 22, 11), _fill);
      case MoodCharacterDialFigure.sleepy:
        c.drawPath(_sleepy, _fill);
        _eyesClosed(c, _lidAsleep);
        _fill.color = _ink;
        c.drawOval(const Rect.fromLTWH(-14, -41, 28, 34), _fill);
        _fill.color = const Color(0xFFf26a5e);
        c.drawOval(const Rect.fromLTWH(-9, -21, 18, 12), _fill);
        // Three letters rise one after the other, growing and fading as they go.
        for (var letter = 0; letter < 3; letter++) {
          final u = (seconds / 2 + letter / 3) % 1;
          final size = 5 + 7 * u, x = 84 + 40 * u, y = -128 - 70 * u;
          _z
            ..reset()
            ..moveTo(x - size, y - size)
            ..lineTo(x + size, y - size)
            ..lineTo(x - size, y + size)
            ..lineTo(x + size, y + size);
          _line
            ..strokeWidth = size * .5
            ..color = rgb(0x2b3fd6, math.sin(math.pi * u) * near);
          c.drawPath(_z, _line);
        }
        _line.strokeWidth = 5.5;
      case MoodCharacterDialFigure.recovery:
        c.drawPath(_recovery, _fill);
        _fill.color = const Color(0xFFFFFFFF);
        c.drawRRect(
          RRect.fromLTRBR(-4.5, -143, 4.5, -113, const Radius.circular(3)),
          _fill,
        );
        c.drawRRect(
          RRect.fromLTRBR(-15, -132.5, 15, -123.5, const Radius.circular(3)),
          _fill,
        );
        _eyesClosed(c, _lidAsleep);
        _stroke(c, _smile);
      case MoodCharacterDialFigure.satisfied:
        c.drawRRect(_block(300, 360, 110), _fill);
        _cheeks(c);
        _eyesClosed(c, _lidSmiling);
        _stroke(c, _smile);
      case MoodCharacterDialFigure.foodie:
        c.drawPath(_foodie, _fill);
        _cheeks(c);
        _eyesOpen(c, 0, .5);
        _fill.color = _rose;
        c.drawOval(const Rect.fromLTWH(2, -25, 20, 18), _fill);
        _stroke(c, _smile);
      case MoodCharacterDialFigure.thoughtful:
        c.drawRRect(_block(290, 360, 145), _fill);
        _fill.color = const Color(0xFFFFFFFF);
        c.drawCircle(const Offset(92, -108), 7, _fill);
        c.drawCircle(const Offset(116, -138), 10, _fill);
        c.drawCircle(const Offset(146, -172), 14, _fill);
        _eyesOpen(c, .6, -.6);
        _flat(c);
      case MoodCharacterDialFigure.nostalgic:
        c.drawPath(_nostalgic, _fill);
        _fill.color = const Color(0xFFFFFFFF);
        c.drawPath(_sparkles, _fill);
        _eyesOpen(c, -.5, -.6);
        _stroke(c, _smirk);
      case MoodCharacterDialFigure.shopping:
        // A bag: two handles behind a rounded square, and a heart under the face.
        _line
          ..strokeWidth = 8
          ..color = _rose;
        for (final x in const [-32.0, 32.0]) {
          c.drawArc(
            Rect.fromCircle(center: Offset(x, -163), radius: 26),
            math.pi,
            math.pi,
            false,
            _line,
          );
        }
        _line.strokeWidth = 5.5;
        c.drawRRect(_block(280, 360, 44), _fill);
        _eyesClosed(c, _lidSmiling);
        _stroke(c, _smile);
        _fill.color = _rose;
        c.drawPath(_bagHeart, _fill);
      case MoodCharacterDialFigure.scrolling:
        c.drawPath(_scrolling, _fill);
        _eyesOpen(c, .8, .2);
        _flat(c);
        // A phone held up at the side, seen from the back.
        c.save();
        c.translate(100, -24);
        c.rotate(-10 * math.pi / 180);
        _fill.color = const Color(0xFF1e1e24);
        c.drawRRect(
          RRect.fromLTRBR(-23, -39, 23, 39, const Radius.circular(10)),
          _fill,
        );
        _fill.color = const Color(0xFF3a3a44);
        c.drawOval(const Rect.fromLTWH(-15, -31, 13, 13), _fill);
        c.restore();
    }
  }

  void _stroke(Canvas c, Path path) {
    _line.color = _ink;
    c.drawPath(path, _line);
  }

  void _flat(Canvas c) {
    _line.color = _ink;
    c.drawLine(const Offset(-13, -26), const Offset(13, -26), _line);
  }

  void _cheeks(Canvas c) {
    _fill.color = _blush;
    c.drawCircle(const Offset(-84, -44), 14, _fill);
    c.drawCircle(const Offset(84, -44), 14, _fill);
  }

  void _eyesClosed(Canvas c, Path lid) {
    _line.color = _ink;
    for (final x in const [-46.0, 46.0]) {
      c.save();
      c.translate(x, 0);
      c.drawPath(lid, _line);
      c.restore();
    }
  }

  void _eyesOpen(Canvas c, double dx, double dy) {
    for (final x in const [-46.0, 46.0]) {
      final px = x + dx * 7, py = -78 + dy * 7;
      _fill.color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(x, -78), 18, _fill);
      _fill.color = _ink;
      c.drawCircle(Offset(px, py), 9, _fill);
      _fill.color = const Color(0xFFFFFFFF);
      c.drawCircle(Offset(px - 3, py - 3), 3, _fill);
    }
  }

  @override
  bool shouldRepaint(covariant _MoodCharacterDialPainter oldDelegate) => false;
}
