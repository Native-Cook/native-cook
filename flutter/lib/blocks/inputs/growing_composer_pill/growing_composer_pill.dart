import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = GrowingComposerPillMetrics;
typedef _Phase = GrowingComposerPillPhase;

abstract final class _P {
  static final ink = rgb(0x111114);
  static final sent = rgb(0xA9A9B4);
  static final placeholder = rgb(0x9C9CA8);
  static final icon = rgb(0x4A4A52);
  static final caret = rgb(0x2D6BFF);
  static final send = rgb(0x0E0E10);
  static final shadow = rgb(0x5A3FC0, .2);
  static const white = Color(0xFFFFFFFF);
}

/// Chat composer that starts as a white pill and grows with its text. While the text fits beside
/// the buttons it stays a pill; once it does not, the pill opens into a card whose height springs
/// one line at a time, the corners ease from a full pill to a rounded rectangle and the buttons
/// drop onto their own row. The send button replaces the microphone with the first character.
/// Sending fades the text, collapses the card into a short status pill with a shimmer, then brings
/// the empty field back.
class GrowingComposerPill extends StatefulWidget {
  const GrowingComposerPill({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.placeholder = 'Ask anything',
    this.script =
        'Can you help me find a great housewarming gift for my friend? maybe handmade, ceramic dinnerware, in white and tan under \$100',
    this.status = 'Thinking…',
    this.onChangeText,
    this.onSend,
    this.onAttach,
    this.onVoice,
  });

  /// Types [script] by itself, sends it and starts over. Never opens the keyboard.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [GrowingComposerPillMetrics.loop]).
  final double? previewTime;
  final String placeholder, script, status;
  final ValueChanged<String>? onChangeText, onSend;
  final VoidCallback? onAttach, onVoice;

  @override
  State<GrowingComposerPill> createState() => GrowingComposerPillState();
}

