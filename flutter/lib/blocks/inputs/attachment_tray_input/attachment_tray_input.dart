import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = AttachmentTrayInputMotion;

/// A prompt composer with a tray of attachments. Files drop into a strip that grows out of the top
/// of the text area, each one pushing the earlier chips along; holding a chip drops a preview card
/// out of it, and a chip's cross shrinks it away, the tray folding shut after the last one. The
/// text field is real; autoplay attaches, previews and removes files without touching it, and
/// starts again 3 s after the last touch while the field is empty and unfocused.
class AttachmentTrayInput extends StatefulWidget {
  const AttachmentTrayInput({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'Add instructions from attached images...',
    this.files = AttachmentTrayInputFile.defaults,
    this.modelLabel = 'Nova 2.0',
    this.summaryLabel = 'Summary by AI',
    this.onSend,
  });

  /// Attaches three files, previews the newest and removes them again in a 10 s loop.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [AttachmentTrayInputMotion.loop]).
  final double? previewTime;
  final String placeholder;

  /// What the attach button adds, one per tap, in this order. Autoplay adds the first three.
  final List<AttachmentTrayInputFile> files;
  final String modelLabel;
  final String summaryLabel;

  /// Called with the trimmed text and the attached files, newest first.
  final void Function(String, List<AttachmentTrayInputFile>)? onSend;

  @override
  State<AttachmentTrayInput> createState() => AttachmentTrayInputState();
}

enum _Target { none, attach, tool, model, send, cross, chip, tray }

