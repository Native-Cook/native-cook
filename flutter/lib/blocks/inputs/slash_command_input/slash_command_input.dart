import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';

typedef _K = SlashCommandInputMetrics;

/// A prompt field with a command menu. Typing "/" boxes the character as a token and opens the menu
/// right under it; more letters filter the list, the rows that don't match folding away while a
/// highlight keeps to the first one that does. Choosing a context flies its name down into the chip
/// row and takes the token out of the text; choosing a skill leaves it in the text as a tinted
/// token. In autoplay the loop types into the field's value without focusing it.
class SlashCommandInput extends StatefulWidget {
  const SlashCommandInput({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.placeholder = 'Ask, or type / for commands',
    this.contexts = const ['Design'],
    this.contextTitle = 'CONTEXT',
    this.contextCommands = const [
      'design-file',
      'from-brief',
      'from-code',
      'past-output',
    ],
    this.skillTitle = 'SKILLS',
    this.skillCommands = const [
      'contrast-check',
      'give-variants',
      'critique',
      'ally-check',
    ],
    this.accent = const Color(0xFF4F8BFF),
    this.onCommand,
    this.onSend,
  });

  static const loop = SlashCommandInputMetrics.loop;

  /// Types a prompt, picks a context and a skill from the menu, clears and starts over, in a loop.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [loop]).
  final double? previewTime;
  final String placeholder, contextTitle, skillTitle;
  final List<String> contexts, contextCommands, skillCommands;
  final Color accent;
  final ValueChanged<String>? onCommand;
  final void Function(String text, List<String> chips)? onSend;

  @override
  State<SlashCommandInput> createState() => SlashCommandInputState();
}

double _measure(String s) => s.isEmpty ? 0 : textPainter(s, _textStyle).width;

final _textStyle = typeStyle(_K.fontSize, rgb(0xE6E6E6));