class GrowingComposerPillState extends State<GrowingComposerPill>
    with SingleTickerProviderStateMixin, EngineClock {
  late GrowingComposerPillModel model = GrowingComposerPillModel(widget.script);
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt;
  bool _started = false;
  String _shownText = '';

  GrowingComposerPillModel? _preview;
  double? _previewAt;

  GrowingComposerPillModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = GrowingComposerPillModel.at(
        widget.script,
        p,
        reduced: reducedMotion,
      );
    }
    return _preview!;
  }

  double get clock => widget.previewTime == null ? now : _previewAt ?? 0;

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    field.addListener(_textChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      model.reduced = reducedMotion;
      _restart();
    }
  }

  @override
  void didUpdateWidget(GrowingComposerPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _restart();
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    _preview = null;
    _frame.value++;
  }

  void _restart() {
    model.playing = widget.autoPlay;
    model.reset(now);
    _loopStart = now;
    _loopT = 0;
    wake();
  }

  /// A touch stops the script and leaves an empty field behind.
  void takeOver() {
    if (!model.playing) return;
    model.playing = false;
    model.reset(now);
    _frame.value++;
  }

  void _focusChanged() {
    if (focus.hasFocus) takeOver();
    _scheduleResume();
  }

  void _scheduleResume() {
    _resumeAt = widget.autoPlay && !model.playing && !focus.hasFocus
        ? now + _K.resumeAfter
        : null;
    wake();
  }

  void _textChanged() {
    if (field.text == _shownText) return;
    _shownText = field.text;
    if (model.playing) return;
    model.write(field.text, now);
    widget.onChangeText?.call(field.text);
    _frame.value++;
    wake();
  }

  void _clearField() {
    _shownText = '';
    field.clear();
  }

  void send() {
    final message = model.text.trim();
    if (!model.submit(now)) return;
    if (!model.playing) {
      HapticFeedback.lightImpact();
      widget.onSend?.call(message);
    }
    _frame.value++;
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null && model.playing ||
      _resumeAt != null ||
      !model.settled(now);

  @override
  void onTick(double now, double dt) {
    if (model.playing) {
      var t = now - _loopStart;
      while (t >= _K.loop) {
        model.playBetween(_loopT, _K.loop, _loopStart);
        _loopStart += _K.loop;
        _loopT = 0;
        t -= _K.loop;
      }
      model.playBetween(_loopT, t, _loopStart);
      _loopT = t;
    } else {
      final wasThinking = model.phase;
      model.tick(now);
      if (wasThinking == _Phase.sending && model.phase == _Phase.thinking)
        _clearField();
      if (wasThinking != _Phase.compose && model.phase == _Phase.compose)
        _scheduleResume();
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (widget.autoPlay &&
          !focus.hasFocus &&
          field.text.isEmpty &&
          model.phase == _Phase.compose) {
        model.playing = true;
        model.reset(now);
        _loopStart = now;
        _loopT = 0;
      }
    }
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _K.panelWidth,
    height: _K.panelHeight,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const Positioned.fill(
          child: RepaintBoundary(child: CustomPaint(painter: _Backdrop())),
        ),
        ListenableBuilder(
          listenable: _frame,
          builder: (context, _) => _card(shown, clock),
        ),
      ],
    ),
  );

  Widget _card(GrowingComposerPillModel m, double t) {
    final w = m.width.at(t), h = m.height.at(t), e = m.open.at(t);
    final radius = _K.pill / 2 + (_K.cardRadius - _K.pill / 2) * e;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(math.max(0, radius)),
    );
    final reduced = reducedMotion;
    final thinking = m.phase == _Phase.thinking;
    final micV = m.mic.at(t), sendV = m.send.at(t);
    Widget at(double x, double y, Widget child) => Positioned(
      left: x - 22,
      top: y - 22,
      width: 44,
      height: 44,
      child: child,
    );
    final card = Container(
      width: w,
      height: h,
      decoration: ShapeDecoration(
        color: _P.white,
        shape: shape,
        shadows: [
          BoxShadow(
            color: _P.shadow,
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: _K.inlineX + (_K.padX - _K.inlineX) * e,
              top: _K.padTop,
              width: _K.inlineWidth + (_K.fullWidth - _K.inlineWidth) * e,
              height: math.max(0, h - _K.padTop),
              child: Opacity(
                opacity: clamp01(m.editor.at(t)),
                child: _editor(m, t),
              ),
            ),
            at(
              _K.buttonInset,
              h - _K.buttonInset,
              Opacity(
                opacity: thinking ? 0 : 1,
                child: _Press(
                  label: 'Attach',
                  onTap: widget.onAttach,
                  child: const _Glyph(_GlyphKind.plus),
                ),
              ),
            ),
            at(
              w - _K.buttonInset,
              h - _K.buttonInset,
              IgnorePointer(
                ignoring: m.hasText,
                child: Opacity(
                  opacity: clamp01(micV),
                  child: Transform.scale(
                    scale: reduced
                        ? 1
                        : _K.swapScale + (1 - _K.swapScale) * micV,
                    child: _Press(
                      label: 'Dictate',
                      onTap: widget.onVoice,
                      child: const _Glyph(_GlyphKind.mic),
                    ),
                  ),
                ),
              ),
            ),
            at(
              w - _K.buttonInset,
              h - _K.buttonInset,
              IgnorePointer(
                ignoring: !(m.hasText && m.phase == _Phase.compose),
                child: Opacity(
                  opacity: clamp01(sendV),
                  child: Transform.scale(
                    scale:
                        (reduced
                            ? 1
                            : _K.swapScale + (1 - _K.swapScale) * sendV) *
                        (1 - (1 - _K.pressScale) * m.press.at(t)),
                    child: _Press(
                      label: 'Send',
                      onTap: send,
                      child: const _Glyph(_GlyphKind.send),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: w,
              height: h,
              child: IgnorePointer(
                child: Center(
                  child: OverflowBox(
                    maxWidth: double.infinity,
                    child: Opacity(
                      opacity: clamp01(m.status.at(t)),
                      child: _statusLabel(m, t),
                    ),
                  ),
                ),
              ),
            ),
            // While autoPlay runs, a touch anywhere on the composer hands the field to the keyboard.
            if (m.playing && widget.previewTime == null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    takeOver();
                    focus.requestFocus();
                  },
                ),
              ),
          ],
        ),
      ),
    );
    return SizedBox(
      width: _K.width,
      height: h,
      child: Center(child: card),
    );
  }

  Widget _editor(GrowingComposerPillModel m, double t) {
    final color = m.phase == _Phase.compose ? _P.ink : _P.sent;
    final style = _K.textStyle(color);
    final playing = m.playing || widget.previewTime != null;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (!m.hasText && !m.caretOn)
          Text(
            widget.placeholder,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: _K.textStyle(_P.placeholder),
          ),
        Semantics(
          textField: true,
          label: widget.placeholder,
          child: EditableText(
            controller: field,
            focusNode: focus,
            minLines: 1,
            maxLines: _K.maxLines,
            style: playing
                ? style.copyWith(color: const Color(0x00000000))
                : style,
            cursorColor: _P.caret,
            cursorWidth: 2,
            backgroundCursorColor: _P.placeholder,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => send(),
          ),
        ),
        if (playing)
          IgnorePointer(
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, row) in m.lines.indexed)
                    SizedBox(
                      height: _K.line,
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              row,
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.clip,
                              style: style,
                            ),
                          ),
                          if (i == m.lines.length - 1) ...[
                            const SizedBox(width: 1),
                            Opacity(
                              opacity: m.caretOn ? _K.blink(t - m.lastKey) : 0,
                              child: Container(
                                width: 2,
                                height: _K.caretHeight,
                                decoration: BoxDecoration(
                                  color: _P.caret,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// The status, one letter at a time so a band of light can sweep across it.
  Widget _statusLabel(GrowingComposerPillModel m, double t) {
    final letters = widget.status.characters.toList();
    final elapsed = t - m.thinkingSince - _K.shimmerDelay;
    final sweep = m.phase == _Phase.thinking && elapsed > 0 && !reducedMotion
        ? (elapsed / _K.shimmerSweep) % 1
        : -1.0;
    final style = typeStyle(_K.fontSize, _P.ink, weight: FontWeight.w500);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, l) in letters.indexed)
          Opacity(
            opacity: _K.shimmer(i, letters.length, sweep),
            child: Text(l, style: style),
          ),
      ],
    );
  }
}

