import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = MicMetrics;

/// An assistant's bottom bar whose black mic capsule changes shape with what it is doing. Tap a
/// suggestion and a frosted veil sweeps up over the cards, which wobble as it passes, the round
/// buttons step back and the capsule stretches into a "Thinking…" pill; then the veil lifts on the
/// answer and the capsule springs back. Hold the capsule and it swells and shows level bars; the
/// keyboard button stretches it into a text field, and "+" brings the suggestions back.
///
/// Nothing is recorded here: the bars are a drawn pattern. Start and stop a real recorder from
/// [onRecordStart] and [onRecordEnd].
class MorphingMicPill extends StatefulWidget {
  const MorphingMicPill({
    super.key,
    this.controller,
    this.autoPlay = true,
    this.previewTime,
    this.heading = 'You might want to ask',
    this.suggestions = morphingMicPillSuggestions,
    this.typedLead =
        'Here is a short answer to get you started. Ask a follow-up to go deeper.',
    this.typedDetailTitle = 'Next',
    this.typedDetail =
        'Tap + to go back to the suggestions and pick another question.',
    this.placeholder = 'Ask anything',
    this.thinkingLabel = 'Thinking…',
    this.thinkingTime = 2.1,
    this.onSuggestion,
    this.onSend,
    this.onNew,
    this.onRecordStart,
    this.onRecordEnd,
  });

  /// The field's text. Leave it out and the component keeps the text itself.
  final TextEditingController? controller;

  /// Taps the first suggestion, waits for the answer, holds the mic and starts over, in a loop.
  final bool autoPlay;

  /// Freezes the autoplay loop at this time (seconds, taken `% loop`).
  final double? previewTime;
  final String heading;
  final List<MorphingMicPillSuggestion> suggestions;
  final String typedLead;
  final String typedDetailTitle;
  final String typedDetail;
  final String placeholder;
  final String thinkingLabel;

  /// Seconds the capsule spends thinking before the answer shows.
  final double thinkingTime;
  final ValueChanged<int>? onSuggestion;
  final ValueChanged<String>? onSend;
  final VoidCallback? onNew;
  final VoidCallback? onRecordStart;
  final VoidCallback? onRecordEnd;

  @override
  State<MorphingMicPill> createState() => MorphingMicPillState();
}

