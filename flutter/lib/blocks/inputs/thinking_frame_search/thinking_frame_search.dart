import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _K = ThinkingFrameSearchMetrics;
typedef _P = ThinkingFrameSearchPalette;

/// Search field that thinks out loud. Submitting a query makes a blurred orange glow bloom behind
/// the field and sharpen into a flowing gradient frame, with "Thinking…" and the current step in a
/// band on top; the frame then melts downwards into a soft panel of results, which unrolls below
/// the field row by row.
///
/// autoPlay: a 9.2 s loop that types [prompt] into the field's value (without focusing it, so no
/// keyboard shows), submits it, shows the results and clears. A touch stops it; it comes back 4 s
/// after the last one while the field is unfocused. Reduced motion: the empty field, no loop; a
/// query sent by hand still thinks and shows its results, without the bloom's blur and growth.
class ThinkingFrameSearch extends StatefulWidget {
  const ThinkingFrameSearch({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'Search or ask',
    this.thinkingLabel = 'Thinking…',
    this.statuses = const [
      'Reading notes',
      'Checking calendar',
      'Looking for files',
    ],
    this.resultsLabel = 'Top results',
    this.results = ThinkingFrameSearchResult.defaults,
    this.prompt = 'Yesterday',
    this.onSend,
    this.onSelect,
    this.onVoice,
  });

  static const double loop = ThinkingFrameSearchMetrics.loop;

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [loop]).
  final double? previewTime;
  final String placeholder, thinkingLabel, resultsLabel, prompt;
  final List<String> statuses;
  final List<ThinkingFrameSearchResult> results;
  final ValueChanged<String>? onSend;
  final ValueChanged<ThinkingFrameSearchResult>? onSelect;
  final VoidCallback? onVoice;

  static double heightFor(int results) =>
      _K.frameTop +
      _K.fieldHeight +
      _K.gap +
      _K.panelHeight(math.min(results, _K.maxRows));

  @override
  State<ThinkingFrameSearch> createState() => ThinkingFrameSearchState();
}

