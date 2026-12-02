import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ModelPickerPromptMotion;

const _coral = Color(0xFFD97757), _ember = Color(0xFFC6613F);
const _boxFill = Color(0xFF2F2D2B), _ink = Color(0xFFF3EFEA);
const _placeholderInk = Color(0xFF8F8B86), _control = Color(0xFFA8A39D);
const _chipText = Color(0xFFCFCAC4), _chipBorder = Color(0xFF55514D);
const _menuFill = Color(0xFF262422), _menuBorder = Color(0xFF3F3B38);
const _white = Color(0xFFFFFFFF);

// Touch targets.
const _plus = 0, _model = 1, _voice = 2, _send = 3, _stop = 4;
const _chip0 = 10, _row0 = 20, _outside = 99;

/// Dark prompt box of an assistant, glowing on a warm vignette under its name. The box holds the
/// text, a plus, a model picker and one button that changes with the state: a waveform while the
/// field is empty, a coral send button once there is text, and a stop ring while the answer is
/// "generating" (the name lifts and three lines of a faux answer shimmer in under it). The model
/// label opens a small menu of models; choosing one closes it and rolls the label. 350 x 500 pt.
class ModelPickerPrompt extends StatefulWidget {
  const ModelPickerPrompt({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSend,
    this.onStop,
    this.onModelChange,
    this.onChip,
    this.onAttach,
    this.onVoice,
  });

  /// Types the script, sends it, waits for the answer and changes the model, by itself (8.6 s a
  /// loop). Never opens the keyboard.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [ModelPickerPromptMotion.cycle]).
  final double? previewTime;

  /// Called with the trimmed message when the send button or the keyboard's send key is used.
  final ValueChanged<String>? onSend;
  final VoidCallback? onStop;
  final ValueChanged<int>? onModelChange;
  final ValueChanged<String>? onChip;
  final VoidCallback? onAttach, onVoice;

  @override
  State<ModelPickerPrompt> createState() => ModelPickerPromptState();
}