class AttachmentTrayInputState extends State<AttachmentTrayInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final text = TextEditingController();
  final focus = FocusNode();
  late TrayModel live = _fresh();
  TrayModel? _preview;
  double _previewAt = -1;

  double? _resumeAt, _restartAt;
  _Target _target = _Target.none;
  int _targetIndex = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  double _scrollFrom = 0, _holdFrom = 0;
  bool _scrolling = false, _holdPending = false;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The model drawn and the moment it is drawn at.
  TrayModel get model => _preview ?? live;
  double get at => _preview != null ? _previewAt : now;

  static double measureName(String name) => textPainter(name, _chipName).width;

  TrayModel _fresh() =>
      TrayModel(widget.files, measureName, reduced: reducedMotion);

  bool get canSend => text.text.trim().isNotEmpty || live.trayOpen;

  @override
  void initState() {
    super.initState();
    text.addListener(_textChanged);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _syncPreview();
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != live.reduced) {
      live = TrayModel(widget.files, measureName, reduced: reduced);
      _preview = null;
    }
    // Configured before the clock reads `moving` (EngineClock wakes in didChangeDependencies).
    if (widget.autoPlay && !reduced && widget.previewTime == null) {
      if (!live.playing && _resumeAt == null && _restartAt == null) {
        live.startLoop(now);
      }
    }
    super.didChangeDependencies();
    _syncPreview();
  }

  @override
  void didUpdateWidget(AttachmentTrayInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPreview();
    if (!_auto && live.playing) live.stopScript(now);
    wake();
  }

  void _syncPreview() {
    final t = widget.previewTime;
    if (t == null) {
      _preview = null;
      _repaint.value++;
      return;
    }
    final time = t % _M.loop;
    if (_preview == null || _previewAt != time) {
      final m = TrayModel(widget.files, measureName, reduced: reducedMotion);
      if (widget.autoPlay && !reducedMotion) {
        m
          ..startLoop(0)
          ..run(time, () => m.trayOpen)
          ..prune(time);
      }
      _preview = m;
      _previewAt = time;
    }
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    text.dispose();
    focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (live.playing ||
          !live.settled(now) ||
          _resumeAt != null ||
          _restartAt != null ||
          _holdPending);

  @override
  void onTick(double now, double dt) {
    live.run(now, () => canSend);
    live.prune(now);
    if (_holdPending && now - _holdFrom >= _M.hold) {
      _holdPending = false;
      live.holding = _targetIndex;
      _interrupt();
      live
        ..openPreview(_targetIndex, now)
        ..chipsChanged(now);
      HapticFeedback.mediumImpact();
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (_auto && !live.playing && !focus.hasFocus && text.text.isEmpty) {
        live.closePreview(now);
        for (final e in live.attached.toList()) {
          live.leave(e.id, now);
        }
        _restartAt = now + .9;
      }
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      if (_auto && !live.playing && !focus.hasFocus && text.text.isEmpty) {
        live.startLoop(restart);
        live.run(now, () => canSend);
      }
    }
    live.canSendChanged(canSend, now);
    _repaint.value++;
  }

  /// Any touch takes the composer away from the script; it starts over 3 s after the last one.
  void _interrupt() {
    if (_auto) _resumeAt = now + _M.resume;
    _restartAt = null;
    live.stopScript(now);
    wake();
  }

  void _textChanged() {
    live.canSendChanged(canSend, now);
    _repaint.value++;
    wake();
  }

  void _focusChanged() {
    if (focus.hasFocus) {
      _interrupt();
    } else if (_auto) {
      _resumeAt = now + _M.resume;
      wake();
    }
  }

  // MARK: actions

  void attachFile() {
    _interrupt();
    if (live.attach(now) != null) HapticFeedback.lightImpact();
    _changed();
  }

  void pickTool(int slot) {
    live.setTool(slot, now);
    HapticFeedback.lightImpact();
    _changed();
  }

  void removeChip(int id) {
    _interrupt();
    HapticFeedback.lightImpact();
    live.leave(id, now);
    _changed();
  }

  void send() {
    _interrupt();
    if (!canSend) return;
    HapticFeedback.lightImpact();
    widget.onSend?.call(text.text.trim(), [
      for (final e in live.attached) e.file,
    ]);
    text.clear();
    for (final e in live.attached.toList()) {
      live.leave(e.id, now);
    }
    _changed();
  }

  void _changed() {
    live.canSendChanged(canSend, now);
    _repaint.value++;
    if (mounted) setState(() {});
    wake();
  }

  // MARK: pointers (composer space)

  static const attachRect = Rect.fromLTWH(16, 122, 36, 36);
  static const toolsRect = Rect.fromLTWH(60, 122, 96, 36);
  static const sendRect = Rect.fromLTWH(298, 122, 36, 36);
  static Rect toolRect(int i) => Rect.fromLTWH(63 + 30.0 * i, 125, 30, 30);
  Rect get modelRect => Rect.fromLTWH(164, 122, modelWidth, 36);
  double get modelWidth =>
      8 + 20 + 6 + textPainter(widget.modelLabel, _modelStyle).width + 11;
  Rect chipRect(TrayEntry e) =>
      Rect.fromLTWH(live.chipX(e, now), 12, e.natural, _M.chipHeight);
  Rect crossRect(TrayEntry e) {
    final c = chipRect(e);
    return Rect.fromLTWH(c.right - 29, 15, 26, 26);
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = event.localPosition;
    _pointer = event.pointer;
    _down = p;
    _scrolling = false;
    _target = _Target.none;
    if (attachRect.contains(p)) {
      _target = _Target.attach;
      TrayModel.press(live.addPress, true, now);
    } else if (toolsRect.contains(p)) {
      _target = _Target.tool;
      _targetIndex = ((p.dx - 63) / 30).floor().clamp(0, 2);
    } else if (modelRect.contains(p)) {
      _target = _Target.model;
      TrayModel.press(live.modelPress, true, now);
    } else if (sendRect.contains(p)) {
      _target = _Target.send;
      if (canSend) TrayModel.press(live.sendPress, true, now);
    } else if (live.tray.at(now) > .5 &&
        p.dy >= 8 &&
        p.dy <= 48 &&
        p.dx >= 4 &&
        p.dx <= 346) {
      _target = _Target.tray;
      _scrollFrom = live.scroll.at(now);
      for (final e in live.entries) {
        if (e.leaving) continue;
        if (crossRect(e).contains(p)) {
          _target = _Target.cross;
          _targetIndex = e.id;
          live.chipsChanged(now, pressedCross: e.id);
          break;
        }
        if (chipRect(e).contains(p)) {
          _target = _Target.chip;
          _targetIndex = e.id;
          _holdPending = true;
          _holdFrom = now;
          break;
        }
      }
    }
    _repaint.value++;
    wake();
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final d = event.localPosition - _down;
    switch (_target) {
      case _Target.chip || _Target.tray || _Target.cross:
        if (live.holding != null) return;
        if (!_scrolling && d.dx.abs() > 10) {
          _scrolling = true;
          _holdPending = false;
          live.chipsChanged(now);
        }
        if (_scrolling) {
          final max = math.max(
            0.0,
            live.contentWidth(now) - (_M.width - 2 * _M.pad),
          );
          live.scroll.set((_scrollFrom - d.dx).clamp(0.0, max));
        } else if (_target == _Target.chip && d.distance > 24) {
          _holdPending = false;
        }
      case _Target.none:
        return;
      default:
        if (d.distance > 30) _release(cancelled: true);
    }
    _repaint.value++;
  }

  void _pointerUp(PointerEvent event, {bool cancelled = false}) {
    if (event.pointer != _pointer) return;
    _release(cancelled: cancelled || _scrolling);
    _pointer = null;
  }

  void _release({required bool cancelled}) {
    final target = _target;
    _target = _Target.none;
    _holdPending = false;
    TrayModel.press(live.addPress, live.heldAdd, now);
    TrayModel.press(live.modelPress, false, now);
    TrayModel.press(live.sendPress, false, now);
    if (live.holding != null) {
      live.holding = null;
      _interrupt();
      live
        ..closePreview(now)
        ..chipsChanged(now);
      _changed();
      return;
    }
    live.chipsChanged(now);
    if (!cancelled) {
      switch (target) {
        case _Target.attach:
          attachFile();
        case _Target.tool:
          pickTool(_targetIndex);
        case _Target.send:
          send();
        case _Target.cross:
          removeChip(_targetIndex);
        default:
          break;
      }
    }
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final attached = live.attached.toList();
    return SizedBox(
      width: _M.width,
      height: _M.height,
      child: Semantics(
        label: 'Prompt composer with attachments',
        hint: 'Attach files, hold a chip to preview it',
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerUp,
                onPointerCancel: (e) => _pointerUp(e, cancelled: true),
                child: CustomPaint(painter: _ComposerPainter(this, _repaint)),
              ),
            ),
            Positioned(
              left: 20,
              top: _M.cardTop + 14,
              width: 310,
              height: _M.textHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: focus.requestFocus,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Semantics(
                    label: widget.placeholder,
                    textField: true,
                    child: EditableText(
                      controller: text,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 2,
                      style: _fieldStyle,
                      cursorColor: rgb(0x111111),
                      backgroundCursorColor: rgb(0xB5B5B5),
                      keyboardType: TextInputType.multiline,
                    ),
                  ),
                ),
              ),
            ),
            _button(attachRect, 'Attach a file', attachFile),
            for (var i = 0; i < 3; i++)
              _button(
                toolRect(i),
                TrayGlyphs.tools[i].$3,
                () => pickTool(i),
                selected: live.tool == i,
              ),
            _button(modelRect, widget.modelLabel, () {}),
            _button(sendRect, 'Send', send, enabled: canSend),
            for (final e in attached)
              _button(
                crossRect(e),
                'Remove ${e.file.name}',
                () => removeChip(e.id),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _PreviewPainter(this, _repaint)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    Rect rect,
    String label,
    VoidCallback onTap, {
    bool selected = false,
    bool enabled = true,
  }) => Positioned.fromRect(
    rect: rect,
    child: Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: selected,
      label: label,
      onTap: enabled ? onTap : null,
    ),
  );
}

