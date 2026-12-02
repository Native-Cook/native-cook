import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'layout.dart';
import 'motion.dart';
import 'scene.dart';
import 'theme.dart';

/// A closed-form tween on the block's clock (SwiftUI `withAnimation(.timingCurve)`), retargeted from
/// its current value.
class _Slot {
  double _from = 0, _to = 0, _start = 0, _duration = 0;
  Curve _curve = const Cubic(.23, 1, .32, 1);

  double value(double now) {
    if (_duration <= 0) return _to;
    final p = ((now - _start) / _duration).clamp(0.0, 1.0);
    return _from + (_to - _from) * _curve.transform(p);
  }

  bool moving(double now) => _duration > 0 && now - _start < _duration;

  void animate(double to, double now, double duration, Curve curve) {
    _from = value(now);
    _to = to;
    _start = now;
    _duration = duration;
    _curve = curve;
  }

  void jump(double to) {
    _from = _to = to;
    _duration = 0;
  }
}

/// Paste Places Import: an import screen for places kept in notes or messages. A text area with a
/// paste button, a character counter and a start import button; pasting the sample note fills it,
/// importing picks out the city and the places, the text area folds into a paper map with a pin per
/// place and a route through them. Port of `PastePlacesImport.swift`.
///
/// The text area is a real field: typing or pasting from the clipboard goes into it (the scripted
/// note is painted, never typed into the field). Start import on the user's own text clears it and
/// imports the sample note, as Swift does.
class PastePlacesImport extends StatefulWidget {
  const PastePlacesImport({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken `% loop`), with the scripted presses.
  final double? previewTime;

  static const loop = PpiMotion.loop;

  @override
  State<PastePlacesImport> createState() => PastePlacesImportState();
}

class PastePlacesImportState extends State<PastePlacesImport>
    with SingleTickerProviderStateMixin, EngineClock {
  final playback = PpiPlayback();
  final frame = PpiFrame();
  final field = TextEditingController();
  final focus = FocusNode();
  final _paste = _Slot(), _start = _Slot(), _close = _Slot(), _fill = _Slot();
  final _opacity = ValueNotifier<double>(1);

  bool _started = false;
  bool _voiceOver = false;
  bool _loops = false;
  bool _live = true;
  bool _draftEmpty = true;
  int? _lastSuccess;

  // Reduce Motion: a 0.1 s fade out, a jump, a fade in.
  double reducedPhase = 0;
  double _fadeAt = -1;
  double? _fadeTo;

  PpiLayout? _layout;
  PpiFaces? _faces;
  double _dpr = 1;

  double get phase {
    final preview = widget.previewTime;
    if (preview != null) return PpiMotion.normalized(preview);
    return reducedMotion ? reducedPhase : playback.phase(now);
  }

  bool get _computeLoops =>
      widget.autoPlay &&
      widget.previewTime == null &&
      !reducedMotion &&
      !_voiceOver &&
      field.text.isEmpty &&
      !focus.hasFocus;

  @override
  void initState() {
    super.initState();
    if (!PpiResources.ready) {
      PpiResources.load().then((_) {
        if (mounted) _render(force: true);
      });
    }
    field.addListener(_onDraft);
    focus.addListener(_onFocus);
    PaintingBinding.instance.systemFonts.addListener(_onFonts);
  }

  @override
  void didChangeDependencies() {
    _voiceOver = MediaQuery.accessibleNavigationOf(context);
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _loops = _computeLoops;
      playback.start(autoPlay: _loops, now: now);
      _render();
      wake();
    } else {
      _syncLoops();
    }
  }

  @override
  void didUpdateWidget(PastePlacesImport old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      _syncLoops();
      _render();
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    if (!_started) return;
    _fadeAt = -1;
    _fadeTo = null;
    _opacity.value = 1;
    reducedPhase = 0;
    _lastSuccess = null;
    for (final s in [_paste, _start, _close]) {
      s.jump(0);
    }
    _loops = _computeLoops;
    playback.start(autoPlay: _loops, now: now);
    _render();
  }

