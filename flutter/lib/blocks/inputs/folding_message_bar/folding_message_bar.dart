import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

typedef _K = FoldingMessageBarMetrics;

abstract final class _C {
  static final caret = rgb(0x5FDBE8);
  static final tool = rgb(0xD5E3E3);
  static final teal = rgb(0x17B6C5);
  static const white = Color(0xFFFFFFFF);
}

/// Chat composer on a teal panel. While a message is written its three attachment tools fold away
/// to the right and the microphone turns into a send plane; sending lifts the text out of the field
/// as a white bubble that grows from the composer's top-right corner, and the tools unfold again.
class FoldingMessageBar extends StatefulWidget {
  const FoldingMessageBar({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.placeholder = 'Message...',
    this.script = 'Here is my order ID 1209475822',
    this.senderName = 'Customer Service',
    this.message = 'Can you send me your order ID so I can check right away?',
    this.time = '09:52 PM',
    this.ownName = 'You',
    this.onSend,
    this.onMic,
  });

  /// Writes and sends [script] by itself in a loop, without the keyboard, until the field is tapped.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [FoldingMessageBarMetrics.loop]).
  final double? previewTime;
  final String placeholder, script, senderName, message, time, ownName;
  final ValueChanged<String>? onSend;
  final VoidCallback? onMic;

  @override
  State<FoldingMessageBar> createState() => FoldingMessageBarState();
}