final _fieldStyle = typeStyle(
  17,
  rgb(0x111111),
  lineHeight: 20.3,
  kerning: -.43,
);
final _placeholderStyle = typeStyle(
  17,
  rgb(0xB5B5B5),
  lineHeight: 20.3,
  kerning: -.43,
);
final _chipName = typeStyle(
  14,
  rgb(0x111111),
  weight: FontWeight.w500,
  kerning: -.15,
);
final _modelStyle = typeStyle(
  15,
  rgb(0x111111),
  weight: FontWeight.w500,
  kerning: -.23,
);
final _nameStyle = typeStyle(
  16,
  rgb(0x111111),
  weight: FontWeight.w500,
  kerning: -.31,
);
final _metaStyle = TextStyle(
  fontFamily: '.AppleSystemUIFontMonospaced',
  fontFamilyFallback: const ['SF Mono', 'Menlo', 'Courier', 'monospace'],
  fontSize: 12,
  letterSpacing: .4,
  color: rgb(0x8A8A8A),
);
final _titleStyle = typeStyle(
  15,
  rgb(0x2A2A2E),
  weight: FontWeight.w600,
  kerning: -.23,
);
final _summaryStyle = typeStyle(12.5, rgb(0x6F6F73), lineHeight: 16.9);

final _fill = Paint();
final _border = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1;
final _shadow = Paint();

