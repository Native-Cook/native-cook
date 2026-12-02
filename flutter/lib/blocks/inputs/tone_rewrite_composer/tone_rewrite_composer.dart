import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _K = ToneRewriteComposerMetrics;
typedef _P = ToneRewriteComposerPalette;

/// Rewrite sheet for a chat draft. The draft sits in the middle as a blue bubble above a row of
/// tone chips and an instruction field. Choosing a tone (or sending an instruction) dissolves the
/// bubble into a shimmering shape, then the rewrite is written into it and the bubble grows to
/// fit; dots under it tell the versions apart and a swipe on the bubble goes back to the original.
///
/// autoPlay: a 9 s loop that scrolls the chips, picks the last tone (its label goes into the
/// field's value without focusing it, so no keyboard shows), writes the rewrite, swipes back to the
/// draft and cancels. A touch stops it; it starts again 3 s after the sheet is left at rest (empty
/// field, no rewrite). Reduced motion: the sheet at rest, no loop; the bubble's size and the pull
/// ease instead of springing, and the shimmer stands still.
class ToneRewriteComposer extends StatefulWidget {
  const ToneRewriteComposer({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.title = 'Rewrite',
    this.cancelLabel = 'Cancel',
    this.applyLabel = 'Apply',
    this.draft = "It's getting ugly out here",
    this.rewritten =
        'Things are getting tough out here, but we can get through this together.',
    this.tones = ToneRewriteComposerTone.defaults,
    this.placeholder = 'Describe your changes',
    this.onChangeText,
    this.onSend,
    this.onApply,
    this.onCancel,
  });

  static const double loop = ToneRewriteComposerMetrics.loop;

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [loop]).
  final double? previewTime;
  final String title, cancelLabel, applyLabel, draft, rewritten, placeholder;

  /// The chips. autoPlay picks the last one.
  final List<ToneRewriteComposerTone> tones;
  final ValueChanged<String>? onChangeText;

  /// Called with the instruction when a chip is chosen or the field is sent.
  final ValueChanged<String>? onSend;

  /// Called with the version on screen.
  final ValueChanged<String>? onApply;
  final VoidCallback? onCancel;

  @override
  State<ToneRewriteComposer> createState() => ToneRewriteComposerState();
}

enum _Hit { none, cancel, apply, stage, chip, dot, send }