  void _onFonts() {
    _layout = null;
    _faces?.dispose();
    _faces = null;
    if (mounted) setState(() {});
  }

  void _onDraft() {
    final empty = field.text.isEmpty;
    if (empty != _draftEmpty) {
      _draftEmpty = empty;
      if (reducedMotion) {
        _fill.jump(empty ? 0 : 1);
      } else {
        _fill.animate(
          empty ? 0 : 1,
          now,
          PpiMotion.fillIn.$2 - PpiMotion.fillIn.$1,
          const Cubic(.77, 0, .175, 1),
        );
      }
    }
    _syncLoops();
    _render();
    wake();
  }

  void _onFocus() {
    _syncLoops();
    wake();
  }

  void _syncLoops() {
    final loops = _computeLoops;
    if (loops == _loops) return;
    _loops = loops;
    playback.setAutoPlay(loops, now);
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_paste.moving(now) ||
          _start.moving(now) ||
          _close.moving(now) ||
          _fill.moving(now) ||
          _fadeAt >= 0 ||
          (!reducedMotion && playback.shouldTick(now)));

  @override
  void onTick(double now, double dt) {
    if (_fadeAt >= 0) {
      final e = now - _fadeAt;
      const d = PpiMotion.reducedFade;
      if (e < d) {
        _opacity.value = 1 - e / d;
      } else {
        final to = _fadeTo;
        if (to != null) {
          reducedPhase = to;
          _fadeTo = null;
        }
        _opacity.value = math.min(1, (e - d) / d);
        if (e >= 2 * d) _fadeAt = -1;
      }
    }
    if (!reducedMotion) {
      final token = playback.successToken(now);
      if (token != null && token != _lastSuccess) {
        _lastSuccess = token;
        HapticFeedback.mediumImpact();
      }
    }
    _render();
  }

  /// Writes the frame; flips the text field's live state when the screen comes to rest or leaves it.
  void _render({bool force = false}) {
    final t = phase;
    final automatic = widget.previewTime != null;
    double scripted(PpiControl c) => reducedMotion
        ? 0
        : automatic
        ? PpiPlayback.scriptedPressAt(c, t)
        : playback.scriptedPress(c, now);
    final changed = frame.set(
      time: t,
      paste: math.max(_paste.value(now), scripted(PpiControl.paste)),
      start: math.max(_start.value(now), scripted(PpiControl.start)),
      close: math.max(_close.value(now), scripted(PpiControl.close)),
      draftCount: field.text.runes.length,
      draftFill: _fill.value(now),
    );
    if (force && !changed) frame.revision.value++;
    final live = PpiPlayback.atRest(t);
    if (live != _live) {
      _live = live;
      if (!live && focus.hasFocus) focus.unfocus();
      if (mounted) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
    }
  }

  // MARK: touches

  bool _inTextArea(Offset p, PpiLayout l) {
    const card = PpiTheme.card;
    final x = p.dx / l.unit, y = (p.dy - l.deltaY) / l.unit;
    final inCard =
        x >= card.x &&
        x <= card.x + card.width &&
        y >= card.y &&
        y <= card.y + card.height;
    final onPaste = x >= 470 && x <= 740 && y >= 1960 && y <= 2100;
    return (inCard && y <= PpiTheme.inputBottom + 30) || onPaste;
  }

  void _pointerDown(PointerDownEvent e, PpiLayout l) {
    if (widget.previewTime != null || playback.isHeld) return;
    if (focus.hasFocus && !_inTextArea(e.localPosition, l)) focus.unfocus();
    if (reducedMotion) return;
    playback.beginTouch(now);
    _render();
    wake();
  }

  void _pointerUp() {
    if (!playback.isHeld) return;
    playback.endTouchWithoutAction(now);
    _resetPresses();
    _render();
    wake();
  }