class SlashCommandInputState extends State<SlashCommandInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  late SlashCommandInputModel model = _fresh();
  SlashCommandInputModel? _preview;
  double? _previewAt;
  bool _applying = false;
  double _quietUntil = 0;

  SlashCommandInputModel _fresh() => SlashCommandInputModel(
    contexts: widget.contexts,
    contextCommands: widget.contextCommands,
    skillCommands: widget.skillCommands,
    measure: _measure,
  );

  /// The model drawn: the live one, or a fresh one played up to `previewTime`.
  SlashCommandInputModel get shown {
    final p = widget.previewTime;
    if (p == null) return model;
    final t = p % _K.loop;
    if (_preview == null || _previewAt != t) {
      final m = _fresh()
        ..looping = !reducedMotion
        ..still = reducedMotion;
      final n = (t * 60).round();
      for (var i = 0; i < n; i++) {
        m.advance(1 / 60, focused: false);
      }
      m.parse();
      _preview = m;
      _previewAt = t;
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    model
      ..onText = _syncField
      ..onCommand = _commanded;
    model.parse();
    field.addListener(_edited);
    focus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    _configure();
    super.didChangeDependencies();
  }

  void _configure() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    model
      ..still = reduced
      ..looping = widget.autoPlay && !reduced;
  }

  @override
  void didUpdateWidget(SlashCommandInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model
      ..still = reduced
      ..looping = widget.autoPlay && !reduced;
    _preview = null;
  }

  void _commanded(String name) {
    HapticFeedback.lightImpact();
    widget.onCommand?.call(name);
  }

  void _syncField() {
    if (field.text == model.text) return;
    _applying = true;
    field.value = TextEditingValue(
      text: model.text,
      selection: TextSelection.collapsed(offset: model.text.length),
    );
    _applying = false;
  }

  void _edited() {
    if (_applying) return;
    model.edited(field.text);
    _poke();
  }

  void _focusChanged() {
    // A tap on the field takes it over from the loop: what the loop typed and chose is cleared.
    if (focus.hasFocus && model.scripted) model.reset();
    _poke();
  }

  void _poke() {
    _quietUntil = now + 2;
    wake();
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (model.looping || focus.hasFocus || now < _quietUntil);

  @override
  void onTick(double now, double dt) {
    model.advance(dt, focused: focus.hasFocus);
    _frame.value++;
  }

  void _submit() {
    if (model.open) {
      model
        ..touch()
        ..choose(model.highlight, byUser: true);
      focus.requestFocus();
      _poke();
      return;
    }
    final sent = model.text.trim();
    if (sent.isEmpty) return;
    widget.onSend?.call(sent, List.of(model.chips));
    model.clearing = true;
    _poke();
  }

  // ------------------------------------------------------------ taps on chips and rows

  Offset? _downAt;
  int _downTarget = -1;

  /// What a point hits: 0..n-1 a menu row, 100 + i a chip.
  int _hit(Offset p) {
    final m = model;
    if (m.open && m.menu.x > .5) {
      for (var i = 0; i < m.matches.length; i++) {
        if (!m.matches[i]) continue;
        final r = Rect.fromLTWH(
          m.menuX,
          _K.menuY + m.rowY[i],
          _K.menuWidth,
          _K.rowHeight * m.rows[i],
        );
        if (r.contains(p)) return i;
      }
    }
    var x = _K.chipInset;
    for (var i = 0; i < m.chips.length; i++) {
      final w = _chipWidth(m.chips[i]);
      if (Rect.fromLTWH(x, _K.chipY, w, _K.chipHeight).contains(p)) {
        return 100 + i;
      }
      x += w + _K.chipGap;
    }
    return -1;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _downAt = e.localPosition;
    _downTarget = _hit(e.localPosition);
  }

  void _up(PointerUpEvent e) {
    final at = _downAt;
    _downAt = null;
    if (at == null || _downTarget < 0) return;
    if ((e.localPosition - at).distance > 12) return;
    if (_hit(e.localPosition) != _downTarget) return;
    model.touch();
    if (_downTarget >= 100) {
      model.remove(_downTarget - 100);
      HapticFeedback.lightImpact();
    } else {
      model
        ..highlight = _downTarget
        ..choose(_downTarget, byUser: true);
    }
    setState(() {});
    _poke();
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final m = shown;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerUp: _up,
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _BackPainter(this, _frame)),
            ),
            Positioned(
              left: _K.inset,
              top: _K.textY - 14,
              width: _K.width - _K.inset * 2,
              height: 28,
              child: ListenableBuilder(
                listenable: _frame,
                builder: (context, child) =>
                    Opacity(opacity: clamp01(shown.fade), child: child),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: focus.requestFocus,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: widget.placeholder,
                      textField: true,
                      child: EditableText(
                        controller: field,
                        focusNode: focus,
                        maxLines: 1,
                        style: _textStyle,
                        cursorColor: widget.accent,
                        backgroundCursorColor: rgb(0x6F6F6F),
                        autocorrect: false,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _FrontPainter(this, _frame)),
              ),
            ),
            for (var i = 0; i < m.chips.length; i++)
              Positioned(
                left: _chipLeft(m.chips, i),
                top: _K.chipY,
                width: _chipWidth(m.chips[i]),
                height: _K.chipHeight,
                child: Semantics(
                  button: true,
                  label: 'Remove ${m.chips[i]}',
                  onTap: () {
                    model
                      ..touch()
                      ..remove(i);
                    setState(() {});
                    _poke();
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

double _chipLeft(List<String> chips, int index) {
  var x = _K.chipInset;
  for (var i = 0; i < index; i++) {
    x += _chipWidth(chips[i]) + _K.chipGap;
  }
  return x;
}

/// Width of a chip: leading 7, check 20, gap 7, label, gap 7, cross 3 + 9, trailing 12.
double _chipWidth(String label) => 65 + textPainter(label, _chipStyle).width;

final _chipStyle = typeStyle(
  15,
  const Color(0xFFFFFFFF),
  weight: FontWeight.w500,
);

// ---------------------------------------------------------------- painting

/// Under the field: the glow, the composer and the boxes behind the tokens.
class _BackPainter extends CustomPainter {
  _BackPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final SlashCommandInputState state;
  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.shown;
    final accent = state.widget.accent;
    // A faint blue light under the composer's right corner.
    canvas
      ..save()
      ..translate(250, 130)
      ..scale(1, .55)
      ..drawCircle(
        Offset.zero,
        150,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = ui.Gradient.radial(Offset.zero, 150, [
            accent.withValues(alpha: .15),
            accent.withValues(alpha: 0),
          ]),
      )
      ..restore();
    _fill.shader = null;

    final composer = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, _K.width, _K.composerHeight),
      const Radius.circular(_K.radius),
    );
    canvas
      ..drawRRect(composer, _fill..color = rgb(0x1B1B1B))
      ..drawRRect(composer.deflate(.5), _stroke..color = rgb(0x2C2C2C));

    final p = m.parsed;
    final token = p.token;
    if (token != null) {
      final w = _measure(token) + _K.tokenPad * 2;
      final a = clamp01(m.box.x * 2 - 1) * m.fade;
      if (a > 0) {
        final r = Rect.fromLTWH(
          _K.inset + _measure(p.prefix) - _K.tokenPad,
          _K.textY - _K.tokenHeight / 2,
          w,
          _K.tokenHeight,
        );
        canvas
          ..save()
          ..translate(r.center.dx, r.center.dy)
          ..scale(m.box.x)
          ..translate(-r.center.dx, -r.center.dy);
        _box(canvas, r, rgb(0x262626, a), rgb(0x3A3A3A, a));
        canvas.restore();
      }
    }
    final a = clamp01(m.tint * m.fade);
    for (var i = 0; i < p.skillsToken.length; i++) {
      final r = Rect.fromLTWH(
        _K.inset + _measure(p.skillsBefore[i]) - _K.tokenPad,
        _K.textY - _K.tokenHeight / 2,
        _measure(p.skillsToken[i]) + _K.tokenPad * 2,
        _K.tokenHeight,
      );
      _box(
        canvas,
        r,
        accent.withValues(alpha: .16 * a),
        accent.withValues(alpha: .5 * a),
      );
    }
    // A frozen preview has no live field: its text is drawn here.
    if (state.widget.previewTime != null && m.text.isNotEmpty) {
      final t = textPainter(
        m.text,
        _textStyle.copyWith(
          color: rgb(0xE6E6E6, (clamp01(m.fade) * 50).round() / 50),
        ),
        maxLines: 1,
      );
      t.paint(canvas, Offset(_K.inset, _K.textY - t.height / 2));
    }
    // the placeholder, when the field is empty
    if (m.text.isEmpty) {
      final ph = textPainter(
        state.widget.placeholder,
        typeStyle(_K.fontSize, rgb(0x6F6F6F, (m.fade * 50).round() / 50)),
        maxLines: 1,
      );
      ph.paint(canvas, Offset(_K.inset, _K.textY - ph.height / 2));
    }
  }

  void _box(Canvas canvas, Rect r, Color fill, Color line) {
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(6));
    canvas
      ..drawRRect(shape, _fill..color = fill)
      ..drawRRect(shape.deflate(.5), _stroke..color = line);
  }

  @override
  bool shouldRepaint(_BackPainter old) => false;
}

