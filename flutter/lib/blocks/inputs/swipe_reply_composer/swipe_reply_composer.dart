import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _K = SwipeReplyComposerMetrics;
typedef _P = SwipeReplyComposerPalette;

/// A dark chat panel where any paragraph of the assistant's answer can be swiped right to reply to
/// it. The paragraph follows the finger with resistance, a coral reply arrow pops in beside it past
/// a threshold and the rest of the answer dims; on release it springs back with a coral bar that
/// marks it as quoted, a quote preview slides up out of the composer, the placeholder changes and a
/// "Branch" pill appears beside the field. The quote can be answered, dismissed, or branched into a
/// new thread.
///
/// autoPlay: an 8.8 s loop that swipes the second paragraph, types and sends a reply, then swipes
/// the last one and dismisses the quote, without the keyboard. A touch stops it; it comes back 3 s
/// after the last touch while the field is empty, unfocused and nothing is quoted. Reduced motion:
/// the panel at rest, no loop; touch still works with short fades.
class SwipeReplyComposer extends StatefulWidget {
  const SwipeReplyComposer({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.title = 'Weekend in Lisbon',
    this.branchTitle = 'New branch',
    this.paragraphs = const [
      'Two days is enough for Lisbon if you stay central and walk.',
      'Start in Alfama before the trams fill up, then ride the 28 up to Graça for the best light over the river.',
      'Keep Belém for the second morning: the tower, the monastery and a warm custard tart.',
    ],
    this.placeholder = 'Reply to Atlas',
    this.quotePlaceholder = 'Reply to this part…',
    this.branchLabel = 'Branch',
    this.script = 'And if it rains?',
    this.onSend,
    this.onQuote,
    this.onBranch,
    this.onAttach,
  });

  static const double loop = SwipeReplyComposerScript.loop;

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [loop]).
  final double? previewTime;
  final String title,
      branchTitle,
      placeholder,
      quotePlaceholder,
      branchLabel,
      script;
  final List<String> paragraphs;

  /// Called with the trimmed message and the index of the quoted paragraph, if any.
  final void Function(String message, int? quoted)? onSend;

  /// Called with the index of the paragraph that was swiped, or null when the quote is dismissed.
  final ValueChanged<int?>? onQuote;
  final ValueChanged<int>? onBranch;
  final VoidCallback? onAttach;

  @override
  State<SwipeReplyComposer> createState() => SwipeReplyComposerState();
}

enum _Button { plus, send, dismiss, branch, field }

