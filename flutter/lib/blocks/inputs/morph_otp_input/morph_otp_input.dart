import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = MorphOtpInputMetrics;
typedef _Phase = MorphOtpInputPhase;
double _c01(double x) => morphOtpInputClamp01(x);

/// A six-digit code input drawn as soft rounded cells. The focused cell's outline collapses into a
/// glowing, breathing caret; typed digits rise softly into their cells. A wrong code shakes the
/// row on a damped spring and flushes it red before the digits drop out; the right one slides the
/// cells together into a single pill that closes into a circle, draws a check and throws a ring
/// of sparks. A hidden text field takes real keyboard and one-time-code input.
///
/// The envelope is SF Symbols' `envelope.open.fill` drawn as a path. iOS's notification haptics
/// have no Flutter twin: an error is a heavy impact, a success a medium one.
class MorphOtpInput extends StatefulWidget {
  const MorphOtpInput({
    super.key,
    this.code = '481930',
    this.destination = 'nora@larkpost.com',
    this.autoPlay = false,
    this.previewTime,
    this.onVerified,
  });

  /// The code that unlocks it.
  final String code;

  /// Where the code was sent, shown under the title.
  final String destination;

  /// Types a wrong code, shakes, types the right one, merges into a check, then starts over.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [MorphOtpInputMetrics.loop]).
  final double? previewTime;

  /// Called once the right code is in.
  final VoidCallback? onVerified;

  @override
  State<MorphOtpInput> createState() => MorphOtpInputState();
}

/// Where the page's parts sit for a screen size and its safe area.
class _Geo {
  _Geo(this.size, this.safe)
    : cellW = math.max(
        24,
        math.min(
          _M.cellMaxW,
          (size.width - 56 - _M.cellGap * (_M.length - 1)) / _M.length,
        ),
      ) {
    rowW = cellW * _M.length + _M.cellGap * (_M.length - 1);
    rowTop = safe.top + 262;
  }

  final Size size;
  final EdgeInsets safe;
  final double cellW;
  late final double rowW, rowTop;

  Rect get rowTap => Rect.fromLTWH(
    (size.width - rowW) / 2 - 8,
    rowTop - 12,
    rowW + 16,
    _M.cellH + 24,
  );

  double get statusTop => rowTop + _M.cellH / 2 + _M.burstMax + 10;
}

