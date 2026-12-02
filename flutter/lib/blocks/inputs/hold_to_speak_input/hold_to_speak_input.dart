import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = HoldToSpeakMotion;

/// A chat field that is also a push-to-talk button. Tap it to type; press and hold it to speak: the
/// suggestion chips step aside, level bars and "Listening" replace the placeholder, a mic sits under
/// the finger and the aurora on the pill's edge gathers there and follows it. Slide up to arm the
/// cancel, release in place to drop the transcript into the field.
///
/// Nothing is recorded: the bars are a drawn pattern. Start and stop a real recorder from
/// [onRecordStart] and [onRecordEnd]. The block lays itself out in a 350 × 192 pt box; the aurora
/// paints 40 pt past it.
class HoldToSpeakInput extends StatefulWidget {
  const HoldToSpeakInput({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSend,
    this.onSuggestion,
    this.onRecordStart,
    this.onRecordEnd,
  });

  /// Holds, speaks and releases by itself, then holds again and cancels, in a 9.6 s loop.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [HoldToSpeakMotion.loop]).
  final double? previewTime;
  final ValueChanged<String>? onSend;
  final ValueChanged<String>? onSuggestion;
  final VoidCallback? onRecordStart;

  /// Called when the finger lifts; true when the recording was cancelled.
  final ValueChanged<bool>? onRecordEnd;

  static const size = Size(_M.width, _M.pillY + _M.height);

  @override
  State<HoldToSpeakInput> createState() => HoldToSpeakInputState();
}

