import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'model.dart';
import 'motion.dart';

typedef _M = ImagePromptCardMotion;

/// A picture attached to the prompt.
class ImagePromptCardImage {
  const ImagePromptCardImage({
    required this.title,
    required this.asset,
    required this.tint,
  });

  final String title;

  /// The bundled photo (Swift loads it from Unsplash); it is shown square.
  final String asset;

  /// Flat colour shown until the photo is decoded.
  final Color tint;
}

const _dir = 'lib/blocks/inputs/image_prompt_card/assets';

const imagePromptCardImages = [
  ImagePromptCardImage(
    title: 'Temple on a lake, Bali',
    asset: '$_dir/1537996194471-e657df975ab4.webp',
    tint: Color(0xFF999787),
  ),
  ImagePromptCardImage(
    title: 'White houses, Santorini',
    asset: '$_dir/1570077188670-e3a8d69ac5ff.webp',
    tint: Color(0xFF8F9AA2),
  ),
  ImagePromptCardImage(
    title: 'Balloons over Cappadocia',
    asset: '$_dir/1641128324972-af3212f0f6bd.webp',
    tint: Color(0xFF7C8986),
  ),
];

/// The photos, decoded once and kept by asset path.
abstract final class ImagePromptCardPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    for (final image in imagePromptCardImages) {
      await _decode(image.asset);
    }
  }();

  static Future<void> _decode(String asset) async {
    if (images.containsKey(asset)) return;
    final buffer = await ui.ImmutableBuffer.fromAsset(asset);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final frame = await codec.getNextFrame();
    codec.dispose();
    images[asset] = frame.image;
  }
}

/// A prompt card that takes reference images. Each one flies in from the plus along a short arc and
/// lands in a row that opens above the text; a badge pops it out again and a long press holds it up
/// larger above the card. On send the thumbnails pile up and sink into the send button, which turns
/// a ring once. 350 x 208 pt (the held preview stands above it).
class ImagePromptCard extends StatefulWidget {
  const ImagePromptCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'Describe what to make',
    this.script = 'Make a moodboard from these photos',
    this.model = 'Nova 2.1',
    this.agent = 'Creative Agent',
    this.images = imagePromptCardImages,
    this.accent = const Color(0xFF6B4EE6),
    this.onSend,
    this.onAdd,
    this.onRemove,
    this.onEnhance,
    this.onModel,
    this.onAgent,
    this.onTool,
  });

  /// Adds three images, holds one up, types the script, sends and starts over (every 9.4 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [ImagePromptCardMotion.loop]).
  final double? previewTime;
  final String placeholder;

  /// The prompt autoPlay types.
  final String script;
  final String model, agent;

  /// The images the plus attaches, in turn.
  final List<ImagePromptCardImage> images;

  /// Colour of the enhance wand and the field's caret.
  final Color accent;

  /// Called with the prompt and its images when the arrow or the return key is pressed.
  final void Function(String prompt, List<ImagePromptCardImage> images)? onSend;
  final ValueChanged<ImagePromptCardImage>? onAdd, onRemove;
  final VoidCallback? onEnhance, onModel, onAgent;

  /// Called with "settings", "history", "ideas", "explore", "web", "focus" or "mic".
  final ValueChanged<String>? onTool;

  @override
  State<ImagePromptCard> createState() => ImagePromptCardState();
}

/// The bare icons: (key, icon, label, centre x) in the header (y 15) and in the bottom row.
const _headerTools = [
  ('settings', 'Settings', 289.0),
  ('history', 'History', 331.0),
];
const _rowTools = [
  ('ideas', 'Ideas', 78.0),
  ('explore', 'Explore', 114.0),
  ('web', 'Search the web', 150.0),
  ('focus', 'Focus', 244.0),
  ('mic', 'Dictate', 280.0),
];

