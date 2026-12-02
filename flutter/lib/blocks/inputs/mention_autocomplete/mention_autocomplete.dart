import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'data.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = MentionMotion;
typedef _G = MentionGeo;

/// Mention Autocomplete: the composer of a team chat. "@" opens a popover of people that grows out
/// of the caret and filters as you type; a pick turns the typed letters into a chip, and Backspace
/// on a chip selects it, then breaks it back into text. Sending pushes the conversation up while
/// the message rises out of the composer.
///
/// The composer is a real text field whose text is drawn as runs (plain text, and the chips' names
/// in semibold accent); the chips' backgrounds sit behind it. The loop types into the value without
/// focusing it, so no keyboard shows; a touch hands everything to the person, and two seconds
/// after the last touch (keyboard down) the loop comes back. The attach menu is drawn by look.
class MentionAutocomplete extends StatefulWidget {
  const MentionAutocomplete({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.channel = '#launch-week',
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [MentionMotion.loop]).
  final double? previewTime;
  final String channel;

  @override
  State<MentionAutocomplete> createState() => MentionAutocompleteState();
}

/// The field's controller: its text is the doc's, drawn as runs.
class _Composer extends TextEditingController {
  MentionDoc doc = MentionDoc.empty;
  int hidden = -1;

  void show(MentionDoc next, int hiddenChip, int caret) {
    if (next == doc && hiddenChip == hidden && text == next.text) return;
    doc = next;
    hidden = hiddenChip;
    value = TextEditingValue(
      text: next.text,
      selection: TextSelection.collapsed(
        offset: caret.clamp(0, next.text.length),
      ),
    );
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (doc.text != text) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return mentionSpan(doc, hidden: hidden);
  }
}

class MentionAutocompleteState extends State<MentionAutocomplete>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = MentionModel();
  final field = _Composer();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  bool _started = false;
  bool menuOpen = false;
  MentionGeo? _g;

  /// The clock the drawing reads: the block's, or the frozen preview's.
  double get clock => widget.previewTime == null ? now : 0;

