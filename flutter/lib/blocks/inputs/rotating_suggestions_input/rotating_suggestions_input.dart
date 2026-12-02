import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = RsiMetrics;
typedef _T = RsiTiming;

/// Assistant composer with three suggestion pills stacked above a real text field. The suggestions
/// rotate by themselves: each pill's text slides down and fades while the next one comes in from
/// just above, the three pills a beat apart, and every pill resizes to fit its new text. Tapping a
/// pill lifts it, drops it into the field, where its text appears letter by letter beside a send
/// button, and sends it. Autoplay (8.4 s) rotates twice, picks the third pill, types it into the
/// field without focusing it, sends, and goes home to the first set. A touch takes over (the sets
/// keep rotating every 1.4 s); the script comes back 3 s after the field is left empty. Reduce
/// Motion: the first set stands still; picks and sends fade instead of flying.
class RotatingSuggestionsInput extends StatefulWidget {
  const RotatingSuggestionsInput({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
    this.onSend,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [RsiTiming.loop]).
  final double? previewTime;

  /// Called with a suggestion when its pill is tapped.
  final ValueChanged<String>? onSelect;

  /// Called with the trimmed message when it is sent by hand.
  final ValueChanged<String>? onSend;

  @override
  State<RotatingSuggestionsInput> createState() =>
      RotatingSuggestionsInputState();
}

class RotatingSuggestionsInputState extends State<RotatingSuggestionsInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  late RsiModel model = _fresh();
  double? _previewOf;

  /// Touch presses (0.96) of the three pills, the plus and the send button.
  final press = List.generate(5, (_) => RsiAnim(1));
  int? _down;
  int? _pointer;

  RsiModel _fresh() =>
      RsiModel(autoPlay: widget.autoPlay, reduced: reducedMotion)
        ..onText = _mirror
        ..onHaptic = (() => HapticFeedback.lightImpact())
        ..onSelect = ((s) => widget.onSelect?.call(s))
        ..onSend = ((s) => widget.onSend?.call(s));