class ImagePromptCardState extends State<ImagePromptCard>
    with SingleTickerProviderStateMixin, EngineClock {
  late ImagePromptCardModel model;
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  final presses = <String, Track>{};
  bool _applying = false;

  // A finger on a thumbnail: held for the long press, then lifted until it lets go.
  int? _holdThumb;
  double _holdAt = 0;
  Offset _holdFrom = Offset.zero;
  bool _holding = false;
  String? _down;

  bool get previewing => widget.previewTime != null;
  double get time => previewing ? widget.previewTime! % _M.loop : now;

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    _start();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    if (widget.images.every(
      (i) => ImagePromptCardPhotos.images.containsKey(i.asset),
    ))
      return;
    await ImagePromptCardPhotos.load();
    for (final i in widget.images) {
      await ImagePromptCardPhotos._decode(i.asset);
    }
    if (mounted) _frame.value++;
  }

  void _start() {
    final play = widget.autoPlay && !reducedMotion;
    model = ImagePromptCardModel(
      imageCount: widget.images.length,
      script: widget.script,
      reduced: reducedMotion,
      autoPlay: widget.autoPlay,
    );
    presses.clear();
    _holdThumb = null;
    _holding = false;
    _down = null;
    if (previewing) {
      if (play) {
        model.startPlay();
        model.advance(widget.previewTime! % _M.loop);
      }
      _setField(model.text);
      return;
    }
    model
      ..now = now
      ..haptic = _haptic
      ..onText = _setField
      ..onUnfocus = focus.unfocus;
    model.onSend = (prompt, images) =>
        widget.onSend?.call(prompt, [for (final i in images) widget.images[i]]);
    model.onAdd = (i) => widget.onAdd?.call(widget.images[i]);
    model.onRemove = (i) => widget.onRemove?.call(widget.images[i]);
    _setField('');
    if (play) model.startPlay();
  }

  static void _haptic(bool medium) {
    if (medium) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  @override
  void didUpdateWidget(ImagePromptCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime ||
        oldWidget.script != widget.script ||
        oldWidget.images != widget.images) {
      _start();
      _loadPhotos();
      _frame.value++;
      wake();
    }
  }

  @override
  void onReducedMotion(bool reduced) => _start();

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _setField(String t) {
    if (field.text == t) return;
    _applying = true;
    field.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
    _applying = false;
  }

  void _fieldChanged() {
    if (_applying || previewing) return;
    model.advance(now);
    model.edit(field.text);
    _changed();
  }

  void _focusChanged() {
    if (previewing) return;
    model.advance(now);
    model.setFocused(focus.hasFocus);
    _changed();
  }

  void _changed() {
    _frame.value++;
    if (mounted) setState(() {}); // the semantics follow the thumbnails
    wake();
  }

  @override
  bool get moving {
    if (previewing) return false;
    if (model.hasEvents || _holdThumb != null || model.caret(now) > 0)
      return true;
    if (!model.settled()) return true;
    for (final p in presses.values) {
      if (!p.settled(now)) return true;
    }
    return false;
  }

  @override
  void onTick(double t, double dt) {
    final count = model.thumbs.length;
    model.advance(t);
    final id = _holdThumb;
    if (id != null && !_holding && t - _holdAt >= _M.holdTime) {
      _holding = true;
      model
        ..touch()
        ..lift(id, byHand: true);
    }
    if (count != model.thumbs.length) setState(() {});
    _frame.value++;
  }

  // MARK: geometry

  double shiftAt(double t) => _M.rowHeight * model.row.at(t);
  double get shift => shiftAt(time);

  TextPainter chipLabel(String s) => textPainter(s, _chipStyle);
  Rect get modelChip => Rect.fromLTWH(
    0,
    0,
    32 + chipLabel(widget.model).width + 10,
    _M.headerHeight,
  );
  Rect get agentChip {
    final left = modelChip.right + 8;
    return Rect.fromLTWH(
      left,
      0,
      34 + chipLabel(widget.agent).width + 10,
      _M.headerHeight,
    );
  }

  double toolRowY(double shift) => _M.cardY + _M.restHeight - _M.toolY + shift;
  Offset get wandCenter => const Offset(_M.width - 28, _M.cardY + 28);
  Rect fieldRect(double shift) => Rect.fromLTWH(
    _M.textX,
    _M.cardY + _M.textY + shift,
    _M.width - _M.textX * 2 - 30 * (1 - shift / _M.rowHeight),
    24,
  );

  Offset thumbCenter(PromptThumb t, double at) =>
      Offset(t.restX.at(at), _M.cardY + _M.thumbY);

  /// The buttons: key -> (centre, size, label).
  Map<String, (Offset, Size, String)> buttons(double shift) {
    final y = toolRowY(shift);
    return {
      'model': (modelChip.center, modelChip.size, 'Model: ${widget.model}'),
      'agent': (agentChip.center, agentChip.size, 'Agent: ${widget.agent}'),
      for (final (key, label, x) in _headerTools)
        key: (Offset(x, _M.headerHeight / 2), const Size(34, 34), label),
      'wand': (wandCenter, const Size(36, 36), 'Enhance the prompt'),
      'plus': (Offset(_M.plusX, y), const Size(36, 36), 'Add an image'),
      for (final (key, label, x) in _rowTools)
        key: (Offset(x, y), const Size(34, 34), label),
      'send': (
        Offset(_M.sendX, y),
        const Size(_M.sendSize, _M.sendSize),
        'Send',
      ),
    };
  }

  String? _hit(Offset p) {
    final t = time, s = shiftAt(t);
    if (!model.busy) {
      for (final th in model.thumbs.reversed) {
        if (th.leaving || th.badge.at(t) < .5) continue;
        final c = thumbCenter(th, t) + const Offset(20, -20);
        if (Rect.fromCenter(center: c, width: 28, height: 28).contains(p)) {
          return 'badge${th.id}';
        }
      }
      for (final th in model.thumbs.reversed) {
        if (th.leaving) continue;
        final c = thumbCenter(th, t);
        if (Rect.fromCenter(
          center: c,
          width: _M.thumb,
          height: _M.thumb,
        ).contains(p)) {
          return 'thumb${th.id}';
        }
      }
    }
    for (final MapEntry(:key, :value) in buttons(s).entries) {
      if (Rect.fromCenter(
        center: value.$1,
        width: value.$2.width,
        height: value.$2.height,
      ).contains(p)) {
        return key;
      }
    }
    if (fieldRect(s).inflate(4).contains(p)) return 'field';
    return null;
  }

  Track press(String key) => presses[key] ??= Track(1);

  void _pointerDown(PointerDownEvent e) {
    if (previewing || _down != null) return;
    model.advance(now);
    final key = _down = _hit(e.localPosition);
    if (key == null) return;
    if (key.startsWith('thumb')) {
      _holdThumb = int.parse(key.substring(5));
      _holdAt = now;
      _holdFrom = e.localPosition;
      _holding = false;
    } else if (key != 'field') {
      press(key).to(.94, now, _M.tap);
    }
    _frame.value++;
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_holdThumb != null &&
        !_holding &&
        (e.localPosition - _holdFrom).distance > 10) {
      _holdThumb = null;
    }
  }

  void _pointerUp(PointerEvent e) {
    final key = _down;
    _down = null;
    if (key == null) return;
    model.advance(now);
    if (key.startsWith('thumb')) {
      if (_holding) model.setLifted(null);
      _holdThumb = null;
      _holding = false;
      _changed();
      return;
    }
    if (key != 'field') press(key).to(1, now, _M.tap);
    if (e is PointerUpEvent && _hit(e.localPosition) == key) _activate(key);
    _changed();
  }

  void _activate(String key) {
    if (key == 'field') {
      focus.requestFocus();
      return;
    }
    if (key.startsWith('badge')) {
      model
        ..touch()
        ..remove(int.parse(key.substring(5)), byHand: true);
      return;
    }
    switch (key) {
      case 'model':
        widget.onModel?.call();
      case 'agent':
        widget.onAgent?.call();
      case 'wand':
        model.touch();
        widget.onEnhance?.call();
      case 'plus':
        model
          ..touch()
          ..add(byHand: true);
      case 'send':
        model
          ..touch()
          ..send(byHand: true);
      default:
        model.touch();
        widget.onTool?.call(key);
    }
  }

  void _semanticTap(String key) {
    if (previewing) return;
    model.advance(now);
    _activate(key);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Image prompt card',
      hint: 'Attach images with the plus, then describe what to make',
      child: SizedBox(
        width: _M.width,
        height: _M.height,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _BackPainter(this, _semanticsKey)),
              ),
              ListenableBuilder(
                listenable: _frame,
                builder: (context, _) {
                  final t = time;
                  final r = fieldRect(shiftAt(t));
                  return Positioned.fromRect(
                    rect: r,
                    child: Opacity(
                      opacity: (1 - model.wipe.at(t)).clamp(0.0, 1.0),
                      child: Semantics(
                        label: widget.placeholder,
                        textField: true,
                        child: EditableText(
                          controller: field,
                          focusNode: focus,
                          maxLines: 1,
                          style: fieldStyle,
                          textScaler: TextScaler.noScaling,
                          cursorColor: widget.accent,
                          backgroundCursorColor: const Color(0xFFA2A2AD),
                          selectionColor: widget.accent.withValues(alpha: .25),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) {
                            model.advance(now);
                            model.send(byHand: true);
                            _changed();
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _FrontPainter(this)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// What the semantics depend on: the thumbnails, the row and the labels.
  Object get _semanticsKey => (
    model.rowOpen,
    model.busy,
    [for (final t in model.thumbs) (t.id, t.leaving, t.slot)].join(),
    widget.model,
    widget.agent,
  );
}

final _chipStyle = typeStyle(13, ink, weight: FontWeight.w500);
final fieldStyle = typeStyle(16, ink, lineHeight: 24);
final _placeholderStyle = typeStyle(
  16,
  const Color(0xFFA2A2AD),
  lineHeight: 24,
);

final _fill = Paint();
final _shadow = Paint();
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// SwiftUI `.shadow(color:radius:y:)` under [shape].
void _drawShadow(
  Canvas canvas,
  RRect shape,
  double alpha,
  double radius,
  double y,
) {
  canvas.drawRRect(
    shape.shift(Offset(0, y)),
    _shadow
      ..color = rgb(0x000000, alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2),
  );
}

void _icon(
  Canvas canvas,
  Path icon,
  Offset center,
  Color color,
  double width, {
  double box = 20,
}) {
  canvas
    ..save()
    ..translate(center.dx - box / 2, center.dy - box / 2)
    ..drawPath(
      icon,
      _stroke
        ..color = color
        ..strokeWidth = width,
    )
    ..restore();
}

/// The header, the card, its field's placeholder and the script's caret, and the bottom row.
class _BackPainter extends CustomPainter {
  _BackPainter(this.s, this.semanticsKey) : super(repaint: s._frame);
  final ImagePromptCardState s;
  final Object semanticsKey;

  double _press(String key, double t) => s.presses[key]?.at(t) ?? 1;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time, m = s.model, shift = s.shiftAt(t);
    _header(canvas, t);

    // The card.
    final card = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, _M.cardY, _M.width, _M.restHeight + shift),
      const Radius.circular(_M.radius),
    );
    _drawShadow(canvas, card, .04, 7, 4);
    canvas
      ..drawRRect(card, _fill..color = white)
      ..drawRRect(
        card.deflate(.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = rgb(0xE4E2F0),
      );
    paintAbout(canvas, s.wandCenter, scale: _press('wand', t), () {
      _icon(canvas, wandIcon, s.wandCenter, s.widget.accent, 1.6);
    });

    // The field: the placeholder, and autoPlay's caret after the text.
    final f = s.fieldRect(shift);
    if (m.text.isEmpty) {
      textPainter(
        s.widget.placeholder,
        _placeholderStyle,
        maxLines: 1,
      ).paint(canvas, f.topLeft);
    }
    final caret = m.caret(t);
    if (caret > .001) {
      final w = m.text.isEmpty
          ? 0.0
          : textPainter(m.text.replaceAll(' ', ' '), fieldStyle).width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            f.left + w + (m.text.isEmpty ? -2 : 1),
            f.top + 2,
            1.5,
            20,
          ),
          const Radius.circular(.75),
        ),
        _fill..color = ink.withValues(alpha: caret.clamp(0.0, 1.0)),
      );
    }

    _toolbar(canvas, t, s.toolRowY(shift));
  }

  void _header(Canvas canvas, double t) {
    final w = s.widget;
    final chip = s.modelChip;
    paintAbout(canvas, chip.center, scale: _press('model', t), () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(chip, const Radius.circular(10)),
        _fill..color = white,
      );
      _icon(canvas, markIcon, Offset(chip.left + 18, 15), ink, 1.7, box: 16);
      final label = s.chipLabel(w.model);
      label.paint(canvas, Offset(chip.left + 32, 15 - label.height / 2));
    });
    final agent = s.agentChip;
    paintAbout(canvas, agent.center, scale: _press('agent', t), () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(agent, const Radius.circular(10)),
        _fill..color = white,
      );
      // A small lilac avatar: a head and shoulders.
      final c = Offset(agent.left + 19, 15);
      canvas
        ..save()
        ..clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: 9)))
        ..drawCircle(c, 9, _fill..color = rgb(0xDDD6FE))
        ..drawCircle(c.translate(0, -2), 3.2, _fill..color = rgb(0x8B7CF6))
        ..drawOval(
          Rect.fromCenter(center: c.translate(0, 7), width: 12, height: 8),
          _fill,
        )
        ..restore();
      final label = s.chipLabel(w.agent);
      label.paint(canvas, Offset(agent.left + 34, 15 - label.height / 2));
    });
    for (final (key, _, x) in _headerTools) {
      final c = Offset(x, 15);
      paintAbout(canvas, c, scale: _press(key, t), () {
        _icon(
          canvas,
          key == 'settings' ? slidersIcon : clockIcon,
          c,
          toolInk,
          1.5,
        );
      });
    }
  }

  void _toolbar(Canvas canvas, double t, double y) {
    final m = s.model, reduced = m.reduced;
    final plusCenter = Offset(_M.plusX, y);
    paintAbout(canvas, plusCenter, scale: _press('plus', t), () {
      // The plus looks the same every quarter turn: only the turn in flight is drawn.
      paintAbout(
        canvas,
        plusCenter,
        rotation: (m.plus.at(t) % 1) * math.pi / 2,
        () {
          _icon(canvas, plusIcon, plusCenter, ink, 1.6);
        },
      );
    });
    canvas.drawRect(
      Rect.fromLTWH(53.5, y - 10, 1, 20),
      _fill..color = rgb(0xE6E6EC),
    );
    for (final (key, _, x) in _rowTools) {
      final c = Offset(x, y);
      paintAbout(canvas, c, scale: _press(key, t), () {
        _icon(canvas, rowIcons[key]!, c, toolInk, 1.5);
      });
    }

    // The send button: the arrow gives way to a turning ring.
    final c = Offset(_M.sendX, y);
    final sending = m.sendingT.at(t);
    paintAbout(canvas, c, scale: _press('send', t) * m.sendScale.at(t), () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: c, width: _M.sendSize, height: _M.sendSize),
          const Radius.circular(12),
        ),
        _fill..color = rgb(0x0F1115),
      );
      final arrow = clamp01(1 - sending);
      if (arrow > .001) {
        paintGroup(
          canvas,
          Rect.fromCenter(center: c, width: 24, height: 24),
          arrow,
          () {
            paintAbout(
              canvas,
              c,
              scale: reduced ? 1 : lerp(1, .5, sending),
              () {
                _icon(canvas, arrowIcon, c, white, 2);
              },
            );
          },
        );
      }
      final ring = clamp01(sending);
      if (ring > .001) {
        paintAbout(
          canvas,
          c,
          scale: reduced ? 1 : lerp(.5, 1, sending),
          rotation: m.ring.at(t) * 2 * math.pi,
          () {
            canvas.drawArc(
              Rect.fromCircle(center: c, radius: 7.5),
              0,
              .72 * 2 * math.pi,
              false,
              _stroke
                ..color = white.withValues(alpha: ring)
                ..strokeWidth = 2,
            );
          },
        );
      }
    });
  }

  @override
  bool shouldRepaint(_BackPainter old) => true;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final shift = s.model.rowOpen ? _M.rowHeight : 0.0;
    return [
      for (final MapEntry(:key, :value) in s.buttons(shift).entries)
        CustomPainterSemantics(
          rect: Rect.fromCenter(
            center: value.$1,
            width: value.$2.width,
            height: value.$2.height,
          ),
          properties: SemanticsProperties(
            label: value.$3,
            button: true,
            enabled: true,
            textDirection: TextDirection.ltr,
            onTap: () => s._semanticTap(key),
          ),
        ),
      for (final th in s.model.live) ...[
        CustomPainterSemantics(
          rect: Rect.fromCenter(
            center: Offset(
              _M.thumbX + th.slot * _M.thumbStep,
              _M.cardY + _M.thumbY,
            ),
            width: _M.thumb,
            height: _M.thumb,
          ),
          properties: SemanticsProperties(
            label: s.widget.images[th.image].title,
            image: true,
            textDirection: TextDirection.ltr,
          ),
        ),
        CustomPainterSemantics(
          rect: Rect.fromCenter(
            center: Offset(
              _M.thumbX + th.slot * _M.thumbStep + 20,
              _M.cardY + _M.thumbY - 20,
            ),
            width: 28,
            height: 28,
          ),
          properties: SemanticsProperties(
            label: 'Remove ${s.widget.images[th.image].title}',
            button: true,
            enabled: true,
            textDirection: TextDirection.ltr,
            onTap: () => s._semanticTap('badge${th.id}'),
          ),
        ),
      ],
    ];
  };

  @override
  bool shouldRebuildSemantics(_BackPainter old) =>
      old.semanticsKey != semanticsKey;
}

