import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = GlowBorderChatbarMetrics;

abstract final class _P {
  static final fieldTop = rgb(0x242424);
  static final fieldBottom = rgb(0x1E1E1E);
  static final rim = rgb(0x3D3547);
  static final lead = rgb(0x8A8A8A);
  static final placeholder = rgb(0x6E6E6E);
  static final chip = rgb(0x1C1C1C);
  static final chipInk = rgb(0x7A7A7A);
  static final sendIdle = rgb(0xFFFFFF, .14);
  static final sendIdleInk = rgb(0xFFFFFF, .55);
  static final lilac = rgb(0xD9A8FF);
  static final pink = rgb(0xFF7AD9);
  static final violet = rgb(0xA855F7);
  static const white = Color(0xFFFFFFFF);
}

/// Dark assistant chat bar whose border is alive: a white hot spot with pink and violet tails keeps
/// travelling around the rounded field, the whole border flares when a prompt starts, and the light
/// runs a faster, brighter lap after it is sent. The model picker sits inside the placeholder
/// sentence, the mic gives way to the send button once there is text, and the chips fill the field.
class GlowBorderChatbar extends StatefulWidget {
  const GlowBorderChatbar({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.greeting = 'Hi Alex',
    this.title = 'What’s the opening move?',
    this.lead = 'Ask',
    this.placeholder = 'anything...',
    this.models = const ['Swift', 'Balanced', 'Deep'],
    this.chips = const [
      'Create image',
      'Compose music',
      'Help me learn',
      'Boost my day',
    ],
    this.prompt = 'Plan a weekend in Lisbon',
    this.backdrop = const Color(0xFF000000),
    this.onSend,
    this.onModelChange,
    this.onChip,
  });

  /// Types [prompt], sends it and starts over, without ever opening the keyboard.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [GlowBorderChatbarMetrics.loop]).
  final double? previewTime;
  final String greeting, title, lead, placeholder, prompt;
  final List<String> models, chips;

  /// Colour behind the bar: the chip row fades into it at its right end.
  final Color backdrop;
  final ValueChanged<String>? onSend, onModelChange, onChip;

  @override
  State<GlowBorderChatbar> createState() => GlowBorderChatbarState();
}