class MorphOtpInputState extends State<MorphOtpInput>
    with SingleTickerProviderStateMixin, EngineClock {
  late MorphOtpInputEngine engine = _make(widget.autoPlay);
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  MorphOtpInputEngine? _preview;
  double? _previewAt;
  int _focusId = 0;
  bool _syncing = false;
  Offset? _downAt;
  Rect _resendRect = Rect.zero;

  bool get auto => widget.autoPlay && !reducedMotion;

  /// A new engine; with autoPlay it has played one silent loop, so its first frame is the rest
  /// every later loop starts from (the caret on the first cell, the countdown already running).
  MorphOtpInputEngine _make(bool autoPlay) {
    final e = MorphOtpInputEngine(widget.code)
      ..reduced = reducedMotion
      ..silent = true;
    if (autoPlay) {
      for (var i = 0; i < (_M.loop * 60).round(); i++) {
        e.stepFrame(autoPlay: true);
      }
    }
    return e
      ..silent = false
      ..onVerified = () => widget.onVerified?.call();
  }

  /// The engine drawn.
  MorphOtpInputEngine get shown {
    final t = widget.previewTime;
    if (t == null) return engine;
    final p = t % _M.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      final e = _make(true)..silent = true;
      for (var i = 0; i < (p * 60).round(); i++) {
        e.stepFrame(autoPlay: true);
      }
      _preview = e;
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      engine.fieldFocused = focus.hasFocus;
      wake();
    });
    field.addListener(_typed);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _subtitle?.dispose();
    for (final p in _resend.values) {
      p.dispose();
    }
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    if (!_started) {
      _started = true;
      reducedMotion = MediaQuery.disableAnimationsOf(context);
      engine = _make(widget.autoPlay);
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(MorphOtpInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.code != widget.code) engine = _make(widget.autoPlay);
    _preview = null;
    _subtitle?.dispose();
    _subtitle = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.reduced = reduced;
    _preview = null;
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || auto || engine.busy);

  @override
  void onTick(double now, double dt) {
    engine.step(dt, autoPlay: auto);
    if (engine.focusId != _focusId) {
      _focusId = engine.focusId;
      if (engine.focusWanted) {
        focus.requestFocus();
      } else {
        focus.unfocus();
      }
    }
    if (field.text != engine.value && !field.value.isComposingRangeValid) {
      _show(engine.value);
    }
    _frame.value++;
  }

  void _show(String text) {
    _syncing = true;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _syncing = false;
  }

  void _typed() {
    if (_syncing) return;
    final text = field.text;
    final value = engine.type(text);
    if (value != text) _show(value);
    _frame.value++;
    wake();
  }

  void tapRow() {
    engine.tapRow();
    _frame.value++;
    wake();
  }

  void resend() {
    engine.resend();
    _frame.value++;
    wake();
  }

  void _up(PointerUpEvent e, _Geo geo) {
    final down = _downAt;
    _downAt = null;
    if (down == null || widget.previewTime != null) return;
    if ((e.localPosition - down).distance >= 10) return;
    if (geo.rowTap.contains(down)) {
      tapRow();
    } else if (engine.phase == _Phase.idle &&
        engine.resendLeft <= 0 &&
        _resendRect.contains(down)) {
      resend();
    }
  }

  // MARK: text that mixes styles, kept here and dropped when fonts arrive

  TextPainter? _subtitle;
  double _subtitleWidth = 0;
  final _resend = <int, TextPainter>{};

  void _fontsChanged() {
    _subtitle?.dispose();
    _subtitle = null;
    for (final p in _resend.values) {
      p.dispose();
    }
    _resend.clear();
    _frame.value++;
  }

  TextPainter subtitle(double width) {
    if (_subtitle != null && _subtitleWidth == width) return _subtitle!;
    _subtitle?.dispose();
    _subtitleWidth = width;
    return _subtitle = TextPainter(
      text: TextSpan(
        style: avenir(16, _paper.withValues(alpha: .55), lineHeight: 23),
        children: [
          const TextSpan(text: 'Enter the 6-digit code we sent to\n'),
          TextSpan(
            text: widget.destination,
            style: avenir(16, _paper, weight: FontWeight.w600, lineHeight: 23),
          ),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout(minWidth: width, maxWidth: width);
  }

  TextPainter resendIn(int seconds) => _resend[seconds] ??= TextPainter(
    text: TextSpan(
      style: avenir(15, _paper.withValues(alpha: .55), weight: FontWeight.w500),
      children: [
        const TextSpan(text: 'Resend code in '),
        TextSpan(
          text: '0:${seconds.toString().padLeft(2, '0')}',
          style: avenir(
            15,
            _paper,
            weight: FontWeight.w500,
          ).copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]),
        ),
      ],
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final geo = _Geo(constraints.biggest, safe);
        final e = engine;
        return Semantics(
          container: true,
          label:
              'Check your inbox. Enter the 6-digit code we sent to ${widget.destination}',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (p) => _downAt = p.localPosition,
            onPointerUp: (p) => _up(p, geo),
            onPointerCancel: (_) => _downAt = null,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _PagePainter(this, geo, _frame)),
                ),
                Positioned(
                  left: -10,
                  top: -10,
                  width: 1,
                  height: 1,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: .02,
                      child: EditableText(
                        controller: field,
                        focusNode: focus,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        style: const TextStyle(
                          fontSize: 1,
                          color: Color(0x00000000),
                        ),
                        cursorColor: const Color(0x00000000),
                        backgroundCursorColor: const Color(0x00000000),
                      ),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: geo.rowTap,
                  child: Semantics(
                    button: true,
                    label: e.phase == _Phase.success
                        ? 'Code verified'
                        : 'Verification code, ${e.value.length} of ${_M.length} digits entered',
                    hint: 'Opens the keyboard',
                    onTap: tapRow,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final _paper = rgb(0xF4F5F7);

/// Avenir Next, as Swift names it; the system font where it is missing.
TextStyle avenir(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  double? lineHeight,
  double kerning = 0,
}) => TextStyle(
  fontFamily: 'Avenir Next',
  fontFamilyFallback: [systemFamily(size)],
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: kerning,
  height: lineHeight == null ? null : lineHeight / size,
  leadingDistribution: TextLeadingDistribution.even,
);

final _fill = Paint();
final _line = Paint()..style = PaintingStyle.stroke;
final _round = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _glow = Paint()
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _M.caretGlow);

/// `envelope.open.fill` in a 24 pt box about its centre.
final Path _envelope = () {
  final p = Path()
    ..moveTo(-1.6, -10.1)
    ..quadraticBezierTo(0, -11.2, 1.6, -10.1)
    ..lineTo(10.6, -3.6)
    ..quadraticBezierTo(11.6, -2.9, 11.6, -1.6)
    ..lineTo(11.6, 9.4)
    ..quadraticBezierTo(11.6, 11.5, 9.5, 11.5)
    ..lineTo(-9.5, 11.5)
    ..quadraticBezierTo(-11.6, 11.5, -11.6, 9.4)
    ..lineTo(-11.6, -1.6)
    ..quadraticBezierTo(-11.6, -2.9, -10.6, -3.6)
    ..close();
  return p;
}();
final Path _flap = Path()
  ..moveTo(0, -8.4)
  ..lineTo(10, .6)
  ..lineTo(0, 8)
  ..lineTo(-10, .6)
  ..close();
final Path _front = Path()
  ..moveTo(-10.4, 11.5)
  ..lineTo(0, -.5)
  ..lineTo(10.4, 11.5)
  ..close();

class _PagePainter extends CustomPainter {
  _PagePainter(this.state, this.geo, Listenable frame) : super(repaint: frame);
  final MorphOtpInputState state;
  final _Geo geo;

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.shown;
    final reduced = state.reducedMotion;
    _fill.color = _M.background.color();
    canvas.drawRect(Offset.zero & size, _fill);
    _head(canvas, size, e);
    _row(canvas, size, e, reduced);
    _status(canvas, size, e);
    final foot = textPainter(
      'Codes expire after 10 minutes',
      avenir(13, _paper.withValues(alpha: .32)),
    );
    foot.paint(
      canvas,
      Offset(
        (size.width - foot.width) / 2,
        size.height - geo.safe.bottom - 24 - foot.height,
      ),
    );
  }

  // MARK: head

  void _head(Canvas canvas, Size size, MorphOtpInputEngine e) {
    final top = geo.safe.top + 48;
    final cx = size.width / 2;
    final badge = Offset(cx, top + 24);
    _fill.color = rgb(0x7CF2C5, .1);
    canvas.drawCircle(badge, 28, _fill);
    // The flap's inside and the gaps read as the badge's own colour.
    final hole = Color.alphaBlend(rgb(0x7CF2C5, .1), _M.background.color());
    canvas
      ..save()
      ..translate(badge.dx, badge.dy)
      ..scale(23 / 24);
    _fill.color = _M.accent.color();
    canvas.drawPath(_envelope, _fill);
    _fill.color = hole;
    canvas.drawPath(_flap, _fill);
    _round
      ..color = hole
      ..strokeWidth = 2.4;
    canvas.drawPath(_front, _round);
    _fill.color = _M.accent.color();
    canvas
      ..drawPath(_front, _fill)
      ..restore();

    final width = size.width - 56;
    final success = _c01(e.successShown.value);
    final titleStyle = avenir(
      30,
      _paper,
      weight: FontWeight.w700,
      kerning: -.6,
    );
    final titleTop = top + 62 + 14;
    for (final (text, opacity) in [
      ('Check your inbox', 1 - success),
      ("You're in", success),
    ]) {
      if (opacity <= .002) continue;
      final p = textPainter(text, titleStyle);
      final at = Offset(cx - p.width / 2, titleTop + (41 - p.height) / 2);
      paintGroup(canvas, at & p.size, opacity, () => p.paint(canvas, at));
    }
    final sub = state.subtitle(width);
    sub.paint(canvas, Offset(28, titleTop + 41 + 14));
  }

  // MARK: status

  void _status(Canvas canvas, Size size, MorphOtpInputEngine e) {
    final y = geo.statusTop;
    final cx = size.width / 2;
    final idle = _c01(e.idleShown.value);
    if (idle > .002) {
      final left = e.resendLeft;
      final TextPainter p;
      if (left > 0) {
        p = state.resendIn(left.toInt());
        state._resendRect = Rect.zero;
      } else {
        p = textPainter(
          'Resend code',
          avenir(15, _M.accent.color(), weight: FontWeight.w500),
        );
        state._resendRect = Rect.fromLTWH(
          cx - p.width / 2,
          y,
          p.width,
          p.height,
        ).inflate(12);
      }
      final at = Offset(cx - p.width / 2, y);
      paintGroup(canvas, at & p.size, idle, () => p.paint(canvas, at));
    }
    for (final (text, color, opacity) in [
      ("That code didn't match. Try again.", _M.error, e.errorShown.value),
      ('Verified. Welcome back, Nora.', _M.accent, e.successShown.value),
    ]) {
      final k = _c01(opacity);
      if (k <= .002) continue;
      final p = textPainter(
        text,
        avenir(15, color.color(), weight: FontWeight.w500),
      );
      final at = Offset(cx - p.width / 2, y);
      paintGroup(canvas, at & p.size, k, () => p.paint(canvas, at));
    }
  }

  // MARK: row

  /// One cell's box at merge `m`: 0 apart, 1 slid together into a pill, 2 closed into a circle.
  (double, double, double) _box(int index, double m) {
    final cellW = geo.cellW;
    final p1 = _c01(m), p2 = _c01(m - 1);
    double mix(double a, double b, double t) => a + (b - a) * t;
    final spacing = mix(
      mix(cellW + _M.cellGap, cellW * _M.mergedSpacing, p1),
      0,
      p2,
    );
    // Merged cells are stadiums wide enough to overlap their neighbours, so the union is one pill.
    final width = mix(
      mix(cellW, cellW * _M.mergedSpacing + _M.cellH, p1),
      _M.cellH,
      p2,
    );
    final radius = mix(_M.cellRadius, _M.cellH / 2, p1);
    return ((index - (_M.length - 1) / 2) * spacing, width, radius);
  }

  static RRect _rr(Rect r, double radius) =>
      RRect.fromRectAndRadius(r, Radius.circular(math.max(0, radius)));

  void _row(Canvas canvas, Size size, MorphOtpInputEngine e, bool reduced) {
    final cx = size.width / 2 + e.shake;
    final cy = geo.rowTop + _M.cellH / 2;
    canvas
      ..save()
      ..translate(cx, cy);
    final m = e.merge.value;
    final boxM = reduced ? 0.0 : m;
    // Under reduced motion the cells stay put and fade; the circle fades in on its own.
    final visible = reduced ? 1 - _c01(m) : 1.0;
    final error = e.errorAmt.value;
    final origin = e.playing ? e.loopOrigin : 0.0;
    final breath = reduced
        ? 1.0
        : .55 + .45 * math.cos(2 * math.pi * (e.now - origin) / _M.caretBreath);
    final cellW = geo.cellW;

    for (var i = 0; i < e.cells.length; i++) {
      final cell = e.cells[i];
      final (bx, bw, br) = _box(i, boxM);
      final rect = Rect.fromLTWH(bx - bw / 2, -_M.cellH / 2, bw, _M.cellH);
      final base = _M.cellFill.mix(_M.cellFilled, cell.fill.value);
      final hurt = base.mix(_M.cellError, error);
      final fill = reduced ? hurt : hurt.mix(_M.accent, _c01(m - 1));
      _fill.color = fill.color(visible);
      canvas.drawRRect(
        _rr(rect, math.min(br, math.min(bw / 2, _M.cellH / 2))),
        _fill,
      );

      // The hairline border, half a stroke inside the cell; mint while the cell has focus.
      final rest = cell.fill.value > .5
          ? const MorphOtpInputColor(0xffffff, .2)
          : const MorphOtpInputColor(0xffffff, .09);
      final edge = rest
          .mix(_M.activeBorder, cell.lit.value)
          .mix(_M.error, error);
      final inner = rect.deflate(_M.border / 2);
      final borderOpacity = visible * (1 - _c01(m * 3));
      if (borderOpacity > .002) {
        _line
          ..strokeWidth = _M.border
          ..color = edge.color(borderOpacity);
        canvas.drawRRect(
          _rr(
            inner,
            math.min(
              br - _M.border / 2,
              math.min(inner.width / 2, inner.height / 2),
            ),
          ),
          _line,
        );
      }

      // The mint outline collapsing into the caret.
      final f = cell.focus.value;
      final fc = _c01(f);
      final caretW = math.max(
        .01,
        (cellW - _M.border) + (.01 - (cellW - _M.border)) * f,
      );
      final caretH =
          ((_M.cellH - _M.border) + (_M.caretH - (_M.cellH - _M.border)) * f) *
          (1 + (.55 - 1) * cell.leave.value);
      final caretR =
          (_M.cellRadius - _M.border / 2) +
          (_M.caretW / 2 - (_M.cellRadius - _M.border / 2)) * f;
      final stroke = 1 + (_M.caretW - 1) * f;
      final settled = _c01((fc - .75) / .25);
      final caretOpacity =
          cell.lit.value *
          (.3 + .7 * fc) *
          (1 - cell.leave.value) *
          (1 + (breath - 1) * settled) *
          (1 - _c01(m * 2));
      if (caretOpacity <= .002) continue;
      final glowOpacity = caretOpacity * fc * fc * fc * .7;
      if (glowOpacity > .002) {
        _glow.color = _M.accent.color(visible * glowOpacity);
        canvas.drawRRect(
          _rr(
            Rect.fromLTWH(bx - _M.caretW / 2, -caretH / 2, _M.caretW, caretH),
            _M.caretW / 2,
          ),
          _glow,
        );
      }
      final caretRect = Rect.fromLTWH(
        bx - caretW / 2,
        -caretH / 2,
        caretW,
        caretH,
      );
      _line
        ..strokeWidth = stroke
        ..color = _M.accent.color(visible * caretOpacity);
      canvas.drawRRect(
        _rr(caretRect, math.min(caretR, math.min(caretW / 2, caretH / 2))),
        _line,
      );
    }

    // Digits are drawn after every box so merged boxes never cover them, each clipped to its own
    // cell: typed, it rises softly into place; cleared, it sinks and fades.
    final dpr =
        ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
    for (var i = 0; i < e.cells.length; i++) {
      final cell = e.cells[i];
      final k = cell.roll.value;
      final shownAmount = k < 1 ? _c01(k * 1.4) : _c01((2 - k) * 1.5);
      final opacity = shownAmount * (1 - _c01((m - 1) * 3)) * visible;
      if (opacity <= .002) continue;
      final (bx, bw, br) = _box(i, boxM);
      final y = reduced
          ? 0.0
          : (k < 1 ? (1 - k) * _M.rollFrom : (k - 1) * _M.rollOut);
      final scale = reduced ? 1.0 : 1 + (.6 - 1) * _c01(m - 1);
      final blur = reduced
          ? 0.0
          : math.min(_M.rollBlur, (1 - k).abs() * _M.rollBlur * 1.5) / dpr;
      final clip = Rect.fromLTWH(
        bx - bw / 2 + 1,
        -_M.cellH / 2 + 1,
        math.max(0, bw - 2),
        _M.cellH - 2,
      );
      final ink = _M.digitInk.mix(_M.error, error).color();
      final p = textPainter(
        cell.glyph,
        avenir(_M.digitSize, ink, weight: FontWeight.w600),
      );
      final ascent = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final at = Offset(-p.width / 2, _M.digitSize * .36 - ascent);
      canvas
        ..save()
        ..clipRRect(
          _rr(
            clip,
            math.min(br - 1, math.min(clip.width / 2, clip.height / 2)),
          ),
        )
        ..translate(bx, y)
        ..scale(scale);
      paintGroup(
        canvas,
        at & p.size,
        opacity,
        () => p.paint(canvas, at),
        blur: blur > .05 ? blur : 0,
      );
      canvas.restore();
    }

    _success(canvas, e, reduced);
    canvas.restore();
  }

  /// The check drawn into the merged circle, the rings it throws and a scatter of spark dashes.
  void _success(Canvas canvas, MorphOtpInputEngine e, bool reduced) {
    const radius = _M.cellH / 2;
    final m = e.merge.value;
    final check = e.check.value;
    final burst = e.burst.value;
    canvas.save();
    if (!reduced) {
      final pop = 1 + math.sin(math.pi * check) * .07;
      canvas.scale(pop);
    }
    if (reduced) {
      _fill.color = _M.accent.color(_c01(m - 1));
      canvas.drawCircle(Offset.zero, radius, _fill);
    }
    if (check > 0) {
      // The check, trimmed by length along its two strokes.
      const a = Offset(-11, 1), b = Offset(-3.5, 8.5), c = Offset(12, -8);
      final l1 = (b - a).distance, l2 = (c - b).distance;
      final along = math.min(1.0, check) * (l1 + l2);
      final mark = Path()..moveTo(a.dx, a.dy);
      if (along <= l1) {
        final q = Offset.lerp(a, b, along / l1)!;
        mark.lineTo(q.dx, q.dy);
      } else {
        final q = Offset.lerp(b, c, (along - l1) / l2)!;
        mark
          ..lineTo(b.dx, b.dy)
          ..lineTo(q.dx, q.dy);
      }
      _round
        ..color = _M.ink.color()
        ..strokeWidth = 4.6;
      canvas.drawPath(mark, _round);
    }
    canvas.restore();
    if (burst <= 0 || burst >= 1) return;
    void ring(double r, double width, double opacity) {
      if (opacity <= .002) return;
      _line
        ..strokeWidth = width
        ..color = _M.accent.color(opacity);
      canvas.drawCircle(Offset.zero, r, _line);
    }

    if (burst > _M.ringLag) {
      final trail = _c01((burst - _M.ringLag) / (1 - _M.ringLag));
      ring(
        radius +
            1 +
            (radius * (_M.ringReach - .32) - radius - 1) *
                morphOtpInputEaseOut(trail),
        1.25,
        .45 * morphOtpInputFadeAfter(trail, .4),
      );
    }
    final eased = morphOtpInputEaseOut(burst);
    ring(
      radius + 1 + (radius * _M.ringReach - radius - 1) * eased,
      3 + (1.25 - 3) * burst,
      morphOtpInputFadeAfter(burst, .55),
    );
    final sparkOpacity = morphOtpInputFadeAfter(burst, .45);
    if (sparkOpacity <= .002) return;
    _round.color = _M.accent.color(sparkOpacity);
    for (var i = 0; i < _M.sparks; i++) {
      final angle = i / _M.sparks * math.pi * 2 + math.pi / _M.sparks;
      final long = i.isEven;
      final reach = long ? _M.burstMax - 3 : _M.burstMax - 12;
      final d = radius + 6 + (reach - radius - 6) * eased;
      final h0 = long ? 6.0 : 4.5;
      final half = h0 + (1 - h0) * eased;
      _round.strokeWidth = long ? 2.4 : 2;
      final dx = math.cos(angle), dy = math.sin(angle);
      canvas.drawLine(
        Offset(dx * (d - half), dy * (d - half)),
        Offset(dx * (d + half), dy * (d + half)),
        _round,
      );
    }
  }

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.state != state ||
      old.geo.size != geo.size ||
      old.geo.safe != geo.safe;
}
