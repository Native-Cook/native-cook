import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DockingPromptCardMotion;

const _violet = Color(0xFF6A2BD9),
    _magenta = Color(0xFFD63CFF),
    _tint = Color(0xFFA77BFF);
const _accent = Color(0xFF5B2BE0),
    _bubbleEdge = Color(0xFF9A7BFF),
    _white = Color(0xFFFFFFFF);

/// An assistant prompt on a glass card over a drifting aurora. Each word is tinted violet as it is
/// typed. On send the sentence lifts out of the field and flies up into a message bubble while the
/// card shrinks to its field and docks at the bottom of the panel; after a moment of "thinking" the
/// card rises back and its heading resolves again from left to right. 350 x 440 pt.
class DockingPromptCard extends StatefulWidget {
  const DockingPromptCard({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.onSend,
  });

  /// Types the script, sends it, waits for the card to come back and starts over (every 9 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [DockingPromptCardMotion.loop]).
  final double? previewTime;

  /// Called with the message when the arrow or the return key is pressed.
  final ValueChanged<String>? onSend;

  @override
  State<DockingPromptCard> createState() => DockingPromptCardState();
}

class DockingPromptCardState extends State<DockingPromptCard>
    with SingleTickerProviderStateMixin, EngineClock {
  DockingModel model = DockingModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);

  bool playing = false;
  double loopStart = 0, _loopDone = 0;
  double? _resumeAt;
  bool _applying = false, _wasBusy = false;

  /// Pressed button: 0 assistant, 1 plus, 2 action; their press scales.
  int _down = -1;
  final presses = [DockChannel(1), DockChannel(1), DockChannel(1)];

  bool get previewing => widget.previewTime != null;

  /// The script owns the field (live, or the still of a playing loop).
  bool get scripted => previewing ? widget.autoPlay && !reducedMotion : playing;

  /// The time everything is drawn at.
  double get time => previewing ? widget.previewTime! % _M.loop : now;

  /// The aurora's and the dots' clock.
  double get ambient => reducedMotion ? 0 : time;

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    _start();
  }

  void _start() {
    model = DockingModel(reduced: reducedMotion);
    _setField('');
    playing = false;
    _resumeAt = null;
    if (previewing) {
      final t = widget.previewTime! % _M.loop;
      if (widget.autoPlay && !reducedMotion) {
        playScript(model, -1, t, 0, _setField);
        model.advance(t);
      }
      return;
    }
    if (widget.autoPlay && !reducedMotion) _play();
  }

  void _play() {
    playing = true;
    loopStart = now;
    _loopDone = -1;
    model.caretChange = now;
  }

  @override
  void didUpdateWidget(DockingPromptCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime) {
      _start();
      wake();
    }
  }

  @override
  void onReducedMotion(bool reduced) => _start();

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _setField(String t) {
    if (field.text == t) return;
    _applying = true;
    field.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
    _applying = false;
  }

  void _fieldChanged() {
    if (_applying || previewing) return;
    model.edit(field.text, now);
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    if (previewing) return;
    model.caretChange = now;
    if (focus.hasFocus && playing) {
      // A touch takes the field over from the script.
      playing = false;
      model.reset(now);
      _setField('');
    }
    _armResume();
    _frame.value++;
    wake();
  }

  /// The script comes back once the field has been left empty, and the card is back, for a while.
  void _armResume() {
    _resumeAt =
        widget.autoPlay &&
            !reducedMotion &&
            !focus.hasFocus &&
            !playing &&
            !model.busy
        ? now + _M.resumeAfter
        : null;
  }

  void send({required bool byHand}) {
    if (focus.hasFocus) focus.unfocus();
    final message = model.words.join(' ');
    if (!model.send(now)) return;
    if (byHand) HapticFeedback.lightImpact();
    widget.onSend?.call(message);
    _setField('');
    _frame.value++;
    wake();
  }

  @override
  bool get moving {
    if (previewing) return false;
    if (!reducedMotion) return true; // the aurora drifts
    return playing ||
        model.busy ||
        focus.hasFocus ||
        _resumeAt != null ||
        !model.settled(now) ||
        presses.any((p) => !p.settled(now));
  }

  @override
  void onTick(double t, double dt) {
    if (playing) {
      var u = t - loopStart;
      while (u >= _M.loop) {
        playScript(model, _loopDone, _M.loop, loopStart, _setField);
        model.advance(loopStart + _M.loop);
        loopStart += _M.loop;
        _loopDone = -1;
        u -= _M.loop;
      }
      playScript(model, _loopDone, u, loopStart, _setField);
      _loopDone = u;
    }
    model.advance(t);
    if (_wasBusy != model.busy) {
      _wasBusy = model.busy;
      _armResume();
    }
    final r = _resumeAt;
    if (r != null && t >= r) {
      _resumeAt = null;
      if (model.text.isEmpty && !focus.hasFocus && !model.busy && !playing)
        _play();
    }
    _frame.value++;
  }

  // MARK: geometry and touches

  static double _l(double a, double b, double p) => _M.lerp(a, b, p);

  Rect cardRect(double p) => Rect.fromLTWH(
    _l(_M.cardX, _M.dockX, p),
    _l(_M.cardY, _M.dockY, p),
    _l(_M.cardWidth, _M.dockWidth, p),
    _l(_M.cardHeight, _M.dockHeight, p),
  );

  Rect fieldRect(double p) {
    final c = cardRect(p);
    return Rect.fromLTWH(
      c.left + _l(_M.fieldX, 0, p),
      c.top + _l(_M.fieldY, 0, p),
      _l(_M.fieldWidth, _M.dockWidth, p),
      _l(_M.fieldHeight, _M.dockHeight, p),
    );
  }

  double inset(double p) => _l(_M.iconInset, _M.dockHeight / 2, p);

  Rect assistantRect(double p) {
    final c = cardRect(p);
    final label = textPainter(_M.assistant, _assistantStyle);
    return Rect.fromLTWH(c.left + 18, c.top + 14, label.width + 5 + 10, 20);
  }

  Offset plusCenter(double p) {
    final f = fieldRect(p), i = inset(p);
    return Offset(f.left + i, f.bottom - i);
  }

  Offset actionCenter(double p) {
    final f = fieldRect(p), i = inset(p);
    return Offset(f.right - i, f.bottom - i);
  }

  int _hit(Offset o) {
    final p = model.dock.value(now);
    if (Rect.fromCircle(center: actionCenter(p), radius: 18).contains(o))
      return 2;
    if (Rect.fromCircle(center: plusCenter(p), radius: 18).contains(o))
      return 1;
    if (clamp01(1 - p * 2.5) > .05 && assistantRect(p).contains(o)) return 0;
    if (fieldRect(p).contains(o)) return 3;
    return -1;
  }

  void _pointerDown(PointerDownEvent e) {
    if (previewing) return;
    _down = _hit(e.localPosition);
    if (_down >= 0 && _down < 3)
      presses[_down].animate(.94, now, DockMotion.tap);
    wake();
  }

  void _pointerUp(PointerEvent e) {
    final was = _down;
    _down = -1;
    if (was < 0) return;
    if (was < 3) presses[was].animate(1, now, DockMotion.tap);
    wake();
    if (e is! PointerUpEvent || _hit(e.localPosition) != was) return;
    switch (was) {
      case 2:
        if (model.isReady) send(byHand: true);
      case 3:
        focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _M.width,
      height: _M.height,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointerDown,
        onPointerUp: _pointerUp,
        onPointerCancel: _pointerUp,
        child: ListenableBuilder(
          listenable: _frame,
          builder: (context, _) {
            final p = model.dock.value(time);
            final o = _M.textOrigin(p);
            final ready = model.isReady;
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _CardPainter(this)),
                ),
                Positioned(
                  left: o.dx,
                  top: o.dy,
                  width: _M.textWidth,
                  height: _M.line,
                  child: Semantics(
                    label: _M.placeholder,
                    textField: true,
                    child: EditableText(
                      controller: field,
                      focusNode: focus,
                      maxLines: 1,
                      style: _sentenceStyle.copyWith(
                        color: const Color(0x00000000),
                      ),
                      cursorColor: const Color(0x00000000),
                      backgroundCursorColor: const Color(0x00000000),
                      selectionColor: const Color(0x00000000),
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => send(byHand: true),
                    ),
                  ),
                ),
                Positioned.fromRect(
                  rect: Rect.fromCircle(center: actionCenter(p), radius: 18),
                  child: Semantics(
                    button: true,
                    label: ready ? 'Send' : 'Dictate',
                    onTap: ready ? () => send(byHand: true) : null,
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

final _sentenceStyle = typeStyle(
  15,
  _white,
  lineHeight: _M.line,
  kerning: -.23,
);
final _assistantStyle = typeStyle(
  12.5,
  _white,
  weight: FontWeight.w500,
  lineHeight: 15,
  kerning: -.04,
);
// One Text per letter in Swift: no tracking between them.
final _headingStyle = typeStyle(20, _white, lineHeight: 24);

Path _svg(List<List<double>> strokes) {
  final path = Path();
  for (final s in strokes) {
    path.moveTo(s[0], s[1]);
    for (var i = 2; i < s.length; i += 2) {
      path.lineTo(s[i], s[i + 1]);
    }
  }
  return path;
}

final _chevron = _svg([
  [2.5, 3.75, 5, 6.25, 7.5, 3.75],
]);
final _plus = _svg([
  [8, 3.25, 8, 12.75],
  [3.25, 8, 12.75, 8],
]);
final _arrowIcon = _svg([
  [8, 12.25, 8, 3.75],
  [4.5, 7.25, 8, 3.75, 11.5, 7.25],
]);
final _mic = Path()
  ..moveTo(8, 2)
  ..cubicTo(9.1, 2, 10, 2.9, 10, 4)
  ..lineTo(10, 7.5)
  ..cubicTo(10, 8.6, 9.1, 9.5, 8, 9.5)
  ..cubicTo(6.9, 9.5, 6, 8.6, 6, 7.5)
  ..lineTo(6, 4)
  ..cubicTo(6, 2.9, 6.9, 2, 8, 2)
  ..close()
  ..moveTo(4, 7.5)
  ..cubicTo(4, 9.71, 5.79, 11.5, 8, 11.5)
  ..cubicTo(10.21, 11.5, 12, 9.71, 12, 7.5)
  ..moveTo(8, 11.5)
  ..lineTo(8, 13.75)
  ..moveTo(6, 13.75)
  ..lineTo(10, 13.75);

/// The aurora's streaks: (x, y, rx, ry, tilt°, dx, dy, turns, phase, colour, alpha).
const _blobs = [
  (70.0, 70.0, 250.0, 135.0, -35.0, 24.0, 16.0, 1.0, 0.0, 0x7A1FFF, .9),
  (300.0, 350.0, 240.0, 125.0, -30.0, -20.0, 18.0, 1.0, 1.9, 0xC81FFF, .8),
  (280.0, 90.0, 170.0, 110.0, 25.0, 16.0, -20.0, 2.0, 4.1, 0x4B1FD6, .65),
  (60.0, 410.0, 170.0, 90.0, 20.0, 18.0, 12.0, 1.0, 3.0, 0xE040FB, .45),
  (175.0, 225.0, 210.0, 90.0, -40.0, 14.0, -14.0, 1.0, 5.2, 0x5A14C8, .5),
];
const _falloff = [
  (0.0, 1.0),
  (.25, .72),
  (.5, .4),
  (.7, .16),
  (.87, .04),
  (1.0, 0.0),
];

final _blobPaints = [
  for (final b in _blobs)
    Paint()
      ..shader = ui.Gradient.radial(
        Offset.zero,
        1,
        [for (final f in _falloff) rgb(b.$10, b.$11 * f.$2)],
        [for (final f in _falloff) f.$1],
      ),
];

final _glowPaint = Paint()
  ..shader = ui.Gradient.radial(Offset.zero, 1, [
    _magenta.withValues(alpha: .8),
    _magenta.withValues(alpha: 0),
  ]);

class _CardPainter extends CustomPainter {
  _CardPainter(this.s);
  final DockingPromptCardState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _icon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time, m = s.model;
    final panel = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(_M.radius),
    );
    canvas
      ..save()
      ..clipRRect(panel);
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x262626));
    _aurora(canvas, s.ambient);
    _card(canvas, m.dock.value(t), t);
    final bubble = _bubbleSize(m.sent);
    _thinking(canvas, t, bubble.height);
    _bubble(canvas, t, bubble);
    canvas.restore();
    canvas.drawRRect(
      panel.deflate(.5),
      _stroke
        ..shader = null
        ..strokeWidth = 1
        ..color = _white.withValues(alpha: .07),
    );
  }

  void _aurora(Canvas canvas, double time) {
    for (var i = 0; i < _blobs.length; i++) {
      final b = _blobs[i];
      final a = 2 * math.pi * b.$8 * time / _M.loop + b.$9;
      canvas
        ..save()
        ..translate(b.$1 + b.$6 * math.sin(a), b.$2 + b.$7 * math.cos(a))
        ..rotate(b.$5 * math.pi / 180)
        ..scale(b.$3, b.$4)
        ..drawCircle(Offset.zero, 1, _blobPaints[i])
        ..restore();
    }
  }

  void _card(Canvas canvas, double p, double t) {
    final r = s.cardRect(p);
    final shape = RRect.fromRectAndRadius(
      r,
      Radius.circular(math.max(0, _M.lerp(_M.cardRadius, _M.dockRadius, p))),
    );
    final fade = clamp01(1 - p * 2.5);
    canvas
      ..save()
      ..clipRRect(shape);
    canvas
      ..drawRRect(shape, _fill..color = const Color.fromRGBO(18, 14, 30, .4))
      ..drawRRect(shape, _fill..color = _white.withValues(alpha: .05));
    // A magenta glow along the bottom edge.
    canvas
      ..save()
      ..translate(r.left + r.width * .56, r.bottom + 4)
      ..scale(r.width * .62, math.min(72, r.height * .62))
      ..drawCircle(Offset.zero, 1, _glowPaint)
      ..restore();

    if (fade > .001) {
      final a = s.assistantRect(p);
      paintAbout(canvas, a.center, scale: s.presses[0].value(t), () {
        paintGroup(canvas, a, fade, () {
          final label = textPainter(_M.assistant, _assistantStyle);
          label.paint(canvas, Offset(a.left, a.center.dy - label.height / 2));
          canvas
            ..save()
            ..translate(a.left + label.width + 5, a.center.dy - 5)
            ..drawPath(
              _chevron,
              _icon
                ..strokeWidth = 1.4
                ..color = _white,
            )
            ..restore();
        });
      });
      _heading(canvas, r, fade, t);
    }
    _field(canvas, p, t);
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.5),
      _stroke
        ..strokeWidth = 1
        ..color =
            _white // a shader is multiplied by the paint's alpha
        ..shader = ui.Gradient.linear(r.topLeft, r.bottomLeft, [
          _violet.withValues(alpha: .8),
          _magenta.withValues(alpha: .95),
        ]),
    );
  }

  /// The heading, letter by letter: each one fades, sharpens and slides in after the one before.
  void _heading(Canvas canvas, Rect card, double fade, double t) {
    final words = _M.heading.split(' ');
    final count = words.fold(0, (n, w) => n + w.length).toDouble();
    var total = _M.headingGap * (words.length - 1);
    for (final w in words) {
      for (final c in w.split('')) {
        total += textPainter(c, _headingStyle).width;
      }
    }
    final p = s.model.reveal.value(t);
    final reduced = s.reducedMotion;
    final box = Rect.fromLTWH(
      card.left,
      card.top + _M.headingY,
      card.width,
      28,
    );
    paintGroup(canvas, box, fade, () {
      var x = card.left + (card.width - total) / 2;
      var index = 0;
      for (final w in words) {
        for (final c in w.split('')) {
          final letter = textPainter(c, _headingStyle);
          final begin = index / count * (1 - _M.revealSpan);
          final q = reduced ? clamp01(p) : clamp01((p - begin) / _M.revealSpan);
          final at = Offset(
            x + (q - 1) * _M.revealShift,
            box.center.dy - letter.height / 2,
          );
          if (q > .001) {
            paintGroup(
              canvas,
              at & letter.size,
              q,
              () => letter.paint(canvas, at),
              blur: (1 - q) * _M.revealBlur,
            );
          }
          x += letter.width;
          index++;
        }
        x += _M.headingGap;
      }
    });
  }

  void _field(Canvas canvas, double p, double t) {
    final m = s.model;
    final f = s.fieldRect(p);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        f,
        Radius.circular(math.max(0, _M.lerp(_M.fieldRadius, _M.dockRadius, p))),
      ),
      _fill..color = _white.withValues(alpha: _M.lerp(.16, .08, p)),
    );

    // The sentence: placeholder, words, caret.
    final o = _M.textOrigin(p);
    final line = Rect.fromLTWH(o.dx, o.dy, _M.textWidth, _M.line);
    final words = m.words;
    final caretShown = s.focus.hasFocus || (s.scripted && words.isNotEmpty);
    final caret = caretShown ? m.caret(t) : 0.0;
    final ph = m.placeholder.value(t);
    if (ph > .001) {
      paintGroup(canvas, line.inflate(4), ph, () {
        final text = textPainter(
          _M.placeholder,
          _sentenceStyle.copyWith(color: _white.withValues(alpha: .42)),
        );
        text.paint(canvas, Offset(o.dx, line.center.dy - text.height / 2));
        if (words.isEmpty) _caret(canvas, o.dx, line.center.dy, caret);
      });
    }
    if (words.isNotEmpty) {
      canvas
        ..save()
        ..clipRect(line);
      var total = _M.gap * (words.length - 1);
      for (final w in words) {
        total += textPainter(w, _sentenceStyle).width;
      }
      var x = o.dx - math.max(0, total + _M.caretRoom - _M.textWidth);
      for (var i = 0; i < words.length; i++) {
        final k = m.tint(i, t);
        final style = k <= 0
            ? _sentenceStyle
            : _sentenceStyle.copyWith(color: Color.lerp(_white, _tint, k));
        final word = textPainter(words[i], style);
        word.paint(canvas, Offset(x, line.center.dy - word.height / 2));
        x += word.width;
        if (i == words.length - 1)
          _caret(
            canvas,
            x + (m.text.endsWith(' ') ? _M.gap : .5),
            line.center.dy,
            caret,
          );
        x += _M.gap;
      }
      canvas.restore();
    }

    // Plus, and the microphone that becomes a white arrow disc.
    final plus = s.plusCenter(p);
    paintAbout(canvas, plus, scale: s.presses[1].value(t), () {
      canvas
        ..save()
        ..translate(plus.dx - 8, plus.dy - 8)
        ..drawPath(
          _plus,
          _icon
            ..strokeWidth = 1.5
            ..color = _white.withValues(alpha: .85),
        )
        ..restore();
    });
    final action = s.actionCenter(p);
    final r = m.ready.value(t);
    paintAbout(canvas, action, scale: s.presses[2].value(t), () {
      final micA = clamp01(1 - r);
      if (micA > .001) {
        paintAbout(
          canvas,
          action,
          scale: s.reducedMotion ? 1 : _M.lerp(1, .5, r),
          () {
            canvas
              ..save()
              ..translate(action.dx - 8, action.dy - 8)
              ..drawPath(
                _mic,
                _icon
                  ..strokeWidth = 1.4
                  ..color = _white.withValues(alpha: .85 * micA),
              )
              ..restore();
          },
        );
      }
      final arrowA = clamp01(r);
      if (arrowA > .001) {
        paintAbout(canvas, action, scale: m.arrow.value(t), () {
          canvas.drawCircle(
            action,
            14,
            _fill..color = _white.withValues(alpha: arrowA),
          );
          canvas
            ..save()
            ..translate(action.dx - 8, action.dy - 8)
            ..drawPath(
              _arrowIcon,
              _icon
                ..strokeWidth = 1.8
                ..color = rgb(0x1B1626, arrowA),
            )
            ..restore();
        });
      }
    });
  }

  void _caret(Canvas canvas, double x, double cy, double alpha) {
    if (alpha <= .001) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, cy - 9, 1.5, 18),
        const Radius.circular(.75),
      ),
      _fill..color = _white.withValues(alpha: alpha),
    );
  }

  /// The bubble's size around [text]: up to 260 pt wide, the words wrapping inside.
  Size _bubbleSize(String text) {
    final p = _bubbleText(text);
    return Size(
      p.width + 2 * _M.bubblePadX,
      math.max(_M.line, p.height) + 2 * _M.bubblePadY,
    );
  }

  TextPainter _bubbleText(String text) {
    final inner = _M.bubbleMax - 2 * _M.bubblePadX;
    final one = textPainter(text, _sentenceStyle);
    return one.width <= inner
        ? one
        : textPainter(text, _sentenceStyle, width: inner);
  }

  /// The sent message: it leaves the field as bare text and lands at the top right as a bubble.
  void _bubble(Canvas canvas, double t, Size size) {
    final m = s.model;
    final shown = m.bubble.value(t);
    if (shown <= .001 || m.sent.isEmpty) return;
    final p = m.fly.value(t);
    final q = clamp01(p);
    final lift = math.sin(math.pi * q);
    final fill = clamp01((q - .15) / .6);
    final x = _M.lerp(
      m.from.dx - _M.bubblePadX,
      _M.width - _M.margin - size.width,
      p,
    );
    final y =
        _M.lerp(m.from.dy - _M.bubblePadY, _M.bubbleTop, p) - lift * _M.flyArc;
    final rect = Offset(x, y) & size;
    paintGroup(canvas, rect.inflate(4), shown, () {
      paintAbout(canvas, rect.center, scale: 1 + _M.flyScale * lift, () {
        final shape = RRect.fromRectAndRadius(
          rect,
          Radius.circular((_M.line + 2 * _M.bubblePadY) / 2),
        );
        if (fill > .001) {
          canvas.drawRRect(
            shape,
            _fill..color = _accent.withValues(alpha: fill),
          );
          canvas.drawRRect(
            shape.deflate(.5),
            _stroke
              ..shader = null
              ..strokeWidth = 1
              ..color = _bubbleEdge.withValues(alpha: .7 * fill),
          );
        }
        final text = _bubbleText(m.sent);
        final inner = math.max(_M.line, text.height);
        text.paint(
          canvas,
          Offset(
            x + _M.bubblePadX,
            y + _M.bubblePadY + (inner - text.height) / 2,
          ),
        );
      });
    });
  }

  void _thinking(Canvas canvas, double t, double bubbleHeight) {
    final m = s.model;
    final k = m.thinking.value(t);
    final a = clamp01(k);
    if (a <= .001) return;
    final reduced = s.reducedMotion;
    final top = _M.bubbleTop + bubbleHeight + 12;
    final row = Rect.fromLTWH(_M.margin, top, 52, 30);
    paintGroup(canvas, row.inflate(8), a, () {
      paintAbout(
        canvas,
        row.centerLeft,
        scale: reduced ? 1 : _M.lerp(.8, 1, k),
        () {
          final cap = RRect.fromRectAndRadius(row, const Radius.circular(15));
          canvas
            ..drawRRect(cap, _fill..color = _white.withValues(alpha: .1))
            ..drawRRect(
              cap.deflate(.5),
              _stroke
                ..shader = null
                ..strokeWidth = 1
                ..color = _white.withValues(alpha: .14),
            );
          for (var i = 0; i < 3; i++) {
            var e = 1.0;
            if (!reduced) {
              final u =
                  math.max(0.0, s.ambient - i * _M.pulseStagger) / _M.pulse;
              final n = u.floor();
              final f = u - n;
              e = Curves.easeInOut.transform(n.isEven ? f : 1 - f);
            }
            canvas.drawCircle(
              Offset(
                row.left + 12 + 3 + i * 11,
                row.center.dy + (reduced ? 0 : 1 - 3.5 * e),
              ),
              3,
              _fill
                ..color = _white.withValues(alpha: reduced ? 1 : .35 + .65 * e),
            );
          }
        },
      );
    });
  }

  @override
  bool shouldRepaint(_CardPainter oldDelegate) => true;
}