class HoldToSpeakInputState extends State<HoldToSpeakInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  final controller = TextEditingController();
  final focus = FocusNode();
  late HoldToSpeakModel model;
  HoldToSpeakModel? _preview;
  double? _previewAt;
  bool _typed = false, _syncing = false, _focused = false;

  /// The chip under a finger and when its press last changed (Swift's 0.13 s press scale).
  int pressedChip = -1, _lastChip = -1;
  double chipAt = -1;

  /// The model drawn: the frozen preview or the live one.
  HoldToSpeakModel get view {
    final t = widget.previewTime;
    if (t == null) return model;
    if (_preview == null || _previewAt != t) {
      _preview = previewModel(t);
      _previewAt = t;
    }
    return _preview!;
  }

  bool get focused => _focused && widget.previewTime == null;

  /// A fresh model played to loop time [t] at 60 Hz, after one silent loop.
  static HoldToSpeakModel previewModel(double t) {
    final m = HoldToSpeakModel.rolled();
    final local = t % _M.loop;
    final frames = local * 60;
    final n = frames.floor();
    for (var i = 0; i < n; i++) {
      m.advance(1 / 60, engaged: false, still: false);
      m.events.clear();
    }
    final rest = frames - n;
    if (rest > 1e-9) m.advance(rest / 60, engaged: false, still: false);
    m.events.clear();
    return m;
  }

  @override
  void initState() {
    super.initState();
    model = HoldToSpeakModel.rolled();
    controller.addListener(_edited);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != reducedMotion) {
      // Reduce Motion: the resting field, nothing breathing.
      if (reduced) model = HoldToSpeakModel.rest();
    }
    model.looping = widget.autoPlay && !reduced;
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(HoldToSpeakInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    model.looping = widget.autoPlay && !reducedMotion;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.looping = widget.autoPlay && !reduced;
    _repaint.value++;
  }

  void _fontsChanged() => setState(() {});

  void _edited() {
    if (_syncing) return;
    model.text = controller.text;
    _typed = controller.text.isNotEmpty;
    wake();
  }

  void _focusChanged() {
    setState(() => _focused = focus.hasFocus);
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    controller.dispose();
    focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (chipAt >= 0 && now - chipAt < .2) return true;
    return !reducedMotion || !model.settled || _focused;
  }

  @override
  void onTick(double now, double dt) {
    model.advance(dt, engaged: _focused || _typed, still: reducedMotion);
    if (model.events.isNotEmpty) _drain();
    _repaint.value++;
  }

  /// Applies what the frame decided: text, focus, haptics and callbacks.
  void _drain() {
    final events = List.of(model.events);
    model.events.clear();
    if (controller.text != model.text) {
      _syncing = true;
      controller.text = model.text;
      _syncing = false;
    }
    for (final e in events) {
      switch (e) {
        case HoldEvent.tap:
          _typed = false;
          focus.requestFocus();
        case HoldEvent.listenStart:
          HapticFeedback.mediumImpact();
          widget.onRecordStart?.call();
        case HoldEvent.armOn:
          HapticFeedback.heavyImpact();
        case HoldEvent.armOff:
          HapticFeedback.lightImpact();
        case HoldEvent.sendByUser:
          _typed = false;
          HapticFeedback.mediumImpact();
          widget.onRecordEnd?.call(false);
          widget.onSend?.call(_M.transcript);
        case HoldEvent.sendScripted:
          _typed = false;
        case HoldEvent.cancel:
          HapticFeedback.lightImpact();
          widget.onRecordEnd?.call(true);
        case HoldEvent.clear:
          break;
      }
    }
  }

  void _submit(String _) {
    final sent = controller.text.trim();
    _syncing = true;
    controller.clear();
    _syncing = false;
    model.text = '';
    _typed = false;
    if (sent.isNotEmpty) widget.onSend?.call(sent);
    wake();
  }

  // MARK: touch on the resting field: let go at once to type, keep it down to speak.

  double _downY = 0;

  void _pillDown(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    if (!model.down || model.scripted) {
      model.press(e.localPosition.dx, scripted: false);
    }
    _downY = e.localPosition.dy;
    model.move(e.localPosition.dx, 0);
    wake();
  }

  void _pillMove(PointerMoveEvent e) {
    if (widget.previewTime != null || !model.down) return;
    model.move(e.localPosition.dx, e.localPosition.dy - _downY);
    wake();
  }

  void _pillUp(PointerEvent e) {
    if (widget.previewTime != null) return;
    model.release();
    if (model.events.isNotEmpty) _drain();
    wake();
  }

  // MARK: chips

  void _chipDown(int index) {
    if (widget.previewTime != null || model.chips <= .9) return;
    pressedChip = _lastChip = index;
    chipAt = now;
    HapticFeedback.lightImpact();
    wake();
  }

  void _chipUp(int index, {required bool fire}) {
    if (pressedChip != index) return;
    pressedChip = -1;
    chipAt = now;
    if (fire) suggest(chipLabel(index));
    wake();
  }

  /// A suggestion lands in the field, stays a moment and clears.
  void suggest(String label) {
    _syncing = true;
    controller.text = label;
    _syncing = false;
    _typed = false;
    model.suggest(label);
    widget.onSuggestion?.call(label);
    wake();
  }

  /// The press scale of chip [index] now.
  double chipScale(int index) {
    if (index != _lastChip || chipAt < 0) return 1;
    final u = ease(const Cubic(.23, 1, .32, 1), (now - chipAt) / .13);
    return pressedChip == index ? 1 - .04 * u : .96 + .04 * u;
  }

  static final chipLabels = [for (final row in _M.suggestionRows) ...row];
  static String chipLabel(int i) => chipLabels[i];

  /// Every chip's rect in the block's box, in reading order.
  static List<Rect> chipRects() {
    final rects = <Rect>[];
    for (var r = 0; r < _M.suggestionRows.length; r++) {
      var x = 0.0;
      final y = r * (_M.chipHeight + _M.chipGap);
      for (final label in _M.suggestionRows[r]) {
        final w = textPainter(label, _chipStyle(label)).width + 32;
        rects.add(Rect.fromLTWH(x, y, w, _M.chipHeight));
        x += w + _M.chipGap;
      }
    }
    return rects;
  }

  static TextStyle _chipStyle(String label) => typeStyle(
    15,
    rgb(label == _M.highlighted ? 0xdcdcdc : 0xbdbdbd),
    weight: FontWeight.w500,
    kerning: -.23,
  );

  static final fieldStyle = typeStyle(16, rgb(0xededed), kerning: -.31);

  @override
  Widget build(BuildContext context) {
    final chips = chipRects();
    const pill = Rect.fromLTWH(0, _M.pillY, _M.width, _M.height);
    final focusedNow = focused;
    return Semantics(
      label: 'Chat field. Tap to type, press and hold to speak.',
      hint: 'Slide up while holding to cancel the recording',
      child: SizedBox.fromSize(
        size: HoldToSpeakInput.size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
            for (var i = 0; i < chips.length; i++)
              Positioned.fromRect(
                rect: chips[i],
                child: Semantics(
                  button: true,
                  label: chipLabel(i),
                  onTap: () => suggest(chipLabel(i)),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) => _chipDown(i),
                    onPointerUp: (e) => _chipUp(
                      i,
                      fire: chips[i].contains(
                        chips[i].topLeft + e.localPosition,
                      ),
                    ),
                    onPointerCancel: (_) => _chipUp(i, fire: false),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            Positioned(
              left: _M.inset,
              top: _M.pillY,
              width: _M.width - _M.inset * 2,
              height: _M.height,
              child: IgnorePointer(
                ignoring: !focusedNow,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Semantics(
                    label: _M.placeholder,
                    textField: true,
                    child: EditableText(
                      controller: controller,
                      focusNode: focus,
                      maxLines: 1,
                      // Until it has the focus the painter draws the text, so it can drop and fade.
                      style: focusedNow
                          ? fieldStyle
                          : fieldStyle.copyWith(color: const Color(0x00000000)),
                      cursorColor: rgb(0x4c8dff),
                      backgroundCursorColor: rgb(0x4c8dff),
                      cursorWidth: 2,
                      cursorRadius: const Radius.circular(1),
                      textInputAction: TextInputAction.send,
                      onSubmitted: _submit,
                    ),
                  ),
                ),
              ),
            ),
            if (!focusedNow)
              Positioned.fromRect(
                rect: pill,
                child: Semantics(
                  button: true,
                  label: _M.placeholder,
                  onTap: () => focus.requestFocus(),
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _pillDown,
                    onPointerMove: _pillMove,
                    onPointerUp: _pillUp,
                    onPointerCancel: _pillUp,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final HoldToSpeakInputState s;
  final _fill = Paint();
  final _shaded = Paint();
  final _edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final _mark = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _stand = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.7
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = const Color(0xFFFFFFFF);
  final _layer = Paint();
  final _path = Path();
  final _chipEdges = <Rect, Shader>{};

  static final _wideBlur = ui.ImageFilter.blur(
    sigmaX: 14,
    sigmaY: 14,
    tileMode: TileMode.decal,
  );
  static final _tightBlur = ui.ImageFilter.blur(
    sigmaX: 5,
    sigmaY: 5,
    tileMode: TileMode.decal,
  );
  static const _pill = Rect.fromLTWH(0, _M.pillY, _M.width, _M.height);
  static final _placeholderStyle = typeStyle(16, rgb(0x9a9a9a), kerning: -.31);
  static final _listeningStyle = typeStyle(16, rgb(0x7a7a7a), kerning: -.31);
  static final _slideStyle = typeStyle(14, rgb(0x9a9a9a), kerning: -.15);
  static final _cancelStyle = typeStyle(14, rgb(0xe8e8e8), kerning: -.15);

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.view;
    final reduced = s.reducedMotion;
    final breath = reduced ? 0.0 : math.sin(_M.tau * m.time / _M.breath + 1.2);
    final blink = reduced
        ? 1.0
        : clamp01(.5 + 3 * math.sin(_M.tau * m.time / _M.blink));
    final voice = reduced ? .4 : m.time - m.listenAt;

    _chips(canvas, m.chips, reduced);
    _drawPill(canvas, m.glowX.x, m.power, m.cancel, breath);

    // The field's text or its placeholder, dropping in after a recording.
    final text = m.text;
    final dy = reduced ? 0.0 : m.drop.x;
    if (m.field > .001) {
      final focused = s.focused;
      final shown = text.isEmpty
          ? textPainter(_M.placeholder, _placeholderStyle)
          : (focused
                ? null
                : textPainter(text, HoldToSpeakInputState.fieldStyle));
      if (shown != null) {
        final o = Offset(
          _M.inset,
          _M.pillY + dy + (_M.height - shown.height) / 2,
        );
        canvas.save();
        canvas.clipRect(
          Rect.fromLTWH(_M.inset, _M.pillY - 20, _M.width - _M.inset * 2, 92),
        );
        paintGroup(canvas, (o & shown.size).inflate(4), m.field, () {
          shown.paint(canvas, o);
        });
        canvas.restore();
      }
      // The caret of the resting field; the system draws its own once the field has the focus.
      final caret = focused || text.isNotEmpty ? 0.0 : m.field * blink;
      if (caret > .001) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(_M.inset - 1, _M.pillY + _M.height / 2 - 10, 2, 20),
            const Radius.circular(1),
          ),
          _fill..color = rgb(0x4c8dff, caret),
        );
      }
    }

    // "Listening" with its bars, on the side the finger is not on.
    if (m.listen > .001) {
      final label = textPainter(_M.listeningLabel, _listeningStyle);
      const barsW = _M.barPitch * 4 + _M.barWidth;
      final rowW = barsW + 10 + label.width;
      final strength = (1 - m.cancel) * m.listen;
      for (final right in const [false, true]) {
        final a = m.listen * (right ? m.side : 1 - m.side);
        if (a <= .001) continue;
        final x = right ? _M.width - _M.inset - rowW : _M.inset;
        const cy = _M.pillY + _M.height / 2;
        paintGroup(canvas, Rect.fromLTWH(x - 2, cy - 14, rowW + 4, 28), a, () {
          _bars(canvas, Offset(x, cy - _M.barMax / 2), voice, strength);
          label.paint(canvas, Offset(x + barsW + 10, cy - label.height / 2));
        });
      }

      // The mic under the finger.
      final micA = m.listen * (1 - m.cancel);
      if (micA > .001) {
        final o = Offset(
          m.micX.x - 12,
          _M.pillY + _M.height / 2 - 12 + m.lift.x * .2,
        );
        paintGroup(canvas, (o & const Size(24, 24)).inflate(8), micA, () {
          canvas.save();
          canvas.translate(o.dx, o.dy);
          final pop = reduced ? 1.0 : m.pop.x;
          if (pop != 1) {
            canvas.translate(12, 12);
            canvas.scale(pop);
            canvas.translate(-12, -12);
          }
          _mic(canvas);
          canvas.restore();
        });
      }

      // The hint over the finger: "Slide up to cancel", then "Release to cancel".
      final hx = math.min(
        math.max(m.micX.x - _M.hintWidth / 2, 0.0),
        _M.width - _M.hintWidth,
      );
      final hy = _M.pillY - _M.hintGap - _M.hintHeight + m.lift.x;
      final box = Rect.fromLTWH(hx, hy, _M.hintWidth, _M.hintHeight);
      paintGroup(canvas, box.inflate(4), m.listen, () {
        if (m.cancel < .999) {
          paintGroup(canvas, box.inflate(4), 1 - m.cancel, () {
            _hint(canvas, box, _M.slideHint, false, rgb(0x9a9a9a), _slideStyle);
          });
        }
        if (m.cancel > .001) {
          paintGroup(canvas, box.inflate(4), m.cancel, () {
            _hint(
              canvas,
              box,
              _M.cancelHint,
              true,
              rgb(0xe8e8e8),
              _cancelStyle,
            );
          });
        }
      });
    }
  }

  void _chips(Canvas canvas, double progress, bool reduced) {
    if (progress <= .001) return;
    final rects = HoldToSpeakInputState.chipRects();
    var i = 0;
    for (var r = 0; r < _M.suggestionRows.length; r++) {
      final rows = _M.suggestionRows.length;
      final shown = _M.rowProgress(progress, rows - 1 - r, rows);
      final dy = reduced ? 0.0 : (1 - shown) * _M.chipRise;
      final row = _M.suggestionRows[r];
      if (shown <= .001) {
        i += row.length;
        continue;
      }
      final first = rects[i], last = rects[i + row.length - 1];
      final bounds = Rect.fromLTRB(
        first.left,
        first.top,
        last.right,
        first.bottom,
      ).shift(Offset(0, dy)).inflate(4);
      paintGroup(canvas, bounds, shown, () {
        for (final label in row) {
          final rect = rects[i].shift(Offset(0, dy));
          final scale = s.chipScale(i);
          paintAbout(
            canvas,
            rect.center,
            () => _chip(canvas, rect, label),
            scale: scale,
          );
          i++;
        }
      });
    }
  }

  void _chip(Canvas canvas, Rect rect, String label) {
    final hi = label == _M.highlighted;
    final capsule = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    canvas.drawRRect(capsule, _fill..color = rgb(hi ? 0x1b201e : 0x1e1e1e));
    if (hi) {
      final key = rect;
      final shader = _chipEdges[key] ??= ui.Gradient.linear(
        rect.centerLeft,
        rect.centerRight,
        [for (final c in _M.glowColors) rgb(c, .8)],
        const [0, .5, 1],
      );
      if (_chipEdges.length > 8) _chipEdges.clear();
      canvas.drawRRect(
        capsule.deflate(.5),
        _edge
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _edge.shader = null;
    }
    final p = textPainter(label, HoldToSpeakInputState._chipStyle(label));
    p.paint(canvas, rect.center - Offset(p.width / 2, p.height / 2));
  }

  /// The aurora behind the pill, the pill, and its hairline.
  void _drawPill(
    Canvas canvas,
    double glowX,
    double power,
    double cancel,
    double breath,
  ) {
    final alpha = (_M.restGlow + _M.restPulse * breath) * (1 - power) + power;
    final reach = _M.glowReach * (_M.restSpread - (_M.restSpread - 1) * power);
    final sink = _M.restSink * (1 - power);
    final x = glowX;
    const r = _M.radius;
    final bounds = _pill.inflate(_M.bleed);

    for (var k = 0; k < 2; k++) {
      final colors = k == 0 ? _M.glowColors : _M.cancelColors;
      final share = k == 0 ? 1 - cancel : cancel * .9;
      if (share <= .01) continue;
      _shaded
        ..color = const Color(0xFFFFFFFF)
        ..shader = _gradient(colors, x, reach, 0);
      _layer
        ..color = Color.fromRGBO(255, 255, 255, clamp01(alpha * share * .55))
        ..imageFilter = _wideBlur;
      canvas.saveLayer(bounds, _layer);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          _pill.inflate(2).shift(Offset(0, sink)),
          const Radius.circular(r + 2),
        ),
        _shaded,
      );
      canvas.restore();
      _layer
        ..color = Color.fromRGBO(255, 255, 255, clamp01(alpha * share))
        ..imageFilter = _tightBlur;
      canvas.saveLayer(bounds, _layer);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          _pill.inflate(1).shift(Offset(0, sink * .5)),
          const Radius.circular(r + 1),
        ),
        _shaded,
      );
      canvas.restore();
    }

    canvas.drawRRect(
      RRect.fromRectAndRadius(_pill, const Radius.circular(r)),
      _fill..color = rgb(0x161616),
    );

    final edge = RRect.fromRectAndRadius(
      _pill.deflate(.5),
      const Radius.circular(r - .5),
    );
    canvas.drawRRect(
      edge,
      _edge
        ..shader = null
        ..color = rgb(0xFFFFFF, .07),
    );
    for (var k = 0; k < 2; k++) {
      final colors = k == 0 ? _M.glowColors : _M.cancelColors;
      final share = k == 0 ? 1 - cancel : cancel;
      if (share <= .01) continue;
      final op = (.45 + .55 * power) * share;
      canvas.drawRRect(
        edge,
        _edge
          ..color = const Color(0xFFFFFFFF)
          ..shader = _gradient(colors, x, reach, op),
      );
    }
    _edge.shader = null;
    _shaded.shader = null;
  }

  /// The aurora's colours across 2 × [reach] around [x]: faded ends for the glow ([line] 0), or
  /// the hairline's 15 % ends, all at [line] opacity.
  Shader _gradient(List<int> c, double x, double reach, double line) {
    final glow = line == 0;
    final k = glow ? 1.0 : line;
    final endA = glow ? 0.0 : .15 * k;
    return ui.Gradient.linear(
      Offset(x - reach, 0),
      Offset(x + reach, 0),
      [
        rgb(c[0], endA),
        rgb(c[0], k),
        rgb(c[1], k),
        rgb(c[2], k),
        rgb(c[2], endA),
      ],
      const [0, .24, .5, .76, 1],
    );
  }

  /// Five level bars that move like a voice; [strength] flattens them into dots.
  void _bars(Canvas canvas, Offset o, double time, double strength) {
    _fill.color = rgb(0xFFFFFF, .92);
    for (var i = 0; i < 5; i++) {
      final level = _M.level(i, time);
      final h = _M.barMin + (_M.barMax - _M.barMin) * level * strength;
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

  /// The microphone, in a 24-point box.
  void _mic(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(9, 3, 6, 11),
        const Radius.circular(3),
      ),
      _fill..color = const Color(0xFFFFFFFF),
    );
    _path
      ..reset()
      ..moveTo(6.5, 10.5)
      ..lineTo(6.5, 11.5)
      ..arcTo(
        Rect.fromCircle(center: const Offset(12, 11.5), radius: 5.5),
        math.pi,
        -math.pi,
        false,
      )
      ..lineTo(17.5, 10.5)
      ..moveTo(12, 17)
      ..lineTo(12, 20)
      ..moveTo(8.5, 20)
      ..lineTo(15.5, 20);
    canvas.drawPath(_path, _stand);
  }

  void _hint(
    Canvas canvas,
    Rect box,
    String label,
    bool cross,
    Color color,
    TextStyle style,
  ) {
    final mx = box.center.dx - 6, my = box.top;
    _path.reset();
    if (cross) {
      _path
        ..moveTo(mx + 1.5, my + 1.5)
        ..lineTo(mx + 10.5, my + 10.5)
        ..moveTo(mx + 10.5, my + 1.5)
        ..lineTo(mx + 1.5, my + 10.5);
    } else {
      _path
        ..moveTo(mx + 1, my + 8.5)
        ..lineTo(mx + 6, my + 3.5)
        ..lineTo(mx + 11, my + 8.5);
    }
    canvas.drawPath(_path, _mark..color = color);
    final p = textPainter(label, style);
    p.paint(
      canvas,
      Offset(box.center.dx - p.width / 2, box.top + 18 + (18 - p.height) / 2),
    );
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
