import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _K = ModeSwitcherInputMetrics;
typedef _G = ModeSwitcherInputGlyph;
typedef _Control = ModeSwitcherInputControl;

abstract final class _C {
  static final ink = rgb(0xE6E8EE);
  static final label = rgb(0xC9CDD6);
  static final chip = rgb(0x12141B);
  static final edge = rgb(0x2A2D38);
  static final placeholder = rgb(0x8A8F9C);
  static final row = rgb(0xAEB3BF);
  static const white = Color(0xFFFFFFFF);
}

/// Dark prompt composer lit by two slow glows, with a hairline border that runs from one glow's
/// colour to the other's. Its mode pill opens a menu; choosing a mode rolls the pill's icon and
/// label and shifts glows and border to that mode's colours, and sending runs a light once around
/// the border.
///
/// The widget fills the box it is given and centres the 350 x 100 composer in it; the glows and
/// the menu hang outside the composer, so give it room (the demo's 420 pt band).
class ModeSwitcherInput extends StatefulWidget {
  const ModeSwitcherInput({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'Ask anything...',
    this.script = 'Plan three days in Lisbon',
    this.modes = defaultModes,
    this.initialMode = 1,
    this.tones = const ['Normal', 'Concise', 'Formal', 'Playful'],
    this.onChangeText,
    this.onSend,
    this.onModeChange,
    this.onToneChange,
    this.onAdd,
    this.onVoice,
  });

  static const defaultModes = [
    ModeSwitcherInputMode(
      label: 'Quick answer',
      short: 'Quick',
      icon: ModeSwitcherInputIcon.bolt,
      warm: 0xffb648,
      cool: 0xff5c8a,
    ),
    ModeSwitcherInputMode(
      label: 'Balanced',
      short: 'Balanced',
      icon: ModeSwitcherInputIcon.scales,
      warm: 0xff7a59,
      cool: 0x4d6bff,
    ),
    ModeSwitcherInputMode(
      label: 'Deep think',
      short: 'Deep think',
      icon: ModeSwitcherInputIcon.bulb,
      warm: 0x9b6bff,
      cool: 0x2fd3ff,
    ),
    ModeSwitcherInputMode(
      label: 'Research',
      short: 'Research',
      icon: ModeSwitcherInputIcon.flask,
      warm: 0x54e08a,
      cool: 0x19c7c0,
    ),
  ];

  /// Changes mode, types [script] and sends it by itself in a loop, without the keyboard, until
  /// the composer is touched.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [ModeSwitcherInputMetrics.loop]).
  final double? previewTime;
  final String placeholder, script;
  final List<ModeSwitcherInputMode> modes;

  /// The mode at rest. autoPlay goes from it to the next one and back.
  final int initialMode;

  /// The tone pill steps through these.
  final List<String> tones;
  final ValueChanged<String>? onChangeText;

  /// Called with the trimmed text and the index of the mode.
  final void Function(String text, int mode)? onSend;
  final ValueChanged<int>? onModeChange, onToneChange;
  final VoidCallback? onAdd, onVoice;

  @override
  State<ModeSwitcherInput> createState() => ModeSwitcherInputState();
}

/// Where everything sits for one frame, in the widget's coordinates.
class _Layout {
  _Layout(Size size, ModeSwitcherInputModel m, double now) {
    final o = Offset(
      size.width / 2 - _K.width / 2,
      size.height / 2 - _K.height / 2,
    );
    box = o & const Size(_K.width, _K.height);
    field = Rect.fromLTWH(o.dx + 16, o.dy + 13, _K.width - 32, 22);
    final y0 = o.dy + _K.height - 10 - _K.control;
    var x = o.dx + 10;
    add = Rect.fromLTWH(x, y0, _K.control, _K.control);
    x += _K.control + 6;
    toneWidth = m.toneWidth.at(now);
    tone = Rect.fromLTWH(x, y0 + 1, 47 + toneWidth, _K.pill);
    x += tone.width + 6;
    modeWidth = m.modeWidth.at(now);
    mode = Rect.fromLTWH(x, y0 + 1, 49 + modeWidth, _K.pill);
    send = Rect.fromLTWH(o.dx + _K.width - 10 - _K.control, y0, 32, 32);
    voice = Rect.fromLTWH(send.left - 6 - 36, y0 + 1, 36, _K.pill);
    menu = Rect.fromLTWH(
      mode.left,
      mode.top + _K.control + 5,
      _K.menuWidth,
      12 + _K.rowHeight * m.modes.length,
    );
  }

