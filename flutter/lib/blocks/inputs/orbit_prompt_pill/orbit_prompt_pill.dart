import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = OrbitMetrics;

/// A picture attached to the prompt: its bundled file and the flat colour shown until it is decoded.
class OrbitPromptPillPhoto {
  const OrbitPromptPillPhoto(this.asset, this.tint);
  final String asset;
  final int tint;
}

const _dir = 'lib/blocks/inputs/orbit_prompt_pill/assets';

/*
 Orbit Prompt Pill — a prompt field whose attachments circle it.

 Once something is typed, tag chips rise from behind the pill's top edge, a cyan light crosses it and
 the attached pictures burst out onto a tilted orbit: behind the pill on the far side, in front of it on
 the near side, larger the nearer they are. "+" adds a picture to the ring; sending spirals them all
 into the send button, which pulses with a ring.

 autoPlay: loop = 9.4 s; types "What's today's run?" into the real field's value without focusing it
 (no keyboard), lets the pictures orbit, presses send at 7.45 s and sends at 7.6 s.
 Touch: a tap on the field takes it over from the loop (what the loop typed is cleared); "+" attaches,
 a chip's cross removes it, send or the keyboard's Send sends. The loop waits 3 s after the last touch
 and while the field holds the user's text. Reduced motion: no loop, the ring stands still, chips and
 pictures fade instead of springing.
*/
class OrbitPromptPill extends StatefulWidget {
  const OrbitPromptPill({
    super.key,
    this.controller,
    this.autoPlay = false,
    this.placeholder = 'Ask anything',
    this.script = "What's today's run?",
    this.tags = const ['Daily', 'Trail', 'Run'],
    this.photos = defaultPhotos,
    this.attached = 5,
    this.accent = 0x2F7BEA,
    this.onSend,
    this.onAttach,
    this.onRemoveTag,
    this.previewTime,
  });

  /// The field's text. Leave it out and the component keeps the text itself.
  final TextEditingController? controller;
  final bool autoPlay;
  final String placeholder;
  final String script;
  final List<String> tags;
  final List<OrbitPromptPillPhoto> photos;

  /// The first [attached] photos are on the ring from the start.
  final int attached;

  /// Colour of the tag chips and the caret.
  final int accent;
  final void Function(String text, int pictures)? onSend;
  final void Function(int count)? onAttach;
  final void Function(String tag)? onRemoveTag;

  /// Freezes the self-playing loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  static const loop = _K.loop;

  static const defaultPhotos = [
    OrbitPromptPillPhoto('$_dir/1441974231531-c6227db76b6e.jpg', 0x4A6332),
    OrbitPromptPillPhoto('$_dir/1507525428034-b723cf961d3e.jpg', 0xC9906C),
    OrbitPromptPillPhoto('$_dir/1470071459604-3b5ec3a7fe05.jpg', 0x5F7C4C),
    OrbitPromptPillPhoto('$_dir/1501785888041-af3ef285b470.jpg', 0x2F8F9A),
    OrbitPromptPillPhoto('$_dir/1501594907352-04cda38ebc29.jpg', 0xB5573C),
    OrbitPromptPillPhoto('$_dir/1472214103451-9374bd1c798e.jpg', 0x8A8F45),
    OrbitPromptPillPhoto('$_dir/1526772662000-3f88f10405ff.jpg', 0x6D808C),
  ];

  /// Decoded pictures by asset path, shared by every instance.
  static final images = <String, ui.Image>{};
  static final _loading = <String, Future<void>>{};

