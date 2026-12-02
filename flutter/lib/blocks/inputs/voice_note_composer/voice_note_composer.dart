import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = VoiceNoteComposerMetrics;
typedef _P = VoiceNoteComposerPalette;
typedef _C = VoiceNoteControl;
typedef _Phase = VoiceNotePhase;

/// Frosted chat composer on a sunset panel that records a voice note in place. The waveform icon
/// starts a take: bars scroll in from the right under a running timer. Stop turns it into a
/// preview with a play button and a scrubber; send lifts it out of the composer into a bubble that
/// shows "Generating transcript…" under a shimmer, then unfolds the transcript.
///
/// Nothing is recorded: the waveform is a fixed pattern drawn as if it were live, and
/// [onRecordStart] / [onRecordEnd] are where a real recorder is connected.
class VoiceNoteComposer extends StatefulWidget {
  const VoiceNoteComposer({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'What’s on your mind',
    this.incoming = 'How was the flight?',
    this.generatingLabel = 'Generating transcript…',
    this.transcript = 'Just landed in Lisbon. The light here is unreal!',
    this.onSend,
    this.onRecordStart,
    this.onRecordEnd,
    this.onSendVoice,
    this.onDiscard,
    this.onAttach,
  });

  /// Records, previews and sends a voice note in a loop, without opening the keyboard.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [VoiceNoteComposerMetrics.loop]).
  final double? previewTime;
  final String placeholder, incoming, generatingLabel, transcript;

  /// Called with the typed text when the send button or the keyboard's send key is pressed.
  final ValueChanged<String>? onSend;
  final VoidCallback? onRecordStart, onDiscard, onAttach;

  /// Called with the length of the take in seconds when stop is pressed / the preview is sent.
  final ValueChanged<double>? onRecordEnd, onSendVoice;

  @override
  State<VoiceNoteComposer> createState() => VoiceNoteComposerState();
}