class ModelPickerPromptState extends State<ModelPickerPrompt>
    with SingleTickerProviderStateMixin, EngineClock {
  PromptModel model = PromptModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);

  double loopStart = 0, _loopDone = -1;
  double? _resumeAt;
  bool _applying = false, _entered = false;
  int _down = -1;
  Offset _downAt = Offset.zero;

  /// The press style's scale per touch target (finger presses).
  final presses = <int, PromptChannel>{};

  bool get previewing => widget.previewTime != null;
  bool get playing => model.playing;

  /// The time everything is drawn at.
  double get time => previewing ? widget.previewTime! % _M.cycle : now;

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    _start();
  }

  void _start() {
    final selected = model.selected;
    model = PromptModel(reduced: reducedMotion)..onIdle = _armResume;
    _setField('');
    _resumeAt = null;
    presses.clear();
    if (previewing) {
      model.entered();
      final t = widget.previewTime! % _M.cycle;
      if (widget.autoPlay && !reducedMotion) {
        model.setPlaying(true, 0);
        playPromptScript(model, -1, math.min(t, _M.loop), 0);
        if (t > _M.loop) playPromptScript(model, -1, t - _M.loop, _M.loop);
        model.advance(t);
      }
      return;
    }
    if (_entered) {
      model
        ..entered()
        ..selected = selected
        ..rollFrom = selected;
      for (var i = 0; i < model.checks.length; i++) {
        model.checks[i].jump(i == selected ? 1 : 0);
      }
    } else {
      _entered = true;
      model.enter(now);
    }
    if (widget.autoPlay && !reducedMotion) _play();
  }

  void _play() {
    model.setPlaying(true, now);
    loopStart = now;
    _loopDone = -1;
    _resumeAt = null;
  }

  @override
  void didUpdateWidget(ModelPickerPrompt oldWidget) {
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
    if (_applying || previewing || playing) return;
    model.setHandText(field.text, now);
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    if (previewing) return;
    _armResume();
    _frame.value++;
    wake();
  }

  /// autoPlay comes back once nothing has been touched for a while and the box is at rest.
  void _armResume() {
    if (previewing) return;
    _resumeAt = widget.autoPlay && !reducedMotion && !playing && !focus.hasFocus
        ? now + _M.resumeAfter
        : null;
    wake();
  }

  /// A touch stops the script and leaves the box at rest.
  void _takeOver() {
    if (!playing) return;
    model.setPlaying(false, now);
    model.reset(now);
  }

  void send() {
    final message = model.shown.trim();
    if (!model.send(now)) return;
    if (focus.hasFocus) focus.unfocus();
    HapticFeedback.lightImpact();
    widget.onSend?.call(message);
    _frame.value++;
    wake();
  }

  void stop() {
    if (!model.generating) return;
    HapticFeedback.lightImpact();
    widget.onStop?.call();
    if (model.stop(now)) _setField('');
    _armResume();
    _frame.value++;
    wake();
  }

  void toggleMenu() {
    model.setMenu(!model.menuOpen, now);
    _armResume();
    _frame.value++;
    wake();
  }

  void choose(int index) {
    HapticFeedback.selectionClick();
    if (index != model.selected) widget.onModelChange?.call(index);
    model.choose(index, now);
    _armResume();
    _frame.value++;
    wake();
  }

  @override
  bool get moving {
    if (previewing) return false;
    return playing ||
        model.generating ||
        _resumeAt != null ||
        !model.settled(now) ||
        presses.values.any((p) => !p.settled(now));
  }

  @override
  void onTick(double t, double dt) {
    if (playing) {
      var u = t - loopStart;
      while (u >= _M.loop) {
        playPromptScript(model, _loopDone, _M.loop, loopStart);
        loopStart += _M.loop;
        _loopDone = -1;
        u -= _M.loop;
      }
      playPromptScript(model, _loopDone, u, loopStart);
      _loopDone = u;
    }
    if (model.advance(t)) _setField('');
    final r = _resumeAt;
    if (r != null && t >= r) {
      _resumeAt = null;
      if (!focus.hasFocus &&
          !playing &&
          model.handText.isEmpty &&
          !model.generating &&
          !model.menuOpen) {
        _setField('');
        _play();
      }
    }
    _frame.value++;
  }

  // MARK: geometry and touches

  static const box = Rect.fromLTWH(
    _M.boxX,
    _M.boxTop,
    _M.boxWidth,
    _M.boxHeight,
  );
  static const rowCenter = _M.boxTop + _M.rowY;
  static const plusCenter = Offset(_M.boxX + _M.plusX, rowCenter);
  static const actionCenter = Offset(_M.boxX + _M.actionX, rowCenter);
  static const labelRight = _M.boxX + _M.modelRight;
  static const labelRect = Rect.fromLTWH(
    labelRight - _M.modelName - 13,
    rowCenter - _M.rowHeight / 2,
    _M.modelName + 13,
    _M.rowHeight,
  );
  static const fieldRect = Rect.fromLTWH(
    _M.boxX,
    _M.boxTop,
    _M.boxWidth,
    _M.boxHeight - _M.rowHeight,
  );
  static const textOrigin = Offset(_M.boxX + _M.padX, _M.boxTop + _M.padTop);
  static const menuRect = Rect.fromLTWH(
    _M.boxX + _M.boxWidth - _M.menuWidth,
    _M.boxTop + _M.boxHeight + _M.menuGap,
    _M.menuWidth,
    _M.menuRow * 3 + _M.menuPad * 2,
  );

  static Rect rowRect(int i) => Rect.fromLTWH(
    menuRect.left + _M.menuPad,
    menuRect.top + _M.menuPad + i * _M.menuRow,
    _M.menuWidth - _M.menuPad * 2,
    _M.menuRow,
  );

  static List<Rect>? _chipRects;
  static TextPainter? _chipKey;

  /// The chips' rects, centred under the box (measured again when fonts change).
  static List<Rect> get chipRects {
    final key = textPainter(_M.chips.first, _chipStyle);
    if (!identical(key, _chipKey)) {
      _chipKey = key;
      _chipRects = null;
    }
    return _chipRects ??= _layoutChips();
  }

  static List<Rect> _layoutChips() {
    final widths = [
      for (final c in _M.chips)
        10 + 13 + 6 + textPainter(c, _chipStyle).width + 10,
    ];
    final total =
        widths.fold(0.0, (a, b) => a + b) +
        _M.chipSpacing * (widths.length - 1);
    var x = (_M.width - total) / 2;
    final top = _M.boxTop + _M.boxHeight + _M.chipGap;
    return [
      for (final w in widths)
        Rect.fromLTWH(
          (x += w + _M.chipSpacing) - w - _M.chipSpacing,
          top,
          w,
          _M.chipHeight,
        ),
    ];
  }

  static Rect _button(Offset c) =>
      Rect.fromCenter(center: c, width: 40, height: 40);

  int _hit(Offset o) {
    if (model.menuOpen) {
      for (var i = 0; i < _M.models.length; i++) {
        if (rowRect(i).contains(o)) return _row0 + i;
      }
      return _outside;
    }
    if (_button(plusCenter).contains(o)) return _plus;
    if (labelRect.contains(o)) return _model;
    if (_button(actionCenter).contains(o)) {
      return const [_voice, _send, _stop][model.mode];
    }
    final chips = chipRects;
    for (var i = 0; i < chips.length; i++) {
      if (chips[i].contains(o)) return _chip0 + i;
    }
    return -1;
  }

  double press(int id, double t) => presses[id]?.value(t) ?? 1;

  void _pointerDown(PointerDownEvent e) {
    if (previewing) return;
    _downAt = e.localPosition;
    if (playing) {
      _down = _outside;
      return;
    }
    _down = _hit(e.localPosition);
    if (_down >= _row0 && _down < _outside) {
      model.pressRow(_down - _row0, now);
    } else if (_down >= 0 && _down < _outside) {
      (presses[_down] ??= PromptChannel(1)).animate(_M.pressScale, now, _M.tap);
    }
    wake();
  }

  void _pointerUp(PointerEvent e) {
    final was = _down;
    _down = -1;
    if (was < 0) return;
    if (was >= _row0 && was < _outside) model.pressRow(null, now);
    presses[was]?.animate(1, now, _M.tap);
    wake();
    if (e is! PointerUpEvent) return;
    final o = e.localPosition;
    if (playing) {
      if ((o - _downAt).distance > 18) return;
      _takeOver();
      if (fieldRect.contains(o)) focus.requestFocus();
      _armResume();
      _frame.value++;
      return;
    }
    if (was == _outside) {
      toggleMenu();
      return;
    }
    if (_hit(o) != was) return;
    switch (was) {
      case _plus:
        widget.onAttach?.call();
      case _model:
        toggleMenu();
      case _voice:
        widget.onVoice?.call();
      case _send:
        send();
      case _stop:
        stop();
      default:
        if (was >= _row0) {
          choose(was - _row0);
        } else if (was >= _chip0) {
          widget.onChip?.call(_M.chips[was - _chip0]);
        }
    }
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${_M.name} prompt box',
      hint: 'Type a message, pick a model and send it',
      child: SizedBox(
        width: _M.width,
        height: _M.height,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _pointerDown,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: ListenableBuilder(
            listenable: _frame,
            builder: (context, _) {
              final t = time;
              final m = model;
              final shown = !m.playing && !previewing;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _PromptPainter(this, _frame, widget.previewTime),
                    ),
                  ),
                  Positioned(
                    left: textOrigin.dx,
                    top: textOrigin.dy,
                    width: _M.textWidth,
                    child: IgnorePointer(
                      ignoring: !shown || m.menuOpen,
                      child: Opacity(
                        opacity: shown
                            ? clamp01(m.textAlpha.value(t) * m.box.value(t))
                            : 0,
                        child: Semantics(
                          label: _M.placeholder,
                          textField: true,
                          child: EditableText(
                            controller: field,
                            focusNode: focus,
                            minLines: 1,
                            maxLines: _M.maxLines,
                            style: _textStyle,
                            cursorColor: _coral,
                            backgroundCursorColor: _control,
                            selectionColor: _coral.withValues(alpha: .3),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => send(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ..._semantics(m),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _semantics(PromptModel m) {
    Widget node(Rect r, String label, VoidCallback onTap, {String? value}) =>
        Positioned.fromRect(
          rect: r,
          child: Semantics(
            button: true,
            label: label,
            value: value,
            onTap: onTap,
            child: const SizedBox.expand(),
          ),
        );
    return [
      node(_button(plusCenter), 'Attach', () => widget.onAttach?.call()),
      node(labelRect, 'Model', toggleMenu, value: _M.models[m.selected].$1),
      node(
        _button(actionCenter),
        const ['Dictate', 'Send', 'Stop'][m.mode],
        () => switch (m.mode) {
          0 => widget.onVoice?.call(),
          1 => send(),
          _ => stop(),
        },
      ),
      for (var i = 0; i < _M.chips.length; i++)
        node(chipRects[i], _M.chips[i], () => widget.onChip?.call(_M.chips[i])),
      if (m.menuOpen)
        for (var i = 0; i < _M.models.length; i++)
          node(rowRect(i), _M.models[i].$1, () => choose(i)),
    ];
  }
}

// MARK: drawing

const _serif = '.AppleSystemUIFontSerif';
const _serifFallback = ['New York', 'Georgia', 'serif'];

final _textStyle = TextStyle(
  fontFamily: _serif,
  fontFamilyFallback: _serifFallback,
  fontSize: _M.fontSize,
  color: _ink,
  height: _M.line / _M.fontSize,
  leadingDistribution: TextLeadingDistribution.even,
);
final _placeholderStyle = typeStyle(
  _M.placeholderSize,
  _placeholderInk,
  lineHeight: _M.line,
);
final _nameStyle = TextStyle(
  fontFamily: _serif,
  fontFamilyFallback: _serifFallback,
  fontSize: 38,
  fontWeight: FontWeight.w500,
  color: _white,
);
final _nameGlowStyle = _nameStyle.copyWith(
  color: null,
  foreground: Paint()
    ..color = _white.withValues(alpha: .35)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
);
final _chipStyle = typeStyle(13, _chipText);
final _rowNameStyle = typeStyle(14, _ink, weight: FontWeight.w500);
final _rowDetailStyle = typeStyle(12, _placeholderInk);
final _labelStyles = <int, TextStyle>{};

TextStyle _labelStyle(double open) {
  final k = (open * 20).round();
  return _labelStyles[k] ??= typeStyle(
    13,
    Color.lerp(_control, _ink, k / 20)!,
    weight: FontWeight.w500,
  );
}

/// The assistant's mark: a four-pointed star with a smaller one turned 45° behind it.
final _mark = () {
  final path = Path();
  const s = _M.markSize, c = s / 2;
  void star(double radius, double turn, double pinch) {
    final r = radius * s;
    Offset p(double a, double d) =>
        Offset(c + math.cos(a) * d, c + math.sin(a) * d);
    final start = p(turn, r);
    path.moveTo(start.dx, start.dy);
    for (var step = 1; step <= 4; step++) {
      final a = turn + step * math.pi / 2;
      final ctl = p(a - math.pi / 4, r * pinch * math.sqrt2);
      final to = p(a, r);
      path.quadraticBezierTo(ctl.dx, ctl.dy, to.dx, to.dy);
    }
    path.close();
  }

  star(.5, 0, .1);
  star(.3, math.pi / 4, .16);
  return path;
}();

/// Five bars of a voice waveform in an 18 x 18 box.
final _waveform = () {
  final path = Path();
  const heights = <double>[6, 12, 16, 9, 5];
  for (var i = 0; i < heights.length; i++) {
    path.addRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(1.1 + i * 3.5, 9 - heights[i] / 2, 1.8, heights[i]),
        const Radius.circular(.9),
      ),
    );
  }
  return path;
}();

final _arrow = Path()
  ..moveTo(15, 21)
  ..lineTo(15, 9.5)
  ..moveTo(10, 14.25)
  ..lineTo(15, 9.25)
  ..lineTo(20, 14.25);
final _chevron = Path()
  ..moveTo(.5, .75)
  ..lineTo(4, 4.25)
  ..lineTo(7.5, .75);
final _check = Path()
  ..moveTo(1, 5.4)
  ..lineTo(4.4, 8.8)
  ..lineTo(11, 1.2);

/// The chips' outline icons in a 13 x 13 box: a sparkle, a pencil, an open book, code brackets.
final _chipIcons = [
  Path()
    ..moveTo(6.5, 1)
    ..quadraticBezierTo(7.2, 5.8, 12, 6.5)
    ..quadraticBezierTo(7.2, 7.2, 6.5, 12)
    ..quadraticBezierTo(5.8, 7.2, 1, 6.5)
    ..quadraticBezierTo(5.8, 5.8, 6.5, 1)
    ..close(),
  Path()
    ..moveTo(1.8, 11.2)
    ..lineTo(2.5, 8.3)
    ..lineTo(8.9, 1.9)
    ..lineTo(11.1, 4.1)
    ..lineTo(4.7, 10.5)
    ..close()
    ..moveTo(7.4, 3.4)
    ..lineTo(9.6, 5.6),
  Path()
    ..moveTo(6.5, 3.4)
    ..quadraticBezierTo(4.4, 2.1, 1.5, 2.6)
    ..lineTo(1.5, 10.2)
    ..quadraticBezierTo(4.4, 9.7, 6.5, 11)
    ..quadraticBezierTo(8.6, 9.7, 11.5, 10.2)
    ..lineTo(11.5, 2.6)
    ..quadraticBezierTo(8.6, 2.1, 6.5, 3.4)
    ..lineTo(6.5, 11),
  Path()
    ..moveTo(4.4, 3.2)
    ..lineTo(1.2, 6.5)
    ..lineTo(4.4, 9.8)
    ..moveTo(8.6, 3.2)
    ..lineTo(11.8, 6.5)
    ..lineTo(8.6, 9.8),
];

final _fill = Paint()..isAntiAlias = true;
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _blurred = Paint();

final _glowBase = Paint()
  ..shader = ui.Gradient.radial(
    const Offset(_M.width / 2, _M.glowY),
    _M.glowRadius,
    [
      _ember.withValues(alpha: .34),
      _ember.withValues(alpha: .12),
      _ember.withValues(alpha: 0),
    ],
    [0, .5, 1],
  );
final _glowHot = Paint()
  ..shader = ui.Gradient.radial(
    const Offset(_M.width / 2, _M.glowY),
    _M.glowRadius,
    [_ember.withValues(alpha: .3), _ember.withValues(alpha: 0)],
  );
final _answerPaint = Paint();

class _PromptPainter extends CustomPainter {
  _PromptPainter(this.s, Listenable repaint, this.preview)
    : super(repaint: repaint);

  final ModelPickerPromptState s;
  final double? preview;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time, m = s.model, reduced = m.reduced;
    const glowRect = Rect.fromLTWH(
      _M.width / 2 - _M.glowRadius,
      _M.glowY - _M.glowRadius,
      _M.glowRadius * 2,
      _M.glowRadius * 2,
    );
    canvas.drawRect(glowRect, _glowBase);
    final hot = clamp01(m.glow.value(t));
    if (hot > .001) {
      _glowHot.color = _white.withValues(alpha: hot);
      canvas.drawRect(glowRect, _glowHot);
    }

    _title(canvas, m.lift.value(t), reduced);
    _answer(canvas, m, t, reduced);

    final e = m.box.value(t);
    paintGroup(
      canvas,
      ModelPickerPromptState.box.inflate(40),
      clamp01(e),
      () => paintAbout(
        canvas,
        ModelPickerPromptState.box.center,
        () => _box(canvas, m, t, reduced),
        scale: _M.enterScale + (1 - _M.enterScale) * e,
      ),
      blur: _M.enterBlur * (1 - clamp01(e)),
    );

    _chips(canvas, m, t, reduced);
    _menu(canvas, m, t, reduced);
  }

  void _title(Canvas canvas, double lift, bool reduced) {
    final name = textPainter(_M.name, _nameStyle);
    final glow = textPainter(_M.name, _nameGlowStyle);
    const gap = 9.0;
    final total = _M.markSize + gap + name.width;
    final left = _M.width / 2 - total / 2;
    const cy = _M.titleY;
    paintAbout(canvas, Offset(_M.width / 2, cy - _M.titleLift * lift), () {
      canvas.translate(0, -_M.titleLift * lift);
      canvas.save();
      canvas.translate(left, cy - _M.markSize / 2);
      _blurred
        ..color = _coral.withValues(alpha: .7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
      canvas.drawPath(_mark, _blurred);
      _fill.color = _coral;
      canvas.drawPath(_mark, _fill);
      canvas.restore();
      final o = Offset(left + _M.markSize + gap, cy - name.height / 2);
      glow.paint(canvas, o);
      name.paint(canvas, o);
    }, scale: reduced ? 1 : 1 - (1 - _M.titleLiftScale) * lift);
  }

  void _answer(Canvas canvas, PromptModel m, double t, bool reduced) {
    final sweep = reduced ? .5 : (m.genElapsed(t) / _M.shimmerSweep) % 1;
    final centre = -.4 + 1.8 * sweep;
    for (var i = 0; i < 3; i++) {
      final a = m.answer[i].value(t);
      final alpha = clamp01(a);
      if (alpha <= .001) continue;
      final w = _M.answerWidths[i];
      final y = _M.answerTop + i * (_M.answerLine + _M.answerGap);
      _answerPaint
        ..color = _white.withValues(alpha: alpha)
        ..shader = ui.Gradient.linear(
          Offset(w * (centre - .35), 0),
          Offset(w * (centre + .35), 0),
          [
            _white.withValues(alpha: .13),
            _white.withValues(alpha: .42),
            _white.withValues(alpha: .13),
          ],
          [0, .5, 1],
        );
      canvas
        ..save()
        ..translate(_M.boxX + _M.padX, y)
        ..scale(reduced ? 1 : .2 + .8 * a, 1)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, w, _M.answerLine),
            const Radius.circular(_M.answerLine / 2),
          ),
          _answerPaint,
        )
        ..restore();
    }
  }

  void _box(Canvas canvas, PromptModel m, double t, bool reduced) {
    const box = ModelPickerPromptState.box;
    final rrect = RRect.fromRectAndRadius(
      box,
      const Radius.circular(_M.boxRadius),
    );
    _blurred
      ..color = _coral.withValues(alpha: .22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawRRect(rrect, _blurred);
    _fill.color = _boxFill;
    canvas.drawRRect(rrect, _fill);
    _stroke
      ..color = _coral.withValues(alpha: .3)
      ..strokeWidth = 1;
    canvas.drawRRect(rrect.deflate(.5), _stroke);

    // Placeholder and the script's text with its drawn caret.
    const origin = ModelPickerPromptState.textOrigin;
    final ph = clamp01(m.placeholder.value(t));
    if (ph > .001) {
      final p = textPainter(_M.placeholder, _placeholderStyle, maxLines: 1);
      paintGroup(canvas, box, ph, () => p.paint(canvas, origin));
    }
    if (m.playing) {
      final rows = _wrap(m.typed);
      final start = math.max(0, rows.length - _M.maxLines);
      paintGroup(canvas, box, clamp01(m.textAlpha.value(t)), () {
        for (var i = start; i < rows.length; i++) {
          final y = origin.dy + (i - start) * _M.line;
          final p = textPainter(rows[i], _textStyle);
          p.paint(canvas, Offset(origin.dx, y));
          if (i == rows.length - 1 && m.caretOn) {
            final a = _M.blink(t - m.lastKey);
            if (a > .001) {
              _fill.color = _coral.withValues(alpha: a);
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(
                    origin.dx +
                        p
                            .getOffsetForCaret(
                              TextPosition(offset: rows[i].length),
                              Rect.zero,
                            )
                            .dx +
                        (rows[i].isEmpty ? 0 : 1),
                    y + (_M.line - _M.caretHeight) / 2,
                    2,
                    _M.caretHeight,
                  ),
                  const Radius.circular(1),
                ),
                _fill,
              );
            }
          }
        }
      });
    }

    // The plus.
    paintAbout(canvas, ModelPickerPromptState.plusCenter, () {
      _fill.color = _control;
      const c = ModelPickerPromptState.plusCenter;
      canvas
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 15, height: 1.6),
            const Radius.circular(.8),
          ),
          _fill,
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: c, width: 1.6, height: 15),
            const Radius.circular(.8),
          ),
          _fill,
        );
    }, scale: s.press(_plus, t));

    _label(canvas, m, t, reduced);
    _action(canvas, m, t, reduced);
  }

  void _label(Canvas canvas, PromptModel m, double t, bool reduced) {
    const right = ModelPickerPromptState.labelRight;
    const cy = ModelPickerPromptState.rowCenter;
    final open = clamp01(m.chevron.value(t));
    final style = _labelStyle(open);
    paintAbout(canvas, const Offset(right, cy), () {
      const slot = Rect.fromLTWH(
        right - 13 - _M.modelName,
        cy - _M.rowHeight / 2,
        _M.modelName,
        _M.rowHeight,
      );
      canvas
        ..save()
        ..clipRect(slot);
      final p = clamp01(ease(_M.rollCurve, (t - m.rollAt) / _M.rollTime));
      void name(int index, double dy, double alpha) {
        if (alpha <= .001) return;
        final painter = textPainter(_M.models[index].$1, style);
        paintGroup(
          canvas,
          slot,
          alpha,
          () => painter.paint(
            canvas,
            Offset(slot.right - painter.width, cy - painter.height / 2 + dy),
          ),
        );
      }

      if (p < 1 && m.rollFrom != m.selected) {
        name(m.rollFrom, reduced ? 0 : -_M.roll * p, 1 - p);
        name(m.selected, reduced ? 0 : _M.roll * (1 - p), p);
      } else {
        name(m.selected, 0, 1);
      }
      canvas.restore();

      // The chevron turns over while the menu is open.
      _stroke
        ..color = style.color!
        ..strokeWidth = 1.5;
      paintAbout(canvas, Offset(right - 4, cy), () {
        canvas
          ..save()
          ..translate(right - 8, cy - 2.5)
          ..drawPath(_chevron, _stroke)
          ..restore();
      }, rotation: math.pi * open);
    }, scale: m.modelPress.value(t) * s.press(_model, t));
  }

  void _action(Canvas canvas, PromptModel m, double t, bool reduced) {
    const c = ModelPickerPromptState.actionCenter;
    final hidden = reduced ? 1.0 : _M.swapScale;
    double scaleOf(int i) => hidden + (1 - hidden) * m.modes[i].value(t);

    final voice = clamp01(m.modes[0].value(t));
    if (voice > .001) {
      paintGroup(
        canvas,
        Rect.fromCenter(center: c, width: 40, height: 40),
        voice,
        () => paintAbout(canvas, c, () {
          _fill.color = _control;
          canvas
            ..save()
            ..translate(c.dx - 9, c.dy - 9)
            ..drawPath(_waveform, _fill)
            ..restore();
        }, scale: scaleOf(0) * s.press(_voice, t)),
      );
    }

    final sendA = clamp01(m.modes[1].value(t));
    if (sendA > .001) {
      paintGroup(
        canvas,
        Rect.fromCenter(center: c, width: 40, height: 40),
        sendA,
        () => paintAbout(canvas, c, () {
          final r = Rect.fromCenter(
            center: c,
            width: _M.sendSize,
            height: _M.sendSize,
          );
          _fill.color = _coral;
          canvas.drawRRect(
            RRect.fromRectAndRadius(r, const Radius.circular(_M.sendRadius)),
            _fill,
          );
          _stroke
            ..color = _white
            ..strokeWidth = 2;
          canvas
            ..save()
            ..translate(r.left, r.top)
            ..drawPath(_arrow, _stroke)
            ..restore();
        }, scale: scaleOf(1) * m.sendPress.value(t) * s.press(_send, t)),
      );
    }

    final stopA = clamp01(m.modes[2].value(t));
    if (stopA > .001) {
      final turns = reduced ? 0.0 : m.genElapsed(t) / _M.ringTurn;
      paintGroup(
        canvas,
        Rect.fromCenter(center: c, width: 40, height: 40),
        stopA,
        () => paintAbout(canvas, c, () {
          _stroke
            ..color = _coral
            ..strokeWidth = 1.8;
          canvas.drawArc(
            Rect.fromCenter(center: c, width: _M.ringSize, height: _M.ringSize),
            turns * 2 * math.pi - math.pi / 2,
            _M.ringArc * 2 * math.pi,
            false,
            _stroke,
          );
          _fill.color = _coral;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: c,
                width: _M.stopSize,
                height: _M.stopSize,
              ),
              const Radius.circular(2.5),
            ),
            _fill,
          );
        }, scale: scaleOf(2) * s.press(_stop, t)),
      );
    }
  }

  void _chips(Canvas canvas, PromptModel m, double t, bool reduced) {
    final rects = ModelPickerPromptState.chipRects;
    for (var i = 0; i < rects.length; i++) {
      final v = m.chips[i].value(t);
      final alpha = clamp01(v);
      if (alpha <= .001) continue;
      final r = rects[i].shift(
        reduced
            ? Offset.zero
            : Offset(_M.chipFlyX * (1 - v), _M.chipFlyY * (1 - v)),
      );
      paintGroup(
        canvas,
        r.inflate(2),
        alpha,
        () => paintAbout(canvas, r.center, () {
          _stroke
            ..color = _chipBorder
            ..strokeWidth = 1;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              r,
              const Radius.circular(_M.chipRadius),
            ).deflate(.5),
            _stroke,
          );
          _stroke
            ..color = _control
            ..strokeWidth = 1.3;
          canvas
            ..save()
            ..translate(r.left + 10, r.center.dy - 6.5)
            ..drawPath(_chipIcons[i % 4], _stroke)
            ..restore();
          final p = textPainter(_M.chips[i], _chipStyle);
          p.paint(canvas, Offset(r.left + 29, r.center.dy - p.height / 2));
        }, scale: s.press(_chip0 + i, t)),
      );
    }
  }

  void _menu(Canvas canvas, PromptModel m, double t, bool reduced) {
    final v = m.menu.value(t);
    final alpha = clamp01(v);
    if (alpha <= .001) return;
    const rect = ModelPickerPromptState.menuRect;
    paintGroup(
      canvas,
      rect.inflate(40).translate(0, 12),
      alpha,
      () => paintAbout(canvas, rect.topRight, () {
        final rrect = RRect.fromRectAndRadius(
          rect,
          const Radius.circular(_M.menuRadius),
        );
        _blurred
          ..color = const Color(0x80000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
        canvas.drawRRect(rrect.shift(const Offset(0, 12)), _blurred);
        _fill.color = _menuFill;
        canvas.drawRRect(rrect, _fill);
        _stroke
          ..color = _menuBorder
          ..strokeWidth = 1;
        canvas.drawRRect(rrect.deflate(.5), _stroke);
        for (var i = 0; i < _M.models.length; i++) {
          final row = ModelPickerPromptState.rowRect(i);
          final lit = clamp01(m.rows[i].value(t));
          if (lit > .001) {
            _fill.color = _white.withValues(alpha: .08 * lit);
            canvas.drawRRect(
              RRect.fromRectAndRadius(row, const Radius.circular(9)),
              _fill,
            );
          }
          final name = textPainter(_M.models[i].$1, _rowNameStyle, maxLines: 1);
          final detail = textPainter(
            _M.models[i].$2,
            _rowDetailStyle,
            maxLines: 1,
          );
          final top = row.center.dy - (name.height + 2 + detail.height) / 2;
          name.paint(canvas, Offset(row.left + 10, top));
          detail.paint(canvas, Offset(row.left + 10, top + name.height + 2));
          final check = clamp01(m.checks[i].value(t));
          if (check > .001) {
            _stroke
              ..color = _coral.withValues(alpha: check)
              ..strokeWidth = 2;
            canvas
              ..save()
              ..translate(row.right - 10 - 12, row.center.dy - 5)
              ..drawPath(_check, _stroke)
              ..restore();
          }
        }
      }, scale: reduced ? 1 : _M.menuScale + (1 - _M.menuScale) * v),
    );
  }

  /// The script's text broken into lines by hand, word by word, so the caret follows the last one.
  static List<String> _wrap(String text) {
    const width = _M.textWidth - _M.caretRoom;
    final lines = <String>[];
    var line = '';
    final words = text.split(' ');
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final candidate = i == 0 ? word : '$line $word';
      if (i > 0 &&
          word.isNotEmpty &&
          textPainter(candidate, _textStyle).width > width) {
        lines.add(line);
        line = word;
      } else {
        line = candidate;
      }
    }
    lines.add(line);
    return lines;
  }

  @override
  bool shouldRepaint(_PromptPainter old) =>
      old.s != s || old.preview != preview;
}