class SwipeReplyComposerState extends State<SwipeReplyComposer>
    with SingleTickerProviderStateMixin, EngineClock {
  late SwipeReplyComposerModel model = _newModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  final _buttonPress = {for (final b in _Button.values) b: SrcValue(0)};
  _Text? _text;
  SwipeReplyComposerModel? _preview;
  double? _previewAt;

  // the finger
  int? _pointer;
  Offset _downAt = Offset.zero;
  _Button? _downButton;
  int? _downParagraph;
  bool _swiping = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  SwipeReplyComposerModel _newModel() => SwipeReplyComposerModel(
    paragraphs: widget.paragraphs,
    script: widget.script,
  )..onResume = _resume;

  /// The model drawn: the live one, or the loop at [SwipeReplyComposer.previewTime].
  SwipeReplyComposerModel get shown {
    final p = widget.previewTime;
    if (p == null) return model;
    final t = p % SwipeReplyComposer.loop;
    if (_preview == null || _previewAt != t) {
      _previewAt = t;
      _preview = _newModel()
        ..reduced = reducedMotion
        ..restart(autoPlay: !reducedMotion)
        ..advance(t);
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    field.addListener(_textChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    if (!_started) {
      _started = true;
      model.reduced = MediaQuery.disableAnimationsOf(context);
      model.restart(autoPlay: widget.autoPlay && !model.reduced);
    }
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    focus.dispose();
    field.dispose();
    _frame.dispose();
    _text?.dispose();
    super.dispose();
  }

  void _fontsChanged() {
    _text?.dispose();
    _text = null;
    if (mounted) _frame.value++;
  }

  @override
  void didUpdateWidget(SwipeReplyComposer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paragraphs != widget.paragraphs ||
        oldWidget.script != widget.script) {
      model = _newModel()..reduced = reducedMotion;
      model.restart(autoPlay: _auto);
      _text?.dispose();
      _text = null;
    } else if (oldWidget.autoPlay != widget.autoPlay) {
      model.restart(autoPlay: _auto);
    }
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    _preview = null;
    if (_started) model.restart(autoPlay: _auto);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (model.moving || _swiping || now < _buttonsBusy);
  double _buttonsBusy = 0;

  @override
  void onTick(double now, double dt) {
    model.advance(now);
    _drain();
    _frame.value++;
  }

  void _resume() {
    if (!_auto || model.playing || focus.hasFocus) return;
    if (field.text.isNotEmpty || model.quoted != null || model.active != null)
      return;
    model.restart(autoPlay: true);
  }

  void _drain() {
    if (model.clearField) {
      model.clearField = false;
      field.clear();
    }
    for (final e in model.events) {
      switch (e) {
        case SrcEvent.tick:
          HapticFeedback.mediumImpact();
        case SrcEvent.impact:
          HapticFeedback.lightImpact();
        case SrcEvent.sent:
          HapticFeedback.lightImpact();
          widget.onSend?.call(model.sentMessage, model.sentQuote);
        case SrcEvent.quotedByHand:
          widget.onQuote?.call(model.quoted);
        case SrcEvent.dismissedByHand:
          HapticFeedback.lightImpact();
          widget.onQuote?.call(null);
        case SrcEvent.branched:
          HapticFeedback.lightImpact();
          final q = model.quoted;
          if (q != null) widget.onBranch?.call(q);
      }
    }
    model.events.clear();
  }

  void _changed() {
    _drain();
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    model.advance(now);
    model.focused = focus.hasFocus;
    if (focus.hasFocus) model.takeOver();
    model.scheduleResume();
    _changed();
  }

  void _textChanged() {
    if (field.text == model.fieldText) return;
    model.advance(now);
    model.fieldText = field.text;
    model.syncText();
    _changed();
  }

  // MARK: actions (public for semantics and tests)

  void tapSend() {
    model.advance(now);
    if (!model.handOver()) model.send();
    _changed();
  }

  void tapDismiss() {
    model.advance(now);
    model.dismissQuote(byHand: true);
    _changed();
  }

  void tapBranch() {
    model.advance(now);
    model.branch();
    _changed();
  }

  void tapAttach() {
    model.advance(now);
    if (!model.handOver()) widget.onAttach?.call();
    _changed();
  }

  void replyTo(int index) {
    model.advance(now);
    model.takeOver();
    model.quote(index, byHand: true);
    model.scheduleResume();
    _changed();
  }

  // MARK: touch

  Rect _buttonRect(_Button b, SwipeReplyComposerModel m) {
    final fw = _fieldWidth(m, m.clock);
    switch (b) {
      case _Button.plus:
        return const Rect.fromLTWH(
          _K.composerX,
          _K.composerTop,
          _K.plusSize,
          _K.fieldHeight,
        );
      case _Button.send:
        return Rect.fromLTWH(
          _fieldLeft + fw - _K.sendSlot,
          _K.composerTop,
          _K.sendSlot,
          _K.fieldHeight,
        );
      case _Button.dismiss:
        return Rect.fromLTWH(
          _K.composerX + _K.composerWidth - 36,
          _K.quoteTop,
          36,
          _K.quoteHeight,
        );
      case _Button.branch:
        return const Rect.fromLTWH(
          _K.composerX + _K.composerWidth - _K.branchWidth,
          _K.composerTop,
          _K.branchWidth,
          _K.fieldHeight,
        );
      case _Button.field:
        return Rect.fromLTWH(_fieldLeft, _K.composerTop, fw, _K.fieldHeight);
    }
  }

  bool _live(_Button b) => switch (b) {
    _Button.plus || _Button.send => true,
    _Button.dismiss => model.quoted != null && !model.flying,
    _Button.branch => model.quoted != null && !model.flying,
    _Button.field => model.playing,
  };

  void _press(_Button b, bool down) {
    _buttonsBusy = math.max(
      _buttonsBusy,
      _buttonPress[b]!.animate(down ? 1 : 0, now, SrcCurve.button),
    );
  }

  void _pointerDown(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    model.advance(now);
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _downButton = null;
    _downParagraph = null;
    _swiping = false;
    for (final b in [
      _Button.dismiss,
      _Button.branch,
      _Button.send,
      _Button.plus,
      _Button.field,
    ]) {
      if (_live(b) && _buttonRect(b, model).contains(_downAt)) {
        _downButton = b;
        if (b != _Button.field) _press(b, true);
        _changed();
        return;
      }
    }
    final text = _text;
    if (text == null) return;
    for (var i = 0; i < text.rects.length; i++) {
      if (text.rects[i].contains(_downAt)) {
        _downParagraph = i;
        return;
      }
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final index = _downParagraph;
    if (index == null) return;
    final d = e.localPosition - _downAt;
    if (!_swiping && d.distance < _K.slop) return;
    model.advance(now);
    _swiping = true;
    model.drag(index, d.dx);
    _changed();
  }

  void _pointerUp(PointerEvent e, {required bool cancelled}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    model.advance(now);
    final b = _downButton;
    if (b != null) {
      if (b != _Button.field) _press(b, false);
      final inside = _buttonRect(
        b,
        model,
      ).inflate(20).contains(e.localPosition);
      if (!cancelled && inside) {
        switch (b) {
          case _Button.plus:
            tapAttach();
          case _Button.send:
            tapSend();
          case _Button.dismiss:
            tapDismiss();
          case _Button.branch:
            tapBranch();
          case _Button.field:
            // While autoPlay runs, a touch on the field hands it to the keyboard.
            model.takeOver();
            focus.requestFocus();
        }
      }
    }
    final index = _downParagraph;
    if (index != null && _swiping) model.endDrag(index);
    _swiping = false;
    _downButton = null;
    _downParagraph = null;
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: systemFamily(_K.fieldFont),
      fontSize: _K.fieldFont,
      color: _P.ink,
    );
    return SizedBox(
      width: _K.panelWidth,
      height: _K.panelHeight,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _Painter(this))),
          ListenableBuilder(
            listenable: _frame,
            builder: (context, child) {
              final m = shown;
              final t = m.clock;
              final fw = _fieldWidth(m, t);
              final clear = m.clearV.at(t);
              final hide =
                  m.playing || m.clearing || widget.previewTime != null;
              return Positioned(
                left: _fieldLeft + _K.fieldPadX,
                top: _K.composerTop,
                width: fw - _K.fieldPadX - _K.sendSlot,
                height: _K.fieldHeight,
                child: IgnorePointer(
                  ignoring: m.playing || widget.previewTime != null,
                  child: Opacity(
                    opacity: hide ? 0 : 1,
                    child: Transform.translate(
                      offset: Offset(
                        0,
                        m.clearing && !reducedMotion
                            ? -_K.clearRise * clear
                            : 0,
                      ),
                      child: child,
                    ),
                  ),
                ),
              );
            },
            child: Align(
              alignment: Alignment.centerLeft,
              child: EditableText(
                controller: field,
                focusNode: focus,
                style: style,
                cursorColor: _P.coral,
                backgroundCursorColor: _P.mute,
                selectionColor: _P.coral.withValues(alpha: .3),
                maxLines: 1,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => tapSend(),
              ),
            ),
          ),
          Positioned.fill(
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: (e) => _pointerUp(e, cancelled: false),
              onPointerCancel: (e) => _pointerUp(e, cancelled: true),
            ),
          ),
          ..._semantics(),
        ],
      ),
    );
  }

  List<Widget> _semantics() {
    final rects = _text?.rects ?? const <Rect>[];
    return [
      for (var i = 0; i < rects.length; i++)
        Positioned.fromRect(
          rect: rects[i],
          child: Semantics(
            container: true,
            label: widget.paragraphs[i],
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Reply to this part'): () =>
                  replyTo(i),
            },
          ),
        ),
      Positioned.fromRect(
        rect: _buttonRect(_Button.plus, model),
        child: Semantics(
          container: true,
          button: true,
          label: 'Attach',
          onTap: tapAttach,
        ),
      ),
      Positioned(
        left:
            _K.composerX +
            _K.plusSize +
            _K.composerGap +
            _K.fieldWide -
            _K.sendSlot,
        top: _K.composerTop,
        width: _K.sendSlot,
        height: _K.fieldHeight,
        child: Semantics(
          container: true,
          button: true,
          label: 'Send',
          onTap: tapSend,
        ),
      ),
      ListenableBuilder(
        listenable: _frame,
        builder: (context, _) => model.quoted == null || model.flying
            ? const SizedBox.shrink()
            : Positioned.fill(
                child: Stack(
                  children: [
                    Positioned.fromRect(
                      rect: _buttonRect(_Button.dismiss, model),
                      child: Semantics(
                        container: true,
                        button: true,
                        label: 'Dismiss quote',
                        onTap: tapDismiss,
                      ),
                    ),
                    Positioned.fromRect(
                      rect: _buttonRect(_Button.branch, model),
                      child: Semantics(
                        container: true,
                        button: true,
                        label: widget.branchLabel,
                        onTap: tapBranch,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    ];
  }

  /// The laid-out text of the panel, rebuilt when fonts change.
  _Text get text {
    final existing = _text;
    if (existing != null) return existing;
    final made = _Text(widget);
    _text = made;
    // the semantics follow the measured paragraphs
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    return made;
  }
}

const _fieldLeft = _K.composerX + _K.plusSize + _K.composerGap;

double _fieldWidth(SwipeReplyComposerModel m, double t) =>
    _K.fieldWide + (_K.fieldNarrow - _K.fieldWide) * m.quoting.at(t);

double _mix(double a, double b, double t) => a + (b - a) * t;

/// The answer's paragraphs and the chip's labels, measured once per font set.
class _Text {
  _Text(SwipeReplyComposer w) {
    var y = _K.answerTop;
    for (final p in w.paragraphs) {
      final painter = TextPainter(
        text: TextSpan(text: p, style: serif),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
        textHeightBehavior: const TextHeightBehavior(
          applyHeightToFirstAscent: false,
          applyHeightToLastDescent: false,
        ),
      )..layout(maxWidth: _K.answerWidth);
      paragraphs.add(painter);
      rects.add(Rect.fromLTWH(_K.padX, y, _K.answerWidth, painter.height));
      y += painter.height + _K.paragraphGap;
    }
  }

  static final serif = TextStyle(
    fontFamily: '.AppleSystemUIFontSerif',
    fontFamilyFallback: const ['New York', 'Georgia', 'serif'],
    fontSize: _K.answerSize,
    height: _K.answerLine / _K.answerSize,
    leadingDistribution: TextLeadingDistribution.even,
    color: _P.ink,
  );

  final paragraphs = <TextPainter>[];
  final rects = <Rect>[];

  void dispose() {
    for (final p in paragraphs) {
      p.dispose();
    }
  }
}

final _reply = Path()
  ..moveTo(3, 12.5)
  ..lineTo(3, 10.5)
  ..quadraticBezierTo(3, 6.5, 7, 6.5)
  ..lineTo(13, 6.5)
  ..moveTo(9.6, 3)
  ..lineTo(13.1, 6.5)
  ..lineTo(9.6, 10);

final _branch = Path()
  ..moveTo(3.5, 1.5)
  ..lineTo(3.5, 12.5)
  ..moveTo(3.5, 4.5)
  ..quadraticBezierTo(3.5, 8.5, 7.5, 8.5)
  ..lineTo(12, 8.5)
  ..moveTo(9.6, 6)
  ..lineTo(12.1, 8.5)
  ..lineTo(9.6, 11);

final _arrow = Path()
  ..moveTo(15, 21)
  ..lineTo(15, 9.5)
  ..moveTo(10, 14.25)
  ..lineTo(15, 9.25)
  ..lineTo(20, 14.25);

final _cross = Path()
  ..moveTo(.8, .8)
  ..lineTo(8.2, 8.2)
  ..moveTo(8.2, .8)
  ..lineTo(.8, 8.2);

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);

  final SwipeReplyComposerState state;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _layer = Paint();
  static final _panel = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _K.panelWidth, _K.panelHeight),
    const Radius.circular(_K.panelRadius),
  );

  static final _chip = typeStyle(13, _P.ink, weight: FontWeight.w500);
  static final _quote = typeStyle(13, _P.quote);
  static final _placeholder = typeStyle(_K.fieldFont, _P.mute);
  static final _typed = typeStyle(_K.fieldFont, _P.ink);

  late SwipeReplyComposerModel m;
  late double t;

  SwipeReplyComposer get w => state.widget;

  @override
  void paint(Canvas canvas, Size size) {
    m = state.shown;
    t = m.clock;
    final text = state.text;
    canvas.save();
    canvas.clipRRect(_panel);
    _fill.color = _P.panel;
    canvas.drawRRect(_panel, _fill);
    _title(canvas);
    for (var i = 0; i < text.paragraphs.length; i++) {
      _paragraph(canvas, i, text);
    }
    _quotePreview(canvas);
    _composer(canvas);
    canvas.restore();
  }

  void _group(Canvas canvas, Rect bounds, double alpha, void Function() draw) {
    if (alpha <= .001) return;
    if (alpha >= .999) {
      draw();
      return;
    }
    canvas.saveLayer(
      bounds,
      _layer..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    draw();
    canvas.restore();
  }

  void _centredV(Canvas canvas, TextPainter p, double x, double cy) =>
      p.paint(canvas, Offset(x, cy - p.height / 2));

  /// The hand's press on a button (SwiftUI's press style) times the script's.
  double _scale(_Button b, [double scripted = 0]) {
    final hand = state.widget.previewTime == null
        ? state._buttonPress[b]!.at(state.now)
        : 0.0;
    return 1 - (1 - _K.pressScale) * math.max(hand, scripted);
  }

  void _title(Canvas canvas) {
    final v = clamp01(m.branchedV.at(t));
    final toBranch = m.branchedV.target > .5;
    final title = textPainter(w.title, _chip),
        branch = textPainter(w.branchTitle, _chip);
    final width = 24 + _mix(title.width, 20 + branch.width, v);
    const top = _K.titleTop, cy = top + _K.titleHeight / 2;
    final chip = RRect.fromLTRBR(
      _K.padX,
      top,
      _K.padX + width,
      top + _K.titleHeight,
      const Radius.circular(_K.titleHeight / 2),
    );
    canvas.save();
    canvas.clipRRect(chip);
    _fill.color = _P.raised;
    canvas.drawRRect(chip, _fill);
    if (v > .001) {
      final c = Offset(_K.padX + 12 + 7, cy);
      _group(canvas, Rect.fromCircle(center: c, radius: 10), v, () {
        paintAbout(canvas, c, () {
          _stroke
            ..strokeWidth = 1.6
            ..color = _P.coral;
          canvas.save();
          canvas.translate(c.dx - 7, c.dy - 7);
          canvas.drawPath(_branch, _stroke);
          canvas.restore();
        }, scale: .5 + .5 * v);
      });
    }
    final x = _K.padX + 12 + 20 * v;
    final incoming = toBranch ? branch : title,
        outgoing = toBranch ? title : branch;
    final p = toBranch ? v : 1 - v;
    final roll = state.reducedMotion ? 0.0 : _K.roll;
    _group(
      canvas,
      chip.outerRect,
      1 - p,
      () => _centredV(canvas, outgoing, x, cy - roll * p),
    );
    _group(
      canvas,
      chip.outerRect,
      p,
      () => _centredV(canvas, incoming, x, cy + roll * (1 - p)),
    );
    canvas.restore();
  }

  void _paragraph(Canvas canvas, int i, _Text text) {
    final rect = text.rects[i];
    final painter = text.paragraphs[i];
    final a = clamp01(m.act[i].at(t));
    final q = clamp01(m.quotedV[i].at(t));
    var actAny = 0.0;
    for (final v in m.act) {
      actAny += v.at(t);
    }
    final quoting = clamp01(m.quoting.at(t));
    final progress = clamp01(m.progress);
    final pull = i == m.lastActive ? m.pull.at(t) : 0.0;
    final armed = m.armedV.at(t);
    final dimmed = _mix(clamp01(actAny) * (1 - a) * progress, 1 - q, quoting);

    // the reply arrow, centred in the gap the paragraph has opened to the left of its bar
    final arrowAlpha = clamp01(a * _mix(.7 * progress, 1, armed));
    if (arrowAlpha > .001) {
      final rest = state.reducedMotion ? 1.0 : .01;
      final scale = math.max(
        0.0,
        _mix(rest, _mix(_K.arrowHint * progress, 1, armed), a),
      );
      final x = _mix(
        -_K.arrowSize / 2,
        (pull - _K.barGap - _K.arrowSize) / 2,
        a,
      );
      final c = Offset(rect.left + x + _K.arrowSize / 2, rect.center.dy);
      _group(canvas, Rect.fromCircle(center: c, radius: 24), arrowAlpha, () {
        paintAbout(canvas, c, () {
          _fill.color = _P.coral;
          canvas.drawCircle(c, _K.arrowSize / 2, _fill);
          _stroke
            ..strokeWidth = 1.8
            ..color = _P.panel;
          canvas.save();
          canvas.translate(c.dx - 8, c.dy - 8);
          canvas.drawPath(_reply, _stroke);
          canvas.restore();
        }, scale: scale);
      });
    }

    _group(
      canvas,
      rect.inflate(16).translate(pull, 0),
      1 - _K.dim * dimmed,
      () {
        canvas.save();
        canvas.translate(pull, 0);
        painter.paint(canvas, rect.topLeft);
        final bar = clamp01(_mix(a * progress, 1, q));
        if (bar > .001) {
          _fill.color = _P.coral.withValues(alpha: bar);
          canvas.drawRRect(
            RRect.fromLTRBR(
              rect.left - _K.barGap,
              rect.top + 3,
              rect.left - _K.barGap + _K.barWidth,
              rect.bottom - 3,
              const Radius.circular(_K.barWidth / 2),
            ),
            _fill,
          );
        }
        canvas.restore();
      },
    );
  }

  void _quotePreview(Canvas canvas) {
    final quoting = m.quoting.at(t);
    final fly = clamp01(m.flyV.at(t));
    final alpha = clamp01(quoting) * (1 - fly);
    if (alpha <= .001 || m.quoteText.isEmpty) return;
    final dy = state.reducedMotion
        ? 0.0
        : _mix(_mix(_K.quoteDrop, 0, quoting), -_K.quoteFly, fly);
    final rect = Rect.fromLTWH(
      _K.composerX,
      _K.quoteTop + dy,
      _K.composerWidth,
      _K.quoteHeight,
    );
    _group(canvas, rect.inflate(4), alpha, () {
      _fill.color = _P.raised;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(_K.quoteRadius)),
        _fill,
      );
      final cy = rect.center.dy;
      _fill.color = _P.coral;
      canvas.drawRRect(
        RRect.fromLTRBR(
          rect.left + 14,
          cy - 8,
          rect.left + 14 + _K.barWidth,
          cy + 8,
          const Radius.circular(_K.barWidth / 2),
        ),
        _fill,
      );
      const textLeft = 14 + _K.barWidth + 9;
      const textWidth = _K.composerWidth - textLeft - 9 - 36;
      final quote = textPainter(
        m.quoteText,
        _quote,
        width: textWidth,
        maxLines: 1,
      );
      _centredV(canvas, quote, rect.left + textLeft, cy);
      final c = Offset(rect.right - 18, cy);
      final s = _scale(_Button.dismiss, m.pressDismiss.at(t));
      paintAbout(canvas, c, () {
        _fill.color = _P.field;
        canvas.drawCircle(c, 11, _fill);
        _stroke
          ..strokeWidth = 1.6
          ..color = _P.mute;
        canvas.save();
        canvas.translate(c.dx - 4.5, c.dy - 4.5);
        canvas.drawPath(_cross, _stroke);
        canvas.restore();
      }, scale: s);
    });
  }

  void _composer(Canvas canvas) {
    const top = _K.composerTop, cy = top + _K.fieldHeight / 2;
    final quoting = m.quoting.at(t);

    // attach
    const plus = Offset(_K.composerX + _K.plusSize / 2, cy);
    paintAbout(canvas, plus, () {
      _fill.color = _P.field;
      canvas.drawCircle(plus, _K.plusSize / 2, _fill);
      _fill.color = _P.quote;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: plus, width: 14, height: 1.6),
          const Radius.circular(.8),
        ),
        _fill,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: plus, width: 1.6, height: 14),
          const Radius.circular(.8),
        ),
        _fill,
      );
    }, scale: _scale(_Button.plus));

    // the field
    final fw = _fieldWidth(m, t);
    final field = RRect.fromLTRBR(
      _fieldLeft,
      top,
      _fieldLeft + fw,
      top + _K.fieldHeight,
      const Radius.circular(_K.fieldHeight / 2),
    );
    _fill.color = _P.field;
    canvas.drawRRect(field, _fill);
    canvas.save();
    canvas.clipRRect(field);
    final hasText = m.hasText;
    if (!hasText && !m.caretOn) {
      final ph = clamp01(m.placeholderV.at(t));
      final avail = fw - _K.fieldPadX - _K.sendSlot;
      void placeholder(String s, double alpha) {
        if (alpha <= .001) return;
        final p = textPainter(s, _placeholder);
        final scale = p.width > avail ? math.max(.85, avail / p.width) : 1.0;
        _group(
          canvas,
          Rect.fromLTWH(_fieldLeft, top, fw, _K.fieldHeight),
          alpha,
          () {
            canvas.save();
            canvas.clipRect(
              Rect.fromLTWH(
                _fieldLeft + _K.fieldPadX,
                top,
                avail,
                _K.fieldHeight,
              ),
            );
            canvas.translate(_fieldLeft + _K.fieldPadX, cy);
            canvas.scale(scale, scale);
            p.paint(canvas, Offset(0, -p.height / 2));
            canvas.restore();
          },
        );
      }

      placeholder(w.placeholder, 1 - ph);
      placeholder(w.quotePlaceholder, ph);
    }
    if (m.playing) {
      final clear = m.clearV.at(t);
      final dy = m.clearing && !state.reducedMotion
          ? -_K.clearRise * clear
          : 0.0;
      _group(canvas, field.outerRect, 1 - (m.clearing ? clear : 0), () {
        final p = textPainter(m.typed, _typed);
        var x = _fieldLeft + _K.fieldPadX;
        if (m.typed.isNotEmpty) {
          _centredV(canvas, p, x, cy + dy);
          x += p.width + 1;
        }
        if (m.caretOn) {
          final blink = SwipeReplyComposerScript.blink(t - m.lastKey);
          if (blink > .001) {
            _fill.color = _P.coral.withValues(alpha: blink);
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x, cy - 9 + dy, 2, 18),
                const Radius.circular(1),
              ),
              _fill,
            );
          }
        }
      });
    }
    canvas.restore();

    // send
    final hv = clamp01(m.hasTextV.at(t));
    final send = Offset(_fieldLeft + fw - _K.sendSlot / 2, cy);
    paintAbout(canvas, send, () {
      _fill.color = Color.lerp(_P.sendIdle, _P.coral, hv)!;
      canvas.drawCircle(send, _K.sendSize / 2, _fill);
      _stroke
        ..strokeWidth = 2
        ..color = Color.lerp(_P.mute, _P.panel, hv)!;
      canvas.save();
      canvas.translate(send.dx - 15, send.dy - 15);
      canvas.drawPath(_arrow, _stroke);
      canvas.restore();
    }, scale: _scale(_Button.send, m.pressSend.at(t)));

    // branch
    final branchAlpha = clamp01(quoting);
    if (branchAlpha > .001) {
      const right = Offset(_K.composerX + _K.composerWidth, cy);
      final s =
          (state.reducedMotion ? 1.0 : _mix(_K.branchScale, 1, quoting)) *
          _scale(_Button.branch);
      const rect = Rect.fromLTWH(
        _K.composerX + _K.composerWidth - _K.branchWidth,
        top,
        _K.branchWidth,
        _K.fieldHeight,
      );
      _group(canvas, rect.inflate(4), branchAlpha, () {
        canvas.save();
        canvas.translate(right.dx, right.dy);
        canvas.scale(s, s);
        canvas.translate(-right.dx, -right.dy);
        _fill.color = _P.field;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            rect,
            const Radius.circular(_K.fieldHeight / 2),
          ),
          _fill,
        );
        final label = textPainter(w.branchLabel, _chip);
        final total = 14 + 5 + label.width;
        final x = rect.left + (rect.width - total) / 2;
        _stroke
          ..strokeWidth = 1.6
          ..color = _P.coral;
        canvas.save();
        canvas.translate(x, cy - 7);
        canvas.drawPath(_branch, _stroke);
        canvas.restore();
        _centredV(canvas, label, x + 19, cy);
        canvas.restore();
      });
    }
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