class FoldingMessageBarState extends State<FoldingMessageBar>
    with SingleTickerProviderStateMixin, EngineClock {
  late FoldingMessageBarModel model = FoldingMessageBarModel(widget.script);
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt, _playAt;
  bool _fingerDown = false;
  FoldingMessageBarModel? _preview;
  double? _previewAt;

  bool get auto => widget.autoPlay && !reducedMotion;

  /// The model drawn and the time it is read at.
  FoldingMessageBarModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = FoldingMessageBarModel.at(widget.script, p)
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
  void dispose() {
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      model.reduced = reducedMotion;
      _setPlaying(auto);
    }
  }

  @override
  void didUpdateWidget(FoldingMessageBar oldWidget) {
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
        ..playing = false
        ..engaged = false
        ..pressed = false
        ..draft = ''
        ..setPressed(false, now)
        ..clearSent(now);
    }
    _syncActive();
  }

  void _syncActive() {
    final active = model.playing
        ? model.engaged
        : focus.hasFocus || field.text.isNotEmpty;
    model.setActive(active, now);
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    if (focus.hasFocus) {
      // A touch on the field ends the script: the field is emptied and the keyboard takes over.
      _resumeAt = null;
      _playAt = null;
      if (model.playing) _setPlaying(false);
    } else if (field.text.isEmpty && auto) {
      // The loop starts over from rest a few seconds after the field is left empty.
      _resumeAt = now + _K.resume;
    }
    _syncActive();
  }

  String _lastText = '';
  void _textChanged() {
    if (field.text == _lastText) return;
    _lastText = field.text;
    _syncActive();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (model.playing ||
          _resumeAt != null ||
          _playAt != null ||
          !model.settled(now));

  @override
  void onTick(double now, double dt) {
    if (model.playing) {
      var t = now - _loopStart;
      while (t >= _K.loop) {
        model.playBetween(_loopT, _K.loop, _loopStart);
        _loopStart += _K.loop;
        _loopT = 0;
        t -= _K.loop;
      }
      model.playBetween(_loopT, t, _loopStart);
      _loopT = t;
      _syncActive();
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (!focus.hasFocus && field.text.isEmpty && auto) {
        model.clearSent(now);
        _playAt = now + .7;
      }
    }
    final play = _playAt;
    if (play != null && now >= play) {
      _playAt = null;
      if (!focus.hasFocus && field.text.isEmpty && auto) _setPlaying(true);
    }
    _frame.value++;
  }

  // MARK: actions

  void tapButton() {
    if (model.playing) return;
    if (field.text.isEmpty) {
      widget.onMic?.call();
    } else {
      submit();
    }
  }

  void submit() {
    final message = field.text.trim();
    if (message.isEmpty) return;
    HapticFeedback.lightImpact();
    widget.onSend?.call(message);
    field.clear();
    model.deliver(message, now);
    _syncActive();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _frame,
    builder: (context, _) => _panel(shown, clock),
  );

  Widget _panel(FoldingMessageBarModel m, double now) {
    final reduced = reducedMotion;
    final lift = -_K.lift * m.lifted.at(now);
    return SizedBox(
      width: _K.panelWidth,
      height: _K.panelHeight,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_K.panelRadius),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [rgb(0x010B0E), rgb(0x00222A), rgb(0x003E4C)],
            ),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_K.panelRadius),
            border: Border.all(color: rgb(0xFFFFFF, .06)),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: _K.margin,
                right: _K.margin + _K.bubbleInset,
                bottom: _K.margin + _K.barHeight + _K.threadGap,
                child: Transform.translate(
                  offset: Offset(0, lift),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: _incoming(),
                  ),
                ),
              ),
              Positioned(
                left: _K.margin + _K.bubbleInset,
                right: _K.margin,
                bottom: _K.margin + _K.barHeight + _K.sentGap,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: _outgoing(m, now, reduced),
                  ),
                ),
              ),
              Positioned(
                left: _K.margin,
                right: _K.margin,
                bottom: _K.margin,
                height: _K.barHeight,
                child: _composer(m, now, reduced),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // MARK: thread

  Widget _incoming() {
    final small = typeStyle(10.5, rgb(0x7F9BA2));
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: _K.avatar,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Avatar(fill: rgb(0xE8F1F2), figure: rgb(0x1C4A52)),
                const SizedBox(width: 8),
                Text(
                  widget.senderName,
                  maxLines: 1,
                  style: typeStyle(12.5, _C.white, weight: FontWeight.w500),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: rgb(0xFFFFFF, .11),
              borderRadius: BorderRadius.circular(_K.bubbleRadius),
              border: Border.all(color: rgb(0xFFFFFF, .06)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                    child: Text(
                      widget.message,
                      textWidthBasis: TextWidthBasis.longestLine,
                      style: typeStyle(13.5, _C.white, lineHeight: 19),
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 14,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CustomPaint(size: Size(10, 10), painter: _Tick()),
                        const SizedBox(width: 5),
                        Text(widget.time, style: small),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _outgoing(FoldingMessageBarModel m, double now, bool reduced) {
    final g = reduced ? 1.0 : m.grown.at(now);
    final bubble = clamp01(m.bubble.at(now)), label = clamp01(m.label.at(now));
    if (bubble <= 0 && label <= 0) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Opacity(
          opacity: label,
          child: SizedBox(
            height: _K.avatar,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.ownName,
                  maxLines: 1,
                  style: typeStyle(12.5, _C.white, weight: FontWeight.w500),
                ),
                const SizedBox(width: 8),
                _Avatar(fill: _C.teal, figure: _C.white),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Opacity(
          opacity: bubble,
          child: Transform.translate(
            offset: Offset(0, _K.sentDrop * (1 - g)),
            child: Transform.scale(
              // It starts small at the composer's top-right corner, behind the bar.
              scale: .3 + .7 * g,
              alignment: Alignment.bottomRight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _C.white,
                  borderRadius: BorderRadius.circular(_K.bubbleRadius),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: 19,
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            m.sent,
                            maxLines: 1,
                            softWrap: false,
                            style: typeStyle(
                              13.5,
                              rgb(0x0C8F9D),
                              weight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 14,
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            widget.time,
                            style: typeStyle(10.5, rgb(0x7CC7D0)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // MARK: composer

  Widget _composer(FoldingMessageBarModel m, double now, bool reduced) {
    final a = m.glyph.at(now);
    final down = m.press.at(now);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: rgb(0x1C454D),
        borderRadius: BorderRadius.circular(_K.barRadius),
        border: Border.all(color: rgb(0xFFFFFF, .07)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_K.barPadding),
        child: Row(
          children: [
            Expanded(child: _field(m, now, reduced)),
            const SizedBox(width: _K.gap),
            Semantics(
              button: true,
              label: m.active ? 'Send' : 'Record a voice message',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => _finger(true),
                onTapUp: (_) => _finger(false),
                onTapCancel: () => _finger(false),
                onTap: tapButton,
                child: Transform.scale(
                  scale: 1 - .1 * down,
                  child: SizedBox.square(
                    dimension: _K.fieldHeight,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: _C.white,
                        borderRadius: BorderRadius.circular(_K.fieldRadius),
                      ),
                      child: CustomPaint(painter: _Glyphs(a, reduced)),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _finger(bool down) {
    if (_fingerDown == down) return;
    _fingerDown = down;
    model.setPressed(down || model.pressed, now);
    _frame.value++;
    wake();
  }

  Widget _field(FoldingMessageBarModel m, double now, bool reduced) {
    final text = typeStyle(14, _C.white);
    final playing =
        m.playing && widget.previewTime == null || widget.previewTime != null;
    final g = clamp01(m.ghostGone.at(now));
    return SizedBox(
      height: _K.fieldHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: rgb(0x375C64),
          borderRadius: BorderRadius.circular(_K.fieldRadius),
        ),
        child: Stack(
          children: [
            Positioned(
              left: _K.textLeft,
              right: 12,
              top: 0,
              bottom: 0,
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  IgnorePointer(
                    child: Opacity(
                      opacity: clamp01(m.placeholder.at(now)),
                      child: Text(
                        widget.placeholder,
                        maxLines: 1,
                        softWrap: false,
                        style: text.copyWith(color: rgb(0xC9DADD)),
                      ),
                    ),
                  ),
                  Semantics(
                    label: widget.placeholder,
                    child: EditableText(
                      controller: field,
                      focusNode: focus,
                      maxLines: 1,
                      // While the script types, the letters are drawn by the row below, with its caret.
                      style: playing
                          ? text.copyWith(color: const Color(0x00000000))
                          : text,
                      cursorColor: _C.caret,
                      backgroundCursorColor: _C.tool,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) {
                        submit();
                        focus.requestFocus();
                      },
                    ),
                  ),
                  if (playing && m.engaged)
                    IgnorePointer(
                      child: ExcludeSemantics(
                        child: Row(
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
                              opacity: m.caretOn(now) ? 1 : 0,
                              child: Container(
                                width: 2,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: _C.caret,
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (g < 1)
                    IgnorePointer(
                      child: ExcludeSemantics(
                        child: Opacity(
                          opacity: 1 - g,
                          child: Transform.translate(
                            offset: Offset(0, reduced ? 0 : -12 * g),
                            child: Text(
                              m.ghost,
                              maxLines: 1,
                              softWrap: false,
                              style: text,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              left: 10,
              top: (_K.fieldHeight - 20) / 2,
              child: Semantics(
                button: true,
                label: 'Emoji',
                child: const CustomPaint(
                  size: Size(20, 20),
                  painter: _Icon(_Glyph.smiley, 1.5),
                ),
              ),
            ),
            for (var i = 0; i < 3; i++)
              Positioned(
                right: 12 + (2 - i) * (20 + _K.toolGap),
                top: (_K.fieldHeight - 20) / 2,
                child: _tool(i, m.tools[i].at(now), reduced, m.active),
              ),
          ],
        ),
      ),
    );
  }

  static const _toolGlyphs = [_Glyph.clip, _Glyph.image, _Glyph.camera];
  static const _toolLabels = ['Attach a file', 'Photo library', 'Camera'];

  Widget _tool(int i, double p, bool reduced, bool active) => IgnorePointer(
    ignoring: active,
    child: Semantics(
      button: true,
      label: _toolLabels[i],
      excludeSemantics: active,
      child: Opacity(
        opacity: clamp01(1 - p),
        child: Transform.translate(
          offset: Offset(reduced ? 0 : _K.foldShift * p, 0),
          child: Transform.scale(
            scale: reduced ? 1 : 1 - .2 * p,
            child: CustomPaint(
              size: const Size(20, 20),
              painter: _Icon(_toolGlyphs[i], 1.5),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Outlines drawn in a 20 pt box (the tick in a 10 pt one), the same strings in the three stacks.
abstract final class _Glyph {
  static const smiley =
      'M 17.6 10 C 17.6 14.2 14.2 17.6 10 17.6 C 5.8 17.6 2.4 14.2 2.4 10 C 2.4 5.8 5.8 2.4 10 2.4 C 14.2 2.4 17.6 5.8 17.6 10 Z M 7.5 8.4 L 7.51 8.4 M 12.5 8.4 L 12.51 8.4 M 13.53 11.95 C 12.89 13.32 11.52 14.2 10 14.2 C 8.48 14.2 7.11 13.32 6.47 11.95';
  static const clip =
      'M 14.6 9.93 L 9.86 14.67 C 8.61 15.92 6.58 15.92 5.33 14.67 C 4.08 13.42 4.08 11.39 5.33 10.14 L 10.85 4.63 C 11.71 3.77 13.1 3.77 13.96 4.63 C 14.82 5.49 14.82 6.88 13.96 7.74 L 8.8 12.9 C 8.33 13.37 7.57 13.37 7.1 12.9 C 6.63 12.43 6.63 11.67 7.1 11.2 L 10.99 7.31';
  static const image =
      'M 5.4 3.6 L 14.6 3.6 C 16.04 3.6 17.2 4.76 17.2 6.2 L 17.2 13.8 C 17.2 15.24 16.04 16.4 14.6 16.4 L 5.4 16.4 C 3.96 16.4 2.8 15.24 2.8 13.8 L 2.8 6.2 C 2.8 4.76 3.96 3.6 5.4 3.6 Z M 8.7 8 C 8.7 8.77 8.07 9.4 7.3 9.4 C 6.53 9.4 5.9 8.77 5.9 8 C 5.9 7.23 6.53 6.6 7.3 6.6 C 8.07 6.6 8.7 7.23 8.7 8 Z M 3.4 14.6 L 7.4 11 L 10.4 13.8 M 9.6 13 L 12.6 10.4 L 16.8 14';
  static const camera =
      'M 4.8 5.6 L 15.2 5.6 C 16.53 5.6 17.6 6.67 17.6 8 L 17.6 14 C 17.6 15.33 16.53 16.4 15.2 16.4 L 4.8 16.4 C 3.47 16.4 2.4 15.33 2.4 14 L 2.4 8 C 2.4 6.67 3.47 5.6 4.8 5.6 Z M 6.9 5.6 L 8 3.8 L 12 3.8 L 13.1 5.6 M 12.9 10.9 C 12.9 12.5 11.6 13.8 10 13.8 C 8.4 13.8 7.1 12.5 7.1 10.9 C 7.1 9.3 8.4 8 10 8 C 11.6 8 12.9 9.3 12.9 10.9 Z';
  static const mic =
      'M 10 2.4 C 11.44 2.4 12.6 3.56 12.6 5 L 12.6 9.2 C 12.6 10.64 11.44 11.8 10 11.8 C 8.56 11.8 7.4 10.64 7.4 9.2 L 7.4 5 C 7.4 3.56 8.56 2.4 10 2.4 Z M 15.2 9.2 C 15.2 12.07 12.87 14.4 10 14.4 C 7.13 14.4 4.8 12.07 4.8 9.2 M 10 14.4 L 10 17.4';
  static const plane =
      'M 4.2 3.9 L 16.8 10 L 4.2 16.1 L 6.4 10 Z M 6.4 10 L 10.8 10';
  static const tick = 'M 2.6 5.2 L 4.4 7 L 7.5 3.2';

  static final _cache = <String, Path>{};

  /// "M x y L x y C x1 y1 x2 y2 x y Z": absolute commands, separated by spaces.
  static Path path(String d) => _cache[d] ??= () {
    final path = Path();
    var command = 'M';
    final n = <double>[];
    for (final token in d.split(' ')) {
      final number = double.tryParse(token);
      if (number == null) {
        command = token;
        n.clear();
        if (command == 'Z') path.close();
        continue;
      }
      n.add(number);
      if (command == 'M' && n.length == 2) path.moveTo(n[0], n[1]);
      if (command == 'L' && n.length == 2) path.lineTo(n[0], n[1]);
      if (command == 'C' && n.length == 6)
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
    }
    return path;
  }();
}

final _strokePaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

class _Icon extends CustomPainter {
  const _Icon(this.d, this.width);
  final String d;
  final double width;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _Glyph.path(d),
    _strokePaint
      ..strokeWidth = width
      ..color = _C.tool,
  );

  @override
  bool shouldRepaint(_Icon oldDelegate) => oldDelegate.d != d;
}

/// The microphone and the plane in the white button: the one going out shrinks and turns away.
class _Glyphs extends CustomPainter {
  _Glyphs(this.a, this.reduced);
  final double a;
  final bool reduced;

  void _one(Canvas canvas, Size size, String d, double shown, double turn) {
    final o = clamp01(shown);
    if (o <= .001) return;
    final c = size.center(Offset.zero);
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    if (!reduced) {
      canvas
        ..rotate((1 - shown) * turn * math.pi / 180)
        ..scale(1 - .5 * (1 - shown));
    }
    canvas.translate(-10, -10);
    final paint = _strokePaint
      ..strokeWidth = 1.7
      ..color = _C.teal.withValues(alpha: o);
    canvas
      ..drawPath(_Glyph.path(d), paint)
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    _one(canvas, size, _Glyph.mic, 1 - a, 30);
    _one(canvas, size, _Glyph.plane, a, -30);
  }

  @override
  bool shouldRepaint(_Glyphs oldDelegate) =>
      oldDelegate.a != a || oldDelegate.reduced != reduced;
}

class _Tick extends CustomPainter {
  const _Tick();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(2.5)),
        Paint()..color = rgb(0x7F9BA2),
      )
      ..drawPath(
        _Glyph.path(_Glyph.tick),
        _strokePaint
          ..strokeWidth = 1.4
          ..color = rgb(0x1B3D44),
      );
  }

  @override
  bool shouldRepaint(_Tick oldDelegate) => false;
}

/// A plain head-and-shoulders figure in a disc.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.fill, required this.figure});
  final Color fill, figure;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(_K.avatar),
    painter: _AvatarPainter(fill, figure),
  );
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.fill, this.figure);
  final Color fill, figure;

  @override
  void paint(Canvas canvas, Size size) {
    const r = _K.avatar / 2;
    final paint = Paint()..color = fill;
    canvas
      ..save()
      ..clipPath(
        Path()..addOval(const Rect.fromLTWH(0, 0, _K.avatar, _K.avatar)),
      )
      ..drawCircle(const Offset(r, r), r, paint)
      ..drawCircle(const Offset(r, r - 2.6), 3.8, paint..color = figure)
      ..drawOval(
        Rect.fromCenter(
          center: const Offset(r, r + 9.6),
          width: 15,
          height: 13,
        ),
        paint,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_AvatarPainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.figure != figure;
}