/// A `.shadow(color: .black.opacity(a), radius: r, y: dy)` under [shape].
void _shadowOf(
  Canvas canvas,
  RRect shape,
  double alpha,
  double radius,
  double dy,
) {
  canvas.drawRRect(
    shape.shift(Offset(0, dy)),
    _shadow
      ..color = rgb(0x000000, alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2),
  );
}

/// `strokeBorder(color, lineWidth: 1)` on [shape].
void _strokeBorder(Canvas canvas, RRect shape, int hex) =>
    canvas.drawRRect(shape.deflate(.5), _border..color = rgb(hex));

/// A white bezel (attach button, model label).
void _bezel(Canvas canvas, Rect r) {
  final shape = RRect.fromRectAndRadius(r, const Radius.circular(10));
  _shadowOf(canvas, shape, .05, 1.5, 1);
  canvas.drawRRect(shape, _fill..color = rgb(0xFFFFFF));
  _strokeBorder(canvas, shape, 0xE8E8E8);
}

class _ComposerPainter extends CustomPainter {
  _ComposerPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final AttachmentTrayInputState s;

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.model;
    final now = s.at;
    final open = m.tray.at(now);

    // The outer tray-coloured container grows upwards with the strip.
    final outer = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        0,
        _M.cardTop - _M.pad - _M.trayHeight * open,
        _M.width,
        _M.height,
      ),
      const Radius.circular(_M.radius),
    );
    _shadowOf(canvas, outer, .05, 12, 6);
    canvas.drawRRect(outer, _fill..color = rgb(0xF5F5F5));
    _strokeBorder(canvas, outer, 0xE8E8E8);

    // The strip, clipped to what has grown out of the card.
    if (open > .001 && m.entries.isNotEmpty) {
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(
            _M.pad,
            _M.cardTop - _M.trayHeight * open.clamp(0.0, 1.0),
            _M.width - _M.pad,
            _M.cardTop,
          ),
        );
      for (final e in m.entries) {
        _chip(canvas, m, e, now);
      }
      canvas.restore();
    }

    // The white text card.
    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(
        _M.pad,
        _M.cardTop,
        _M.width - 2 * _M.pad,
        _M.cardHeight,
      ),
      const Radius.circular(_M.cardRadius),
    );
    _shadowOf(canvas, card, .04, 3, 1);
    canvas.drawRRect(card, _fill..color = rgb(0xFFFFFF));
    _strokeBorder(canvas, card, 0xE6E6E6);
    if (s.text.text.isEmpty) {
      textPainter(
        s.widget.placeholder,
        _placeholderStyle,
        width: 310,
        maxLines: 1,
      ).paint(canvas, const Offset(20, _M.cardTop + 14));
    }
    _toolbar(canvas, m, now);
  }

  void _chip(Canvas canvas, TrayModel m, TrayEntry e, double now) {
    final drop = e.drop.at(now), gone = e.gone.at(now);
    final opacity = clamp01(drop * (1 - gone));
    if (opacity <= .001) return;
    final x = m.chipX(e, now);
    final rect = Rect.fromLTWH(x, 12, e.natural, _M.chipHeight);
    final scale = m.reduced ? 1.0 : (.8 + .2 * drop) * (1 - .4 * gone);
    final dy = m.reduced ? 0.0 : -_M.dropHeight * (1 - drop);
    paintGroup(canvas, rect.shift(Offset(0, dy)).inflate(6), opacity, () {
      canvas
        ..save()
        ..translate(0, dy);
      paintAbout(canvas, rect.center, scale: scale, () {
        final shape = RRect.fromRectAndRadius(rect, const Radius.circular(16));
        _shadowOf(canvas, shape, .06, 1.5, 1);
        canvas.drawRRect(
          shape,
          _fill
            ..color = Color.lerp(
              rgb(0xFFFFFF),
              rgb(0xF0F0F0),
              clamp01(e.fill.at(now)),
            )!,
        );
        _strokeBorder(canvas, shape, 0xEBEBEB);
        paintFileIcon(canvas, e.file.kind, Offset(x + 8, rect.center.dy - 9));
        final nameWidth = math.min(
          textPainter(e.file.name, _chipName).width,
          _M.nameMax,
        );
        final name = textPainter(
          e.file.name,
          _chipName,
          width: nameWidth,
          maxLines: 1,
        );
        name.paint(canvas, Offset(x + 32, rect.center.dy - name.height / 2));
        final cross = Offset(rect.right - 16, rect.center.dy);
        paintAbout(canvas, cross, scale: e.cross.at(now), () {
          strokeGlyph(
            canvas,
            TrayGlyphs.cross,
            cross - const Offset(6, 6),
            rgb(0x111111),
          );
        });
      });
      canvas.restore();
    });
  }

  void _toolbar(Canvas canvas, TrayModel m, double now) {
    const attach = AttachmentTrayInputState.attachRect;
    paintAbout(canvas, attach.center, scale: m.addPress.at(now), () {
      _bezel(canvas, attach);
      strokeGlyph(
        canvas,
        TrayGlyphs.note,
        attach.center - const Offset(10, 10),
        rgb(0x111111),
      );
    });

    const tools = AttachmentTrayInputState.toolsRect;
    canvas.drawRRect(
      RRect.fromRectAndRadius(tools, const Radius.circular(10)),
      _fill..color = rgb(0xF3F3F3),
    );
    final tile = RRect.fromRectAndRadius(
      Rect.fromLTWH(63 + m.toolX.at(now), 125, 30, 30),
      const Radius.circular(8),
    );
    _shadowOf(canvas, tile, .1, 1.5, 1);
    canvas.drawRRect(tile, _fill..color = rgb(0xFFFFFF));
    for (var i = 0; i < 3; i++) {
      final ink = Color.lerp(
        rgb(0x8D8D8D),
        rgb(0x111111),
        clamp01(m.toolInk[i].at(now)),
      )!;
      final origin = Offset(68 + 30.0 * i, 130);
      final (dashed, solid, _) = TrayGlyphs.tools[i];
      if (dashed != null) strokeGlyph(canvas, dashed, origin, ink);
      if (solid != null) strokeGlyph(canvas, solid, origin, ink);
    }

    final model = s.modelRect;
    paintAbout(canvas, model.center, scale: m.modelPress.at(now), () {
      _bezel(canvas, model);
      strokeGlyph(
        canvas,
        TrayGlyphs.mark,
        Offset(model.left + 8, model.top + 8),
        rgb(0x111111),
      );
      final label = textPainter(s.widget.modelLabel, _modelStyle);
      label.paint(
        canvas,
        Offset(model.left + 34, model.center.dy - label.height / 2),
      );
    });

    const send = AttachmentTrayInputState.sendRect;
    paintAbout(canvas, send.center, scale: m.sendPress.at(now), () {
      canvas.drawCircle(
        send.center,
        18,
        _fill
          ..color = Color.lerp(
            rgb(0xD6D6D6),
            rgb(0x111111),
            clamp01(m.sendInk.at(now)),
          )!,
      );
      strokeGlyph(
        canvas,
        TrayGlyphs.arrow,
        send.center - const Offset(10, 10),
        rgb(0xFFFFFF),
        width: 1.9,
      );
    });
  }

  @override
  bool shouldRepaint(_ComposerPainter oldDelegate) => false;
}