  static Future<void> loadPhoto(String asset) => _loading[asset] ??= () async {
    final data = await rootBundle.load(asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    images[asset] = (await codec.getNextFrame()).image;
  }();

  /// Decodes the default pictures; tests await it in `runAsync`.
  static Future<void> load() =>
      Future.wait([for (final p in defaultPhotos) loadPhoto(p.asset)]);

  @override
  State<OrbitPromptPill> createState() => OrbitPromptPillState();
}

class OrbitPromptPillState extends State<OrbitPromptPill>
    with SingleTickerProviderStateMixin, EngineClock {
  late OrbitSim sim = _fresh();
  final frame = ValueNotifier(0);
  final focus = FocusNode();
  TextEditingController? _own;
  bool _writing = false;
  String _lastText = '';
  int? _sendPointer;
  OrbitSim? _preview;
  double? _previewAt;

  /// Rounded ink and field opacity: the field rebuilds only when they change.
  final _look = ValueNotifier((1.0, 1.0));

  TextEditingController get field =>
      widget.controller ?? (_own ??= TextEditingController());

  int get _base =>
      math.min(widget.attached, math.min(widget.photos.length, _K.maxPhotos));
  int get photoCount => math.min(widget.photos.length, _K.maxPhotos);
  bool get _looping => widget.autoPlay && !reducedMotion;

  OrbitSim _fresh() => OrbitSim(base: _base)..looping = _looping;

  @override
  void initState() {
    super.initState();
    field.addListener(_edited);
    focus.addListener(_focusChanged);
    for (final p in widget.photos.take(_K.maxPhotos)) {
      if (!OrbitPromptPill.images.containsKey(p.asset)) {
        OrbitPromptPill.loadPhoto(p.asset).then((_) {
          if (mounted) frame.value++;
        });
      }
    }
  }

  @override
  void dispose() {
    field.removeListener(_edited);
    focus.dispose();
    _own?.dispose();
    frame.dispose();
    _look.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(OrbitPromptPill old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_edited);
      field.addListener(_edited);
    }
    if (old.autoPlay != widget.autoPlay) sim.looping = _looping;
    if (old.previewTime != widget.previewTime) _preview = null;
    frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    sim.looping = _looping;
    _preview = null;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!sim.settled || focus.hasFocus);

  @override
  void onTick(double now, double dt) {
    sim.advance(
      dt,
      engaged: _engaged,
      script: widget.script,
      still: reducedMotion,
    );
    _drain(sim);
    _sync(sim);
    frame.value++;
  }

  bool get _engaged =>
      focus.hasFocus ||
      (!sim.scripted && (sim.hasText || sim.count > sim.base));

  void _sync(OrbitSim s) {
    final look = (
      (s.ink * 100).roundToDouble() / 100,
      (s.fieldAlpha * 100).roundToDouble() / 100,
    );
    if (look != _look.value) _look.value = look;
  }

  /// Applies the text the last frame decided on.
  void _drain(OrbitSim s) {
    final pending = s.pendingText;
    if (pending == null) return;
    s.pendingText = null;
    _store(pending);
  }

  void _store(String text) {
    if (field.text == text) return;
    _writing = true;
    _lastText = text;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _writing = false;
  }

  void _edited() {
    if (_writing || widget.previewTime != null) return;
    if (field.text == _lastText) return; // a selection change
    _lastText = field.text;
    sim
      ..scripted = false
      ..edited(hasText: field.text.isNotEmpty);
    wake();
  }

  void _focusChanged() {
    // A tap on the field takes it over from the loop: what the loop typed is cleared.
    if (focus.hasFocus && sim.scripted) {
      sim.scripted = false;
      _store('');
      sim.edited(hasText: false);
    }
    wake();
    frame.value++;
  }

  /// The sim this frame draws: the live one, or a fresh one stepped to [OrbitPromptPill.previewTime]
  /// after one silent loop, so the pill has faded in and the loop closes.
  OrbitSim currentSim() {
    final t = widget.previewTime;
    if (t == null) return sim;
    final at = t % _K.loop;
    if (_preview == null || _previewAt != at) {
      final s = _fresh()..looping = !reducedMotion;
      final steps = ((_K.loop + at) * 60).round();
      for (var i = 0; i < steps; i++) {
        s.advance(
          1 / 60,
          engaged: false,
          script: widget.script,
          still: reducedMotion,
        );
      }
      _preview = s;
      _previewAt = at;
    }
    return _preview!;
  }

  // MARK: actions

  void attach() {
    sim.touch();
    if (sim.attach()) {
      HapticFeedback.lightImpact();
      widget.onAttach?.call(sim.count);
    }
    wake();
  }

  void removeTag(int i) {
    sim
      ..touch()
      ..gone[i] = true;
    HapticFeedback.lightImpact();
    widget.onRemoveTag?.call(widget.tags[i]);
    wake();
  }

  void send() {
    final sent = field.text.trim();
    if (sent.isEmpty && sim.count <= sim.base) return;
    final pictures = sim.stage == OrbitStage.open ? sim.count : 0;
    _store('');
    sim
      ..touch()
      ..scripted = false
      ..send();
    HapticFeedback.mediumImpact();
    widget.onSend?.call(sent, pictures);
    wake();
  }