class _Press extends StatefulWidget {
  const _Press({required this.label, required this.onTap, required this.child});
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap ?? () {},
      child: AnimatedScale(
        scale: _down ? _K.pressScale : 1,
        duration: const Duration(milliseconds: 130),
        curve: easeOutStrong,
        child: widget.child,
      ),
    ),
  );
}

enum _GlyphKind { plus, mic, send }

class _Glyph extends StatelessWidget {
  const _Glyph(this.kind);
  final _GlyphKind kind;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 44,
    child: CustomPaint(painter: _GlyphPainter(kind)),
  );
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.kind);
  final _GlyphKind kind;

  static final _mic = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(7.25, 2.5, 5.5, 9.5),
        const Radius.circular(2.75),
      ),
    )
    ..moveTo(4.5, 9.5)
    ..arcTo(
      Rect.fromCircle(center: const Offset(10, 9.5), radius: 5.5),
      math.pi,
      -math.pi,
      false,
    )
    ..moveTo(10, 15)
    ..lineTo(10, 17.75);
  static final _arrow = Path()
    ..moveTo(15, 21)
    ..lineTo(15, 9.5)
    ..moveTo(10, 14.25)
    ..lineTo(15, 9.25)
    ..lineTo(20, 14.25);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (kind) {
      case _GlyphKind.plus:
        final fill = Paint()..color = _P.icon;
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: 16, height: 1.7),
              const Radius.circular(.85),
            ),
            fill,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: c, width: 1.7, height: 16),
              const Radius.circular(.85),
            ),
            fill,
          );
      case _GlyphKind.mic:
        canvas
          ..save()
          ..translate(c.dx - 10, c.dy - 10)
          ..drawPath(
            _mic,
            stroke
              ..strokeWidth = 1.6
              ..color = _P.icon,
          )
          ..restore();
      case _GlyphKind.send:
        canvas
          ..drawCircle(c, _K.sendSize / 2, Paint()..color = _P.send)
          ..save()
          ..translate(c.dx - 15, c.dy - 15)
          ..drawPath(
            _arrow,
            stroke
              ..strokeWidth = 2
              ..color = _P.white,
          )
          ..restore();
    }
  }

  @override
  bool shouldRepaint(_GlyphPainter oldDelegate) => oldDelegate.kind != kind;
}

/// The pastel panel the composer floats on: a lavender-to-sky wash with soft blobs of colour.
class _Backdrop extends CustomPainter {
  const _Backdrop();

  static const _blobs = [
    (0xA9D4F7, .22, .1, 230.0),
    (0xC9B8F5, .98, .22, 240.0),
    (0xF5B8D8, .82, .96, 250.0),
    (0xFAFAFF, .06, .6, 190.0),
    (0xB3A2F0, .3, 1.08, 170.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(_K.panelRadius)),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
            rgb(0xCFC2F8),
            rgb(0xB4D0F8),
          ]),
      );
    for (final (hex, x, y, r) in _blobs) {
      final color = rgb(hex);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(size.width * x, size.height * y),
            r,
            [color, color.withValues(alpha: 0)],
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Backdrop oldDelegate) => false;
}