  MentionModel? _preview;
  MentionModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    return _preview ??= MentionModel()
      ..configure(autoPlay: true, reduced: false, now: -(t % _M.loop));
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fonts);
  }

  void _fonts() {
    clearMentionNames();
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (!_started) {
      _started = true;
      model.configure(autoPlay: widget.autoPlay, reduced: reduced);
      _sync();
    }
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (model.reduced == reduced) return;
    model.configure(autoPlay: widget.autoPlay, reduced: reduced, now: now);
    _preview = null;
    _sync();
  }

  @override
  void didUpdateWidget(MentionAutocomplete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      model.configure(
        autoPlay: widget.autoPlay,
        reduced: reducedMotion,
        now: now,
      );
    }
    _preview = null;
    _sync();
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fonts);
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving => widget.previewTime == null && model.moving(now);

  @override
  void onTick(double now, double dt) {
    model.tick(now);
    _sync();
  }

  /// Hands the doc to the field when it changed, plays a haptic the model asked for, repaints.
  void _sync() {
    final m = shown;
    final c = m.content(clock);
    field.show(
      c.doc,
      c.mode == MentionChipMode.morph ? c.active : -1,
      m.user ? m.uCaret : c.doc.text.length,
    );
    if (model.haptic != 0) {
      if (model.haptic == 1) {
        HapticFeedback.selectionClick();
      } else {
        HapticFeedback.lightImpact();
      }
      model.haptic = 0;
    }
    _frame.value++;
  }

  void _act(void Function(double now) action) {
    if (widget.previewTime != null) return;
    action(now);
    _sync();
    wake();
  }

  void _focusChanged() => _act((n) => model.focusChanged(focus.hasFocus, n));

  TextEditingValue _format(TextEditingValue old, TextEditingValue next) {
    if (widget.previewTime != null || next.text == old.text) return next;
    model.onText(next.text, now);
    final c = model.content(now);
    field
      ..doc = c.doc
      ..hidden = c.mode == MentionChipMode.morph ? c.active : -1;
    if (model.haptic != 0) _sync();
    _frame.value++;
    wake();
    return TextEditingValue(
      text: model.uDoc.text,
      selection: TextSelection.collapsed(offset: model.uCaret),
    );
  }

  /// Picks a person from the open popover.
  void pick(int person) => _act((n) => model.pick(person, n));

  void sendMessage() => _act(model.sendMessage);

  void _attach() {
    _act(model.takeOver);
    setState(() => menuOpen = !menuOpen);
  }

  void _attachPicked() {
    _act(model.attachPicked);
    setState(() => menuOpen = false);
  }

  void _threadSize(double h) {
    // A frozen preview keeps the thread hung from its bottom edge: nothing to move.
    if (widget.previewTime != null || h == model.threadFull) return;
    model.threadLaidOut(h, now);
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: _G.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final g = _g = MentionGeo(
            box.maxWidth,
            box.maxHeight,
            mq.padding.top,
            mq.padding.bottom,
          );
          final lift = math.max(
            0.0,
            mq.viewInsets.bottom - math.max(mq.padding.bottom, 10),
          );
          return ClipRect(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(0, -lift),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              focus.unfocus();
                              if (menuOpen) setState(() => menuOpen = false);
                            },
                          ),
                        ),
                        _thread(g),
                        _composer(g),
                        _popover(g),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  child: _Header(g: g, channel: widget.channel),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _Finger(this, g, _frame)),
                  ),
                ),
                if (menuOpen) ..._menu(g, lift),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _thread(MentionGeo g) {
    final threadW = g.w - (g.margin + 4) * 2;
    final clipH = g.composerTop - 4;
    final messages = _ThreadColumn(
      messages: shown.messages,
      width: threadW,
      onSize: _threadSize,
    );
    return Positioned(
      left: g.margin + 4,
      top: 0,
      width: threadW,
      height: clipH,
      child: IgnorePointer(
        child: ClipRect(
          child: ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, child) {
              final m = shown;
              final h = m.threadFull == 0 ? 0.0 : m.thread.value(clock);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    width: threadW,
                    top: m.threadFull == 0 ? null : clipH - h,
                    bottom: m.threadFull == 0 ? 0 : null,
                    child: child!,
                  ),
                ],
              );
            },
            child: messages,
          ),
        ),
      ),
    );
  }

  Widget _composer(MentionGeo g) {
    final top = g.composerTop;
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _ComposerPainter(this, g, _frame)),
            ),
          ),
          // The attach button.
          Positioned(
            left: g.margin,
            top: top + (_G.pillH - _G.plus) / 2,
            width: _G.plus,
            height: _G.plus,
            child: Semantics(
              container: true,
              button: true,
              label: 'Attach',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _attach,
                child: const SizedBox.expand(),
              ),
            ),
          ),
          Positioned(
            left: g.textLeft,
            top: top,
            width: g.textW,
            height: _G.pillH,
            child: ClipRect(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(
                  label: 'Message ${widget.channel}',
                  child: EditableText(
                    controller: field,
                    focusNode: focus,
                    style: mentionFieldStyle,
                    cursorColor: _G.accent,
                    backgroundCursorColor: _G.muted,
                    cursorWidth: 2,
                    maxLines: 1,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.send,
                    inputFormatters: [TextInputFormatter.withFunction(_format)],
                    onEditingComplete: () {},
                    onSubmitted: (_) => _act(model.onReturn),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: g.pillLeft + g.pillW - 6 - _G.send - 6,
            top: top + (_G.pillH - _G.send) / 2 - 6,
            width: _G.send + 12,
            height: _G.send + 12,
            child: Semantics(
              container: true,
              button: true,
              label: 'Send',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: sendMessage,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// x of the "@" being typed, from the start of the text (0 once the popover closes).
  static double atX(MentionContent c) {
    final q = c.query;
    if (q == null) return 0;
    return docWidth(c.doc.prefix(q.at));
  }

  Widget _popover(MentionGeo g) {
    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _PopoverPainter(this, g, _frame)),
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: _frame,
            builder: (context, _, _) {
              final m = shown;
              final c = m.content(clock);
              final q = c.query;
              final ranked = q == null
                  ? const <int>[]
                  : MentionData.rank(q.query);
              final open = ranked.isNotEmpty && m.user;
              final p = m.pose(clock);
              if (!open || p.pop < 0.5) return const SizedBox.shrink();
              final left = g.popLeft(atX(c));
              final n = math.max(0.0, p.count);
              final top0 = g.popBottom - _M.popMaxH;
              return Stack(
                children: [
                  for (final i in ranked)
                    Positioned(
                      left: left + 6,
                      width: g.popW - 12,
                      top:
                          top0 +
                          _M.popMaxH -
                          _M.popPad -
                          (n - p.rowY[i]) * _M.rowH,
                      height: _M.rowH,
                      child: Semantics(
                        container: true,
                        button: true,
                        label: 'Mention ${MentionData.people[i].fullName}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => pick(i),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _menu(MentionGeo g, double lift) {
    const items = ['Photo', 'File', 'Poll'];
    const rowH = 44.0, menuW = 220.0;
    final bottom = g.composerTop - lift - 8;
    return [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => menuOpen = false),
        ),
      ),
      Positioned(
        left: g.margin,
        top: bottom - rowH * items.length,
        width: menuW,
        height: rowH * items.length,
        child: CustomPaint(
          painter: const _MenuPainter(items, rowH),
          child: Column(
            children: [
              for (final label in items)
                SizedBox(
                  height: rowH,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: label,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _attachPicked,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  MentionGeo? get geo => _g;
}

// MARK: painters

class _ComposerPainter extends CustomPainter {
  _ComposerPainter(this.s, this.g, Listenable repaint)
    : super(repaint: repaint);

  final MentionAutocompleteState s;
  final MentionGeo g;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.shown;
    final t = s.clock;
    final p = m.pose(t);
    final c = m.content(t);
    final top = g.composerTop;
    // The attach button.
    final plusC = Offset(g.margin + _G.plus / 2, top + _G.pillH / 2);
    canvas
      ..drawCircle(
        plusC + const Offset(0, 1),
        _G.plus / 2,
        _fill
          ..color = const Color.fromRGBO(30, 26, 20, .08)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      )
      ..drawCircle(
        plusC,
        _G.plus / 2,
        _fill
          ..maskFilter = null
          ..color = _G.card,
      )
      ..drawCircle(
        plusC,
        _G.plus / 2 - .25,
        _stroke
          ..strokeWidth = .5
          ..color = _G.hairline,
      );
    MentionGlyphs.stroke(canvas, MentionGlyphs.plus, plusC, _G.ink, 1.6);

    final pill = Rect.fromLTWH(g.pillLeft, top, g.pillW, _G.pillH);
    final shape = RRect.fromRectAndRadius(
      pill,
      const Radius.circular(_G.pillH / 2),
    );
    if (p.focus > .001) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          pill.inflate(4),
          const Radius.circular(_G.pillH / 2 + 4),
        ),
        _fill..color = Color.fromRGBO(47, 99, 214, .10 * clamp01(p.focus)),
      );
    }
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 1)),
        _fill
          ..color = const Color.fromRGBO(30, 26, 20, .08)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
      )
      ..drawRRect(
        shape.shift(const Offset(0, 8)),
        _fill
          ..color = const Color.fromRGBO(30, 26, 20, .07)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawRRect(
        shape,
        _fill
          ..maskFilter = null
          ..color = _G.card,
      );

    // Chip layer, placeholder and the loop's caret, clipped to the text box.
    final textBox = Rect.fromLTWH(g.textLeft, top, g.textW, _G.pillH);
    canvas
      ..save()
      ..clipRect(textBox)
      ..translate(g.textLeft, top);
    _chips(canvas, c, p);
    if (c.doc.text.isEmpty && p.placeholder > .001) {
      final ph = textPainter(
        'Message ${s.widget.channel}',
        typeStyle(16, rgb(0xA7A297)),
        maxLines: 1,
      );
      paintGroup(
        canvas,
        Rect.fromLTWH(0, 0, g.textW, _G.pillH),
        clamp01(p.placeholder),
        () => ph.paint(canvas, Offset(0, (_G.pillH - ph.height) / 2)),
      );
    }
    if (p.caret > .001) {
      final endX = docWidth(c.doc);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(endX + 1, (_G.pillH - 22) / 2, 2, 22),
          const Radius.circular(1),
        ),
        _fill..color = _G.accent.withValues(alpha: clamp01(p.caret)),
      );
    }
    canvas.restore();

    // Send button.
    final sendC = Offset(
      g.pillLeft + g.pillW - 6 - _G.send / 2,
      top + _G.pillH / 2,
    );
    paintAbout(canvas, sendC, scale: 0.9 + 0.1 * p.send, () {
      canvas.drawCircle(
        sendC,
        _G.send / 2,
        _fill..color = mixColor(rgb(0xE2DFD8), _G.accent, p.send),
      );
      MentionGlyphs.stroke(
        canvas,
        MentionGlyphs.arrowUp,
        sendC,
        rgb(0xFFFDF8),
        2.2,
      );
    });
    canvas.drawRRect(
      shape.deflate(.5),
      _stroke
        ..strokeWidth = 1
        ..color = mixColor(
          _G.hairline,
          const Color.fromRGBO(47, 99, 214, .45),
          p.focus,
        ),
    );
  }

  /// Chip backgrounds behind the field, and the letters of the chip being born or broken.
  void _chips(Canvas canvas, MentionContent c, MentionPose p) {
    final doc = c.doc;
    const chipY = (_G.pillH - _G.chipH) / 2;
    for (var i = 0; i < doc.chips.length; i++) {
      final chip = doc.chips[i];
      final x = docWidth(doc.prefix(chip.start));
      final label = doc.slice(chip.start, chip.start + chip.len);
      final w = textWidth(label, semibold: true);
      if (i == c.active &&
          (c.mode == MentionChipMode.morph ||
              c.mode == MentionChipMode.selected ||
              c.mode == MentionChipMode.chip)) {
        _liveChip(canvas, x, w, c, label, c.mode == MentionChipMode.morph, p);
      } else {
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            Rect.fromLTWH(x - _G.chipPad, chipY, w + _G.chipPad * 2, _G.chipH),
            const Radius.circular(7),
          ),
          _fill..color = _G.chipBg,
        );
      }
    }
    if (c.mode == MentionChipMode.breaking) {
      final x = textWidth(c.broke.prefix);
      final w = textWidth(c.broke.label, semibold: true);
      final b = p.breakUp;
      final box = Rect.fromLTWH(
        x - _G.chipPad,
        chipY,
        w + _G.chipPad * 2,
        _G.chipH,
      );
      final boxAlpha = 1 - _M.seg(b, 0.05, 0.75);
      if (boxAlpha > .001) {
        canvas
          ..save()
          ..translate(box.center.dx, box.center.dy)
          ..scale(1 + 0.06 * b, 1 + 0.14 * b)
          ..translate(-box.center.dx, -box.center.dy)
          ..drawRSuperellipse(
            RSuperellipse.fromRectAndRadius(box, const Radius.circular(7)),
            _fill
              ..color = mixColor(
                _G.accent,
                _G.chipBg,
                _M.seg(b, 0, 0.5),
              ).withValues(alpha: boxAlpha),
          )
          ..restore();
      }
      final textAlpha = 1 - _M.seg(b, 0.1, 0.65);
      if (textAlpha > .001) {
        final ink = mixColor(rgb(0xFFFDF8), rgb(0x2452B9), _M.seg(b, 0, 0.4));
        final tp = textPainter(
          c.broke.label,
          typeStyle(16, ink, weight: FontWeight.w600),
        );
        paintGroup(
          canvas,
          Rect.fromLTWH(x - 2, 0, tp.width + 4, _G.pillH + 4),
          textAlpha,
          () => tp.paint(canvas, Offset(x, (_G.pillH - tp.height) / 2 + 2 * b)),
        );
      }
    }
  }

  void _liveChip(
    Canvas canvas,
    double x,
    double w,
    MentionContent c,
    String label,
    bool morphing,
    MentionPose p,
  ) {
    final fromW = textWidth(c.from);
    final m = morphing ? p.morph : 1.0;
    final grow = _M.easeOutBack(m);
    final pad = _G.chipPad * _M.clamp01(m * 3);
    final width = fromW + (w - fromW) * grow + pad * 2;
    final bg = mixColor(_G.chipBg, _G.accent, p.select);
    final pulse =
        1 + 0.04 * math.sin(math.pi * _M.seg(p.select, 0, 1)) * (1 - p.select);
    final boxAlpha = morphing
        ? _M.seg(m, 0, 0.25) * 0.6 + 0.4 * _M.clamp01(m * 4)
        : 1.0;
    const chipY = (_G.pillH - _G.chipH) / 2;
    final box = Rect.fromLTWH(x - pad, chipY, math.max(0, width), _G.chipH);
    paintAbout(canvas, box.center, scale: pulse, () {
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(box, const Radius.circular(7)),
        _fill..color = bg.withValues(alpha: bg.a * clamp01(boxAlpha)),
      );
    });
    if (!morphing) return;
    final clip = Rect.fromLTWH(x, chipY, math.max(0, width - pad), _G.chipH);
    paintAbout(canvas, clip.center, scale: pulse, () {
      canvas
        ..save()
        ..clipRect(clip);
      final from = textPainter(c.from, typeStyle(16, _G.ink));
      final fromA = 1 - _M.seg(m, 0.08, 0.45);
      if (fromA > .001) {
        paintGroup(
          canvas,
          clip.inflate(4),
          fromA,
          () => from.paint(
            canvas,
            Offset(x, (_G.pillH - from.height) / 2 - 2 * _M.seg(m, 0, 0.45)),
          ),
        );
      }
      final to = textPainter(
        label,
        typeStyle(16, rgb(0x2452B9), weight: FontWeight.w600),
      );
      final toA = _M.seg(m, 0.12, 0.55);
      if (toA > .001) {
        paintGroup(
          canvas,
          clip.inflate(4),
          toA,
          () => to.paint(
            canvas,
            Offset(
              x,
              (_G.pillH - to.height) / 2 + 3 * (1 - _M.seg(m, 0.12, 0.6)),
            ),
          ),
        );
      }
      canvas.restore();
    });
  }

  @override
  bool shouldRepaint(_ComposerPainter oldDelegate) => oldDelegate.g != g;
}

class _PopoverPainter extends CustomPainter {
  _PopoverPainter(this.s, this.g, Listenable repaint) : super(repaint: repaint);

  final MentionAutocompleteState s;
  final MentionGeo g;

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.shown;
    final t = s.clock;
    final p = m.pose(t);
    if (p.pop <= .001) return;
    final c = m.content(t);
    final x = MentionAutocompleteState.atX(c);
    final left = g.popLeft(x);
    final anchor = g.textLeft + x + 5 - left;
    canvas
      ..save()
      ..translate(left, g.popBottom - _M.popMaxH);
    paintPopover(
      canvas,
      p,
      c.query?.query ?? '',
      g.popW,
      anchor,
      s.widget.channel,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PopoverPainter oldDelegate) => oldDelegate.g != g;
}

/// The ghost finger: taps the composer, then Maya's row.
class _Finger extends CustomPainter {
  _Finger(this.s, this.g, Listenable repaint) : super(repaint: repaint);

  final MentionAutocompleteState s;
  final MentionGeo g;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.shown;
    final t = s.clock;
    final d = m.dot(t);
    if (d.alpha <= .001) return;
    final p = m.pose(t);
    var x = g.pillLeft + g.pillW * 0.42;
    var y = g.composerTop + _G.pillH / 2;
    if (d.target == 1) {
      final n = math.max(1.0, p.count);
      x = g.popLeft(MentionAutocompleteState.atX(m.content(t))) + g.popW * 0.4;
      y = g.popBottom - _M.popPad - (n - 1) * _M.rowH - _M.rowH / 2;
    }
    final c = Offset(x, y + (1 - d.alpha) * 8);
    paintGroup(canvas, Rect.fromCircle(center: c, radius: 40), d.alpha, () {
      paintAbout(canvas, c, scale: d.scale, () {
        canvas
          ..drawCircle(
            c + const Offset(0, 4),
            22,
            _fill
              ..color = const Color.fromRGBO(30, 26, 20, .14 * .16)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
          )
          ..drawCircle(
            c,
            22,
            _fill
              ..maskFilter = null
              ..color = const Color.fromRGBO(30, 26, 20, .16),
          )
          ..drawCircle(
            c,
            21.5,
            _stroke..color = const Color.fromRGBO(255, 255, 255, .75),
          );
      });
    });
  }

  @override
  bool shouldRepaint(_Finger oldDelegate) => oldDelegate.g != g;
}