/// The preview card that drops out of a held chip, over the text area and past the composer.
class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final AttachmentTrayInputState s;
  Shader? _labelShader;
  double _labelWidth = -1;
  TextStyle? _labelStyle;
  final _fade = Paint();
  Shader? _fadeShader;

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.model;
    final now = s.at;
    final file = m.previewed;
    final p = m.card.at(now);
    if (file == null || p <= .001) return;
    final scale = m.reduced ? 1.0 : .6 + .4 * p;
    final dy = m.reduced ? 0.0 : -10 * (1 - p);
    final o = Offset(m.previewLeft, _M.previewTop + dy);
    final bounds = (o & const Size(_M.previewWidth, _M.previewHeight)).inflate(
      40,
    );
    paintGroup(canvas, bounds, clamp01(p), () {
      canvas
        ..save()
        ..translate(o.dx + m.previewOrigin, o.dy)
        ..scale(scale)
        ..translate(-m.previewOrigin, 0);
      _card(canvas, m, file, now);
      canvas.restore();
    });
  }

  void _card(
    Canvas canvas,
    TrayModel m,
    AttachmentTrayInputFile file,
    double now,
  ) {
    final shape = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, _M.previewWidth, _M.previewHeight),
      const Radius.circular(20),
    );
    _shadowOf(canvas, shape, .12, 20, 12);
    canvas.drawRRect(shape, _fill..color = rgb(0xFFFFFF));
    _strokeBorder(canvas, shape, 0xEDEDED);

    for (var i = 0; i < 3; i++) {
      final r = clamp01(m.rows[i].at(now));
      if (r <= .001) continue;
      final rise = m.reduced ? 0.0 : 8 * (1 - r);
      final top = const [12.0, 38.0, 64.0][i] + rise;
      final height = const [22.0, 16.0, _M.summaryHeight][i];
      paintGroup(
        canvas,
        Rect.fromLTWH(0, top, _M.previewWidth, height).inflate(4),
        r,
        () {
          switch (i) {
            case 0:
              final name = textPainter(
                file.name,
                _nameStyle,
                width: 272,
                maxLines: 1,
              );
              name.paint(canvas, Offset(16, top + (22 - name.height) / 2));
            case 1:
              paintAbout(canvas, Offset(23, top + 8), scale: .78, () {
                paintFileIcon(canvas, file.kind, Offset(14, top - 1));
              });
              final meta = textPainter(
                file.meta,
                _metaStyle,
                width: 244,
                maxLines: 1,
              );
              meta.paint(canvas, Offset(36, top + (16 - meta.height) / 2));
            default:
              _summary(canvas, Rect.fromLTWH(12, top, 276, _M.summaryHeight));
          }
        },
      );
    }
  }

  void _summary(Canvas canvas, Rect box) {
    final m = s.model;
    final file = m.previewed!;
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(14));
    canvas
      ..save()
      ..clipRRect(shape);
    canvas
      ..save()
      ..translate(box.left + 14, box.top + 14);
    final spark = TrayGlyphs.spark;
    canvas.drawPath(spark, _fill..color = rgb(0x8B5CF6));
    canvas.restore();

    final plain = typeStyle(
      11,
      rgb(0x8B5CF6),
      weight: FontWeight.w500,
      kerning: .06,
    );
    final width = textPainter(s.widget.summaryLabel, plain).width;
    if (width != _labelWidth) {
      _labelWidth = width;
      _labelShader = ui.Gradient.linear(Offset.zero, Offset(width, 0), [
        rgb(0x8B5CF6),
        rgb(0xF59E0B),
      ]);
      _labelStyle = plain.copyWith(
        color: null,
        foreground: Paint()..shader = _labelShader,
      );
    }
    final label = textPainter(s.widget.summaryLabel, _labelStyle!);
    canvas
      ..save()
      ..translate(box.left + 30, box.top + 14 + (14 - label.height) / 2);
    label.paint(canvas, Offset.zero);
    canvas.restore();

    final title = textPainter(file.title, _titleStyle, width: 248, maxLines: 1);
    title.paint(
      canvas,
      Offset(box.left + 14, box.top + 36 + (20 - title.height) / 2),
    );
    textPainter(
      file.summary,
      _summaryStyle,
      width: 248,
    ).paint(canvas, Offset(box.left + 14, box.top + 62));

    // The text runs out of the box and fades before its edge.
    _fadeShader ??= ui.Gradient.linear(
      const Offset(0, _M.summaryHeight - 44),
      const Offset(0, _M.summaryHeight),
      [rgb(0xFFFFFF, 0), rgb(0xFFFFFF)],
    );
    canvas
      ..save()
      ..translate(box.left, box.top)
      ..drawRect(
        Rect.fromLTWH(0, _M.summaryHeight - 44, box.width, 44),
        _fade
          ..color = rgb(0xFFFFFF)
          ..shader = _fadeShader,
      )
      ..restore()
      ..restore();
    _strokeBorder(canvas, shape, 0xECECEC);
  }

  @override
  bool shouldRepaint(_PreviewPainter oldDelegate) => false;
}