  void _resetPresses() {
    for (final s in [_paste, _start, _close]) {
      s.animate(0, now, PpiMotion.pressOut, const Cubic(.23, 1, .32, 1));
    }
  }

  _Slot _slot(PpiControl c) => switch (c) {
    PpiControl.paste => _paste,
    PpiControl.start => _start,
    PpiControl.close => _close,
  };

  void _pressChanged(PpiControl control, bool pressed) {
    if (widget.previewTime != null || reducedMotion) return;
    if (pressed) playback.beginTouch(now);
    final enabled = playback.isEnabled(
      control,
      phase,
      hasDraft: field.text.isNotEmpty,
    );
    _slot(control).animate(
      pressed && enabled ? 1 : 0,
      now,
      pressed ? PpiMotion.pressIn : PpiMotion.pressOut,
      const Cubic(.23, 1, .32, 1),
    );
    if (!pressed && playback.isHeld) playback.endTouchWithoutAction(now);
    _render();
    wake();
  }

  /// The clipboard's text, if it holds any.
  Future<String?> _clipboardText() async {
    try {
      // Checked without a paste prompt first, as Swift does.
      if (!await Clipboard.hasStrings()) return null;
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text;
      if (text == null || text.trim().isEmpty) return null;
      return text;
    } catch (_) {
      return null;
    }
  }

  void _appendDraft(String text) {
    final next = field.text + text;
    final runes = next.runes.toList();
    field.text = runes.length > PpiTheme.inputMax
        ? String.fromCharCodes(runes.take(PpiTheme.inputMax))
        : next;
  }

  Future<void> activateControl(PpiControl control) async {
    if (widget.previewTime != null) return;
    final hasDraft = field.text.isNotEmpty;
    if (reducedMotion) {
      await _activateReduced(control);
      return;
    }
    final current = playback.phase(now);
    if (!playback.isEnabled(control, current, hasDraft: hasDraft)) {
      playback.endTouchWithoutAction(now);
      _render();
      wake();
      return;
    }
    switch (control) {
      case PpiControl.paste:
        HapticFeedback.lightImpact();
        // The clipboard decides: its text goes into the text area, or (empty) the sample note is pasted.
        final text = await _clipboardText();
        if (!mounted) return;
        if (text != null) {
          _appendDraft(text);
          playback.endTouchWithoutAction(now);
          _render();
          wake();
          return;
        }
      case PpiControl.start:
        // The demo only knows the sample note's places: the user's own text is cleared and the sample imported.
        if (hasDraft) {
          field.clear();
          focus.unfocus();
        }
      case PpiControl.close:
        HapticFeedback.lightImpact();
    }
    playback.activate(control, now, hasDraft: hasDraft);
    _render();
    wake();
  }