/// The thumbnails (over the field, as in Swift's ZStack) and the held preview above the card.
class _FrontPainter extends CustomPainter {
  _FrontPainter(this.s) : super(repaint: s._frame);
  final ImagePromptCardState s;

  static final _photo = Paint()..filterQuality = FilterQuality.medium;

  void _drawPhoto(Canvas canvas, int index, RRect clip) {
    final image = s.widget.images[index];
    final photo = ImagePromptCardPhotos.images[image.asset];
    if (photo == null) {
      canvas.drawRRect(clip, _fill..color = image.tint);
      return;
    }
    canvas
      ..save()
      ..clipRRect(clip)
      ..drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
        clip.outerRect,
        _photo,
      )
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time, m = s.model, reduced = m.reduced;
    final order = [...m.thumbs]..sort((a, b) => _z(a).compareTo(_z(b)));
    for (final th in order) {
      _thumb(canvas, th, t, reduced);
    }
    _preview(canvas, t, reduced);
  }

  double _z(PromptThumb t) => s.model.lifted == t.id ? 10 : t.slot.toDouble();

  void _thumb(Canvas canvas, PromptThumb th, double t, bool reduced) {
    final a = th.landed.at(t), d = th.departed.at(t);
    // Under reduced motion a thumbnail fades in and out where it stands.
    final away = reduced ? 0.0 : 1 - a;
    final sunk = reduced ? 0.0 : d;
    final homeX = _M.thumbX + th.home * _M.thumbStep;
    final pileX = _M.thumbX + th.slot * _M.pileStep;
    const sendY = _M.restHeight + _M.rowHeight - _M.toolY;
    final ox =
        (th.fromX - homeX) * away +
        _M.flyArc * math.sin(math.pi * clamp01(1 - away)) * (reduced ? 0 : 1) +
        (_M.sendX - pileX) * sunk;
    final oy =
        (th.fromY - _M.thumbY) * away +
        (sendY - _M.thumbY) * sunk -
        _M.sinkArc * math.sin(math.pi * clamp01(sunk));
    final scale = lerp(1, _M.flyScale, away) * lerp(1, _M.sinkScale, sunk);
    final turn = (th.pileTilt.at(t) + _M.flyTilt * away) * math.pi / 180;
    final leave = th.leave.at(t);
    final opacity =
        clamp01(a * 4) * clamp01((1 - d) / .25) * clamp01(1 - leave);
    if (opacity <= .001) return;

    canvas
      ..save()
      ..translate(th.restX.at(t), _M.cardY + _M.thumbY)
      ..scale(lerp(1, .6, leave))
      ..translate(ox, oy)
      ..rotate(turn)
      ..scale(scale);
    paintGroup(canvas, const Rect.fromLTRB(-40, -40, 50, 45), opacity, () {
      final h = th.held.at(t);
      paintAbout(
        canvas,
        Offset.zero,
        scale: reduced ? 1 : lerp(1, _M.liftScale, h),
        () {
          final frame = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: _M.thumb,
              height: _M.thumb,
            ),
            const Radius.circular(8),
          );
          _drawShadow(
            canvas,
            frame,
            lerp(.14, .24, h),
            lerp(4, 9, h),
            lerp(2, 6, h),
          );
          canvas.drawRRect(frame, _fill..color = white);
          _drawPhoto(
            canvas,
            th.image,
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: _M.thumb - 4,
                height: _M.thumb - 4,
              ),
              const Radius.circular(6.5),
            ),
          );
        },
      );
      final badge = clamp01(th.badge.at(t));
      if (badge > .001) {
        const c = Offset(20, -20);
        paintGroup(canvas, Rect.fromCircle(center: c, radius: 14), badge, () {
          paintAbout(
            canvas,
            c,
            scale: s.presses['badge${th.id}']?.at(t) ?? 1,
            () {
              canvas
                ..drawCircle(
                  c.translate(0, 1),
                  9,
                  _shadow
                    ..color = rgb(0x000000, .18)
                    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
                )
                ..drawCircle(c, 9, _fill..color = white);
              _icon(canvas, xIcon, c, toolInk, 1.4, box: 10);
            },
          );
        });
      }
    });
    canvas.restore();
  }

  void _preview(Canvas canvas, double t, bool reduced) {
    final m = s.model, peek = m.peek;
    final p = m.shown.at(t);
    final opacity = clamp01(p);
    if (peek == null || opacity <= .001) return;
    final x = m.peekX.clamp(_M.peek / 2 + 4, _M.width - _M.peek / 2 - 4);
    const y = _M.cardY - _M.peekGap - _M.peek / 2;
    final box = Rect.fromCenter(
      center: Offset(x, y),
      width: _M.peek,
      height: _M.peek,
    );
    paintAbout(
      canvas,
      box.bottomCenter,
      scale: reduced ? 1 : lerp(.3, 1, p),
      () {
        paintGroup(canvas, box.inflate(30), opacity, () {
          final frame = RRect.fromRectAndRadius(box, const Radius.circular(22));
          _drawShadow(canvas, frame, .22, 14, 12);
          canvas.drawRRect(frame, _fill..color = white);
          _drawPhoto(
            canvas,
            peek.image,
            RRect.fromRectAndRadius(box.deflate(3), const Radius.circular(19)),
          );
        });
      },
    );
  }

  @override
  bool shouldRepaint(_FrontPainter old) => true;
}