  void _mirror(String text) {
    if (field.text != text) field.text = text;
  }

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    _restart();
  }

  void _restart() {
    model = _fresh()..restart();
    _mirror(model.value);
    _previewOf = null;
    _applyPreview();
  }

  void _applyPreview() {
    final p = widget.previewTime;
    if (p == null) return;
    final t = p % _T.loop;
    if (_previewOf == t) return;
    _previewOf = t;
    model = RsiModel(autoPlay: true, reduced: reducedMotion)
      ..onText = _mirror
      ..restart()
      ..advance(t);
    _mirror(model.value);
  }

  @override
  void onReducedMotion(bool reduced) => _restart();

  @override
  void didUpdateWidget(RotatingSuggestionsInput old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        (old.previewTime == null) != (widget.previewTime == null)) {
      _restart();
    }
    _applyPreview();
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    focus
      ..removeListener(_focusChanged)
      ..dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (model.scripted ||
          (!reducedMotion && !model.reduced) ||
          model.busy ||
          press.any((p) => p.running(model.clock)));

  @override
  void onTick(double now, double dt) {
    final before = (model.picked, model.clearing, model.hasText, model.set);
    model.advance(model.clock + dt);
    if (before != (model.picked, model.clearing, model.hasText, model.set)) {
      setState(() {});
    }
    _frame.value++;
  }

  void _focusChanged() {
    model.setFocused(focus.hasFocus);
    _changed();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _frame.value++;
    wake();
  }

  Rect _pillRect(int i) => Rect.fromLTWH(
    _M.fieldX,
    _M.pillTop(i),
    model.pills[i].width(model.clock),
    _M.pillHeight,
  );

  static const _plusRect = Rect.fromLTWH(
    _M.plusX - 22,
    _M.fieldTop,
    44,
    _M.fieldHeight,
  );
  static const _sendRect = Rect.fromLTWH(
    _M.fieldX + _M.fieldWidth - _M.fieldHeight,
    _M.fieldTop,
    _M.fieldHeight,
    _M.fieldHeight,
  );

  bool _enabled(int target) => switch (target) {
    < 3 => model.picked == null && !model.clearing,
    3 => true,
    _ => model.hasText && !model.clearing,
  };

  Rect _target(int i) =>
      i < 3 ? _pillRect(i) : (i == 3 ? _plusRect : _sendRect);

  int? _hit(Offset p) {
    for (var i = 0; i < 5; i++) {
      if (_enabled(i) && _target(i).contains(p)) return i;
    }
    return null;
  }

  void _press(int i, bool down) =>
      press[i].curve(down ? .96 : 1, model.clock, _T.pressCurve, .13);

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final hit = _hit(e.localPosition);
    if (hit == null) return;
    _pointer = e.pointer;
    _down = hit;
    _press(hit, true);
    _changed();
  }

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final hit = _down!;
    _pointer = _down = null;
    _press(hit, false);
    if (_target(hit).inflate(8).contains(e.localPosition) && _enabled(hit)) {
      tapTarget(hit);
    }
    _changed();
  }

  void _pointerCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _press(_down!, false);
    _pointer = _down = null;
    _changed();
  }

  /// Taps a pill (0–2), the plus (3) or the send button (4).
  void tapTarget(int target) {
    if (widget.previewTime != null || !_enabled(target)) return;
    if (target < 3) {
      model.pick(target, byHand: true);
    } else if (target == 4) {
      model.send(byHand: true);
    }
    _changed();
  }

  static final _fieldStyle = typeStyle(_M.fieldFont, rgb(0x141416));

  @override
  Widget build(BuildContext context) {
    final interactive = widget.previewTime == null;
    return SizedBox(
      width: _M.panelWidth,
      height: _M.panelHeight,
      child: Semantics(
        container: true,
        label: 'Nova composer',
        hint: 'Tap a suggestion to send it, or type a message.',
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _pointerDown,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerCancel,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _ComposerPainter(this, _frame)),
              ),
              for (var i = 0; i < 3; i++)
                Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    _M.fieldX,
                    _M.pillTop(i),
                    _M.pillWidth(model.label(i)),
                    _M.pillHeight,
                  ),
                  child: Semantics(
                    button: true,
                    enabled: _enabled(i),
                    label: model.label(i),
                    onTap: () => tapTarget(i),
                  ),
                ),
              Positioned.fromRect(
                rect: _plusRect,
                child: Semantics(
                  button: true,
                  label: 'Attach',
                  onTap: () => tapTarget(3),
                ),
              ),
              if (model.hasText)
                Positioned.fromRect(
                  rect: _sendRect,
                  child: Semantics(
                    button: true,
                    label: 'Send',
                    onTap: () => tapTarget(4),
                  ),
                ),
              Positioned(
                left: _M.fieldX + _M.fieldPadX,
                top: _M.fieldTop,
                width: _M.fieldWidth - _M.fieldPadX - _M.fieldHeight,
                height: _M.fieldHeight,
                child: IgnorePointer(
                  ignoring: !interactive,
                  child: ListenableBuilder(
                    listenable: _frame,
                    builder: (context, child) {
                      final c = model.clear.value(model.clock);
                      return Opacity(
                        opacity: clamp01(1 - c),
                        child: Transform.translate(
                          offset: Offset(
                            0,
                            model.reduced ? 0 : -_M.clearRise * c,
                          ),
                          child: child,
                        ),
                      );
                    },
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        label: 'Ask anything',
                        textField: true,
                        child: EditableText(
                          controller: field,
                          focusNode: focus,
                          maxLines: 1,
                          style: _fieldStyle,
                          cursorColor: rgb(0x2D6BFF),
                          backgroundCursorColor: rgb(0x9A9AA0),
                          textInputAction: TextInputAction.send,
                          onChanged: (v) {
                            model.edit(v);
                            _changed();
                          },
                          onSubmitted: (_) {
                            model.send(byHand: true);
                            _changed();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// MARK: drawing

final _ink = rgb(0x141416),
    _pillText = rgb(0x55555A),
    _pillIcon = rgb(0x8E8E93);

/// Four-pointed sparkles in a 15 × 15 box: one large, or with `points: 2` a small one at its
/// shoulder.
Path _sparkle(int points) {
  final p = Path();
  void star(double x, double y, double r) => p
    ..moveTo(x, y - r)
    ..quadraticBezierTo(x, y, x + r, y)
    ..quadraticBezierTo(x, y, x, y + r)
    ..quadraticBezierTo(x, y, x - r, y)
    ..quadraticBezierTo(x, y, x, y - r)
    ..close();
  if (points == 1) {
    star(7.5, 7.5, 7);
  } else {
    star(6.5, 8.5, 6);
    star(12, 3.2, 2.8);
  }
  return p;
}

final _mark = _sparkle(1), _sparkle2 = _sparkle(2);
final _bars = Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(1.8, 8.5, 2.6, 5),
      const Radius.circular(1.2),
    ),
  )
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(6.2, 5.2, 2.6, 8.3),
      const Radius.circular(1.2),
    ),
  )
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(10.6, 1.8, 2.6, 11.7),
      const Radius.circular(1.2),
    ),
  );