class VoiceNoteComposerState extends State<VoiceNoteComposer>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = VoiceNoteComposerModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt;
  bool _started = false;
  int? _pointer;

  VoiceNoteComposerModel? _preview;
  double? _previewAt;

  bool get _auto => widget.autoPlay && !reducedMotion;

  VoiceNoteComposerModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = VoiceNoteComposerModel.at(p, reduced: reducedMotion);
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
    final reduced = MediaQuery.disableAnimationsOf(context);
    model.reduced = reduced;
    if (!_started) {
      _started = true;
      reducedMotion = reduced;
      _startScript(widget.autoPlay && !reduced);
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(VoiceNoteComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _startScript(_auto);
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
    if (reduced && model.playing) {
      model
        ..playing = false
        ..holdScript(null, now)
        ..reset(now)
        ..fadeBubble(now);
      _resumeAt = null;
    } else if (!reduced && widget.autoPlay && !model.playing) {
      _startScript(true);
    }
    _frame.value++;
  }

  void _startScript(bool on) {
    model.playing = on;
    _loopStart = now;
    _loopT = 0;
    model.epoch = now;
    wake();
  }

  /// Any touch stops the script; it comes back a few seconds after the last one.
  void _touch() {
    model
      ..playing = false
      ..holdScript(null, now);
    _resumeAt = _auto ? now + _K.resumeAfter : null;
    wake();
  }

  void _focusChanged() {
    // A tap on the field takes the composer over from the script and starts from rest.
    if (focus.hasFocus && model.playing) model.reset(now);
    _touch();
    _frame.value++;
  }

  void _textChanged() {
    model.setHasText(field.text.isNotEmpty, now);
    _frame.value++;
    wake();
  }

  void _sendText() {
    final sent = field.text;
    if (sent.isEmpty) return;
    field.clear();
    widget.onSend?.call(sent);
  }

  /// The main button, pressed by hand.
  void pressMain() {
    _touch();
    final action = model.pressMain(now);
    switch (action) {
      case VoiceNoteAction.recordStart:
        focus.unfocus();
        widget.onRecordStart?.call();
      case VoiceNoteAction.recordEnd:
        widget.onRecordEnd?.call(model.take);
      case VoiceNoteAction.sendVoice:
        widget.onSendVoice?.call(model.sent);
      case VoiceNoteAction.sendText:
        _sendText();
      case VoiceNoteAction.none:
        break;
    }
    _after();
  }

  void togglePreview() {
    _touch();
    model.togglePreview(now);
    _after();
  }

  void toggleBubble() {
    _touch();
    model.toggleBubble(now);
    _after();
  }

  void discard() {
    _touch();
    model.discard(now);
    widget.onDiscard?.call();
    _after();
  }

  void _after() {
    if (model.wantsResume) {
      model.wantsResume = false;
      _resumeAt = _auto ? now + _K.resumeAfter : null;
    }
    _frame.value++;
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (model.playing ||
          _resumeAt != null ||
          model.phase != _Phase.idle ||
          model.generating ||
          model.bubblePlaying ||
          !model.settled(now));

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
      model.runTimers(now);
    }
    if (model.wantsResume) {
      model.wantsResume = false;
      _resumeAt = _auto ? now + _K.resumeAfter : null;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      // A take in progress is never cut short.
      if (_auto && !focus.hasFocus && model.phase != _Phase.recording) {
        model
          ..reset(now)
          ..fadeBubble(now);
        field.clear();
        _startScript(true);
      }
    }
    _frame.value++;
  }

  // Touch: the painted buttons are hit-tested against the same rects the painter uses.

  final _bubble = VoiceNoteBubble();

  _C? _hit(Offset p) {
    final m = model;
    _bubble.update(m, now);
    bool inBox(double x, double y, double s) =>
        Rect.fromLTWH(x, y, s, s).contains(p);
    if (inBox(_K.pillX + _K.mainX, _K.rowY + 4, 36)) return _C.main;
    if (m.phase == _Phase.preview) {
      if (inBox(_K.pillX + _K.discardX, _K.rowY + 7, 30)) return _C.discard;
      if (inBox(_K.pillX + 4, _K.rowY + 4, 36)) return _C.play;
    }
    if (inBox(_K.pad, _K.rowY + 2, _K.plus)) return _C.attach;
    if (_bubble.ink > .5 &&
        inBox(_bubble.rect.left + 12, _bubble.rect.top + 12, 32)) {
      return _C.bubble;
    }
    return null;
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    final c = _hit(e.localPosition);
    if (c != null) {
      HapticFeedback.lightImpact();
      model.holdFinger(c, now);
      _frame.value++;
      wake();
    }
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final held = model.fingerPress;
    model.holdFinger(null, now);
    final c = _hit(e.localPosition);
    if (held != null && c == held) {
      switch (c!) {
        case _C.attach:
          widget.onAttach?.call();
        case _C.main:
          pressMain();
        case _C.play:
          togglePreview();
        case _C.discard:
          discard();
        case _C.bubble:
          toggleBubble();
      }
    } else if (held == null &&
        model.phase == _Phase.idle &&
        _fieldRect.contains(e.localPosition)) {
      focus.requestFocus();
    }
    _frame.value++;
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    model.holdFinger(null, now);
    _frame.value++;
    wake();
  }

  static const _fieldRect = Rect.fromLTWH(
    _K.pillX + 16,
    _K.rowY,
    _K.pillWidth - 16 - 44,
    _K.pillHeight,
  );

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Voice note composer',
      hint: 'Record a voice note, preview it and send it',
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _down,
          onPointerUp: _up,
          onPointerCancel: _cancel,
          child: ListenableBuilder(
            listenable: _frame,
            builder: (context, _) => _layers(shown, clock),
          ),
        ),
      ),
    );
  }

  Widget _layers(VoiceNoteComposerModel m, double t) {
    final idle = (1 - m.rec.at(t)) * (1 - m.pre.at(t));
    final preview = m.phase == _Phase.preview;
    _bubble.update(m, t);
    final bubble = _bubble.rect;
    final bubbleOn = _bubble.ink >= .5;
    Widget button(Rect r, String label, VoidCallback onTap) =>
        Positioned.fromRect(
          rect: r,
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
          child: CustomPaint(painter: _ComposerPainter(this, m, t, widget)),
        ),
        Positioned.fromRect(
          rect: _fieldRect,
          child: Opacity(
            opacity: clamp01(idle),
            child: IgnorePointer(
              ignoring: m.phase != _Phase.idle,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  textField: true,
                  label: widget.placeholder,
                  child: EditableText(
                    controller: field,
                    focusNode: focus,
                    maxLines: 1,
                    style: typeStyle(15, _P.ink),
                    cursorColor: _P.ink,
                    backgroundCursorColor: _P.mute,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendText(),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.previewTime == null) ...[
          button(
            const Rect.fromLTWH(_K.pad, _K.rowY + 2, _K.plus, _K.plus),
            'Attach',
            () => widget.onAttach?.call(),
          ),
          button(
            const Rect.fromLTWH(_K.pillX + _K.mainX, _K.rowY + 4, 36, 36),
            m.phase == _Phase.recording
                ? 'Stop recording'
                : preview || m.hasText
                ? 'Send'
                : 'Record a voice note',
            pressMain,
          ),
          if (preview) ...[
            button(
              const Rect.fromLTWH(_K.pillX + 4, _K.rowY + 4, 36, 36),
              m.previewPlaying ? 'Stop' : 'Play',
              togglePreview,
            ),
            button(
              const Rect.fromLTWH(_K.pillX + _K.discardX, _K.rowY + 7, 30, 30),
              'Discard',
              discard,
            ),
          ],
          if (bubbleOn)
            button(
              Rect.fromLTWH(bubble.left + 12, bubble.top + 12, 32, 32),
              m.bubblePlaying ? 'Stop' : 'Play voice note',
              toggleBubble,
            ),
        ],
      ],
    );
  }
}