/// Over the field: the loop's caret, the chips, the menu and the flying name.
class _FrontPainter extends CustomPainter {
  _FrontPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final SlashCommandInputState state;
  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.shown;
    final w = state.widget;
    final reduced = state.reducedMotion;
    final focused = state.focus.hasFocus;

    // The loop's own caret, right after the last letter it typed.
    if (m.scripted && !focused && m.text.isNotEmpty) {
      final since = m.time - m.lastEdit;
      final blink = since < .5
          ? 1.0
          : clamp01(.5 + 3 * math.sin(2 * math.pi * since / _K.blink));
      final a = blink * m.fade;
      if (a > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              _K.inset + _measure(m.text) + 1,
              _K.textY - 10.5,
              2,
              21,
            ),
            const Radius.circular(1),
          ),
          _fill..color = w.accent.withValues(alpha: a),
        );
      }
    }

    // the chips
    canvas
      ..save()
      ..clipRect(
        const Rect.fromLTWH(
          _K.chipInset,
          _K.chipY,
          _K.width - _K.chipInset * 2,
          _K.chipHeight,
        ),
      );
    var x = _K.chipInset;
    for (var i = 0; i < m.chips.length; i++) {
      final label = m.chips[i];
      final cw = _chipWidth(label);
      final pop = reduced ? 1.0 : slashSettle(m.time - m.bornAt[i], 18, .5);
      final a =
          (m.time >= m.bornAt[i] ? clamp01(pop * 2) : 0.0) *
          (i < w.contexts.length ? 1 : m.fade);
      if (a > 0) {
        final r = Rect.fromLTWH(x, _K.chipY, cw, _K.chipHeight);
        paintGroup(canvas, r.inflate(4), a, () {
          paintAbout(
            canvas,
            r.center,
            () => _chip(canvas, r, label, w.accent),
            scale: .6 + .4 * pop,
          );
        });
      }
      x += cw + _K.chipGap;
    }
    canvas.restore();

    _menu(canvas, m, reduced);

    // The chosen context's name, on its way from the menu to the chip row.
    if (!reduced) {
      final p = (m.time - m.flyAt) / _K.flyTime;
      if (p >= 0 && p < 1) {
        final alpha = math.min(1.0, (1 - p) / .25);
        final across = 1 - math.pow(1 - p, 3);
        final down = p * p * (3 - 2 * p);
        final fx = m.flyFromX + (m.flyToX - m.flyFromX) * across;
        final fy = m.flyFromY + (m.flyToY - m.flyFromY) * down - 9;
        final label = textPainter(
          m.flyLabel,
          typeStyle(
            15,
            rgb(0xFFFFFF, (alpha * 50).round() / 50),
            weight: FontWeight.w500,
          ),
          maxLines: 1,
        );
        label.paint(canvas, Offset(fx, fy));
      }
    }
  }

  void _chip(Canvas canvas, Rect r, String label, Color accent) {
    final shape = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas
      ..drawRRect(shape, _fill..color = rgb(0x232A3A))
      ..drawRRect(shape.deflate(.5), _stroke..color = rgb(0x2F3A52));
    final dot = Rect.fromLTWH(r.left + 7, r.center.dy - 10, 20, 20);
    canvas.drawOval(
      dot,
      Paint()
        ..shader = ui.Gradient.linear(
          dot.topLeft + const Offset(4, 0),
          dot.topLeft + const Offset(16, 20),
          [rgb(0x86B1FF), accent, rgb(0x3566D6)],
          const [0, .5, 1],
        ),
    );
    final check = Path()
      ..moveTo(dot.left + 6, dot.top + 10.4)
      ..lineTo(dot.left + 8.9, dot.top + 13.2)
      ..lineTo(dot.left + 14.2, dot.top + 7.2);
    canvas.drawPath(
      check,
      _line
        ..strokeWidth = 1.8
        ..color = const Color(0xFFFFFFFF),
    );
    final text = textPainter(label, _chipStyle, maxLines: 1);
    text.paint(canvas, Offset(dot.right + 7, r.center.dy - text.height / 2));
    final cx = dot.right + 7 + text.width + 7 + 3, cy = r.center.dy - 4.5;
    _line
      ..strokeWidth = 1.3
      ..color = rgb(0x9AA3B8);
    canvas
      ..drawLine(Offset(cx + 1.5, cy + 1.5), Offset(cx + 7.5, cy + 7.5), _line)
      ..drawLine(Offset(cx + 7.5, cy + 1.5), Offset(cx + 1.5, cy + 7.5), _line);
  }

  /// The command menu: two titled groups, a hairline between them, and the highlight behind one row.
  void _menu(Canvas canvas, SlashCommandInputModel m, bool reduced) {
    final shown = clamp01(m.menu.x);
    final opacity = math.min(1.0, shown * 1.6);
    if (opacity <= 0) return;
    final w = state.widget;
    final h = math.max(_K.menuPad * 2, m.height);
    final box = Rect.fromLTWH(0, 0, _K.menuWidth, h);
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(16));
    final scale = reduced ? 1.0 : .7 + .3 * m.menu.x;
    canvas
      ..save()
      ..translate(m.menuX, _K.menuY)
      ..scale(scale);
    paintGroup(canvas, box.inflate(40).translate(0, 12), opacity, () {
      canvas
        ..drawRRect(
          shape.shift(const Offset(0, 12)),
          _shadow..color = rgb(0x000000, .45),
        )
        ..save()
        ..clipRRect(shape)
        ..drawRRect(shape, _fill..color = rgb(0x1E1E1E));
      if (m.barAlpha > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(6, m.bar.x, _K.menuWidth - 12, _K.rowHeight),
            const Radius.circular(8),
          ),
          _fill..color = rgb(0xFFFFFF, .08 * clamp01(m.barAlpha)),
        );
      }
      for (var g = 0; g < 2; g++) {
        final a = m.headers[g] * m.headers[g];
        if (a <= 0.004) continue;
        final t = textPainter(
          g == 0 ? w.contextTitle : w.skillTitle,
          typeStyle(
            11,
            rgb(0x777777, (clamp01(a) * 50).round() / 50),
            weight: FontWeight.w500,
            kerning: .9,
          ),
          maxLines: 1,
        );
        t.paint(
          canvas,
          Offset(_K.rowInset, m.headerY[g] + (_K.headerHeight - t.height) / 2),
        );
      }
      final d = m.divider * m.divider;
      if (d > 0) {
        canvas.drawRect(
          Rect.fromLTWH(0, m.dividerY + _K.dividerHeight / 2, _K.menuWidth, 1),
          _fill..color = rgb(0x333333, clamp01(d)),
        );
      }
      var order = 0;
      for (var i = 0; i < m.matches.length; i++) {
        final rowH = _K.rowHeight * m.rows[i];
        final alpha =
            m.rows[i] *
            clamp01((m.time - m.openAt - order * _K.rowStagger) / _K.rowFade);
        if (m.matches[i]) order++;
        final a = clamp01(alpha * alpha);
        if (a <= 0.004 || rowH <= 0) continue;
        final t = textPainter(
          m.commands[i],
          typeStyle(15, rgb(0xEDEDED, (a * 50).round() / 50)),
          maxLines: 1,
        );
        canvas
          ..save()
          ..clipRect(Rect.fromLTWH(0, m.rowY[i], _K.menuWidth, rowH))
          ..translate(0, m.rowY[i]);
        t.paint(canvas, Offset(_K.rowInset, (_K.rowHeight - t.height) / 2));
        canvas.restore();
      }
      canvas
        ..restore()
        ..drawRRect(shape.deflate(.5), _stroke..color = rgb(0x333333));
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FrontPainter old) => false;
}