class MorphingMicPillState extends State<MorphingMicPill>
    with SingleTickerProviderStateMixin, EngineClock {
  MicSim sim = MicSim();
  final frame = ValueNotifier(0);
  final _fieldAlpha = ValueNotifier(0.0);
  TextEditingController? _own;
  final focus = FocusNode();

  /// The capsule is a text field.
  bool typing = false;
  String _typedQuestion = '';

  MicSim? _preview;
  double? _previewAt;

  TextEditingController get field =>
      widget.controller ?? (_own ??= TextEditingController());

  /// Which control the finger went down on: 0…2 a card, 3 "+", 4 keyboard, 5 the capsule.
  int _down = -1;
  int? _pointer;

  @override
  void initState() {
    super.initState();
    sim.looping = widget.autoPlay;
    focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    focus
      ..removeListener(_focusChanged)
      ..dispose();
    _own?.dispose();
    frame.dispose();
    _fieldAlpha.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(MorphingMicPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      sim.looping = widget.autoPlay && !reducedMotion;
      wake();
    }
    if (oldWidget.previewTime != widget.previewTime) _preview = null;
    frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    sim.looping = widget.autoPlay && !reduced;
    frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (sim.looping || !sim.still(typing));

  @override
  void onTick(double now, double dt) {
    sim.advance(
      dt,
      typing: typing,
      thinkingTime: widget.thinkingTime,
      still: reducedMotion,
    );
    if (sim.recordStarted) {
      sim.recordStarted = false;
      HapticFeedback.mediumImpact();
      widget.onRecordStart?.call();
    }
    _fieldAlpha.value = (sim.type * 100).roundToDouble() / 100;
    frame.value++;
  }

  /// The model to draw: the live one, or a fresh one stepped at 60 Hz to [previewTime].
  MicSim get shown {
    final t = widget.previewTime;
    if (t == null) return sim;
    final at = t % _M.loop;
    if (_preview != null && _previewAt == at) return _preview!;
    final s = MicSim()..looping = true;
    final n = (at * 60).floor();
    for (var i = 0; i < n; i++) {
      s.advance(
        1 / 60,
        typing: false,
        thinkingTime: widget.thinkingTime,
        still: false,
      );
    }
    s.advance(
      at - n / 60,
      typing: false,
      thinkingTime: widget.thinkingTime,
      still: false,
    );
    _previewAt = at;
    return _preview = s;
  }

  void _focusChanged() {
    // A field left empty folds back into the mic capsule.
    if (!focus.hasFocus && field.text.isEmpty && typing) {
      setState(() => typing = false);
      wake();
    }
  }

  // MARK: touch

  static Rect cardRect(int i) => Rect.fromLTWH(
    _M.inset,
    _M.cardsY + i * (_M.cardHeight + _M.cardGap),
    _M.width - _M.inset * 2,
    _M.cardHeight,
  );
  static Offset sideCentre(int index) => Offset(
    index == 3 ? _M.sideX : _M.width - _M.sideX,
    _M.barY + _M.barHeight / 2,
  );
  Rect capsuleRect(MicSim s) => Rect.fromCenter(
    center: const Offset(_M.width / 2, _M.barY + _M.barHeight / 2),
    width: math.max(_M.barHeight, s.width.x),
    height: math.max(30, s.height.x),
  );

  int _hit(Offset p) {
    if (sim.cards > .9 && !sim.thinking) {
      for (var i = 0; i < math.min(3, widget.suggestions.length); i++) {
        if (cardRect(i).contains(p)) return i;
      }
    }
    if (sim.sides.x.clamp(0.0, 1.0) > .9) {
      for (final i in const [3, 4]) {
        if ((p - sideCentre(i)).distance <= _M.barHeight / 2) return i;
      }
    }
    if (!typing && capsuleRect(sim).inflate(4).contains(p)) return 5;
    return -1;
  }

  Rect _targetRect(int target) => switch (target) {
    3 ||
    4 => Rect.fromCircle(center: sideCentre(target), radius: _M.barHeight / 2),
    5 => capsuleRect(sim),
    _ => cardRect(target),
  };

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final target = _hit(e.localPosition);
    if (target < 0) return;
    _pointer = e.pointer;
    _down = target;
    if (target == 5) {
      if (!sim.micDown || sim.micByLoop) {
        sim.touch();
        sim.micPress(byLoop: false);
      }
    } else {
      _press(target, true);
    }
    wake();
  }

  void _pointerUp(PointerEvent e, {required bool cancelled}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final target = _down;
    _down = -1;
    if (target == 5) {
      if (sim.micRelease()) widget.onRecordEnd?.call();
    } else {
      _press(target, false);
      if (!cancelled &&
          _targetRect(target).inflate(20).contains(e.localPosition)) {
        tapControl(target);
      }
    }
    wake();
  }

  void _press(int index, bool down) {
    if (down) {
      sim.touch();
      sim.pressed = index;
      HapticFeedback.lightImpact();
    } else if (sim.pressed == index) {
      sim.pressed = -1;
    }
  }

  /// What a tap on a control does: 0…2 a card, 3 "+", 4 the keyboard / send button.
  void tapControl(int target) {
    sim.touch();
    if (target < 3) {
      sim.ask(target);
      widget.onSuggestion?.call(target);
    } else if (target == 3) {
      sim.reset();
      widget.onNew?.call();
    } else {
      _keyboardTapped();
    }
    wake();
    frame.value++;
  }

  /// The keyboard button opens the field; once there is text in it, it sends.
  void _keyboardTapped() {
    if (!typing) {
      setState(() => typing = true);
      focus.requestFocus();
    } else if (field.text.trim().isEmpty) {
      field.clear();
      setState(() => typing = false);
      focus.unfocus();
    } else {
      _send();
    }
  }

  void _send() {
    final question = field.text.trim();
    field.clear();
    setState(() => typing = false);
    focus.unfocus();
    if (question.isEmpty) return;
    _typedQuestion = question;
    sim.touch();
    sim.ask(-1);
    widget.onSend?.call(question);
    wake();
  }

  /// Holds the capsule from a semantic action: records for a moment, then lets go.
  void _semanticHold() {
    sim.touch();
    sim.micPress(byLoop: false);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final fieldStyle = typeStyle(15, rgb(0xFFFFFF), kerning: -.23);
    const centre = Offset(_M.width / 2, _M.barY + _M.barHeight / 2);
    final fieldBox = Rect.fromLTWH(
      centre.dx - (_M.fieldWidth - 36) / 2,
      centre.dy - 22,
      _M.fieldWidth - 36,
      44,
    );
    final cards = math.min(3, widget.suggestions.length);
    return Semantics(
      container: true,
      label: 'Assistant panel',
      hint:
          'Pick a suggestion, hold the microphone to speak, or open the keyboard to type',
      child: SizedBox(
        width: _M.width,
        height: _M.height,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerUp: (e) => _pointerUp(e, cancelled: false),
          onPointerCancel: (e) => _pointerUp(e, cancelled: true),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _MicPainter(this, Listenable.merge([frame, field])),
                ),
              ),
              Positioned.fromRect(
                rect: fieldBox,
                child: ValueListenableBuilder<double>(
                  valueListenable: _fieldAlpha,
                  builder: (context, alpha, child) => IgnorePointer(
                    ignoring: !typing,
                    child: Opacity(opacity: alpha, child: child),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: widget.placeholder,
                      child: EditableText(
                        controller: field,
                        focusNode: focus,
                        maxLines: 1,
                        style: fieldStyle,
                        cursorColor: rgb(0xFFFFFF),
                        backgroundCursorColor: rgb(0x8E8E93),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < cards; i++)
                Positioned.fromRect(
                  rect: cardRect(i),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: widget.suggestions[i].question.replaceAll('\n', ' '),
                    onTap: () => tapControl(i),
                  ),
                ),
              Positioned.fromRect(
                rect: Rect.fromCircle(center: sideCentre(3), radius: 20),
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'New question',
                  onTap: () => tapControl(3),
                ),
              ),
              Positioned.fromRect(
                rect: Rect.fromCircle(center: sideCentre(4), radius: 20),
                child: Semantics(
                  container: true,
                  button: true,
                  label: typing ? 'Send' : 'Type a question',
                  onTap: () => tapControl(4),
                ),
              ),
              if (!typing)
                Positioned.fromRect(
                  rect: Rect.fromCenter(
                    center: centre,
                    width: _M.micWidth,
                    height: _M.barHeight,
                  ),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: 'Hold to speak',
                    onTap: _semanticHold,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// MARK: drawing

final _micPath = Path()
  ..moveTo(5.2, 8.6)
  ..lineTo(5.2, 9.4)
  ..arcTo(
    Rect.fromCircle(center: const Offset(10, 9.4), radius: 4.8),
    math.pi,
    -math.pi,
    false,
  )
  ..lineTo(14.8, 8.6)
  ..moveTo(10, 14.2)
  ..lineTo(10, 17)
  ..moveTo(7, 17)
  ..lineTo(13, 17);
final _micBody = RRect.fromRectAndRadius(
  const Rect.fromLTWH(7.5, 2, 5, 9.5),
  const Radius.circular(2.5),
);
final _plusPath = Path()
  ..moveTo(13, 20)
  ..lineTo(27, 20)
  ..moveTo(20, 13)
  ..lineTo(20, 27);
final _arrowPath = Path()
  ..moveTo(20, 27)
  ..lineTo(20, 13.5)
  ..moveTo(14.5, 19)
  ..lineTo(20, 13.5)
  ..lineTo(25.5, 19);
final _cardArrow = Path()
  ..moveTo(2, 7)
  ..lineTo(12, 7)
  ..moveTo(8, 3)
  ..lineTo(12, 7)
  ..lineTo(8, 11);
final _keysPath = () {
  final keys = Path();
  for (final x in const [14.6, 18.2, 21.8, 25.4]) {
    keys
      ..addOval(Rect.fromLTWH(x - .8, 16.9, 1.6, 1.6))
      ..addOval(Rect.fromLTWH(x - .8, 19.6, 1.6, 1.6));
  }
  return keys;
}();

const _ink = Color(0xFF1C1B19);

/// SF's line height (`UIFont.lineHeight`) per point of size.
const _sfLine = 1.193;

/// SwiftUI text with `.lineSpacing(spacing)`: Flutter puts the spacing on every line, half above.
TextStyle _swiftText(
  double size,
  Color color, {
  FontWeight? weight,
  double spacing = 0,
  double kerning = 0,
}) => typeStyle(
  size,
  color,
  weight: weight,
  lineHeight: size * _sfLine + spacing,
  kerning: kerning,
);

class _MicPainter extends CustomPainter {
  _MicPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final MorphingMicPillState state;

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final s = state.shown;
    final w = state.widget;
    final reduce = state.reducedMotion;
    const panelRect = Rect.fromLTWH(0, 0, _M.width, _M.height);
    final panel = RRect.fromRectAndRadius(
      panelRect,
      const Radius.circular(_M.radius),
    );

    _shadow
      ..color = const Color(0x1A000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawRRect(panel.shift(const Offset(0, 14)), _shadow);
    canvas.drawRRect(panel, _fill..color = rgb(0xF7F6F3));

    canvas
      ..save()
      ..clipRRect(panel);

    // Heading.
    paintGroup(canvas, panelRect, micRowProgress(s.cards, 0, 4), () {
      paintAbout(canvas, const Offset(_M.width / 2, _M.headingY + 10), () {
        final p = textPainter(
          w.heading,
          _swiftText(15, _ink, weight: FontWeight.w600, kerning: -.23),
          maxLines: 1,
        );
        p.paint(
          canvas,
          Offset((_M.width - p.width) / 2, _M.headingY + (20 - p.height) / 2),
        );
      }, rotation: s.wobble[0].x * math.pi / 180);
    });

    // Cards.
    final count = math.min(3, w.suggestions.length);
    for (var i = 0; i < count; i++) {
      final shown = micRowProgress(s.cards, i + 1, 4);
      if (shown <= .001) continue;
      final rect = MorphingMicPillState.cardRect(
        i,
      ).shift(Offset(0, reduce ? 0 : (1 - shown) * _M.rise));
      paintGroup(canvas, rect.inflate(16), shown, () {
        paintAbout(
          canvas,
          rect.center,
          () => _card(canvas, rect, w.suggestions[i]),
          scale: 1 - _M.pressDip * s.press[i],
          rotation: s.wobble[i + 1].x * math.pi / 180,
        );
      });
    }

    _answer(canvas, s, w, math.max(0, s.answer), reduce);

    _sideButton(canvas, s, 3);
    _sideButton(canvas, s, 4);

    _veil(canvas, s, reduce);
    canvas.restore();

    _capsule(canvas, s, w, reduce);
  }

  void _card(Canvas canvas, Rect rect, MorphingMicPillSuggestion item) {
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(16));
    _shadow
      ..color = const Color.fromRGBO(60, 50, 40, .09)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
    canvas.drawRRect(shape.shift(const Offset(0, 4)), _shadow);
    canvas.drawRRect(shape, _fill..color = const Color(0xFFFFFFFF));

    const textWidth = 306.0 - 16 - 14 - 36 - 14 - 20;
    final p = textPainter(
      item.question,
      _swiftText(13, _ink, weight: FontWeight.w500, spacing: 2, kerning: -.08),
      width: textWidth,
      maxLines: 2,
    );
    p.paint(
      canvas,
      Offset(rect.left + 16, rect.top + (rect.height - (p.height - 2)) / 2 - 1),
    );

    canvas
      ..save()
      ..translate(rect.right - 14 - 14 - 10 - 36, rect.top + 13);
    _glyph(canvas, item.glyph);
    canvas.restore();

    canvas
      ..save()
      ..translate(rect.right - 14 - 14, rect.top + 24);
    _stroke
      ..color = _ink
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..shader = null;
    canvas.drawPath(_cardArrow, _stroke);
    canvas.restore();
  }

  void _glyph(Canvas canvas, MorphingMicPillGlyph glyph) {
    const disc = Rect.fromLTWH(0, 0, 36, 36);
    switch (glyph) {
      case MorphingMicPillGlyph.ball:
        canvas.drawOval(disc, _fill..color = rgb(0xF6EBE8));
        canvas.drawOval(
          const Rect.fromLTWH(8, 8, 20, 20),
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(15, 14),
              15,
              [rgb(0xF0796C), rgb(0xD9463B), rgb(0xB5342C)],
              const [0, .5, 1],
            ),
        );
        canvas.drawOval(
          const Rect.fromLTWH(12.5, 11.5, 5, 3.6),
          _fill..color = rgb(0xFFFFFF, .45),
        );
      case MorphingMicPillGlyph.medal:
        canvas.drawOval(disc, _fill..color = rgb(0xF7F0DE));
        canvas.drawPath(
          Path()
            ..moveTo(12.5, 7.5)
            ..lineTo(18, 18)
            ..lineTo(23.5, 7.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.2
            ..strokeJoin = StrokeJoin.miter
            ..color = rgb(0xE5484D),
        );
        canvas.drawOval(
          const Rect.fromLTWH(11.5, 15.5, 13, 13),
          Paint()
            ..shader = ui.Gradient.radial(
              const Offset(16.5, 20),
              9,
              [rgb(0xFFD978), rgb(0xF2B84B), rgb(0xD99A2B)],
              const [0, .5, 1],
            ),
        );
        canvas.drawOval(
          const Rect.fromLTWH(14.5, 18.5, 7, 7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = rgb(0xC98A1E, .7),
        );
      case MorphingMicPillGlyph.court:
        canvas.drawOval(disc, _fill..color = rgb(0xF8EBE2));
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 11, 20, 14),
            const Radius.circular(2.5),
          ),
          _fill..color = rgb(0xE0703A),
        );
        final lines = Path()
          ..addRect(const Rect.fromLTWH(10.5, 13.5, 15, 9))
          ..moveTo(18, 13.5)
          ..lineTo(18, 22.5)
          ..moveTo(13.5, 18)
          ..lineTo(22.5, 18);
        canvas.drawPath(
          lines,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = rgb(0xFFFFFF, .92),
        );
    }
  }

  /// The answer, where the cards were: its four lines arrive one after another.
  void _answer(
    Canvas canvas,
    MicSim s,
    MorphingMicPill w,
    double progress,
    bool reduce,
  ) {
    if (progress <= 0) return;
    final item = s.asked >= 0 && s.asked < w.suggestions.length
        ? w.suggestions[s.asked]
        : null;
    const width = _M.width - _M.answerInset * 2;
    var y = _M.answerY;
    for (var order = 0; order < 4; order++) {
      final (text, style, pad) = switch (order) {
        0 => (
          (item?.question ?? state._typedQuestion).replaceAll('\n', ' '),
          _swiftText(12, rgb(0x8A8782), weight: FontWeight.w500, spacing: 3),
          12.0,
        ),
        1 => (
          item?.lead ?? w.typedLead,
          _swiftText(16, _ink, spacing: 3, kerning: -.31),
          22.0,
        ),
        2 => (
          item?.detailTitle ?? w.typedDetailTitle,
          _swiftText(
            14,
            _ink,
            weight: FontWeight.w600,
            spacing: 3,
            kerning: -.15,
          ),
          8.0,
        ),
        _ => (
          item?.detail ?? w.typedDetail,
          _swiftText(13, rgb(0x5C5953), spacing: 3, kerning: -.08),
          0.0,
        ),
      };
      final p = textPainter(text, style, width: width);
      final h = p.height - 3;
      final shown = micRowProgress(progress, order, 4);
      if (shown > .001) {
        final dy = reduce ? 0.0 : (1 - shown) * _M.rise;
        final box = Rect.fromLTWH(_M.answerInset, y + dy - 4, width, h + 8);
        paintGroup(
          canvas,
          box,
          shown,
          () => p.paint(canvas, Offset(_M.answerInset, y + dy - 1.5)),
        );
      }
      y += h + pad;
    }
  }

  void _sideButton(Canvas canvas, MicSim s, int index) {
    final shown = s.sides.x.clamp(0.0, 1.0);
    final c = MorphingMicPillState.sideCentre(index);
    final scale =
        (.5 + .5 * s.sides.x) * (1 - _M.pressDip * 1.5 * s.press[index]);
    final box = Rect.fromCircle(center: c, radius: 30);
    paintGroup(canvas, box, shown * (1 - .55 * s.rec), () {
      paintAbout(canvas, c, () {
        _shadow
          ..color = const Color.fromRGBO(60, 50, 40, .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
        canvas.drawCircle(c + const Offset(0, 3), 20, _shadow);
        canvas.drawCircle(c, 20, _fill..color = const Color(0xFFFFFFFF));
        canvas
          ..save()
          ..translate(c.dx - 20, c.dy - 20);
        _stroke
          ..color = _ink
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..shader = null;
        if (index == 3) {
          canvas.drawPath(_plusPath, _stroke..strokeWidth = 1.7);
        } else {
          const iconBox = Rect.fromLTWH(0, 0, 40, 40);
          paintGroup(canvas, iconBox, 1 - s.type, () {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                const Rect.fromLTWH(11, 14, 18, 12),
                const Radius.circular(3),
              ),
              _stroke..strokeWidth = 1.4,
            );
            canvas.drawPath(_keysPath, _fill..color = _ink);
            canvas.drawLine(
              const Offset(16, 23),
              const Offset(24, 23),
              _stroke..strokeWidth = 1.4,
            );
          });
          paintGroup(
            canvas,
            iconBox,
            s.type,
            () => canvas.drawPath(_arrowPath, _stroke..strokeWidth = 1.8),
          );
        }
        canvas.restore();
      }, scale: scale);
    });
  }

  /// The veil: a tinted sheet with a soft front edge rising from the bar, and a pale sheen drifting across it.
  void _veil(Canvas canvas, MicSim s, bool reduce) {
    final alpha = s.veilAlpha;
    if (alpha <= .001) return;
    final front = micVeilFront(s.veilIn);
    final sheen = reduce ? .3 : (s.time - s.thinkAt) / _M.sheenPeriod;
    const panelRect = Rect.fromLTWH(0, 0, _M.width, _M.height);
    paintGroup(canvas, panelRect, alpha, () {
      final sheet = Rect.fromLTWH(0, front, _M.width, _M.height + _M.veilEdge);
      canvas.drawRect(
        sheet,
        Paint()
          ..shader = ui.Gradient.linear(
            sheet.topCenter,
            sheet.bottomCenter,
            [rgb(0xA9A3BD, 0), rgb(0xA9A3BD, .52), rgb(0xA9A3BD, .52)],
            const [0, _M.veilEdge / (_M.height + _M.veilEdge), 1],
          ),
      );
      final f = front < 0 ? 1.0 : math.max(0.0, 1 - front / _M.height);
      if (f <= .001) return;
      final x =
          -_M.sheenWidth * 1.3 +
          (_M.width + _M.sheenWidth * 1.6) * (sheen - sheen.floorToDouble());
      final band = Rect.fromLTWH(
        x,
        -_M.height * .3,
        _M.sheenWidth,
        _M.height * 1.6,
      );
      paintAbout(canvas, band.center, () {
        canvas.drawRect(
          band,
          Paint()
            ..shader = ui.Gradient.linear(
              band.centerLeft,
              band.centerRight,
              [
                rgb(0xFFD6EC, 0),
                rgb(0xFFD6EC, .34 * f),
                rgb(0xC4E8FF, .34 * f),
                rgb(0xD6FFEC, .28 * f),
                rgb(0xD6FFEC, 0),
              ],
              const [0, .3, .5, .7, 1],
            ),
        );
      }, rotation: _M.sheenTilt * math.pi / 180);
    });
  }

  /// The black capsule: mic, level bars, the "Thinking…" label or the field's placeholder.
  void _capsule(Canvas canvas, MicSim s, MorphingMicPill w, bool reduce) {
    final rect = state.capsuleRect(s);
    final c = rect.center;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.shortestSide / 2),
    );
    _shadow
      ..color = const Color(0x38000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawRRect(shape.shift(const Offset(0, 5)), _shadow);
    canvas.drawRRect(shape, _fill..color = rgb(0x111111));
    if (s.think > .001) {
      _stroke
        ..color = rgb(0xFFFFFF, s.think)
        ..strokeWidth = 1.5
        ..shader = null;
      canvas.drawRRect(shape.deflate(.75), _stroke);
    }

    // Mic.
    final micAlpha = (1 - s.think) * (1 - s.type);
    if (micAlpha > .001) {
      final o = c + Offset(-_M.recordShift * s.rec - 10, -10);
      paintGroup(
        canvas,
        Rect.fromLTWH(o.dx - 2, o.dy - 2, 24, 24),
        micAlpha,
        () {
          canvas
            ..save()
            ..translate(o.dx, o.dy);
          canvas.drawRRect(_micBody, _fill..color = const Color(0xFFFFFFFF));
          _stroke
            ..color = const Color(0xFFFFFFFF)
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          canvas.drawPath(_micPath, _stroke);
          canvas.restore();
        },
      );
    }

    // Level bars.
    final barsAlpha = s.rec * (1 - s.think);
    if (barsAlpha > .001) {
      final voice = reduce ? .4 : s.time - s.recordAt;
      const bw = _M.barPitch * 6 + _M.barWidth;
      final o = c + const Offset(_M.recordShift * .45 - bw / 2, -_M.barMax / 2);
      _fill.color = rgb(0xFFFFFF, barsAlpha);
      for (var i = 0; i < 7; i++) {
        final h =
            _M.barMin + (_M.barMax - _M.barMin) * micBarLevel(i, voice) * s.rec;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              o.dx + i * _M.barPitch,
              o.dy + (_M.barMax - h) / 2,
              _M.barWidth,
              h,
            ),
            const Radius.circular(_M.barWidth / 2),
          ),
          _fill,
        );
      }
    }

    // Thinking…
    if (s.think > .001) {
      final beat = reduce ? .3 : s.time - s.thinkAt;
      final letters = w.thinkingLabel.characters.toList();
      final style = typeStyle(
        12,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w500,
      );
      var total = 14.0 + 7;
      for (final l in letters) {
        total += textPainter(l, style).width;
      }
      final left = c.dx - total / 2;
      paintGroup(
        canvas,
        Rect.fromCenter(center: c, width: total + 8, height: 24),
        s.think,
        () {
          final rc = Offset(left + 7, c.dy);
          _stroke
            ..color = const Color(0xFFFFFFFF)
            ..strokeWidth = 1.6;
          canvas.drawCircle(rc, 5.5, _stroke);
          final r = 2.5 * (.85 + .3 * math.sin(2 * math.pi * beat / _M.pulse));
          canvas.drawCircle(rc, r, _fill..color = const Color(0xFFFFFFFF));
          var x = left + 21;
          for (var i = 0; i < letters.length; i++) {
            final a = (micShimmer(i, letters.length, beat) * 50).round() / 50;
            final p = textPainter(
              letters[i],
              style.copyWith(color: rgb(0xFFFFFF, a)),
            );
            p.paint(canvas, Offset(x, c.dy - p.height / 2));
            x += p.width;
          }
        },
      );
    }

    // The field's placeholder (the field itself is a widget over the capsule).
    if (s.type > .001 && state.field.text.isEmpty) {
      final p = textPainter(
        w.placeholder,
        typeStyle(15, rgb(0x8E8E93, (s.type * 50).round() / 50), kerning: -.23),
      );
      p.paint(
        canvas,
        Offset(c.dx - (_M.fieldWidth - 36) / 2, c.dy - p.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(_MicPainter old) => old.state != state;
}