final _plusPath = Path()
  ..moveTo(9, 3.5)
  ..lineTo(9, 14.5)
  ..moveTo(3.5, 9)
  ..lineTo(14.5, 9);
final _crossPath = Path()
  ..moveTo(5, 5)
  ..lineTo(13, 13)
  ..moveTo(13, 5)
  ..lineTo(5, 13);
final _arrowPath = Path()
  ..moveTo(9, 14.5)
  ..lineTo(9, 3.5)
  ..moveTo(4.5, 8)
  ..lineTo(9, 3.5)
  ..lineTo(13.5, 8);

/// Five bars of a waveform: the icon that starts a take.
final _wavePath = () {
  final p = Path();
  const heights = [4.0, 9, 14, 8, 3];
  for (var i = 0; i < heights.length; i++) {
    final x = 3 + 3.0 * i;
    p
      ..moveTo(x, 9 - heights[i] / 2)
      ..lineTo(x, 9 + heights[i] / 2);
  }
  return p;
}();
final _trianglePath = Path()
  ..moveTo(6, 4.2)
  ..lineTo(14, 9)
  ..lineTo(6, 13.8)
  ..close();
final _pausePath = Path()
  ..addRect(const Rect.fromLTWH(5.4, 4.6, 2, 8.8))
  ..addRect(const Rect.fromLTWH(10.6, 4.6, 2, 8.8));

final _sky = Paint()
  ..shader = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _K.height),
    _P.sky,
    _P.skyStops,
  );
final _liveShader = ui.Gradient.linear(
  const Offset(_K.pillX + _K.liveLeft, 0),
  const Offset(_K.pillX + _K.liveLeft + _K.liveFade, 0),
  [_P.ink.withValues(alpha: 0), _P.ink],
);

// Bars are round-capped 2 pt lines: the same shape as SwiftUI's 2 pt rounded rects.
final _barInk = Float32List(4 * 64), _barFaint = Float32List(4 * 64);

class _ComposerPainter extends CustomPainter {
  _ComposerPainter(this.state, this.m, this.t, this.widget);

  final VoiceNoteComposerState state;
  final VoiceNoteComposerModel m;
  final double t;
  final VoiceNoteComposer widget;