/// The attach menu, drawn by look (a system menu in Swift).
class _MenuPainter extends CustomPainter {
  const _MenuPainter(this.items, this.rowH);

  final List<String> items;
  final double rowH;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 10)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
      )
      ..drawRRect(
        shape,
        Paint()..color = const Color.fromRGBO(250, 249, 246, .98),
      );
    final glyphs = [
      MentionGlyphs.photo,
      MentionGlyphs.doc,
      MentionGlyphs.chart,
    ];
    for (var i = 0; i < items.length; i++) {
      final top = i * rowH;
      if (i > 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, top, size.width, .5),
          Paint()..color = MentionGeo.hairline,
        );
      }
      final label = textPainter(items[i], typeStyle(17, MentionGeo.ink));
      label.paint(canvas, Offset(16, top + (rowH - label.height) / 2));
      MentionGlyphs.stroke(
        canvas,
        glyphs[i],
        Offset(size.width - 26, top + rowH / 2),
        MentionGeo.ink,
        1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_MenuPainter oldDelegate) => false;
}

// MARK: header and thread

class _Header extends StatelessWidget {
  const _Header({required this.g, required this.channel});

  final MentionGeo g;
  final String channel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(top: g.top),
      decoration: const BoxDecoration(
        color: Color(0xFFFBFAF7),
        border: Border(
          bottom: BorderSide(color: MentionGeo.hairline, width: .5),
        ),
      ),
      child: SizedBox(
        height: MentionGeo.headerH,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: g.margin + 2),
          child: Row(
            children: [
              Semantics(
                label: 'Back',
                child: const CustomPaint(
                  size: Size(12, 22),
                  painter: _Chevron(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel,
                      style: typeStyle(
                        17,
                        MentionGeo.ink,
                        weight: FontWeight.w600,
                        kerning: -.3,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '14 members · 5 online',
                      style: typeStyle(12.5, MentionGeo.muted),
                    ),
                  ],
                ),
              ),
              const ExcludeSemantics(
                child: CustomPaint(size: Size(80, 30), painter: _Stack()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chevron extends CustomPainter {
  const _Chevron();

  @override
  void paint(Canvas canvas, Size size) => MentionGlyphs.stroke(
    canvas,
    MentionGlyphs.chevronLeft,
    Offset(size.width / 2, size.height / 2),
    MentionGeo.ink,
    2,
  );

  @override
  bool shouldRepaint(_Chevron oldDelegate) => false;
}

/// Three overlapping avatars on the bar's colour.
class _Stack extends CustomPainter {
  const _Stack();

  @override
  void paint(Canvas canvas, Size size) {
    const people = [2, 0, 1];
    // 30 pt each (26 + a 2 pt ring), overlapping by 9: the first one on top.
    for (var i = people.length - 1; i >= 0; i--) {
      final x = size.width - 30 - (people.length - 1 - i) * 21.0;
      canvas.drawCircle(
        Offset(x + 15, 15),
        15,
        Paint()..color = MentionGeo.bar,
      );
      paintAvatar(canvas, MentionData.people[people[i]], Offset(x + 2, 2), 26);
    }
  }

  @override
  bool shouldRepaint(_Stack oldDelegate) => false;
}

class _ThreadColumn extends StatelessWidget {
  const _ThreadColumn({
    required this.messages,
    required this.width,
    required this.onSize,
  });

  final List<MentionMessage> messages;
  final double width;
  final ValueChanged<double> onSize;

  @override
  Widget build(BuildContext context) {
    final hairline = Container(height: .5, color: MentionGeo.hairline);
    return _Measured(
      onSize: onSize,
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(child: hairline),
                    const SizedBox(width: 10),
                    Text(
                      'Today',
                      style: typeStyle(
                        12,
                        MentionGeo.muted,
                        weight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: hairline),
                  ],
                ),
              ),
              for (final m in messages) ...[
                const SizedBox(height: 16),
                _MessageRow(message: m),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({required this.message});

  final MentionMessage message;

  @override
  Widget build(BuildContext context) {
    final a = message.author;
    final body = typeStyle(16, rgb(0x34312C), lineHeight: 21, kerning: -.15);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CustomPaint(size: const Size(36, 36), painter: _Avatar(a, 36)),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    a.id == 'you' ? 'You' : a.fullName,
                    style: typeStyle(
                      15,
                      MentionGeo.ink,
                      weight: FontWeight.w600,
                      kerning: -.2,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    message.time,
                    style: typeStyle(12, MentionGeo.muted, tabular: true),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  style: body,
                  children: [
                    for (final r in message.doc.runs)
                      if (r.chip < 0)
                        TextSpan(text: r.text)
                      else
                        TextSpan(
                          text: r.text,
                          style: body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: rgb(0x2452B9),
                            backgroundColor: MentionGeo.chipBg,
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Avatar extends CustomPainter {
  const _Avatar(this.person, this.size);

  final MentionPerson person;
  final double size;

  @override
  void paint(Canvas canvas, Size box) => paintAvatar(
    canvas,
    person,
    Offset.zero,
    size,
    online: person.online,
    ring: MentionGeo.page,
  );

  @override
  bool shouldRepaint(_Avatar oldDelegate) => oldDelegate.person != person;
}

/// Reports its child's laid-out height after each layout that changed it.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({required this.onSize, super.child});

  final ValueChanged<double> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured renderObject) =>
      renderObject.onSize = onSize;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onSize);

  ValueChanged<double> onSize;
  double _last = -1;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h != _last) {
      _last = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onSize(h));
    }
  }
}