final _bubble = Path()
  ..moveTo(4.6, 11)
  ..lineTo(4.2, 11)
  ..quadraticBezierTo(1.6, 11, 1.6, 8.4)
  ..lineTo(1.6, 4.8)
  ..quadraticBezierTo(1.6, 2.2, 4.2, 2.2)
  ..lineTo(10.8, 2.2)
  ..quadraticBezierTo(13.4, 2.2, 13.4, 4.8)
  ..lineTo(13.4, 8.4)
  ..quadraticBezierTo(13.4, 11, 10.8, 11)
  ..lineTo(7.8, 11)
  ..lineTo(4.6, 13.6)
  ..close();
final _arrow = Path()
  ..moveTo(16, 22.2)
  ..lineTo(16, 10.4)
  ..moveTo(10.8, 15.4)
  ..lineTo(16, 10.2)
  ..lineTo(21.2, 15.4);

class _ComposerPainter extends CustomPainter {
  _ComposerPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final RotatingSuggestionsInputState state;

  static TextPainter? _footnote;
  static bool _watching = false;

  static TextPainter _footnotePainter() {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(() => _footnote = null);
    }
    TextStyle s(int hex) => typeStyle(11, rgb(hex));
    return _footnote ??= TextPainter(
      text: TextSpan(
        style: s(0xA4A4AA),
        children: [
          const TextSpan(text: 'By continuing you agree to the '),
          TextSpan(text: 'Terms', style: s(0x6E6E73)),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: s(0x6E6E73)),
        ],
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
  }