  static final _fill = Paint();
  static final _bars = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  static final _icon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  bool get _reduced => m.reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final bubble = VoiceNoteBubble()..update(m, t);
    final rec = m.rec.at(t), pre = m.pre.at(t), arm = m.arm.at(t);
    final idle = (1 - rec) * (1 - pre);
    const panel = Rect.fromLTWH(0, 0, _K.width, _K.height);
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(panel, const Radius.circular(_K.radius)),
      )
      ..drawRect(panel, _sky);
    _fill.color = _P.frost;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(
            _K.pad,
            _K.incomingY,
            _K.incomingWidth,
            _K.incomingHeight,
          ),
          const Radius.circular(18),
        ),
        _fill,
      )
      ..drawCircle(
        const Offset(_K.pad + _K.plus / 2, _K.rowY + 2 + _K.plus / 2),
        _K.plus / 2,
        _fill,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          _K.pill,
          const Radius.circular(_K.pillHeight / 2),
        ),
        _fill,
      );

    // The take: a bar is born at the right end every sixteenth of a second and travels left.
    if (rec > 0) {
      final head = math.max(t - m.recordAt, 0.0) * _K.rate;
      final newest = head.floor() - 1;
      var n = 0;
      for (var k = math.max(0, newest - _K.liveBars); k <= newest; k++) {
        final age = head - (k + 1);
        final g = 1 - math.min(age / (_K.growSeconds * _K.rate), 1.0);
        final grown = 1 - g * g * g;
        n = _addBar(
          _barInk,
          n,
          _K.pillX + _K.liveRight - age * _K.pitch,
          _K.pill.center.dy,
          voiceLevel(k) * (_reduced ? 1 : grown),
        );
      }
      _bars
        ..shader = _liveShader
        ..color = rgb(0xFFFFFF, rec);
      canvas.drawRawPoints(
        ui.PointMode.lines,
        Float32List.sublistView(_barInk, 0, n),
        _bars,
      );
      _bars.shader = null;
    }

    // The preview: the same take, squeezed between the play button and its length.
    if (pre > 0) {
      final played = m.previewPlaying
          ? clamp01((t - m.previewAt) / m.take)
          : null;
      _drawTake(
        canvas,
        bars: _K.previewBars,
        x: _K.pillX + _K.previewX + bubble.carry.dx,
        y: _K.pill.center.dy + bubble.carry.dy,
        seconds: m.take,
        played: played,
        settle: _reduced ? null : t - m.stopAt,
        opacity: pre,
      );
    }

    if (bubble.fill > 0) {
      _fill.color = _P.frost.withValues(alpha: .55 * bubble.fill);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bubble.rect, Radius.circular(bubble.radius)),
        _fill,
      );
    }
    if (bubble.ink > 0) {
      final played = m.bubblePlaying
          ? clamp01((t - m.bubbleAt) / m.sent)
          : null;
      _drawTake(
        canvas,
        bars: _K.bubbleBars,
        x: bubble.rect.left + 52,
        y: bubble.rect.top + 28,
        seconds: m.sent,
        played: played,
        settle: null,
        opacity: bubble.ink,
      );
    }

    // The message already in the chat.
    final incoming = textPainter(widget.incoming, typeStyle(15, _P.ink));
    incoming.paint(
      canvas,
      Offset(
        _K.pad + 14,
        _K.incomingY + (_K.incomingHeight - incoming.height) / 2,
      ),
    );

    if (bubble.ink > 0) _paintBubble(canvas, bubble);
    _paintComposer(canvas, bubble, rec, pre, arm, idle);
    canvas.restore();
  }

  void _paintBubble(Canvas canvas, VoiceNoteBubble bubble) {
    final r = bubble.rect;
    paintGroup(canvas, r.inflate(4), bubble.ink, () {
      canvas
        ..save()
        ..translate(r.left, r.top);
      _pressed(canvas, _C.bubble, const Offset(28, 28), () {
        _fill.color = _P.well;
        canvas.drawCircle(const Offset(28, 28), 16, _fill);
        _playIcon(canvas, const Offset(28, 28), m.bubblePlaying);
      });

      // The label, with the shimmer: two windows keep crossing it and show a darker copy.
      final label = textPainter(widget.generatingLabel, typeStyle(13, _P.mute));
      const box = Rect.fromLTWH(12, _K.bubbleTextY, _K.bubbleText, _K.textLine);
      final labelY = _K.bubbleTextY + (_K.textLine - label.height) / 2;
      paintGroup(canvas, box, 1 - math.min(1.0, m.unfold.at(t) * 3), () {
        canvas
          ..save()
          ..clipRect(box);
        label.paint(canvas, Offset(12, labelY));
        if (!_reduced) {
          final sweep =
              (math.max(t - m.sentAt, 0.0) % _K.shimmerSeconds) /
              _K.shimmerSeconds;
          for (final (width, ink) in _P.shimmerWindows) {
            final x =
                -_K.shimmerWidth +
                (_K.bubbleText + _K.shimmerWidth) * sweep +
                (_K.shimmerWidth - width) / 2;
            final copy = textPainter(
              widget.generatingLabel,
              typeStyle(13, _P.ink.withValues(alpha: ink)),
            );
            canvas
              ..save()
              ..clipRect(
                Rect.fromLTWH(12 + x, _K.bubbleTextY, width, _K.textLine),
              );
            copy.paint(canvas, Offset(12, labelY));
            canvas.restore();
          }
        }
        canvas.restore();
      });

      // The transcript is uncovered from its first line down as the bubble grows.
      if (m.transcribed) {
        final unfold = m.unfold.at(t);
        final text = textPainter(
          widget.transcript,
          typeStyle(13, _P.ink, lineHeight: _K.textLine),
          width: _K.bubbleText,
          maxLines: 2,
        );
        final shown = Rect.fromLTWH(
          12,
          _K.bubbleTextY,
          _K.bubbleText,
          _K.textLine * (1 + clamp01(unfold)),
        );
        paintGroup(canvas, shown, clamp01(unfold * 1.5), () {
          canvas
            ..save()
            ..clipRect(shown);
          text.paint(canvas, const Offset(12, _K.bubbleTextY - 1.25));
          canvas.restore();
        });
      }

      final length = textPainter(
        voiceClock(m.sent),
        typeStyle(12, _P.mute, tabular: true),
      );
      length.paint(
        canvas,
        Offset(
          _K.bubbleWidth - 12 - length.width,
          r.height - 12 - _K.textLine + (_K.textLine - length.height) / 2,
        ),
      );
      canvas.restore();
    });
  }

  void _paintComposer(
    Canvas canvas,
    VoiceNoteBubble bubble,
    double rec,
    double pre,
    double arm,
    double idle,
  ) {
    const midY = _K.rowY + _K.pillHeight / 2;
    _pressed(
      canvas,
      _C.attach,
      const Offset(_K.pad + _K.plus / 2, _K.rowY + 2 + _K.plus / 2),
      () => _strokeIcon(
        canvas,
        _plusPath,
        const Offset(_K.pad + _K.plus / 2, _K.rowY + 2 + _K.plus / 2),
        1.8,
        _P.ink,
      ),
    );

    // The field's placeholder, and the caret the script draws since it never focuses the field.
    if (idle > 0) {
      paintGroup(canvas, VoiceNoteComposerState._fieldRect, idle, () {
        if (!m.hasText) {
          final p = textPainter(widget.placeholder, typeStyle(15, _P.mute));
          p.paint(canvas, Offset(_K.pillX + 16, midY - p.height / 2));
        }
        if (m.playing && m.phase == _Phase.idle && (t - m.epoch) % 1 < .55) {
          _fill.color = _P.ink;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(_K.pillX + 14, midY - 10, 1.5, 20),
              const Radius.circular(.75),
            ),
            _fill,
          );
        }
      });
    }

    final medium = typeStyle(
      13,
      _P.ink,
      weight: FontWeight.w500,
      tabular: true,
    );
    if (rec > 0) {
      final elapsed = m.phase == _Phase.recording ? t - m.recordAt : m.take;
      final p = textPainter(voiceClock(elapsed), medium);
      paintGroup(canvas, _K.pill, rec, () {
        p.paint(
          canvas,
          Offset(_K.pillX + _K.timerRight - p.width, midY - p.height / 2),
        );
      });
    }

    if (pre > 0) {
      final c = bubble.carry;
      final p = textPainter(voiceClock(m.take), medium);
      paintGroup(canvas, _K.pill.shift(c).inflate(4), pre, () {
        p.paint(
          canvas,
          Offset(_K.pillX + _K.discardX - 2 - p.width, midY - p.height / 2) + c,
        );
        final play = Offset(_K.pillX + 22, _K.rowY + 22) + c;
        _pressed(
          canvas,
          _C.play,
          play,
          () => _playIcon(canvas, play, m.previewPlaying),
        );
      });
      paintGroup(canvas, _K.pill, pre, () {
        const cross = Offset(_K.pillX + _K.discardX + 15, _K.rowY + 22);
        _pressed(
          canvas,
          _C.discard,
          cross,
          () => _strokeIcon(canvas, _crossPath, cross, 1.7, _P.mute),
        );
      });
    }

    // The button at the right end of the pill: it starts a take, stops it, or sends what is there.
    final wave = idle * (1 - arm);
    final arrow = math.max(pre, idle * arm);
    const main = Offset(_K.pillX + _K.mainX + 18, _K.rowY + 22);
    _pressed(canvas, _C.main, main, () {
      final disc = math.max(rec, arrow);
      if (disc > 0) {
        _fill.color = _P.well.withValues(alpha: .1 * clamp01(disc));
        canvas.drawCircle(main, 18, _fill);
      }
      if (wave > 0) {
        _scaled(canvas, main, .6 + .4 * wave, () {
          _strokeIcon(
            canvas,
            _wavePath,
            main,
            1.8,
            _P.ink.withValues(alpha: clamp01(wave)),
          );
        });
      }
      if (rec > 0) {
        _scaled(canvas, main, .6 + .4 * rec, () {
          _fill.color = _P.ink.withValues(alpha: clamp01(rec));
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: main, width: 12, height: 12),
              const Radius.circular(3.5),
            ),
            _fill,
          );
        });
      }
      if (arrow > 0) {
        _scaled(canvas, main, .6 + .4 * arrow, () {
          _strokeIcon(
            canvas,
            _arrowPath,
            main,
            1.9,
            _P.ink.withValues(alpha: clamp01(arrow)),
          );
        });
      }
    });
  }

  /// A button's label under its press scale.
  void _pressed(Canvas canvas, _C c, Offset centre, void Function() draw) {
    final p = m.press(c, t);
    if (p <= 0) return draw();
    _scaled(canvas, centre, 1 - (1 - _K.pressScale) * p, draw);
  }

  void _scaled(Canvas canvas, Offset c, double s, void Function() draw) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(s)
      ..translate(-c.dx, -c.dy);
    draw();
    canvas.restore();
  }

  /// An 18 pt icon path centred on [c].
  void _strokeIcon(
    Canvas canvas,
    Path path,
    Offset c,
    double width,
    Color color,
  ) {
    _icon
      ..strokeWidth = width
      ..color = color;
    canvas
      ..save()
      ..translate(c.dx - 9, c.dy - 9)
      ..drawPath(path, _icon)
      ..restore();
  }

  void _playIcon(Canvas canvas, Offset c, bool playing) {
    final path = playing ? _pausePath : _trianglePath;
    _fill.color = _P.ink;
    _icon
      ..strokeWidth = 1.6
      ..color = _P.ink;
    canvas
      ..save()
      ..translate(c.dx - 9, c.dy - 9)
      ..drawPath(path, _fill)
      ..drawPath(path, _icon)
      ..restore();
  }

  /// A finished take as [bars] bars. While it plays, the part behind the playhead keeps its ink.
  void _drawTake(
    Canvas canvas, {
    required int bars,
    required double x,
    required double y,
    required double seconds,
    required double? played,
    required double? settle,
    required double opacity,
  }) {
    final samples = math.max(1, (seconds * _K.rate).floor());
    var a = 0, b = 0;
    for (var i = 0; i < bars; i++) {
      // Stopping sends one ripple along the bars before they stand still.
      final ripple = settle == null
          ? 1.0
          : 1 + _K.ripple * voiceWobble(settle - i * .008);
      final level = voiceLevel(i * samples ~/ bars) * ripple;
      final bx = x + i * _K.pitch;
      if (played != null && i >= played * bars) {
        b = _addBar(_barFaint, b, bx, y, level);
      } else {
        a = _addBar(_barInk, a, bx, y, level);
      }
    }
    final o = clamp01(opacity);
    _bars.color = _P.ink.withValues(alpha: o);
    canvas.drawRawPoints(
      ui.PointMode.lines,
      Float32List.sublistView(_barInk, 0, a),
      _bars,
    );
    if (b > 0) {
      _bars.color = _P.ink.withValues(alpha: .32 * o);
      canvas.drawRawPoints(
        ui.PointMode.lines,
        Float32List.sublistView(_barFaint, 0, b),
        _bars,
      );
    }
    if (played != null) {
      final head = x + played * bars * _K.pitch - 1;
      _fill.color = _P.ink.withValues(alpha: o);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(head - .75, y - 14, 1.5, 28),
          const Radius.circular(.75),
        ),
        _fill,
      );
    }
  }

  /// One bar centred at (x + 1, y): a 2 pt round-capped line, 1 pt shorter at each end.
  static int _addBar(
    Float32List list,
    int n,
    double x,
    double y,
    double level,
  ) {
    if (n + 4 > list.length) return n;
    final h = _K.barMin + (_K.barMax - _K.barMin) * level;
    final half = math.max(0.0, h / 2 - 1);
    list[n] = x + 1;
    list[n + 1] = y - half;
    list[n + 2] = x + 1;
    list[n + 3] = y + half;
    return n + 4;
  }

  @override
  bool shouldRepaint(_ComposerPainter old) => true;
}