  void _press(bool down) {
    sim
      ..touch()
      ..pressed = down;
    wake();
  }

  // MARK: geometry (component box)

  static const plusRect = Rect.fromLTWH(
    _K.pillX + _K.plusX - 22,
    _K.pillY + _K.pillHeight / 2 - 22,
    44,
    44,
  );
  static final sendRect = Rect.fromCircle(
    center: const Offset(_K.sendX, _K.pillY + _K.pillHeight / 2),
    radius: _K.sendSize / 2,
  );
  static const fieldRect = Rect.fromLTWH(
    _K.pillX + _K.fieldX,
    _K.pillY,
    _K.fieldWidth,
    _K.pillHeight,
  );

  TextStyle get fieldStyle =>
      typeStyle(15, rgb(0x222222), weight: FontWeight.w500, kerning: -.23);

  /// The chips' boxes, laid out at rest.
  List<Rect> chipRects() {
    final rects = <Rect>[];
    var x = _K.pillX + _K.chipInset;
    const y = _K.pillY - _K.chipGap - _K.chipHeight;
    for (final tag in widget.tags.take(_K.maxTags)) {
      final w = 9 + textPainter(tag, _chipStyle).width + 5 + 8 + 8;
      rects.add(Rect.fromLTWH(x, y, w, _K.chipHeight));
      x += w + 5;
    }
    return rects;
  }

  static final _chipStyle = typeStyle(
    11,
    rgb(0xFFFFFF),
    weight: FontWeight.w700,
    kerning: .06,
  );