  static Color _alpha(Color c, double a) =>
      c.withValues(alpha: (clamp01(a) * 50).round() / 50);

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.model, now = m.clock;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, _M.panelWidth, _M.panelHeight),
        const Radius.circular(_M.panelRadius),
      ),
      Paint()..color = rgb(0xF7F7F8),
    );
    final title = textPainter(
      'Nova',
      typeStyle(15, _ink, weight: FontWeight.w600),
    );
    title.paint(
      canvas,
      Offset((_M.panelWidth - title.width) / 2, _M.titleY - title.height / 2),
    );
    canvas
      ..save()
      ..translate((_M.panelWidth - _M.markSize) / 2, _M.markY - _M.markSize / 2)
      ..scale(_M.markSize / 15)
      ..drawPath(_mark, Paint()..color = rgb(0xE9E9ED))
      ..restore();

    // The picked pill is drawn last, over the others.
    for (var i = 0; i < _M.slots; i++) {
      if (m.picked != i) _pill(canvas, i);
    }

    // The plus.
    final plus = state.press[3].value(now);
    final pc = Offset(_M.plusX, _M.fieldTop + _M.fieldHeight / 2);
    final grey = Paint()..color = _pillIcon;
    canvas
      ..save()
      ..translate(pc.dx, pc.dy)
      ..scale(plus)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 15, height: 1.6),
          const Radius.circular(.8),
        ),
        grey,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 1.6, height: 15),
          const Radius.circular(.8),
        ),
        grey,
      )
      ..restore();

    _field(canvas, m, now);

    final foot = _footnotePainter();
    var k = 1.0;
    if (foot.width > _M.panelWidth) {
      k = (_M.panelWidth / foot.width).clamp(.8, 1.0);
    }
    canvas
      ..save()
      ..translate(_M.panelWidth / 2, _M.footnoteY)
      ..scale(k)
      ..translate(-foot.width / 2, -foot.height / 2);
    foot.paint(canvas, Offset.zero);
    canvas.restore();

    if (m.picked != null) _pill(canvas, m.picked!);
  }

  void _field(Canvas canvas, RsiModel m, double now) {
    final field = RRect.fromRectAndRadius(
      const Rect.fromLTWH(
        _M.fieldX,
        _M.fieldTop,
        _M.fieldWidth,
        _M.fieldHeight,
      ),
      const Radius.circular(_M.fieldHeight / 2),
    );
    canvas
      ..drawRRect(
        field.shift(const Offset(0, 2)),
        Paint()
          ..color = rgb(0x000000, .06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
      )
      ..drawRRect(field, Paint()..color = rgb(0xFFFFFF));
    final cy = _M.fieldTop + _M.fieldHeight / 2;
    final textX = _M.fieldX + _M.fieldPadX;
    final ph = m.placeholder.value(now);
    if (ph > .002) {
      final p = textPainter(
        'Ask anything',
        typeStyle(_M.fieldFont, _alpha(rgb(0x9A9AA0), ph)),
        maxLines: 1,
      );
      p.paint(canvas, Offset(textX, cy - p.height / 2));
    }
    final caret = m.caretOpacity;
    if (caret > 0) {
      final x = textX + _M.textWidth(m.value, _M.fieldFont) + 1;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, cy - 9, 2, 18),
          const Radius.circular(1),
        ),
        Paint()..color = rgb(0x2D6BFF, caret),
      );
    }

    // The send button: pops in with the first letter, dips when a picked suggestion sends itself.
    final opacity = clamp01(m.sendOpacity.value(now));
    if (opacity <= .002) return;
    final scale =
        m.sendScale.value(now) *
        m.pressed.value(now) *
        state.press[4].value(now);
    final c = Offset(_M.fieldX + _M.fieldWidth - _M.fieldHeight / 2, cy);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(scale);
    if (opacity < 1) {
      canvas.saveLayer(
        const Rect.fromLTWH(-20, -20, 40, 40),
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    canvas
      ..drawCircle(Offset.zero, _M.sendSize / 2, Paint()..color = rgb(0x0E0E10))
      ..translate(-16, -16)
      ..drawPath(
        _arrow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = rgb(0xFFFFFF),
      );
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  void _pill(Canvas canvas, int i) {
    final m = state.model, now = m.clock, p = m.pills[i];
    final opacity = clamp01(p.opacity.value(now));
    if (opacity <= .002) return;
    final top = _M.pillTop(i);
    final w = p.width(now);
    final rect = Rect.fromLTWH(_M.fieldX, top, w, _M.pillHeight);
    final capsule = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_M.pillHeight / 2),
    );
    final scale = p.scale.value(now), lift = clamp01(p.lift.value(now));
    final anchor = Offset(_M.fieldX, top + _M.pillHeight / 2);
    final touch = state.press[i].value(now);
    canvas
      ..save()
      ..translate(p.dx.value(now), p.dy.value(now))
      ..translate(anchor.dx, anchor.dy)
      ..scale(scale)
      ..translate(-anchor.dx, -anchor.dy);
    if (opacity < 1) {
      canvas.saveLayer(
        rect.inflate(24),
        Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    canvas
      ..translate(rect.center.dx, rect.center.dy)
      ..scale(touch)
      ..translate(-rect.center.dx, -rect.center.dy)
      // The pill's shadow grows while it is lifted.
      ..drawRRect(
        capsule.shift(Offset(0, ui.lerpDouble(1, 7, lift)!)),
        Paint()
          ..color = rgb(0x000000, ui.lerpDouble(.07, .16, lift)!)
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            ui.lerpDouble(3, 10, lift)! / 2,
          ),
      )
      ..drawRRect(capsule, Paint()..color = rgb(0xFFFFFF))
      ..save()
      ..clipRRect(capsule);
    // The icon.
    final iconPaint = Paint()..color = _pillIcon;
    canvas
      ..save()
      ..translate(
        _M.fieldX + _M.pillPadLeft,
        top + (_M.pillHeight - _M.iconSize) / 2,
      );
    switch (i % _M.slots) {
      case 0:
        canvas.drawPath(_sparkle2, iconPaint);
      case 1:
        canvas.drawPath(_bars, iconPaint);
      default:
        canvas.drawPath(
          _bubble,
          iconPaint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }
    canvas.restore();
    // The text, the old one sliding out below as the new one comes in from above.
    final x = _M.fieldX + _M.pillPadLeft + _M.iconSize + _M.iconGap;
    final cy = top + _M.pillHeight / 2;
    final u = p.changeProgress(now);
    final reduced = m.reduced;
    void text(String s, double alpha, double dy) {
      if (alpha <= .002) return;
      final t = textPainter(s, _M.pillStyle(_alpha(_pillText, alpha)));
      t.paint(canvas, Offset(x, cy - t.height / 2 + dy));
    }

    final previous = p.previous;
    if (previous != null && u < 1) {
      text(previous, 1 - u, reduced ? 0 : _M.slide * u);
      text(p.label, u, reduced ? 0 : -_M.slide * (1 - u));
    } else {
      text(p.label, 1, 0);
    }
    canvas.restore();
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ComposerPainter old) => old.state != state;
}