class GlowBorderChatbarState extends State<GlowBorderChatbar>
    with SingleTickerProviderStateMixin, EngineClock {
  late GlowBorderChatbarModel model = GlowBorderChatbarModel(widget.prompt);
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt;
  bool _started = false;

  int modelIndex = 0, _prevModel = 0;
  double _modelAt = -1e9;

  GlowBorderChatbarModel? _preview;
  double? _previewAt;

  bool get auto => widget.autoPlay && !reducedMotion;

  GlowBorderChatbarModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = GlowBorderChatbarModel.at(widget.prompt, p)
        ..reduced = reducedMotion;
    }
    return _preview!;
  }

  double get clock => widget.previewTime == null ? now : _previewAt ?? 0;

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
      model.reduced = reducedMotion;
      if (auto) _play();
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
  void didUpdateWidget(GlowBorderChatbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      auto ? _play() : _stop();
    }
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    _preview = null;
    if (!auto) _stop();
    _frame.value++;
  }

  void _play() {
    model.playing = true;
    _loopStart = now;
    _loopT = 0;
    wake();
  }

  void _stop() {
    model
      ..playing = false
      ..setScriptPress(false, now);
  }

  /// Any touch stops the script; it comes back a few seconds after the last one.
  void touch() {
    _stop();
    _resumeAt = auto ? now + _K.resumeAfter : null;
    wake();
  }

  void _focusChanged() {
    // A tap on the field takes it over from the script and starts from empty.
    if (focus.hasFocus && model.playing) _write('');
    touch();
  }

  String _shownText = '';
  void _textChanged() {
    if (field.text == _shownText) return;
    _shownText = field.text;
    model.write(field.text, now);
    _frame.value++;
    wake();
  }

  /// Writes the field from outside (the script, a chip, a send).
  void _write(String value) {
    _shownText = value;
    if (field.text != value) {
      field.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    model.write(value, now);
  }

  @override
  bool get moving =>
      widget.previewTime == null && !reducedMotion ||
      _resumeAt != null ||
      !model.settled(now);

  @override
  void onTick(double now, double dt) {
    if (model.playing) {
      var t = now - _loopStart;
      while (t >= _K.loop) {
        _playBetween(_loopT, _K.loop);
        _loopStart += _K.loop;
        _loopT = 0;
        t -= _K.loop;
      }
      _playBetween(_loopT, t);
      _loopT = t;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (!focus.hasFocus && auto) {
        _write('');
        _play();
      }
    }
    _frame.value++;
  }

  /// The script's moments, mirrored into the real field so a take-over starts from what it shows.
  void _playBetween(double from, double to) {
    final before = model.draft;
    model.playBetween(from, to, _loopStart);
    if (model.draft != before) {
      _shownText = model.draft;
      field.value = TextEditingValue(
        text: model.draft,
        selection: TextSelection.collapsed(offset: model.draft.length),
      );
    }
  }

  void send() {
    final sent = field.text;
    if (sent.isEmpty) return;
    touch();
    model.submit(now);
    _write('');
    focus.unfocus();
    widget.onSend?.call(sent);
    _frame.value++;
  }

  void nextModel() {
    if (widget.models.isEmpty) return;
    touch();
    _prevModel = modelIndex;
    modelIndex = (modelIndex + 1) % widget.models.length;
    _modelAt = now;
    widget.onModelChange?.call(widget.models[modelIndex]);
    _frame.value++;
  }

  void pickChip(String chip) {
    touch();
    _write(chip);
    widget.onChip?.call(chip);
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _frame,
    builder: (context, _) {
      final m = shown, t = clock;
      return SizedBox(
        width: _K.width,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: _K.inset),
              child: SizedBox(
                height: 24,
                child: Row(
                  children: [
                    const CustomPaint(size: Size(20, 20), painter: _Mark()),
                    const SizedBox(width: 8),
                    Text(
                      widget.greeting,
                      maxLines: 1,
                      style: typeStyle(17, _P.white),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: _K.inset, top: 6),
              child: SizedBox(
                height: 30,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    softWrap: false,
                    style: typeStyle(
                      24,
                      _P.white,
                      weight: FontWeight.w500,
                      kerning: -.3,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _bar(m, t),
            const SizedBox(height: 12),
            _chipRow(),
          ],
        ),
      );
    },
  );

  Widget _bar(GlowBorderChatbarModel m, double t) {
    final a = m.armed.at(t);
    final reduced = reducedMotion;
    return SizedBox(
      width: _K.width,
      height: _K.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -_K.bleed,
            top: -_K.bleed,
            width: _K.width + 2 * _K.bleed,
            height: _K.height + 2 * _K.bleed,
            child: IgnorePointer(
              child: CustomPaint(
                painter: _Border(m.laps(t), _flare(m, t), _boost(m, t)),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 14,
            height: 24,
            child: Row(
              children: [
                Text(widget.lead, style: typeStyle(15, _P.lead)),
                const SizedBox(width: 6),
                _picker(t),
                const SizedBox(width: 8),
                Expanded(child: _input(m, t)),
              ],
            ),
          ),
          Positioned(
            left: 9,
            top: _K.height - 10 - 33,
            child: Row(
              children: [
                _Press(
                  scale: .9,
                  label: 'Attach',
                  onTap: () {},
                  child: const _Icon(_Glyph.plus),
                ),
                const SizedBox(width: 2),
                _Press(
                  scale: .9,
                  label: 'Tools',
                  onTap: () {},
                  child: const _Icon(_Glyph.sliders),
                ),
              ],
            ),
          ),
          Positioned(
            left: _K.width - 10 - _K.send - 6 - 32,
            top: _K.height - 10 - 33,
            child: IgnorePointer(
              ignoring: m.hasText,
              child: Opacity(
                opacity: clamp01(1 - a),
                child: Transform.translate(
                  offset: Offset(reduced ? 0 : 12 * a, 0),
                  child: Transform.scale(
                    scale: 1 - .4 * a,
                    child: _Press(
                      scale: .9,
                      label: 'Dictate',
                      onTap: () {},
                      child: const _Icon(_Glyph.mic),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: _K.width - 10 - _K.send,
            top: _K.height - 10 - _K.send,
            child: Transform.scale(
              scale: 1 - .1 * m.scriptPress.at(t),
              child: _Press(
                scale: .9,
                label: 'Send',
                onTap: send,
                child: SizedBox.square(
                  dimension: _K.send,
                  child: CustomPaint(painter: _SendButton(a)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  double _flare(GlowBorderChatbarModel m, double t) =>
      _K.envelope(t - m.flareAt, .16, .45, .8);
  double _boost(GlowBorderChatbarModel m, double t) =>
      _K.envelope(t - m.boostAt, .25, .9, .45);

  Widget _picker(double t) {
    final names = widget.models;
    final name = names.isEmpty ? '' : names[modelIndex % names.length];
    final p = easeOutStrong.transform(segment(t, _modelAt, _modelAt + .18));
    final style = typeStyle(15, _P.white, weight: FontWeight.w600);
    Widget label(String text, double dy, double opacity) => Opacity(
      opacity: clamp01(opacity),
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      ),
    );
    final reduced = reducedMotion;
    return _Press(
      scale: .96,
      label: 'Model: $name',
      onTap: nextModel,
      child: SizedBox(
        height: 24,
        child: ClipRect(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (p < 1 && names.isNotEmpty)
                    label(
                      names[_prevModel % names.length],
                      reduced ? 0 : -24 * p,
                      1 - p,
                    ),
                  label(name, reduced ? 0 : 24 * (1 - p), p < 1 ? p : 1),
                ],
              ),
              const SizedBox(width: 3),
              const _Icon(_Glyph.chevron, size: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input(GlowBorderChatbarModel m, double t) {
    final text = typeStyle(15, _P.white);
    final sent = clamp01((t - m.sentAt) / _K.ghostSeconds);
    final out = 1 - math.pow(1 - sent, 3).toDouble();
    final playing = m.playing;
    return ClipRect(
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          IgnorePointer(
            child: Opacity(
              opacity: clamp01(m.placeholder.at(t)),
              child: Text(
                widget.placeholder,
                maxLines: 1,
                softWrap: false,
                style: text.copyWith(color: _P.placeholder),
              ),
            ),
          ),
          Semantics(
            label:
                '${widget.lead} ${widget.models.isEmpty ? '' : widget.models[modelIndex]} ${widget.placeholder}',
            textField: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: focus.requestFocus,
              child: EditableText(
                controller: field,
                focusNode: focus,
                maxLines: 1,
                // While the script types, the letters are drawn by the row below, with its caret.
                style: playing || widget.previewTime != null
                    ? text.copyWith(color: const Color(0x00000000))
                    : text,
                cursorColor: _P.lilac,
                backgroundCursorColor: _P.lead,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => send(),
              ),
            ),
          ),
          IgnorePointer(
            child: ExcludeSemantics(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  if (out < 1 && m.ghost.isNotEmpty)
                    Opacity(
                      opacity: 1 - out,
                      child: Transform.translate(
                        offset: Offset(0, reducedMotion ? 0 : -10 * out),
                        child: Text(
                          m.ghost,
                          maxLines: 1,
                          softWrap: false,
                          style: text,
                        ),
                      ),
                    ),
                  if (playing && m.hasText)
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            m.draft,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.clip,
                            style: text,
                          ),
                        ),
                        const SizedBox(width: 1),
                        Opacity(
                          opacity: _K.caretOpacity(t - m.keyAt),
                          child: Container(
                            width: 2,
                            height: 18,
                            decoration: BoxDecoration(
                              color: _P.lilac,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipRow() => SizedBox(
    width: _K.width,
    height: 36,
    child: Stack(
      children: [
        ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(right: _K.fade),
          children: [
            for (final (i, chip) in widget.chips.indexed) ...[
              if (i > 0) const SizedBox(width: 10),
              _Press(
                scale: .96,
                label: chip,
                onTap: () => pickChip(chip),
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: _P.chip,
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    chip,
                    maxLines: 1,
                    style: typeStyle(14, _P.chipInk),
                  ),
                ),
              ),
            ],
          ],
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: _K.fade,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    widget.backdrop.withValues(alpha: 0),
                    widget.backdrop,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Press extends StatefulWidget {
  const _Press({
    required this.scale,
    required this.label,
    required this.onTap,
    required this.child,
  });
  final double scale;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  void _set(bool v) {
    if (_down == v) return;
    if (v) HapticFeedback.lightImpact();
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 130),
        curve: easeOutStrong,
        child: widget.child,
      ),
    ),
  );
}

enum _Glyph { plus, sliders, mic, chevron }

class _Icon extends StatelessWidget {
  const _Icon(this.glyph, {this.size = 32});
  final _Glyph glyph;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _IconPainter(glyph)),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.glyph);
  final _Glyph glyph;

  static final _plus = Path()
    ..moveTo(9, 3.5)
    ..lineTo(9, 14.5)
    ..moveTo(3.5, 9)
    ..lineTo(14.5, 9);
  static final _sliders = Path()
    ..moveTo(3, 6)
    ..lineTo(8.2, 6)
    ..addOval(const Rect.fromLTWH(8.6, 3.9, 4.2, 4.2))
    ..moveTo(13.2, 6)
    ..lineTo(15, 6)
    ..moveTo(3, 12)
    ..lineTo(4.8, 12)
    ..addOval(const Rect.fromLTWH(5.2, 9.9, 4.2, 4.2))
    ..moveTo(9.8, 12)
    ..lineTo(15, 12);
  static final _micArc = Path()
    ..addArc(
      Rect.fromCircle(center: const Offset(9, 8.6), radius: 4.8),
      0,
      math.pi,
    )
    ..moveTo(9, 13.4)
    ..lineTo(9, 16);
  static final _chevron = Path()
    ..moveTo(2, 3.5)
    ..lineTo(5, 6.5)
    ..lineTo(8, 3.5);

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _P.white;
    if (glyph == _Glyph.chevron) {
      canvas.drawPath(_chevron, stroke..strokeWidth = 1.7);
      return;
    }
    canvas
      ..save()
      ..translate((size.width - 18) / 2, (size.height - 18) / 2);
    switch (glyph) {
      case _Glyph.plus:
        canvas.drawPath(_plus, stroke..strokeWidth = 1.7);
      case _Glyph.sliders:
        canvas.drawPath(_sliders, stroke..strokeWidth = 1.5);
      case _Glyph.mic:
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(6.4, 2, 5.2, 8.6),
              const Radius.circular(2.6),
            ),
            Paint()..color = _P.white,
          )
          ..drawPath(_micArc, stroke..strokeWidth = 1.5);
      case _Glyph.chevron:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) => oldDelegate.glyph != glyph;
}

/// The four-point mark beside the greeting.
class _Mark extends CustomPainter {
  const _Mark();

  static final _path = Path()
    ..moveTo(10, 0)
    ..cubicTo(10.9, 6, 14, 9.1, 20, 10)
    ..cubicTo(14, 10.9, 10.9, 14, 10, 20)
    ..cubicTo(9.1, 14, 6, 10.9, 0, 10)
    ..cubicTo(6, 9.1, 9.1, 6, 10, 0)
    ..close();

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _path,
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(20, 20), [
        _P.lilac,
        _P.violet,
      ]),
  );

  @override
  bool shouldRepaint(_Mark oldDelegate) => false;
}

class _SendButton extends CustomPainter {
  _SendButton(this.armed);
  final double armed;

  static final _arrow = Path()
    ..moveTo(9, 15.5)
    ..lineTo(9, 2.5)
    ..moveTo(3.8, 7.7)
    ..lineTo(9, 2.5)
    ..lineTo(14.2, 7.7);

  void _arrowIn(Canvas c, Color color) {
    c
      ..save()
      ..translate(_K.send / 2 - 9, _K.send / 2 - 9)
      ..drawPath(
        _arrow,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.1
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    const c = Offset(_K.send / 2, _K.send / 2);
    canvas.drawCircle(c, _K.send / 2, Paint()..color = _P.sendIdle);
    _arrowIn(canvas, _P.sendIdleInk);
    final o = clamp01(armed);
    if (o <= .001) return;
    canvas
      ..saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, o))
      ..translate(c.dx, c.dy)
      ..scale(.6 + .4 * armed)
      ..translate(-c.dx, -c.dy)
      ..drawCircle(c, _K.send / 2, Paint()..color = _P.white);
    _arrowIn(canvas, const Color(0xFF000000));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SendButton oldDelegate) => oldDelegate.armed != armed;
}

/// The field and its travelling light. The conic gradient lives in a space stretched sideways (so
/// its streaks keep a similar length on the long and short edges); each stroke is a ring clip of
/// two rounded rectangles with the gradient painted through it.
class _Border extends CustomPainter {
  _Border(this.laps, this.flare, this.boost);
  final double laps, flare, boost;

  static const _b = _K.bleed;
  static final _rect = const Rect.fromLTWH(_b, _b, _K.width, _K.height);
  static final _edge = RRect.fromRectAndRadius(
    _rect,
    const Radius.circular(_K.radius),
  );
  static final _fill = Paint()
    ..shader = ui.Gradient.linear(
      Offset(0, _rect.top),
      Offset(0, _rect.bottom),
      [_P.fieldTop, _P.fieldBottom],
    );
  static final _veil = Paint()
    ..shader =
        ui.Gradient.linear(Offset(0, _rect.top), Offset(0, _rect.bottom), [
          _P.fieldTop.withValues(alpha: _K.veil),
          _P.fieldBottom.withValues(alpha: _K.veil),
        ]);

  /// The ring a stroke of [width] centred on the outline [inset] in from the field's edge covers.
  static Path _ring(double inset, double width) {
    final mid = _rect.deflate(inset);
    final r = _K.radius - inset;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(
        RRect.fromRectAndRadius(
          mid.inflate(width / 2),
          Radius.circular(r + width / 2),
        ),
      )
      ..addRRect(
        RRect.fromRectAndRadius(
          mid.deflate(width / 2),
          Radius.circular(math.max(0, r - width / 2)),
        ),
      );
  }

  static final _edge5 = _ring(0, 5), _edge9 = _ring(0, 9), _rim2 = _ring(1, 2);

  // Conic stops run clockwise from 3 o'clock. The hot spot sits at 0.5 with a short lilac nose
  // ahead of it and a long pink and violet tail behind; a dimmer pink streak runs opposite.
  static final _light = ui.Gradient.sweep(
    Offset.zero,
    [
      _P.pink,
      _P.violet.withValues(alpha: .55),
      _P.violet.withValues(alpha: 0),
      _P.violet.withValues(alpha: 0),
      _P.violet.withValues(alpha: .7),
      _P.pink,
      _P.white,
      _P.white,
      _P.lilac,
      _P.violet.withValues(alpha: 0),
      _P.violet.withValues(alpha: 0),
      _P.violet.withValues(alpha: .5),
      _P.pink,
    ],
    const [0, .025, .06, .33, .37, .43, .475, .505, .525, .56, .88, .93, 1],
  );
  static final _lightPaint = Paint()..shader = _light;
  static final _layer = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;

  void _lit(Canvas c, Path ring) {
    final centre = _rect.center;
    c
      ..save()
      ..clipPath(ring)
      ..translate(centre.dx, centre.dy)
      ..scale(_K.stretch, 1)
      ..rotate(_K.angleAt(laps) - math.pi)
      ..drawCircle(Offset.zero, 400, _lightPaint)
      ..restore();
  }

  void _blurred(Canvas c, double opacity, double sigma, void Function() draw) {
    if (opacity <= .001) return;
    c.saveLayer(
      _rect.inflate(_b),
      _layer
        ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0))
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.decal,
        ),
    );
    draw();
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(_edge, _fill);
    // The blurs are filters (applied after shading), so the bloom follows the border instead of
    // smearing into an angular wedge.
    _blurred(canvas, .85, 7, () => _lit(canvas, _edge5));
    if (boost > 0) _blurred(canvas, boost, 14, () => _lit(canvas, _edge9));
    if (flare > 0) {
      _blurred(
        canvas,
        flare * .8,
        16,
        () => canvas.drawRRect(
          _edge,
          _stroke
            ..strokeWidth = 10
            ..color = _P.violet,
        ),
      );
      _blurred(
        canvas,
        flare,
        6,
        () => canvas.drawRRect(
          _edge,
          _stroke
            ..strokeWidth = 5
            ..color = _P.lilac,
        ),
      );
    }
    // A veil of the field's own colour keeps the bloom that spills inwards quieter than outside.
    canvas
      ..drawRRect(_edge, _veil)
      ..drawRRect(
        _edge.deflate(.75),
        _stroke
          ..strokeWidth = 1.5
          ..color = _P.rim,
      );
    _lit(canvas, _rim2);
    if (flare > 0) {
      canvas.drawRRect(
        _edge.deflate(1),
        _stroke
          ..strokeWidth = 2
          ..color = Color.fromRGBO(255, 255, 255, flare.clamp(0.0, 1.0)),
      );
    }
  }

  @override
  bool shouldRepaint(_Border oldDelegate) =>
      oldDelegate.laps != laps ||
      oldDelegate.flare != flare ||
      oldDelegate.boost != boost;
}