  @override
  Widget build(BuildContext context) {
    final preview = widget.previewTime != null;
    if (preview) {
      final s = currentSim();
      // The preview's text: what the loop had typed at that moment.
      final typed = s.scripted ? widget.script.substring(0, s.typed) : '';
      _store(typed);
      _sync(s);
    }
    final chips = chipRects();
    return SizedBox(
      width: _K.width,
      height: _K.height,
      child: ValueListenableBuilder<int>(
        valueListenable: frame,
        builder: (context, _, child) {
          final s = currentSim();
          final scale = reducedMotion
              ? 1.0
              : _K.introScale + (1 - _K.introScale) * s.intro;
          return Transform.scale(scale: scale, child: child);
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _OrbitPainter(this, frame, front: false),
              ),
            ),
            Positioned.fromRect(
              rect: fieldRect,
              child: ValueListenableBuilder<(double, double)>(
                valueListenable: _look,
                builder: (context, look, child) {
                  final grey = 34 + 126 * (1 - look.$1);
                  final c = Color.fromARGB(
                    255,
                    grey.round(),
                    grey.round(),
                    grey.round(),
                  );
                  return Opacity(
                    opacity: look.$2,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        label: widget.placeholder,
                        textField: true,
                        child: EditableText(
                          controller: field,
                          focusNode: focus,
                          maxLines: 1,
                          readOnly: preview,
                          style: fieldStyle.copyWith(color: c),
                          cursorColor: rgb(widget.accent),
                          backgroundCursorColor: rgb(0xA8A8A8),
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => send(),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _OrbitPainter(this, frame, front: true),
                ),
              ),
            ),
            Positioned.fromRect(
              rect: plusRect,
              child: Semantics(
                button: true,
                label: 'Attach a picture',
                onTap: attach,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: preview ? null : attach,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: sendRect,
              child: Semantics(
                button: true,
                label: 'Send',
                onTap: send,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) {
                    if (preview || _sendPointer != null) return;
                    _sendPointer = e.pointer;
                    _press(true);
                  },
                  onPointerUp: (e) {
                    if (e.pointer != _sendPointer) return;
                    _sendPointer = null;
                    _press(false);
                    if (sendRect
                        .inflate(20)
                        .contains(e.localPosition + sendRect.topLeft))
                      send();
                  },
                  onPointerCancel: (e) {
                    if (e.pointer != _sendPointer) return;
                    _sendPointer = null;
                    _press(false);
                  },
                ),
              ),
            ),
            for (var i = 0; i < chips.length; i++)
              Positioned.fromRect(
                rect: chips[i],
                child: ValueListenableBuilder<int>(
                  valueListenable: frame,
                  builder: (context, _, _) {
                    final up = currentSim().chips[i].x > .9;
                    return IgnorePointer(
                      ignoring: !up || preview,
                      child: Semantics(
                        button: true,
                        label: 'Remove ${widget.tags[i]}',
                        onTap: up ? () => removeTag(i) : null,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => removeTag(i),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  _OrbitPainter(this.state, Listenable repaint, {required this.front})
    : super(repaint: repaint);
  final OrbitPromptPillState state;

  /// The back layer (far pictures, chips, the pill) or the front one (the loop's caret, near pictures).
  final bool front;

  final _spots = List.generate(_K.maxPhotos, (_) => OrbitSpot());
  final _order = <OrbitSpot>[];
  final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final s = state.currentSim();
    final reduced = state.reducedMotion;
    final n = state.photoCount;
    final spots = _spots.sublist(0, n);
    orbitRing(s, spots, reduced: reduced);
    _order
      ..clear()
      ..addAll(spots.where((p) => p.front == front))
      ..sort((a, b) => a.depth.compareTo(b.depth));
    if (front) {
      _caret(canvas, s);
      for (final p in _order) {
        _photo(canvas, p, s);
      }
      return;
    }
    for (final p in _order) {
      _photo(canvas, p, s);
    }
    _chips(canvas, s, reduced);
    paintGroup(
      canvas,
      const Rect.fromLTWH(
        -20,
        _K.pillY - 30,
        _K.width + 40,
        _K.pillHeight + 80,
      ),
      s.intro,
      () {
        _pill(canvas, s, reduced);
      },
    );
  }

  void _photo(Canvas c, OrbitSpot p, OrbitSim s) {
    final alpha = p.alpha * s.intro;
    if (alpha <= .001 || p.scale <= .001) return;
    final photo = state.widget.photos[p.id];
    final rect = Rect.fromCenter(
      center: Offset(p.x, p.y),
      width: p.size,
      height: p.size,
    );
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_K.photoRadius),
    );
    paintAbout(c, rect.center, () {
      paintGroup(c, rect.inflate(30), alpha, () {
        c.drawRRect(
          shape.shift(const Offset(0, 5)),
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, .1 + .1 * math.max(0, p.depth))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
        );
        c.drawRRect(shape, _fill..color = rgb(photo.tint));
        final image = OrbitPromptPill.images[photo.asset];
        if (image != null) {
          c
            ..save()
            ..clipRRect(shape);
          final iw = image.width.toDouble(), ih = image.height.toDouble();
          final side = math.min(iw, ih);
          c.drawImageRect(
            image,
            Rect.fromLTWH((iw - side) / 2, (ih - side) / 2, side, side),
            rect,
            Paint()..filterQuality = FilterQuality.medium,
          );
          c.restore();
        }
      });
    }, scale: p.scale);
  }

  void _chips(Canvas c, OrbitSim s, bool reduced) {
    final rects = state.chipRects();
    for (var i = 0; i < rects.length; i++) {
      final up = s.chips[i].x;
      final a = (up * 3).clamp(0.0, 1.0);
      if (a <= .001) continue;
      final r = rects[i].shift(
        Offset(0, reduced ? 0 : (1 - up) * _K.chipTravel),
      );
      paintGroup(c, r.inflate(2), a, () {
        c.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(_K.chipHeight / 2)),
          _fill..color = rgb(state.widget.accent),
        );
        final tp = textPainter(
          state.widget.tags[i],
          OrbitPromptPillState._chipStyle,
        );
        tp.paint(c, Offset(r.left + 9, r.center.dy - tp.height / 2));
        final x = r.left + 9 + tp.width + 5, y = r.center.dy - 4;
        c.drawPath(
          Path()
            ..moveTo(x + 1, y + 1)
            ..lineTo(x + 7, y + 7)
            ..moveTo(x + 7, y + 1)
            ..lineTo(x + 1, y + 7),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round
            ..color = rgb(0xFFFFFF),
        );
      });
    }
  }

  void _pill(Canvas c, OrbitSim s, bool reduced) {
    const pill = Rect.fromLTWH(_K.pillX, _K.pillY, _K.pillWidth, _K.pillHeight);
    final shape = RRect.fromRectAndRadius(
      pill,
      const Radius.circular(_K.pillHeight / 2),
    );
    c
      ..drawRRect(
        shape.shift(const Offset(0, 6)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .07)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawRRect(shape, _fill..color = rgb(0xFFFFFF));

    // The light that crosses the pill just before the pictures come out.
    final sweep = reduced || s.stage != OrbitStage.open
        ? -1.0
        : (s.time - s.openAt - _K.sweepDelay) / _K.sweepTime;
    if (sweep > 0 && sweep < 1) {
      final x0 =
          pill.left - _K.sweepWidth + (_K.pillWidth + _K.sweepWidth) * sweep;
      c
        ..save()
        ..clipRRect(shape)
        ..drawRect(
          Rect.fromLTWH(x0, pill.top, _K.sweepWidth, _K.pillHeight),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(x0, 0),
              Offset(x0 + _K.sweepWidth, 0),
              [
                rgb(0x7FE3FF, 0),
                rgb(0x7FE3FF, .55),
                rgb(0xC8F6FF, .85),
                rgb(0x7FE3FF, .55),
                rgb(0x7FE3FF, 0),
              ],
              const [0, .35, .5, .65, 1],
            ),
        )
        ..restore();
    }
    c.drawRRect(
      shape.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xE6E6E6),
    );

    // "+".
    final plus = OrbitPromptPillState.plusRect.center;
    paintAbout(c, plus, () {
      c.drawPath(
        Path()
          ..moveTo(plus.dx - 10, plus.dy)
          ..lineTo(plus.dx + 10, plus.dy)
          ..moveTo(plus.dx, plus.dy - 10)
          ..lineTo(plus.dx, plus.dy + 10),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..color = rgb(0xB4B4B4),
      );
    }, rotation: s.plusSpin.x * math.pi / 180);

    // The placeholder, under the real field while it is empty.
    if (state.field.text.isEmpty && s.fieldAlpha > .001) {
      final tp = textPainter(
        state.widget.placeholder,
        state.fieldStyle.copyWith(color: rgb(0xA8A8A8)),
      );
      paintGroup(c, OrbitPromptPillState.fieldRect, s.fieldAlpha, () {
        tp.paint(
          c,
          Offset(
            OrbitPromptPillState.fieldRect.left,
            pill.center.dy - tp.height / 2,
          ),
        );
      });
    }

    // Send: its ripple, then the button.
    final send = OrbitPromptPillState.sendRect.center;
    final ripple = (s.time - s.rippleAt) / _K.rippleTime;
    if (ripple > 0 && ripple < 1) {
      final r = _K.sendSize / 2 * (1 + _K.rippleGrow * ripple);
      final w = 2 * (1 + _K.rippleGrow * ripple);
      c.drawCircle(
        send,
        r - w / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..color = rgb(0x0B0B0B, .5 * (1 - ripple)),
      );
    }
    paintAbout(c, send, () {
      c.drawCircle(send, _K.sendSize / 2, _fill..color = rgb(0x0B0B0B));
      final o = send - const Offset(_K.sendSize / 2, _K.sendSize / 2);
      c.drawPath(
        Path()
          ..moveTo(o.dx + 19, o.dy + 26.5)
          ..lineTo(o.dx + 19, o.dy + 12)
          ..moveTo(o.dx + 12.5, o.dy + 18.5)
          ..lineTo(o.dx + 19, o.dy + 12)
          ..lineTo(o.dx + 25.5, o.dy + 18.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = rgb(0xFFFFFF),
      );
    }, scale: s.pulse.x * (1 - _K.pressDip * s.sendPress));
  }

  /// The loop's own caret, right after the last letter it typed.
  void _caret(Canvas c, OrbitSim s) {
    if (!s.scripted || !s.hasText || state.focus.hasFocus) return;
    final since = s.time - s.lastEdit;
    final blink = since < .5
        ? 1.0
        : (.5 + 3 * math.sin(2 * math.pi * since / _K.blink)).clamp(0.0, 1.0);
    if (blink <= .001) return;
    final a = blink * s.intro;
    final w = textPainter(state.field.text, state.fieldStyle).width;
    final f = OrbitPromptPillState.fieldRect;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(f.left + w + 1, f.center.dy - 9.5, 2, 19),
        const Radius.circular(1),
      ),
      _fill..color = rgb(state.widget.accent, a),
    );
  }

  @override
  bool shouldRepaint(_OrbitPainter old) =>
      old.state != state || old.front != front;
}