class ThinkingFrameSearchState extends State<ThinkingFrameSearch>
    with SingleTickerProviderStateMixin, EngineClock {
  late ThinkingFrameSearchModel model = _newModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  ThinkingFrameSearchModel? _preview;
  double? _previewAt;

  /// Presses: the voice button (scale) and a row (highlight), on the block's clock.
  final voicePress = TfsTween(0);
  int _pressedRow = -1;
  final rowPress = TfsTween(0);
  bool _syncing = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  ThinkingFrameSearchModel _newModel() =>
      ThinkingFrameSearchModel(prompt: widget.prompt, statuses: widget.statuses)
        ..onResume = _resume;

  ThinkingFrameSearchModel get shown {
    final p = widget.previewTime;
    if (p == null) return model;
    final t = p % ThinkingFrameSearch.loop;
    if (_preview == null || _previewAt != t) {
      _previewAt = t;
      _preview = _newModel()
        ..reduced = reducedMotion
        ..restart(autoPlay: !reducedMotion)
        ..advance(t);
    }
    return _preview!;
  }

  int get _rows => math.min(widget.results.length, _K.maxRows);

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    field.addListener(_textChanged);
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
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ThinkingFrameSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prompt != widget.prompt ||
        oldWidget.statuses != widget.statuses) {
      model = _newModel()..reduced = reducedMotion;
      model.restart(autoPlay: _auto);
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
      (model.moving || now < voicePress.end || now < rowPress.end);

  @override
  void onTick(double now, double dt) {
    model.advance(now);
    _sync();
  }

  /// After the model moved: the field's value follows the script, a hand's results schedule the resume.
  void _sync() {
    if (field.text != model.text) {
      _syncing = true;
      field.value = TextEditingValue(
        text: model.text,
        selection: TextSelection.collapsed(offset: model.text.length),
      );
      _syncing = false;
    }
    if (model.resultsByHand) {
      model.resultsByHand = false;
      model.touch(auto: _auto);
    }
    _frame.value++;
  }

  void _changed() {
    _sync();
    wake();
  }

  void _resume() {
    if (!_auto || focus.hasFocus) return;
    model
      ..clear()
      ..restart(autoPlay: true);
  }

  void _focusChanged() {
    model.advance(now);
    model.focused = focus.hasFocus;
    if (focus.hasFocus) {
      // A tap on the field takes it over from the script and starts from empty; a query typed
      // by hand stays, and only its results go away.
      if (model.playing) {
        model.clear();
      } else {
        model.dismiss();
      }
    }
    model.touch(auto: _auto);
    _changed();
  }

  void _textChanged() {
    if (_syncing || field.text == model.text) return;
    model.advance(now);
    model.write(field.text);
    _changed();
  }

  // MARK: actions

  void send() {
    model.advance(now);
    if (!model.hasText) return;
    model.touch(auto: _auto);
    model.submit();
    widget.onSend?.call(model.text);
    _changed();
  }

  void select(int index) {
    model.advance(now);
    model.touch(auto: _auto);
    model.clear();
    widget.onSelect?.call(widget.results[index]);
    _changed();
  }

  void voice() {
    widget.onVoice?.call();
  }

  void _pressVoice(bool down) {
    if (down) HapticFeedback.lightImpact();
    voicePress.retarget(down ? 1 : 0, now, .13, const Cubic(.23, 1, .32, 1));
    _changed();
  }

  void _pressRow(int index, bool down) {
    if (down) {
      _pressedRow = index;
      HapticFeedback.selectionClick();
    }
    rowPress.retarget(down ? 1 : 0, now, .13, Curves.easeOut);
    _changed();
  }

  Rect _rowRect(int i) => Rect.fromLTWH(
    _K.border,
    _K.frameTop + _K.fieldHeight + _K.gap + _K.panelHead + _K.row * i,
    _K.fieldWidth,
    _K.row,
  );

  static const _voiceRect = Rect.fromLTWH(
    _K.border + _K.fieldWidth - 6 - 36,
    _K.frameTop + (_K.fieldHeight - 36) / 2,
    36,
    36,
  );

  @override
  Widget build(BuildContext context) {
    final height = ThinkingFrameSearch.heightFor(widget.results.length);
    final style = TextStyle(
      fontFamily: systemFamily(16),
      fontSize: 16,
      color: _P.ink,
    );
    return SizedBox(
      width: _K.width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -_K.bleed,
            top: -_K.bleed,
            width: _K.width + 2 * _K.bleed,
            height: height + 2 * _K.bleed,
            child: IgnorePointer(child: CustomPaint(painter: _Painter(this))),
          ),
          Positioned(
            left: _K.border + 16,
            top: _K.frameTop,
            width: _K.textWidth,
            height: _K.fieldHeight,
            child: ListenableBuilder(
              listenable: _frame,
              builder: (context, child) {
                final m = shown;
                // While the script types (or a frozen frame shows), the painter draws the text
                // with its caret; the field keeps the value.
                final painted = widget.previewTime != null || m.playing;
                return Opacity(opacity: painted ? 0 : 1, child: child);
              },
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  label: widget.placeholder,
                  child: EditableText(
                    controller: field,
                    focusNode: focus,
                    style: style,
                    cursorColor: _P.orange,
                    backgroundCursorColor: _P.mute,
                    selectionColor: _P.orange.withValues(alpha: .3),
                    maxLines: 1,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => send(),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: _voiceRect,
            child: Semantics(
              button: true,
              label: 'Voice search',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => _pressVoice(true),
                onTapUp: (_) => _pressVoice(false),
                onTapCancel: () => _pressVoice(false),
                onTap: voice,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: _frame,
            builder: (context, _) {
              final live =
                  widget.previewTime == null && model.phase == TfsPhase.results;
              return Positioned.fill(
                child: Stack(
                  children: [
                    for (var i = 0; i < _rows; i++)
                      Positioned.fromRect(
                        rect: _rowRect(i),
                        child: IgnorePointer(
                          ignoring: !live,
                          child: Semantics(
                            button: true,
                            excludeSemantics: !live,
                            label:
                                '${widget.results[i].title}, ${widget.results[i].detail}',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (_) => _pressRow(i, true),
                              onTapUp: (_) => _pressRow(i, false),
                              onTapCancel: () => _pressRow(i, false),
                              onTap: () => select(i),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The frame's colours from x = 0 to two periods; drawn under a translate that slides them.
final _flowPaint = Paint()
  ..shader = ui.Gradient.linear(
    Offset.zero,
    const Offset(2 * _K.flowPeriod, 0),
    _P.flowColors,
    _P.flowStops,
  );
final _tilePaints = <List<Color>, Paint>{};

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);

  final ThinkingFrameSearchState state;

  static final _fill = Paint();
  static final _blurred = Paint();
  static final _layer = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.8;
  static final _blurs = <double, MaskFilter>{};
  static final _tile = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 30, 30),
    const Radius.circular(8),
  );

  static final _label = typeStyle(
    12,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w600,
  );
  static final _status = typeStyle(12, _P.statusInk, weight: FontWeight.w500);
  static final _head = typeStyle(12, _P.mute, weight: FontWeight.w500);
  static final _title = typeStyle(15, _P.ink, weight: FontWeight.w500);
  static final _detail = typeStyle(13, _P.mute);
  static final _text = typeStyle(16, _P.ink);
  static final _placeholder = typeStyle(16, _P.mute);

  late ThinkingFrameSearchModel m;
  late double t;

  ThinkingFrameSearch get w => state.widget;
  bool get still => state.reducedMotion;

  void _group(
    Canvas canvas,
    Rect bounds,
    double alpha,
    void Function() draw, {
    double blur = 0,
  }) {
    if (alpha <= .001) return;
    if (alpha >= .999 && blur <= .05) {
      draw();
      return;
    }
    _layer
      ..color = Color.fromRGBO(255, 255, 255, math.min(1, alpha))
      ..imageFilter = blur > .05
          ? ui.ImageFilter.blur(
              sigmaX: blur,
              sigmaY: blur,
              tileMode: TileMode.decal,
            )
          : null;
    canvas.saveLayer(bounds, _layer);
    draw();
    canvas.restore();
  }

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
    canvas.translate(_K.bleed, _K.bleed);
    final since = t - m.thinkAt;
    final frame = TfsFrame(since, m.melt.at(t), still: still);
    final open = m.panel.at(t);
    final panelFull = _K.panelHeight(state._rows);

    // the flowing gradient, two periods long, sliding right
    final phase = tfsFlowPhase(still ? 0 : since);
    final slide = -phase * _K.flowPeriod;
    void flow(RRect shape) {
      canvas.save();
      canvas.translate(slide, 0);
      canvas.drawRRect(shape.shift(Offset(-slide, 0)), _flowPaint);
      canvas.restore();
    }

    const fieldRect = Rect.fromLTWH(
      _K.border,
      _K.frameTop,
      _K.fieldWidth,
      _K.fieldHeight,
    );
    final shown = clamp01(open);
    final panelRect = Rect.fromLTWH(
      fieldRect.left,
      fieldRect.bottom + _K.gap,
      _K.fieldWidth,
      still ? panelFull : panelFull * math.max(open, 0),
    );
    if (shown > 0) {
      // What is left of the frame: a soft halo of its colours around the results.
      final halo = RRect.fromRectAndRadius(
        panelRect.deflate(2),
        const Radius.circular(_K.panelRadius),
      );
      _group(
        canvas,
        panelRect.inflate(60),
        .42 * shown,
        () => flow(halo),
        blur: 18,
      );
      _shadow(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            panelRect.left + 10,
            panelRect.top + 6,
            panelRect.right - 10,
            panelRect.bottom - 6,
          ).shift(const Offset(0, 8)),
          const Radius.circular(_K.panelRadius),
        ),
        Color.fromRGBO(0, 0, 0, .1 * shown),
        12,
      );
    }

    if (frame.opacity > 0) {
      final rect = Rect.fromLTWH(
        _K.border * (1 - frame.grow),
        frame.top + frame.drop,
        _K.fieldWidth + 2 * _K.border * frame.grow,
        _K.fieldHeight +
            (_K.frameTop + _K.border) * frame.grow +
            2 * frame.drop,
      );
      final shape = RRect.fromRectAndRadius(
        rect,
        Radius.circular(_K.fieldRadius + _K.border * frame.grow),
      );
      _group(
        canvas,
        rect.inflate(60),
        frame.opacity,
        () => flow(shape),
        blur: frame.blur,
      );
    }

    final field = RRect.fromRectAndRadius(
      fieldRect,
      const Radius.circular(_K.fieldRadius),
    );
    _shadow(
      canvas,
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          fieldRect.left + 6,
          fieldRect.top + 4,
          fieldRect.right - 6,
          fieldRect.bottom - 4,
        ).shift(const Offset(0, 4)),
        const Radius.circular(_K.fieldRadius),
      ),
      const Color.fromRGBO(0, 0, 0, .08),
      6,
    );
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRRect(field, _fill);

    _band(canvas, frame, since);
    _panel(canvas, open, panelFull);
    _fieldRow(canvas);
    canvas.restore();
  }

  void _band(Canvas canvas, TfsFrame frame, double since) {
    if (frame.label <= .001) return;
    final top = frame.top + frame.drop + 2;
    final cy = top + _K.bandHeight / 2;
    final rect = Rect.fromLTWH(0, top, _K.width, _K.bandHeight);
    _group(canvas, rect.inflate(8), frame.label, () {
      for (var i = 0; i < tfsSparkDots.length; i++) {
        final (x, y, r) = tfsSparkDots[i];
        final pulse = still ? 1.0 : .6 + .4 * math.sin(since * 6 - i * 1.4);
        _fill.color = Color.fromRGBO(255, 255, 255, clamp01(pulse));
        canvas.drawCircle(Offset(14 + x, cy - 6 + y), r, _fill);
      }
      final label = textPainter(w.thinkingLabel, _label);
      label.paint(canvas, Offset(14 + 12 + 6, cy - label.height / 2));
      final swap = clamp01((t - m.statusAt) / _K.statusSeconds);
      final slide = still ? 0.0 : 4.0;
      void status(int index, double alpha, double dy) {
        if (index < 0 || index >= w.statuses.length || alpha <= .001) return;
        final p = textPainter(w.statuses[index], _status);
        final at = Offset(_K.width - 14 - p.width, cy - p.height / 2 + dy);
        _group(
          canvas,
          Rect.fromLTWH(at.dx - 4, at.dy - 4, p.width + 8, p.height + 8),
          alpha,
          () => p.paint(canvas, at),
        );
      }

      status(m.lastStatus, 1 - swap, -slide * swap);
      status(m.status, swap, slide * (1 - swap));
    });
  }

  void _panel(Canvas canvas, double open, double full) {
    final shown = clamp01(open);
    if (shown <= 0) return;
    final top = _K.frameTop + _K.fieldHeight + _K.gap;
    final height = still ? full : full * math.max(open, 0);
    final rect = Rect.fromLTWH(_K.border, top, _K.fieldWidth, height);
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_K.panelRadius),
    );
    _group(canvas, rect.inflate(4), math.min(1, shown * 3), () {
      canvas.save();
      canvas.clipRRect(shape);
      _fill.color = const Color(0xFFFFFFFF);
      canvas.drawRect(rect, _fill);
      final head = textPainter(w.resultsLabel, _head);
      _group(
        canvas,
        Rect.fromLTWH(rect.left, top, rect.width, _K.panelHead),
        tfsReveal(open, .15),
        () {
          head.paint(
            canvas,
            Offset(
              rect.left + 14,
              top + 6 + (_K.panelHead - 6 - head.height) / 2,
            ),
          );
        },
      );
      for (var i = 0; i < state._rows; i++) {
        final seen = tfsReveal(open, .3 + .18 * i);
        if (seen <= .001) continue;
        final r = state
            ._rowRect(i)
            .shift(Offset(0, still ? 0 : -8 * (1 - seen)));
        final result = w.results[i];
        _group(canvas, r.inflate(2), seen, () {
          if (state._pressedRow == i && state.widget.previewTime == null) {
            final p = state.rowPress.at(state.now);
            if (p > .001) {
              _fill.color = _P.rowPressed.withValues(alpha: p);
              canvas.drawRect(r, _fill);
            }
          }
          final tint = _tilePaints[result.tint] ??= Paint()
            ..shader = ui.Gradient.linear(
              Offset.zero,
              const Offset(30, 30),
              result.tint,
            );
          canvas.save();
          canvas.translate(r.left + 12, r.center.dy - 15);
          canvas.drawRRect(_tile, tint);
          canvas.restore();
          final title = textPainter(result.title, _title);
          title.paint(
            canvas,
            Offset(r.left + 12 + 30 + 10, r.center.dy - title.height / 2),
          );
          final detail = textPainter(result.detail, _detail);
          detail.paint(
            canvas,
            Offset(
              r.right - 14 - detail.width,
              r.center.dy - detail.height / 2,
            ),
          );
        });
      }
      canvas.restore();
    });
  }

  void _fieldRow(Canvas canvas) {
    const x = _K.border + 16, cy = _K.frameTop + _K.fieldHeight / 2;
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTWH(x, _K.frameTop, _K.textWidth, _K.fieldHeight),
    );
    final ph = m.hasText ? 0.0 : m.placeholder.at(t);
    if (ph > .001) {
      final p = textPainter(w.placeholder, _placeholder);
      _group(
        canvas,
        Rect.fromLTWH(x, _K.frameTop, _K.textWidth, _K.fieldHeight),
        ph,
        () {
          p.paint(canvas, Offset(x, cy - p.height / 2));
        },
      );
    }
    final painted = w.previewTime != null || m.playing;
    if (painted && m.hasText) {
      final p = textPainter(m.text, _text);
      p.paint(canvas, Offset(x, cy - p.height / 2));
      if (m.playing && m.phase == TfsPhase.idle) {
        if (tfsCaret(t - m.keyAt) > 0) {
          _fill.color = _P.orange;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x + p.width + 1, cy - 9.5, 2, 19),
              const Radius.circular(1),
            ),
            _fill,
          );
        }
      }
    }
    final ghost = m.ghostFade.at(t);
    if (ghost > .001 && m.ghost.isNotEmpty) {
      final p = textPainter(m.ghost, _text);
      _group(
        canvas,
        Rect.fromLTWH(x, _K.frameTop, _K.textWidth, _K.fieldHeight),
        ghost,
        () {
          p.paint(canvas, Offset(x, cy - p.height / 2));
        },
      );
    }
    canvas.restore();

    // the voice button
    final c = ThinkingFrameSearchState._voiceRect.center;
    final press = state.widget.previewTime == null
        ? state.voicePress.at(state.now)
        : 0.0;
    paintAbout(canvas, c, () {
      _stroke.color = _P.mute;
      for (var i = 0; i < tfsWaveBars.length; i++) {
        final bx = c.dx - 10 + 3.6 + 3.2 * i;
        final h = tfsWaveBars[i];
        canvas.drawLine(
          Offset(bx, c.dy - h / 2),
          Offset(bx, c.dy + h / 2),
          _stroke,
        );
      }
    }, scale: 1 - .1 * press);
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