  late final Rect box, field, add, tone, mode, voice, send, menu;
  late final double toneWidth, modeWidth;

  Rect control(_Control c) => switch (c) {
    _Control.add => add,
    _Control.tone => tone,
    _Control.mode => mode,
    _Control.voice => voice,
    _Control.send => send,
  };

  Rect row(int i) => Rect.fromLTWH(
    menu.left + 6,
    menu.top + 6 + i * _K.rowHeight,
    _K.menuWidth - 12,
    _K.rowHeight,
  );
}

class ModeSwitcherInputState extends State<ModeSwitcherInput>
    with SingleTickerProviderStateMixin, EngineClock {
  late ModeSwitcherInputModel model = _fresh();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt, _playAt;
  ModeSwitcherInputModel? _preview;
  double? _previewAt;
  bool _started = false;
  String _lastText = '';

  /// The finger's control (or menu row, as `100 + row`) per pointer.
  final _held = <int, int>{};

  static final _labelStyle = typeStyle(13, _C.label, weight: FontWeight.w500);

  ModeSwitcherInputModel _fresh() => ModeSwitcherInputModel(
    modes: widget.modes,
    tones: widget.tones,
    initialMode: widget.initialMode.clamp(0, widget.modes.length - 1),
    script: widget.script,
    modeWidths: [
      for (final m in widget.modes) textPainter(m.short, _labelStyle).width,
    ],
    toneWidths: [
      for (final t in widget.tones) textPainter(t, _labelStyle).width,
    ],
    reduced: reducedMotion,
  );

  bool get auto => widget.autoPlay && !reducedMotion && widget.modes.length > 1;

  /// The model drawn.
  ModeSwitcherInputModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = _fresh()
        ..playing = true
        ..playBetween(-1, p, 0);
    }
    return _preview!;
  }

  /// The time the model is read at.
  double get clock => widget.previewTime == null ? now : _previewAt ?? 0;

  /// The glows' own clock: they breathe from the moment the composer appeared.
  double get glowTime {
    if (reducedMotion) return 0;
    return widget.previewTime == null ? now : _previewAt ?? 0;
  }

  String get value => model.playing ? model.draft : field.text;

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    field.addListener(_textChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Label widths come from the font: measure again when a font arrives.
  void _fontsChanged() {
    final m = model;
    for (var i = 0; i < widget.modes.length; i++) {
      m.modeWidths[i] = textPainter(widget.modes[i].short, _labelStyle).width;
    }
    for (var i = 0; i < widget.tones.length; i++) {
      m.toneWidths[i] = textPainter(widget.tones[i], _labelStyle).width;
    }
    m.modeWidth.jump(m.modeWidths[m.mode]);
    if (m.toneWidths.isNotEmpty) m.toneWidth.jump(m.toneWidths[m.tone]);
    _preview = null;
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    if (!_started) {
      _started = true;
      reducedMotion = MediaQuery.disableAnimationsOf(context);
      model.reduced = reducedMotion;
      _setPlaying(auto);
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(ModeSwitcherInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _setPlaying(auto);
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    _preview = null;
    _setPlaying(auto);
  }

  void _setPlaying(bool on) {
    if (on == model.playing) return;
    if (on) {
      model.playing = true;
      _loopStart = now;
      _loopT = 0;
    } else {
      model
        ..stopScript(now)
        ..draft = '';
    }
    model.syncPlaceholder(value.isEmpty, now);
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    if (focus.hasFocus) {
      // A touch on the field ends the script: the field is emptied and the keyboard takes over.
      if (model.playing) model.draft = '';
      _interrupt();
      model.setMenu(false, now);
    } else {
      _scheduleResume();
    }
    model.syncPlaceholder(value.isEmpty, now);
    setState(() {});
    wake();
  }

  void _textChanged() {
    if (field.text == _lastText) return;
    _lastText = field.text;
    widget.onChangeText?.call(field.text);
    model.syncPlaceholder(value.isEmpty, now);
    _frame.value++;
    wake();
  }

  void _scheduleResume() {
    _playAt = null;
    _resumeAt = auto ? now + _K.resume : null;
  }

  /// Any touch takes the composer away from the script.
  void _interrupt() {
    _scheduleResume();
    if (!model.playing) return;
    model.stopScript(now);
    model.draft = '';
    model.syncPlaceholder(value.isEmpty, now);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion ||
          model.playing ||
          _resumeAt != null ||
          _playAt != null ||
          !model.settled(now));

  @override
  void onTick(double now, double dt) {
    if (model.playing) {
      var t = _loopT + dt;
      while (t >= _K.loop) {
        model.playBetween(_loopT, _K.loop, _loopStart);
        _loopStart += _K.loop;
        _loopT = 0;
        t -= _K.loop;
      }
      model.playBetween(_loopT, t, _loopStart);
      _loopT = t;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (!focus.hasFocus && value.isEmpty && auto && !model.playing) {
        model
          ..setMenu(false, now)
          ..choose(model.initialMode, now);
        _playAt = now + .9;
        setState(() {});
      }
    }
    final play = _playAt;
    if (play != null && now >= play) {
      _playAt = null;
      if (!focus.hasFocus && value.isEmpty && auto) _setPlaying(true);
    }
    _frame.value++;
  }

  // MARK: actions

  void tapControl(_Control c) {
    _interrupt();
    switch (c) {
      case _Control.add:
        widget.onAdd?.call();
      case _Control.tone:
        if (widget.tones.isEmpty) return;
        model.stepTone(now);
        HapticFeedback.selectionClick();
        widget.onToneChange?.call(model.tone);
      case _Control.mode:
        model.setMenu(!model.menuOpen, now);
        HapticFeedback.lightImpact();
      case _Control.voice:
        widget.onVoice?.call();
      case _Control.send:
        submit();
    }
    setState(() {});
    wake();
  }

  void chooseRow(int slot) {
    _interrupt();
    HapticFeedback.lightImpact();
    final before = model.mode;
    model
      ..choose(slot, now)
      ..setMenu(false, now);
    if (model.mode != before) widget.onModeChange?.call(slot);
    setState(() {});
    wake();
  }

  void submit() {
    _interrupt();
    final message = field.text.trim();
    if (message.isEmpty) return;
    HapticFeedback.lightImpact();
    widget.onSend?.call(message, model.mode);
    field.clear();
    model.deliver(message, now);
    _frame.value++;
    wake();
  }

  // MARK: touch

  int? _hit(Offset p) {
    final l = _Layout(context.size ?? Size.zero, model, now);
    if (model.menuOpen) {
      for (var i = 0; i < model.modes.length; i++) {
        if (l.row(i).contains(p)) return 100 + i;
      }
    }
    for (final c in _Control.values) {
      if (l.control(c).contains(p)) return c.index;
    }
    return null;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    final hit = _hit(e.localPosition);
    if (hit == null) return;
    _held[e.pointer] = hit;
    if (hit >= 100) {
      model.rowDown[hit - 100].timing(1, now, Curves.easeOut, .12);
    } else {
      model.press(_Control.values[hit], true, now);
    }
    _frame.value++;
    wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    final held = _held.remove(e.pointer);
    if (held == null) return;
    final inside = !cancel && _hit(e.localPosition) == held;
    if (held >= 100) {
      final row = held - 100;
      model.rowDown[row].timing(0, now, Curves.easeOut, .12);
      if (inside) chooseRow(row);
    } else {
      final c = _Control.values[held];
      model.press(c, false, now);
      if (inside) tapControl(c);
    }
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = Size(
        constraints.hasBoundedWidth ? constraints.maxWidth : _K.width + 2 * 160,
        constraints.hasBoundedHeight ? constraints.maxHeight : 420,
      );
      final rest = _Layout(size, model, 1e9);
      final playing = model.playing || widget.previewTime != null;
      final text = typeStyle(15, _C.ink);
      return Semantics(
        container: true,
        label: 'Prompt composer',
        hint: 'Type a prompt, pick a mode and send it',
        child: SizedBox.fromSize(
          size: size,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _down,
            onPointerUp: _up,
            onPointerCancel: (e) => _up(e, cancel: true),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _ComposerPainter(this, _frame)),
                ),
                Positioned.fromRect(
                  rect: rest.field,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: widget.placeholder,
                      child: EditableText(
                        controller: field,
                        focusNode: focus,
                        maxLines: 1,
                        // While the script types, the letters are drawn by the painter, with its caret.
                        style: playing
                            ? text.copyWith(color: const Color(0x00000000))
                            : text,
                        cursorColor: _C.ink,
                        backgroundCursorColor: _C.label,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) {
                          submit();
                          focus.requestFocus();
                        },
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ControlsSemantics(
                        this,
                        rest,
                        '${model.mode} ${model.tone} ${model.menuOpen} $size',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Labels and actions of the painted controls for assistive technology.
class _ControlsSemantics extends CustomPainter {
  _ControlsSemantics(this.state, this.layout, this.key);
  final ModeSwitcherInputState state;
  final _Layout layout;
  final String key;

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_ControlsSemantics old) => false;

  @override
  bool shouldRebuildSemantics(_ControlsSemantics old) => old.key != key;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final m = state.model;
    final w = state.widget;
    CustomPainterSemantics node(
      Rect rect,
      String label,
      VoidCallback onTap, [
      String? value,
    ]) => CustomPainterSemantics(
      rect: rect,
      properties: SemanticsProperties(
        button: true,
        label: label,
        value: value,
        textDirection: TextDirection.ltr,
        onTap: onTap,
      ),
    );
    return [
      node(layout.add, 'Add', () => state.tapControl(_Control.add)),
      node(
        layout.tone,
        'Tone',
        () => state.tapControl(_Control.tone),
        w.tones.isEmpty ? null : w.tones[m.tone],
      ),
      node(
        layout.mode,
        'Mode',
        () => state.tapControl(_Control.mode),
        w.modes[m.mode].label,
      ),
      if (m.menuOpen)
        for (var i = 0; i < w.modes.length; i++)
          CustomPainterSemantics(
            rect: layout.row(i),
            properties: SemanticsProperties(
              button: true,
              selected: i == m.mode,
              label: w.modes[i].label,
              textDirection: TextDirection.ltr,
              onTap: () => state.chooseRow(i),
            ),
          ),
      node(layout.voice, 'Voice', () => state.tapControl(_Control.voice)),
      node(layout.send, 'Send', () => state.tapControl(_Control.send)),
    ];
  };
}

final _fill = Paint();
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _plain = Paint()..style = PaintingStyle.stroke;
final _rim = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = _K.rimWidth
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, _K.rimBlur);
final _shadow = Paint()
  ..color = const Color(0x80000000)
  ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);

/// The grid of dots behind the composer, from the glows' canvas origin.
final Path _dots = () {
  final path = Path();
  const step = 13.0;
  for (var y = step / 2; y < _K.height + _K.bleed * 2; y += step) {
    for (var x = step / 2; x < _K.width + _K.bleed * 2; x += step) {
      path.addOval(Rect.fromCircle(center: Offset(x, y), radius: 1));
    }
  }
  return path;
}();

class _ComposerPainter extends CustomPainter {
  _ComposerPainter(this.state, Listenable frame) : super(repaint: frame);
  final ModeSwitcherInputState state;

  @override
  void paint(Canvas canvas, Size size) {
    final m = state.shown;
    final now = state.clock;
    final reduced = state.reducedMotion;
    final l = _Layout(size, m, now);
    _aura(canvas, l, m, now, reduced);
    _field(canvas, l, m, now, reduced);
    _toolbar(canvas, l, m, now, reduced);
    _menu(canvas, l, m, now, reduced);
  }

  // MARK: aura

  void _aura(
    Canvas canvas,
    _Layout l,
    ModeSwitcherInputModel m,
    double now,
    bool reduced,
  ) {
    final time = state.glowTime;
    final (warm, cool) = m.tints(now);
    final box = l.box;
    final shape = RRect.fromRectAndRadius(
      box,
      const Radius.circular(_K.radius),
    );
    const tau = 2 * math.pi;
    final breath = .5 + .5 * math.sin(time * tau / _K.breathPeriod);
    final sway = math.sin(time * tau / _K.swayPeriod);
    final bob = math.cos(time * tau / _K.breathPeriod);
    final origin = box.topLeft - const Offset(_K.bleed, _K.bleed);
    for (var i = 0; i < 2; i++) {
      final center = i == 0
          ? Offset(box.left + 30 + 8 * sway, box.top + 16 + 5 * bob)
          : Offset(box.right - 30 - 8 * sway, box.bottom - 16 - 5 * bob);
      final radius = i == 0
          ? 128 * (.94 + .12 * breath)
          : 138 * (1.06 - .12 * breath);
      final tint = i == 0 ? warm : cool;
      final strength = i == 0 ? .6 + .2 * breath : .8 - .2 * breath;
      _fill.shader = ui.Gradient.radial(
        center,
        radius,
        [tint.color(strength), tint.color(strength * .38), tint.color(0)],
        const [0, .42, 1],
      );
      canvas.drawCircle(center, radius, _fill);
      // A grid of dots shows only where a glow falls on it.
      final pale = tint.pale;
      _fill.shader = ui.Gradient.radial(
        center - origin,
        radius,
        [pale.color(.55 * strength), pale.color(0)],
        const [0, .85],
      );
      canvas
        ..save()
        ..translate(origin.dx, origin.dy)
        ..drawPath(_dots, _fill)
        ..restore();
    }
    _fill.shader = null;

    // The two ends of the box are rimmed with light, as if the glows sat right behind it.
    final start = Offset(box.left, box.center.dy);
    final end = Offset(box.right, box.center.dy);
    _rim.shader = ui.Gradient.linear(
      start,
      end,
      [warm.color(.95), warm.color(0), cool.color(0), cool.color(.95)],
      const [0, .42, .58, 1],
    );
    canvas.drawRRect(shape, _rim);
    _fill.color = rgb(0x07080C);
    canvas.drawRRect(shape, _fill);
    _plain
      ..strokeWidth = 1
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        start,
        end,
        [warm.color(), rgb(0xD9D4E6, .55), cool.color()],
        const [0, .5, 1],
      );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        box.deflate(.5),
        const Radius.circular(_K.radius - .5),
      ),
      _plain,
    );
    _plain.shader = null;

    // After a send a light runs once around the border, from the send button and back to it.
    final run = m.lap.at(now);
    if (run <= 0 || run >= 1 || reduced) return;
    final angle = (_K.lapStart + 360 * run) * math.pi / 180;
    final c = box.center;
    final rotation = Float64List(16)
      ..[0] = math.cos(angle)
      ..[1] = math.sin(angle)
      ..[4] = -math.sin(angle)
      ..[5] = math.cos(angle)
      ..[10] = 1
      ..[15] = 1;
    rotation
      ..[12] = c.dx - rotation[0] * c.dx - rotation[4] * c.dy
      ..[13] = c.dy - rotation[1] * c.dx - rotation[5] * c.dy;
    final glint = ui.Gradient.sweep(
      c,
      const [
        Color(0x00FFFFFF),
        Color(0x00FFFFFF),
        Color(0x8CFFFFFF),
        Color(0xFFFFFFFF),
      ],
      const [0, .7, .93, 1],
      TileMode.clamp,
      0,
      2 * math.pi,
      rotation,
    );
    final light = math.min(1.0, math.min(run, 1 - run) * 5);
    _plain
      ..shader = glint
      ..strokeWidth = 5
      ..color = Color.fromRGBO(255, 255, 255, light * .25);
    canvas.drawRRect(shape, _plain);
    _plain
      ..strokeWidth = 1.5
      ..color = Color.fromRGBO(255, 255, 255, light);
    canvas.drawRRect(shape, _plain);
    _plain
      ..shader = null
      ..color = const Color(0xFFFFFFFF);
  }

  // MARK: field

  void _field(
    Canvas canvas,
    _Layout l,
    ModeSwitcherInputModel m,
    double now,
    bool reduced,
  ) {
    final f = l.field;
    final p = clamp01(m.placeholder.at(now));
    if (p > 0) {
      final painter = textPainter(
        state.widget.placeholder,
        typeStyle(15, _C.placeholder),
        maxLines: 1,
      );
      paintGroup(
        canvas,
        f.inflate(4),
        p,
        () => painter.paint(
          canvas,
          Offset(f.left, f.center.dy - painter.height / 2),
        ),
      );
    }
    final text = typeStyle(15, _C.ink);
    if (m.playing && m.engaged) {
      final mirror = m.draft.endsWith(' ')
          ? '${m.draft.substring(0, m.draft.length - 1)} '
          : m.draft;
      var x = f.left;
      if (mirror.isNotEmpty) {
        final painter = textPainter(mirror, text, maxLines: 1);
        painter.paint(canvas, Offset(x, f.center.dy - painter.height / 2));
        x += painter.width;
      }
      if (m.caretOn(now)) {
        _fill.color = _C.ink;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + 1, f.center.dy - 9, 2, 18),
            const Radius.circular(1),
          ),
          _fill,
        );
      }
    }
    final g = clamp01(m.ghostGone.at(now));
    if (g < 1 && m.ghost.isNotEmpty) {
      final painter = textPainter(m.ghost, text, maxLines: 1);
      final dy = reduced ? 0.0 : -12 * g;
      paintGroup(
        canvas,
        f.inflate(16),
        1 - g,
        () => painter.paint(
          canvas,
          Offset(f.left, f.center.dy - painter.height / 2 + dy),
        ),
      );
    }
  }

  // MARK: toolbar

  void _glyph(
    Canvas canvas,
    String d,
    Offset at,
    Color color, {
    double rotation = 0,
    double size = 16,
  }) {
    _stroke
      ..color = color
      ..strokeWidth = 1.4;
    canvas
      ..save()
      ..translate(at.dx, at.dy);
    if (rotation != 0) {
      canvas
        ..translate(size / 2, size / 2)
        ..rotate(rotation)
        ..translate(-size / 2, -size / 2);
    }
    canvas
      ..drawPath(_G.path(d), _stroke)
      ..restore();
  }

  void _chip(Canvas canvas, Rect r) {
    final shape = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    _fill.color = _C.chip;
    canvas.drawRRect(shape, _fill);
    _plain
      ..strokeWidth = 1
      ..color = _C.edge;
    canvas.drawRRect(shape.deflate(.5), _plain);
  }

  /// A pill's label: the names stand one above the other and the strip rolls to the one in use.
  void _roll(
    Canvas canvas,
    List<String> labels,
    double index,
    Offset at,
    double width,
  ) {
    final style = ModeSwitcherInputState._labelStyle;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(at.dx, at.dy, width, _K.rollHeight));
    final first = math.max(0, index.floor() - 1);
    final last = math.min(labels.length - 1, index.ceil() + 1);
    for (var i = first; i <= last; i++) {
      final painter = textPainter(labels[i], style, maxLines: 1);
      final top = at.dy + (i - index) * _K.rollHeight;
      painter.paint(
        canvas,
        Offset(at.dx, top + (_K.rollHeight - painter.height) / 2),
      );
    }
    canvas.restore();
  }

  void _pressed(
    Canvas canvas,
    Rect r,
    ModeSwitcherInputModel m,
    _Control c,
    double now,
    void Function() draw,
  ) {
    final down = m.presses[c.index].at(now);
    paintAbout(canvas, r.center, draw, scale: 1 - .06 * down);
  }

  void _toolbar(
    Canvas canvas,
    _Layout l,
    ModeSwitcherInputModel m,
    double now,
    bool reduced,
  ) {
    final w = state.widget;
    _pressed(canvas, l.add, m, _Control.add, now, () {
      _chip(canvas, l.add);
      _glyph(canvas, _G.plus, l.add.center - const Offset(8, 8), _C.label);
    });

    final tone = l.tone;
    _pressed(canvas, tone, m, _Control.tone, now, () {
      _chip(canvas, tone);
      _glyph(canvas, _G.feather, Offset(tone.left + 8, tone.top + 8), _C.label);
      if (w.tones.isNotEmpty) {
        _roll(
          canvas,
          w.tones,
          m.toneRoll.at(now),
          Offset(tone.left + 26, tone.top + 6),
          l.toneWidth,
        );
      }
      _glyph(
        canvas,
        _G.chevron,
        Offset(tone.left + 30 + l.toneWidth, tone.top + 10),
        _C.label,
        size: 10,
      );
    });

    final mode = l.mode;
    _pressed(canvas, mode, m, _Control.mode, now, () {
      _chip(canvas, mode);
      // The icon rolls with the label, one mode above the other.
      final index = m.roll.at(now);
      final icons = Rect.fromLTWH(mode.left + 8, mode.top + 6, 16, 18);
      canvas
        ..save()
        ..clipRect(icons);
      for (var i = 0; i < w.modes.length; i++) {
        final top = icons.top + (i - index) * _K.rollHeight;
        if (top > icons.bottom || top + _K.rollHeight < icons.top) continue;
        _glyph(
          canvas,
          _G.mode(w.modes[i].icon),
          Offset(icons.left, top + 1),
          _C.label,
        );
      }
      canvas.restore();
      _roll(
        canvas,
        [for (final x in w.modes) x.short],
        index,
        Offset(mode.left + 28, mode.top + 6),
        l.modeWidth,
      );
      _glyph(
        canvas,
        _G.chevron,
        Offset(mode.left + 32 + l.modeWidth, mode.top + 10),
        _C.label,
        size: 10,
        rotation: math.pi * m.chevron.at(now),
      );
    });

    _pressed(canvas, l.voice, m, _Control.voice, now, () {
      _chip(canvas, l.voice);
      _glyph(canvas, _G.wave, l.voice.center - const Offset(8, 8), _C.label);
    });

    final send = l.send;
    _pressed(canvas, send, m, _Control.send, now, () {
      _fill.shader = ui.Gradient.linear(send.topLeft, send.bottomRight, [
        rgb(0x7B4DFF),
        rgb(0xFF7A59),
      ]);
      canvas.drawOval(send, _fill);
      _fill
        ..shader = null
        ..color = _C.white;
      canvas
        ..save()
        ..translate(send.center.dx - 8, send.center.dy - 8)
        ..drawPath(_G.path(_G.plane), _fill)
        ..restore();
    });
  }

  // MARK: menu

  void _menu(
    Canvas canvas,
    _Layout l,
    ModeSwitcherInputModel m,
    double now,
    bool reduced,
  ) {
    final p = m.panel.at(now);
    final opacity = clamp01(p);
    if (opacity <= 0) return;
    final w = state.widget;
    final scale = reduced ? 1.0 : .86 + .14 * p;
    final dy = reduced ? 0.0 : -6 * (1 - p);
    final menu = l.menu;
    paintGroup(canvas, menu.inflate(40), opacity, () {
      canvas
        ..save()
        ..translate(menu.left, menu.top + dy)
        ..scale(scale)
        ..translate(-menu.left, -menu.top);
      final shape = RRect.fromRectAndRadius(menu, const Radius.circular(12));
      canvas.drawRRect(shape.shift(const Offset(0, 10)), _shadow);
      _fill.color = rgb(0x14161D);
      canvas.drawRRect(shape, _fill);
      for (var i = 0; i < w.modes.length; i++) {
        final row = l.row(i);
        final enter = clamp01(m.rowIn[i].at(now));
        if (enter <= 0) continue;
        final rowDy = reduced ? 0.0 : 6 * (1 - enter);
        final down = clamp01(m.rowDown[i].at(now));
        final current = i == m.mode && m.heldRow == null;
        final bright = i == m.mode || i == m.heldRow;
        paintGroup(canvas, row.inflate(2).shift(Offset(0, rowDy)), enter, () {
          final r = row.shift(Offset(0, rowDy));
          final bg = current ? 1.0 : down;
          if (bg > 0) {
            _fill.color = Color.lerp(
              rgb(0x1E212B),
              rgb(0x262A36),
              down,
            )!.withValues(alpha: bg);
            canvas.drawRRect(
              RRect.fromRectAndRadius(r, const Radius.circular(8)),
              _fill,
            );
          }
          final ink = bright ? _C.white : _C.row;
          _glyph(
            canvas,
            _G.mode(w.modes[i].icon),
            Offset(r.left + 8, r.center.dy - 8),
            ink,
          );
          final painter = textPainter(
            w.modes[i].label,
            typeStyle(14, ink),
            maxLines: 1,
          );
          painter.paint(
            canvas,
            Offset(r.left + 32, r.center.dy - painter.height / 2),
          );
          if (i == m.mode) {
            _glyph(
              canvas,
              _G.check,
              Offset(r.right - 8 - 16, r.center.dy - 8),
              ink,
            );
          }
        });
      }
      _plain
        ..strokeWidth = 1
        ..color = _C.edge;
      canvas
        ..drawRRect(shape.deflate(.5), _plain)
        ..restore();
    });
  }

  @override
  bool shouldRepaint(_ComposerPainter old) => old.state != state;
}