class ToneRewriteComposerState extends State<ToneRewriteComposer>
    with SingleTickerProviderStateMixin, EngineClock {
  late ToneRewriteComposerModel model = _newModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  ToneRewriteComposerModel? _preview;
  double? _previewAt;
  bool _syncing = false, _started = false;

  static final chipText = typeStyle(
    13,
    const Color(0xFF000000),
    weight: FontWeight.w500,
  );
  static final fieldText = typeStyle(15, _P.ink);

  bool get _auto => widget.autoPlay && !reducedMotion;

  ToneRewriteComposerModel _newModel() => ToneRewriteComposerModel(
    tones: widget.tones,
    rewritten: widget.rewritten,
  );

  ToneRewriteComposerModel get shown {
    final p = widget.previewTime;
    if (p == null) return model;
    final t = p % ToneRewriteComposer.loop;
    if (_preview == null || _previewAt != t) {
      _previewAt = t;
      _preview = _newModel()
        ..reduced = reducedMotion
        ..auto = !reducedMotion
        ..restart()
        ..advance(t);
    }
    return _preview!;
  }

  /// Width of each chip, and how far the row scrolls.
  double chipWidth(int i) =>
      12 + 14 + 6 + textPainter(widget.tones[i].label, chipText).width + 12;
  double get rowWidth {
    var w = 2 * _K.inset + _K.chipGap * (widget.tones.length - 1);
    for (var i = 0; i < widget.tones.length; i++) {
      w += chipWidth(i);
    }
    return w;
  }

  double get maxScroll => math.max(0, rowWidth - _K.width);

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
      _configure();
      wake();
    }
  }

  void _configure() {
    model
      ..reduced = reducedMotion
      ..auto = _auto
      ..restart();
  }

  @override
  void didUpdateWidget(ToneRewriteComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tones != widget.tones ||
        oldWidget.rewritten != widget.rewritten) {
      model = _newModel();
      _configure();
    } else if (oldWidget.autoPlay != widget.autoPlay) {
      _configure();
    }
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _preview = null;
    if (_started) {
      model.reset();
      _configure();
    }
  }

  @override
  void dispose() {
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving => widget.previewTime == null && model.moving;

  @override
  void onTick(double now, double dt) {
    model.advance(now);
    _sync();
  }

  void _sync() {
    if (field.text != model.text) {
      _syncing = true;
      field.value = TextEditingValue(
        text: model.text,
        selection: TextSelection.collapsed(offset: model.text.length),
      );
      _syncing = false;
      widget.onChangeText?.call(model.text);
    }
    for (final e in model.events) {
      e == TrcEvent.tap
          ? HapticFeedback.lightImpact()
          : HapticFeedback.selectionClick();
    }
    model.events.clear();
    _frame.value++;
  }

  void _changed() {
    _sync();
    wake();
  }

  void _focusChanged() {
    model.advance(now);
    model.focus(focus.hasFocus);
    _changed();
  }

  void _textChanged() {
    if (_syncing || field.text == model.text) return;
    model.advance(now);
    model.write(field.text);
    widget.onChangeText?.call(field.text);
    _changed();
  }

  // MARK: actions

  void send() {
    model.advance(now);
    model.interrupt();
    if (model.rewrite(model.text)) widget.onSend?.call(model.instruction!);
    _changed();
  }

  void choose(int slot) {
    model.advance(now);
    model.interrupt();
    model.choose(slot);
    if (model.thinking) widget.onSend?.call(widget.tones[slot].label);
    _changed();
  }

  void cancel() {
    model.advance(now);
    model.cancel();
    focus.unfocus();
    widget.onCancel?.call();
    _changed();
  }

  void apply() {
    model.advance(now);
    if (!model.hasResult) return;
    model.apply();
    widget.onApply?.call(model.index == 1 ? widget.rewritten : widget.draft);
    _changed();
  }

  void showVersion(int slot) {
    model.advance(now);
    model.interrupt();
    model.show(slot, byUser: true);
    _changed();
  }

  // MARK: touches

  static const _cancelRect = Rect.fromLTWH(0, 0, 100, _K.barHeight);
  static const _applyRect = Rect.fromLTWH(_K.width - 100, 0, 100, _K.barHeight);
  static const _stageRect = Rect.fromLTWH(
    0,
    _K.barHeight,
    _K.width,
    _K.stageHeight,
  );
  static const _sendCenter = Offset(
    _K.inset + _K.fieldWidth - 7 - _K.sendSize / 2,
    _K.fieldTop + _K.fieldHeight / 2,
  );

  Offset dotCenter(int slot) => Offset(
    _K.width / 2 + (slot - .5) * 12,
    _K.barHeight + _K.stageHeight - 16 - 3,
  );

  Rect chipRect(int i, double scroll) {
    var x = _K.inset - scroll;
    for (var j = 0; j < i; j++) {
      x += chipWidth(j) + _K.chipGap;
    }
    return Rect.fromLTWH(x, _K.chipsTop + 1, chipWidth(i), _K.chipHeight);
  }

  (_Hit, int) _hit(Offset p) {
    if (_cancelRect.contains(p)) return (_Hit.cancel, 0);
    if (_applyRect.contains(p)) return (_Hit.apply, 0);
    if (model.hasResult) {
      for (var s = 0; s < 2; s++) {
        if ((p - dotCenter(s)).distance <= 9) return (_Hit.dot, s);
      }
    }
    if (_stageRect.contains(p)) return (_Hit.stage, 0);
    final scroll = model.scroll.at(now) * maxScroll;
    for (var i = 0; i < widget.tones.length; i++) {
      if (chipRect(i, scroll).contains(p)) return (_Hit.chip, i);
    }
    if ((p - _sendCenter).distance <= 20) return (_Hit.send, 0);
    return (_Hit.none, 0);
  }

  (_Hit, int) _target = (_Hit.none, 0);
  Offset _down = Offset.zero;
  double _scrollAtDown = 0;
  bool _dragging = false;

  void _press(bool down) {
    switch (_target.$1) {
      case _Hit.chip:
        model.pressChip(_target.$2, down);
      case _Hit.cancel:
        model.pressCancel(down);
      case _Hit.send:
        model.pressSend(down);
      default:
    }
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    model.advance(now);
    _target = _hit(e.localPosition);
    _down = e.localPosition;
    _scrollAtDown = model.scroll.at(now);
    _dragging = false;
    _press(true);
    _changed();
  }

  void _onMove(PointerMoveEvent e) {
    if (widget.previewTime != null || _target.$1 == _Hit.none) return;
    model.advance(now);
    final dx = e.localPosition.dx - _down.dx;
    if (!_dragging &&
        dx.abs() > _K.slop &&
        (_target.$1 == _Hit.stage || _target.$1 == _Hit.chip)) {
      _dragging = true;
      _press(false);
    }
    if (_dragging) {
      if (_target.$1 == _Hit.stage) {
        model.drag(dx);
      } else if (maxScroll > 0) {
        model.scrollTo(_scrollAtDown - dx / maxScroll);
      }
    }
    _changed();
  }

  void _onUp(PointerUpEvent e) {
    if (widget.previewTime != null || _target.$1 == _Hit.none) return;
    model.advance(now);
    final dx = e.localPosition.dx - _down.dx;
    _press(false);
    if (_dragging) {
      if (_target.$1 == _Hit.stage) model.endDrag(dx);
    } else if (_hit(e.localPosition) == _target) {
      switch (_target.$1) {
        case _Hit.cancel:
          cancel();
        case _Hit.apply:
          apply();
        case _Hit.chip:
          choose(_target.$2);
        case _Hit.dot:
          showVersion(_target.$2);
        case _Hit.send:
          if (model.text.isNotEmpty && !model.thinking) send();
        default:
      }
    }
    _target = (_Hit.none, 0);
    _changed();
  }

  void _onCancel(PointerCancelEvent e) {
    _press(false);
    if (_dragging && _target.$1 == _Hit.stage) model.endDrag(0);
    _target = (_Hit.none, 0);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    const bleed = 48.0;
    final painted = widget.previewTime != null;
    return SizedBox(
      width: _K.width,
      height: _K.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -bleed,
            top: -bleed,
            width: _K.width + 2 * bleed,
            height: _K.height + 2 * bleed,
            child: IgnorePointer(
              child: CustomPaint(painter: _Painter(this, bleed)),
            ),
          ),
          Positioned(
            left: _K.inset + 14,
            top: _K.fieldTop,
            width: _K.textWidth,
            height: _K.fieldHeight,
            child: Opacity(
              // A frozen frame paints the field's value itself.
              opacity: painted ? 0 : 1,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  label: widget.placeholder,
                  child: EditableText(
                    controller: field,
                    focusNode: focus,
                    style: fieldText,
                    cursorColor: _P.action,
                    backgroundCursorColor: _P.placeholder,
                    selectionColor: _P.action.withValues(alpha: .25),
                    maxLines: 1,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => send(),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
            ),
          ),
          ListenableBuilder(
            listenable: _frame,
            builder: (context, _) {
              final m = shown;
              return Positioned.fill(
                child: IgnorePointer(
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: _cancelRect,
                        child: Semantics(
                          button: true,
                          label: widget.cancelLabel,
                          onTap: cancel,
                        ),
                      ),
                      Positioned.fromRect(
                        rect: _applyRect,
                        child: Semantics(
                          button: true,
                          enabled: m.hasResult,
                          label: widget.applyLabel,
                          onTap: m.hasResult ? apply : null,
                        ),
                      ),
                      Positioned.fromRect(
                        rect: _stageRect,
                        child: Semantics(
                          label: m.index == 1 ? widget.rewritten : widget.draft,
                          onScrollLeft: m.hasResult && m.index == 0
                              ? () => showVersion(1)
                              : null,
                          onScrollRight: m.hasResult && m.index == 1
                              ? () => showVersion(0)
                              : null,
                        ),
                      ),
                      for (var i = 0; i < widget.tones.length; i++)
                        Positioned.fromRect(
                          rect: chipRect(i, m.scroll.at(m.clock) * maxScroll),
                          child: Semantics(
                            button: true,
                            selected: m.chosen == i,
                            label: widget.tones[i].label,
                            onTap: () => choose(i),
                          ),
                        ),
                      Positioned.fromRect(
                        rect: Rect.fromCircle(
                          center: _sendCenter,
                          radius: _K.sendSize / 2,
                        ),
                        child: Semantics(
                          button: true,
                          enabled: m.text.isNotEmpty && !m.thinking,
                          label: m.answered ? 'Rewrite again' : 'Rewrite',
                          onTap: m.text.isNotEmpty && !m.thinking ? send : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, this.bleed) : super(repaint: state._frame);

  final ToneRewriteComposerState state;
  final double bleed;

  static final _fill = Paint();
  static final _blurred = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _blurs = <double, MaskFilter>{};
  static final _panelPaint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, _K.height), [
      _P.panelTop,
      _P.panelBottom,
    ]);
  static final _sparkPaint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(20, 20), [
      _P.blue,
      _P.sparkEnd,
    ]);
  static final _bandPaint = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(_K.band, 0),
      const [Color(0x00FFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)],
      const [0, .5, 1],
    );

  static final _title = typeStyle(15, _P.ink, weight: FontWeight.w600);
  static final _bubble = typeStyle(
    _K.bubbleText,
    const Color(0xFFFFFFFF),
    lineHeight: _K.bubbleLine,
  );
  static final _placeholder = typeStyle(15, _P.placeholder);
  static final _cancel = typeStyle(15, _P.action);
  static final _applyOff = typeStyle(15, _P.applyOff, weight: FontWeight.w600);
  static final _applyOn = typeStyle(15, _P.action, weight: FontWeight.w600);
  static final _chipInk = ToneRewriteComposerState.chipText.copyWith(
    color: _P.ink,
  );
  static final _chipPicked = ToneRewriteComposerState.chipText.copyWith(
    color: _P.action,
  );

  /// [off] fading into [on] by [k], each painted at its own opacity.
  void _cross(
    Canvas canvas,
    TextPainter off,
    TextPainter on,
    Offset at,
    double k,
  ) {
    final box = (at & off.size).inflate(4);
    paintGroup(canvas, box, 1 - k, () => off.paint(canvas, at));
    paintGroup(canvas, box, k, () => on.paint(canvas, at));
  }

  late ToneRewriteComposerModel m;
  late double t;

  ToneRewriteComposer get w => state.widget;
  bool get still => state.reducedMotion;

  void _shadow(Canvas canvas, RRect shape, Color color, double sigma) {
    _blurred
      ..color = color
      ..maskFilter = _blurs[sigma] ??= MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawRRect(shape, _blurred);
  }

  @override
  void paint(Canvas canvas, Size size) {
    m = state.shown;
    t = m.clock;
    canvas.save();
    canvas.translate(bleed, bleed);
    final panel = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, _K.width, _K.height),
      const Radius.circular(_K.radius),
    );
    _shadow(canvas, panel.shift(const Offset(0, 16)), _P.shadow, 11);
    canvas.drawRRect(panel, _panelPaint);
    _topBar(canvas);
    _stage(canvas);
    _chips(canvas);
    _field(canvas);
    canvas.restore();
  }

  void _topBar(Canvas canvas) {
    const cy = _K.barHeight / 2;
    final title = textPainter(w.title, _title);
    final total = 20 + 6 + title.width;
    final x = (_K.width - total) / 2;
    canvas.save();
    canvas.translate(x, cy - 10);
    canvas.drawPath(TrcGlyph.spark, _sparkPaint);
    canvas.restore();
    title.paint(canvas, Offset(x + 26, cy - title.height / 2));

    final cancel = textPainter(w.cancelLabel, _cancel);
    paintGroup(
      canvas,
      Rect.fromLTWH(18, 0, cancel.width, _K.barHeight),
      1 - .65 * m.cancelFade.at(t),
      () => cancel.paint(canvas, Offset(18, cy - cancel.height / 2)),
    );
    final off = textPainter(w.applyLabel, _applyOff);
    final on = textPainter(w.applyLabel, _applyOn);
    _cross(
      canvas,
      off,
      on,
      Offset(_K.width - 18 - on.width, cy - on.height / 2),
      m.applyOn.at(t),
    );
  }

  /// The laid-out text of one version at rest: its painter and the bubble's size.
  (TextPainter, Size) _version(int slot) {
    final text = slot == 0 ? w.draft : w.rewritten;
    const maxText = _K.bubbleMax - 2 * _K.bubblePadX;
    var p = textPainter(text, _bubble);
    var width = p.width;
    if (width > maxText) {
      p = textPainter(text, _bubble, width: maxText);
      width = 0;
      for (final line in p.computeLineMetrics()) {
        width = math.max(width, line.width);
      }
    }
    final lines = (p.height / _K.bubbleLine).round();
    final height =
        lines * _K.bubbleLine -
        _K.lineSpacing +
        _K.bubbleText * 0 +
        2 * _K.bubblePadY;
    return (p, Size(width + 2 * _K.bubblePadX, height));
  }

  void _stage(Canvas canvas) {
    final center = Offset(
      _K.width / 2 + m.pull.at(t),
      _K.barHeight + _K.stageHeight / 2,
    );
    final (p0, s0) = _version(0);
    final (p1, s1) = _version(1);
    final k = m.size.at(t);
    final bw = s0.width + (s1.width - s0.width) * k;
    final bh = s0.height + (s1.height - s0.height) * k;
    final rect = Rect.fromCenter(center: center, width: bw, height: bh);
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_K.bubbleRadius),
    );
    final think = m.think.at(t);
    canvas.save();
    canvas.clipRRect(shape);
    if (think < .999) {
      _fill.color = _P.blue.withValues(alpha: 1 - think);
      canvas.drawRect(rect, _fill);
    }
    if (think > .001) {
      paintGroup(canvas, rect, think, () {
        _fill.color = _P.shimmerBase;
        canvas.drawRect(rect, _fill);
        final beat = (t - m.thinkStart) / _K.shimmer;
        final sweep = beat - beat.floorToDouble();
        final bx =
            center.dx -
            m.pull.at(t) +
            (still ? 0 : (sweep - .5) * _K.sweep) -
            _K.band / 2;
        canvas.save();
        canvas.translate(bx, 0);
        canvas.drawRect(
          Rect.fromLTWH(0, rect.top, _K.band, rect.height),
          _bandPaint,
        );
        canvas.restore();
        _fill.color = _P.blue.withValues(alpha: .75);
        paintAbout(
          canvas,
          center,
          () {
            canvas.save();
            canvas.translate(center.dx - 10, center.dy - 10);
            canvas.drawPath(TrcGlyph.star, _fill);
            canvas.restore();
          },
          scale: still ? 1 : 1 + .18 * math.sin(beat * 2 * math.pi),
          rotation: still ? 0 : math.pi / 2 * beat,
        );
      });
    }
    canvas.restore();

    // The versions' text, each at its own rest size, centred on the bubble.
    for (var slot = 0; slot < 2; slot++) {
      final a = m.versions[slot].at(t);
      if (a <= .001) continue;
      final (p, s) = slot == 0 ? (p0, s0) : (p1, s1);
      final origin = Offset(
        center.dx - s.width / 2 + _K.bubblePadX,
        center.dy - s.height / 2 + _K.bubblePadY - 1,
      );
      paintGroup(
        canvas,
        Rect.fromCenter(
          center: center,
          width: s.width,
          height: s.height,
        ).inflate(4),
        a,
        () {
          if (slot == 0) {
            p.paint(canvas, origin);
            return;
          }
          // The letters still to come hold their place, so the lines do not move.
          final n = m.writtenAt(t);
          if (n >= w.rewritten.length) {
            p.paint(canvas, origin);
            return;
          }
          if (n <= 0) return;
          final caret = p.getOffsetForCaret(TextPosition(offset: n), Rect.zero);
          canvas.save();
          canvas.clipRect(
            Rect.fromLTWH(origin.dx - 2, origin.dy - 4, s.width, caret.dy + 4),
          );
          p.paint(canvas, origin);
          canvas.restore();
          canvas.save();
          canvas.clipRect(
            Rect.fromLTWH(
              origin.dx - 2,
              origin.dy + caret.dy,
              caret.dx + 2,
              _K.bubbleLine,
            ),
          );
          p.paint(canvas, origin);
          canvas.restore();
        },
      );
    }

    // dots
    for (var slot = 0; slot < 2; slot++) {
      final inV = m.dotIn[slot].at(t);
      final a = clamp01(inV);
      if (a <= .001) continue;
      final scale = still ? 1.0 : .3 + .7 * inV;
      _fill.color = _P.blue.withValues(
        alpha: a * (.25 + .75 * m.dotOn[slot].at(t)),
      );
      canvas.drawCircle(state.dotCenter(slot), 3 * math.max(0, scale), _fill);
    }
  }

  void _chips(Canvas canvas) {
    final scroll = m.scroll.at(t) * state.maxScroll;
    final dim = m.dim.at(t);
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTWH(
        -20,
        _K.chipsTop - 6,
        _K.width + 40,
        _K.chipsHeight + 12,
      ),
    );
    for (var i = 0; i < w.tones.length; i++) {
      final r = state.chipRect(i, scroll);
      if (r.right < -4 || r.left > _K.width + 4) continue;
      final pick = m.picked[i].at(t);
      final alpha = 1 - .55 * dim * (1 - pick);
      final scale = 1 - .06 * m.chipPress[i].at(t);
      paintGroup(canvas, r.inflate(2), alpha, () {
        paintAbout(canvas, r.center, () {
          final shape = RRect.fromRectAndRadius(
            r,
            Radius.circular(r.height / 2),
          );
          _fill.color = Color.lerp(
            const Color(0xFFFFFFFF),
            _P.chipPicked,
            pick,
          )!;
          canvas.drawRRect(shape, _fill);
          _stroke
            ..strokeWidth = 1
            ..color = Color.lerp(
              _P.chipLine,
              _P.blue.withValues(alpha: .45),
              pick,
            )!;
          canvas.drawRRect(shape.deflate(.5), _stroke);
          final ink = Color.lerp(_P.ink, _P.action, pick)!;
          canvas.save();
          canvas.translate(r.left + 12, r.center.dy - 7);
          _stroke
            ..strokeWidth = 1.4
            ..color = ink;
          canvas.drawPath(TrcGlyph.tones[w.tones[i].icon]!, _stroke);
          canvas.restore();
          final off = textPainter(w.tones[i].label, _chipInk);
          final on = textPainter(w.tones[i].label, _chipPicked);
          _cross(
            canvas,
            off,
            on,
            Offset(r.left + 32, r.center.dy - on.height / 2),
            pick,
          );
        }, scale: scale);
      });
    }
    canvas.restore();
  }

  void _field(Canvas canvas) {
    const rect = Rect.fromLTWH(
      _K.inset,
      _K.fieldTop,
      _K.fieldWidth,
      _K.fieldHeight,
    );
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_K.fieldRadius),
    );
    _shadow(canvas, shape.shift(const Offset(0, 2)), _P.fieldShadow, 2.5);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRRect(shape, _fill);
    const tx = _K.inset + 14, cy = _K.fieldTop + _K.fieldHeight / 2;
    if (m.text.isEmpty) {
      final p = textPainter(
        w.placeholder,
        _placeholder,
        maxLines: 1,
        width: _K.textWidth,
      );
      p.paint(canvas, Offset(tx, cy - p.height / 2));
    } else if (w.previewTime != null) {
      canvas.save();
      canvas.clipRect(
        const Rect.fromLTWH(tx, _K.fieldTop, _K.textWidth, _K.fieldHeight),
      );
      final p = textPainter(m.text, ToneRewriteComposerState.fieldText);
      p.paint(canvas, Offset(tx, cy - p.height / 2));
      canvas.restore();
    }

    // the send button
    const c = ToneRewriteComposerState._sendCenter;
    final answered = m.answeredV.at(t);
    final empty = m.emptyV.at(t);
    paintAbout(canvas, c, () {
      if (answered < .999) {
        _fill.color = Color.lerp(
          _P.blue,
          _P.sendOff,
          empty,
        )!.withValues(alpha: 1 - answered);
        canvas.drawCircle(c, _K.sendSize / 2, _fill);
        _stroke
          ..strokeWidth = 1.9
          ..color = Color.fromRGBO(255, 255, 255, 1 - answered);
        paintAbout(canvas, c, () {
          canvas.save();
          canvas.translate(c.dx - 10, c.dy - 10);
          canvas.drawPath(TrcGlyph.arrow, _stroke);
          canvas.restore();
        }, scale: still ? 1 : 1 - .5 * answered);
      }
      if (answered > .001) {
        _stroke
          ..strokeWidth = 1.7
          ..color = _P.action.withValues(alpha: answered);
        paintAbout(
          canvas,
          c,
          () {
            canvas.save();
            canvas.translate(c.dx - 10, c.dy - 10);
            canvas.drawPath(TrcGlyph.again, _stroke);
            canvas.restore();
          },
          scale: still ? 1 : .5 + .5 * answered,
          rotation: still ? 0 : 2 * math.pi * m.spin.at(t),
        );
      }
    }, scale: 1 - .06 * m.sendPress.at(t));
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