  Future<void> _activateReduced(PpiControl control) async {
    if (!playback.isEnabled(
      control,
      reducedPhase,
      hasDraft: field.text.isNotEmpty,
    ))
      return;
    final double destination;
    switch (control) {
      case PpiControl.paste:
        final text = await _clipboardText();
        if (!mounted) return;
        if (text != null) {
          _appendDraft(text);
          return;
        }
        destination = PpiMotion.filledAt;
      case PpiControl.start:
        if (field.text.isNotEmpty) {
          field.clear();
          focus.unfocus();
        }
        destination = PpiMotion.foundAtTime;
      case PpiControl.close:
        destination = 0;
    }
    _fadeAt = now;
    _fadeTo = destination;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_onFonts);
    field
      ..removeListener(_onDraft)
      ..dispose();
    focus.dispose();
    _faces?.dispose();
    _opacity.dispose();
    frame.revision.dispose();
    super.dispose();
  }

  PpiLayout _layoutFor(Size view) {
    final l = _layout;
    if (l != null &&
        l.size.width == view.width &&
        l.size.height >= view.height - .5) {
      return l;
    }
    _faces?.dispose();
    _faces = null;
    return _layout = PpiLayout(view);
  }

  PpiFaces _facesFor(PpiLayout l) => _faces ??= PpiFaces(l, _dpr);

  Widget _button(PpiControl control, String label, Rect rect) =>
      Positioned.fromRect(
        rect: rect,
        child: Semantics(
          button: true,
          label: label,
          onTap: () => activateControl(control),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (_) => _pressChanged(control, true),
            onTapUp: (_) => _pressChanged(control, false),
            onTapCancel: () => _pressChanged(control, false),
            onTap: () => activateControl(control),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    _dpr = MediaQuery.devicePixelRatioOf(context);
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: PpiTheme.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final view = Size(
            constraints.maxWidth,
            math.max(0, constraints.maxHeight - top),
          );
          final l = _layoutFor(view);
          return Padding(
            padding: EdgeInsets.only(top: top),
            child: ValueListenableBuilder<double>(
              valueListenable: _opacity,
              builder: (context, opacity, child) =>
                  Opacity(opacity: opacity, child: child),
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) => _pointerDown(e, l),
                onPointerUp: (_) => _pointerUp(),
                onPointerCancel: (_) => _pointerUp(),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: PpiPainter(
                            frame: frame,
                            layout: l,
                            faces: () => _facesFor(l),
                          ),
                        ),
                      ),
                    ),
                    _textArea(l),
                    _button(
                      PpiControl.close,
                      'Close',
                      Rect.fromCenter(
                        center: Offset(l.px(1098), l.y(225)),
                        width: l.px(150),
                        height: l.px(150),
                      ),
                    ),
                    _button(
                      PpiControl.paste,
                      'Paste',
                      Rect.fromCenter(
                        center: Offset(l.px(605), l.y(2030)),
                        width: l.px(270),
                        height: l.px(140),
                      ),
                    ),
                    _button(
                      PpiControl.start,
                      'Start import',
                      Rect.fromLTWH(
                        l.px(PpiTheme.button.x),
                        l.y(PpiTheme.button.y),
                        l.px(PpiTheme.button.width),
                        l.px(PpiTheme.button.height),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// The real text field over the card: the note's font, size and left edge, live only at rest.
  Widget _textArea(PpiLayout l) {
    final box = l.lineBox(PpiTheme.noteSize, PpiTheme.noteFirstBaseline);
    final width = l.px(PpiTheme.inputRight - PpiTheme.inputLeft);
    final height = l.y(PpiTheme.inputBottom) - box.top;
    final live = _live && widget.previewTime == null;
    return Positioned(
      left: l.px(PpiTheme.inputLeft),
      top: box.top,
      width: width,
      height: height,
      child: Semantics(
        label: PpiTheme.inputLabel,
        hint: 'Type a note, or use paste',
        excludeSemantics: !live,
        child: IgnorePointer(
          ignoring: !live,
          child: Opacity(
            opacity: live ? 1 : 0,
            child: EditableText(
              controller: field,
              focusNode: focus,
              style: TextStyle(
                fontFamily: PpiTheme.textFont,
                fontSize: box.fontSize,
                height: box.lineHeight / box.fontSize,
                leadingDistribution: TextLeadingDistribution.even,
                color: PpiTheme.noteInk,
              ),
              strutStyle: StrutStyle(
                fontFamily: PpiTheme.textFont,
                fontSize: box.fontSize,
                height: box.lineHeight / box.fontSize,
                leadingDistribution: TextLeadingDistribution.even,
                forceStrutHeight: true,
              ),
              cursorColor: PpiTheme.detect,
              backgroundCursorColor: PpiTheme.placeholder,
              selectionColor: PpiTheme.detect.withValues(alpha: .25),
              maxLines: null,
              keyboardType: TextInputType.multiline,
              autocorrect: false,
              inputFormatters: [
                LengthLimitingTextInputFormatter(PpiTheme.inputMax),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
