import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'bake.dart';
import 'engine.dart';
import 'motion.dart';

export 'bake.dart' show CrossStitchInputResources;

typedef _M = CrossStitchInputMotion;

abstract final class _S {
  static final ink = rgb(0x2E2620), muted = rgb(0x7D6D5C), card = rgb(0xFBF7EF);
  static const shade = Color(0xFF4A3220);
  static final background = rgb(0xEDE3D3);
  static const chip = 40.0, chipGap = 14.0, digitH = 22.0;
}

/// Swift's column, laid out once per size: every rect the screen draws or hits.
class _Column {
  _Column(this.w, this.h, double top, double bottom) {
    y0 = top + 6;
    heroTop = y0 + 44 + 12 + 36 + 4 + 17.9;
    final b = h - bottom - 12;
    save = Rect.fromLTWH(20, b - 56, w - 40, 56);
    chips = Rect.fromLTWH(20, save.top - 16 - 48, w - 40, 48);
    field = Rect.fromLTWH(20, chips.top - 16 - 64, w - 40, 64);
    statsTop = field.top - 12 - (14.3 + 2 + _S.digitH);
    hero = Rect.fromLTRB(
      20,
      heroTop,
      w - 20,
      math.max(heroTop + 220, statsTop),
    );
  }
  final double w, h;
  late final double y0, heroTop, statsTop;
  late final Rect save, chips, field, hero;

  double get chipsLeft => w / 2 - (5 * _S.chip + 4 * _S.chipGap) / 2;
  Rect chip(int i) => Rect.fromLTWH(
    chipsLeft + i * (_S.chip + _S.chipGap),
    chips.top + 4,
    _S.chip,
    _S.chip,
  );

  bool same(_Column? o) =>
      o != null && o.w == w && o.h == h && o.y0 == y0 && o.save == save;
}

/// "Stitchbook · Name your sampler": a wooden hoop of cream aida cloth; the name typed in the field is
/// cross-stitched onto the cloth by a needle and thread, one X at a time on a 5 x 7 sampler alphabet,
/// in the colour of the chosen skein, while the stitch counter and the thread's name roll. Tap the
/// hoop to edit the name. Autoplay unpicks "Hi", stitches "June" in madder and works "Hi" again every
/// 9 s, typing into the real field without focusing it.
class CrossStitchInput extends StatefulWidget {
  const CrossStitchInput({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [CrossStitchInputMotion.loop]).
  final double? previewTime;

  @override
  State<CrossStitchInput> createState() => CrossStitchInputState();
}

class CrossStitchInputState extends State<CrossStitchInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = StitchEngine();
  final field = TextEditingController(text: _M.restText);
  final focus = FocusNode();
  final _live = ValueNotifier(0),
      _controls = ValueNotifier(0),
      _static = ValueNotifier(0);
  final stitches = StitchPainter();

  int thread = _M.restThread;
  String get text => field.text;
  _Column? column;
  ui.Picture? scene;
  bool _applying = false;

  /// Pressed control: 0..4 a chip, 5 save, -1 none.
  int pressed = -1;

  double _kbFrom = 0, _kbTo = 0, _kbAt = -100;

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _setMode();
    if (!CrossStitchInputResources.ready) {
      CrossStitchInputResources.load().then((_) {
        if (!mounted) return;
        _bake();
        wake();
      });
    }
  }

  void _fontsChanged() => _static.value++;

  void _setMode() {
    engine.setMode(
      auto: widget.autoPlay && !reducedMotion && widget.previewTime == null,
      reduced: reducedMotion,
    );
    final p = widget.previewTime;
    if (p != null) {
      engine.preview(widget.autoPlay && !reducedMotion ? p : 0);
      _applyPending();
    }
  }

  @override
  void didUpdateWidget(CrossStitchInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    _setMode();
    _live.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _setMode();
    _live.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    field.dispose();
    focus.dispose();
    scene?.dispose();
    _live.dispose();
    _controls.dispose();
    _static.dispose();
    super.dispose();
  }

  void _bake() {
    final g = engine.geo;
    if (g == null || !CrossStitchInputResources.ready) return;
    scene?.dispose();
    scene = recordScene(g, stitches);
    _static.value++;
    _live.value++;
  }

  double get keyboard {
    final u = clamp01((now - _kbAt) / .25);
    return _kbFrom +
        (_kbTo - _kbFrom) * const Cubic(.32, .72, 0, 1).transform(u);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      engine.geo != null &&
      (engine.wantsFrames || now - _kbAt < .25);

  @override
  void onTick(double t, double dt) {
    engine.step(dt);
    _applyPending();
    _live.value++;
  }

  /// The loop's threshold events: the field's text (set without focusing it) and the skein.
  void _applyPending() {
    final t = engine.pendingText;
    if (t != null) {
      engine.pendingText = null;
      if (t != field.text) {
        _applying = true;
        field.value = TextEditingValue(
          text: t,
          selection: TextSelection.collapsed(offset: t.length),
        );
        _applying = false;
      }
      _prevText = t;
    }
    final i = engine.pendingThread;
    if (i != null) {
      engine.pendingThread = null;
      if (i != thread) {
        thread = i;
        _controls.value++;
      }
    }
  }

  void _fieldChanged() {
    if (_applying || widget.previewTime != null) return;
    final runes = field.text.runes;
    final next = String.fromCharCodes(runes.take(CrossStitchFont.maxLetters));
    if (next != field.text) {
      _applying = true;
      field.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
      _applying = false;
    }
    if (next == _prevText) return;
    if (engine.mode != StitchMode.user) engine.takeOver(_prevText, thread);
    engine.type(next, _prevText);
    if (next.runes.length > _prevText.runes.length)
      HapticFeedback.selectionClick();
    _prevText = next;
    wake();
  }

  /// The field's text as the engine last saw it.
  String _prevText = _M.restText;

  void _focusChanged() {
    if (widget.previewTime != null) return;
    engine.focusChanged(focus.hasFocus);
    if (focus.hasFocus) engine.takeOver(field.text, thread);
    _prevText = field.text;
    wake();
  }

  void pickThread(int i) {
    _prevText = field.text;
    if (engine.mode != StitchMode.user) engine.takeOver(field.text, thread);
    engine.pickThread(i);
    thread = i;
    HapticFeedback.selectionClick();
    _controls.value++;
    wake();
  }

  void _down(PointerDownEvent e) {
    final c = column;
    if (c == null || widget.previewTime != null) return;
    final p = e.localPosition;
    pressed = -1;
    for (var i = 0; i < 5; i++) {
      if (c.chip(i).inflate(6).contains(p)) pressed = i;
    }
    if (c.save.contains(p)) pressed = 5;
    if (pressed >= 0) _controls.value++;
  }

  void _up(PointerEvent e) {
    final c = column;
    final was = pressed;
    if (was < 0 || c == null) return;
    pressed = -1;
    _controls.value++;
    final p = e.localPosition;
    if (e is! PointerUpEvent) return;
    if (was < 5 && c.chip(was).inflate(14).contains(p)) pickThread(was);
  }

  double _lift = 0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: _S.background,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final c = _Column(
            size.width,
            size.height,
            mq.padding.top,
            mq.padding.bottom,
          );
          if (!c.same(column)) {
            column = c;
            final g = StitchGeo(size.width, size.height, c.hero);
            if (!g.same(engine.geo)) {
              engine.geo = g;
              engine.needle = (g.parkX, g.parkY, g.parkX - 30, g.parkY, 0);
              _bake();
            }
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          final kb = mq.viewInsets.bottom;
          if (kb != _kbTo) {
            _kbFrom = keyboard;
            _kbTo = kb;
            _kbAt = now;
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          return ListenableBuilder(
            listenable: _live,
            builder: (context, child) {
              _lift = math.max(0.0, keyboard - (c.h - c.field.bottom - 12));
              return Transform.translate(
                offset: Offset(0, -_lift),
                child: child,
              );
            },
            child: Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _StaticPainter(this, _static)),
                  ),
                ),
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _ControlsPainter(this, _controls),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: _down,
                    onPointerUp: _up,
                    onPointerCancel: _up,
                    child: CustomPaint(painter: _LivePainter(this, _live)),
                  ),
                ),
                Positioned.fromRect(
                  rect: c.hero,
                  child: Semantics(
                    button: true,
                    label:
                        'Sampler preview reading ${text.isEmpty ? 'nothing yet' : text}. Double tap to edit the name.',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.previewTime == null
                          ? focus.requestFocus
                          : null,
                    ),
                  ),
                ),
                Positioned(
                  left: c.field.left + 16,
                  top: c.field.top + 10 + 14.3,
                  width: c.field.width - 32 - 48,
                  height: 27.9,
                  child: Semantics(
                    label: 'Name on the sampler',
                    textField: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: ListenableBuilder(
                        listenable: _controls,
                        builder: (context, _) => EditableText(
                          controller: field,
                          focusNode: focus,
                          maxLines: 1,
                          style: typeStyle(
                            20,
                            _S.ink,
                            weight: FontWeight.w600,
                            lineHeight: 23.9,
                            kerning: .38,
                          ),
                          cursorColor: stitchColor(
                            StitchArt.threads[thread].$2,
                          ),
                          backgroundCursorColor: _S.muted,
                          selectionColor: stitchColor(
                            StitchArt.threads[thread].$2,
                            .25,
                          ),
                          textCapitalization: TextCapitalization.words,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => focus.unfocus(),
                        ),
                      ),
                    ),
                  ),
                ),
                for (var i = 0; i < 5; i++)
                  Positioned.fromRect(
                    rect: c.chip(i).inflate(6),
                    child: Semantics(
                      button: true,
                      selected: thread == i,
                      label: '${StitchArt.threads[i].$1} thread',
                      onTap: () => pickThread(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
                Positioned.fromRect(
                  rect: c.save,
                  child: Semantics(
                    button: true,
                    label: 'Save sampler',
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

TextStyle _sf(
  double size,
  Color color, {
  FontWeight? weight,
  double? lineHeight,
  double kerning = 0,
  bool tabular = false,
}) => typeStyle(
  size,
  color,
  weight: weight,
  lineHeight: lineHeight,
  kerning: kerning,
  tabular: tabular,
);

/// The baked scene and every part of the column that never changes.
class _StaticPainter extends CustomPainter {
  _StaticPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final CrossStitchInputState s;

  @override
  void paint(Canvas canvas, Size size) {
    final c = s.column;
    final pic = s.scene;
    if (c == null) return;
    if (pic != null) canvas.drawPicture(pic);

    // Header: back, title, kit badge.
    final cy = c.y0 + 22;
    final back = Offset(40, cy);
    canvas.drawCircle(
      back + const Offset(0, 1),
      20,
      Paint()
        ..color = _S.shade.withValues(alpha: .18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawCircle(
      back + const Offset(0, 6),
      20,
      Paint()
        ..color = _S.shade.withValues(alpha: .08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(
      back,
      20,
      Paint()..color = const Color.fromRGBO(255, 251, 243, .8),
    );
    canvas.drawPath(
      chevronLeft(back),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _S.ink,
    );
    final kit = textPainter(
      'KIT 04',
      _sf(
        11,
        _S.muted,
        weight: FontWeight.w700,
        lineHeight: 13.1,
        kerning: 1.2 + .06,
      ),
    );
    final kw = kit.width + 24;
    final kr = RRect.fromRectAndRadius(
      Rect.fromLTWH(c.w - 20 - kw, cy - 14, kw, 28),
      const Radius.circular(14),
    );
    canvas.drawRRect(
      kr.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _S.ink.withValues(alpha: .18),
    );
    kit.paint(canvas, Offset(kr.left + 12, cy - kit.height / 2));
    final title = textPainter(
      'Stitchbook',
      _sf(
        15,
        _S.ink,
        weight: FontWeight.w600,
        lineHeight: 17.9,
        kerning: .2 - .23,
      ),
    );
    final mid = (60 + kr.left) / 2;
    title.paint(canvas, Offset(mid - title.width / 2, cy - title.height / 2));

    // Title block.
    final t = textPainter(
      'Name your sampler',
      _sf(
        30,
        _S.ink,
        weight: FontWeight.w700,
        lineHeight: 35.8,
        kerning: -.4 + .4,
      ),
    );
    final ty = c.y0 + 44 + 12;
    t.paint(canvas, Offset(20, ty + 18 - t.height / 2));
    final sub = textPainter(
      'Two strands on 14-count aida · up to 10 letters',
      _sf(15, _S.muted, lineHeight: 17.9, kerning: -.23),
    );
    final fit = math.min(1.0, math.max(.85, (c.w - 40) / sub.width));
    canvas
      ..save()
      ..translate(20, ty + 40)
      ..scale(fit, fit);
    sub.paint(canvas, Offset.zero);
    canvas.restore();

    // Stat labels.
    final st = textPainter(
      'STITCHES',
      _sf(12, _S.muted, weight: FontWeight.w600, lineHeight: 14.3, kerning: .4),
    );
    st.paint(canvas, Offset(20, c.statsTop));
    final th = textPainter(
      'THREAD',
      _sf(12, _S.muted, weight: FontWeight.w600, lineHeight: 14.3, kerning: .4),
    );
    th.paint(canvas, Offset(c.w - 20 - th.width, c.statsTop));

    // The field's card.
    final f = c.field;
    final card = RSuperellipse.fromRectAndRadius(f, const Radius.circular(16));
    final rr = RRect.fromRectAndRadius(f, const Radius.circular(16));
    canvas.drawRRect(
      rr.shift(const Offset(0, 1)),
      Paint()
        ..color = _S.shade.withValues(alpha: .16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawRRect(
      rr.shift(const Offset(0, 10)),
      Paint()
        ..color = _S.shade.withValues(alpha: .08)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRSuperellipse(card, Paint()..color = _S.card);
    canvas.drawRSuperellipse(
      card.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          Offset(0, f.top),
          Offset(0, f.top + f.height * .12),
          [
            const Color.fromRGBO(255, 255, 255, .8),
            const Color.fromRGBO(255, 255, 255, 0),
          ],
        ),
    );
    textPainter(
      'Name on the sampler',
      _sf(12, _S.muted, weight: FontWeight.w600, lineHeight: 14.3),
    ).paint(canvas, Offset(f.left + 16, f.top + 10));
  }

  @override
  bool shouldRepaint(_StaticPainter oldDelegate) => false;
}

/// The skein chips, their ring and the save button.
class _ControlsPainter extends CustomPainter {
  _ControlsPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final CrossStitchInputState s;
  static const _brown = Color.fromRGBO(46, 30, 20, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final c = s.column;
    if (c == null) return;
    for (var i = 0; i < 5; i++) {
      final r = c.chip(i);
      paintAbout(
        canvas,
        r.center,
        scale: s.pressed == i ? .94 : 1,
        () => _chip(canvas, r, StitchArt.threads[i].$2),
      );
    }
    final save = c.save;
    paintAbout(canvas, save.center, scale: s.pressed == 5 ? .97 : 1, () {
      final cap = RRect.fromRectAndRadius(
        save,
        Radius.circular(save.height / 2),
      );
      canvas.drawRRect(
        cap.shift(const Offset(0, 2)),
        Paint()
          ..color = _S.ink.withValues(alpha: .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
      );
      canvas.drawRRect(
        cap.shift(const Offset(0, 12)),
        Paint()
          ..color = _S.ink.withValues(alpha: .18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawRRect(cap, Paint()..color = _S.ink);
      canvas.drawRRect(
        cap.deflate(.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..shader = ui.Gradient.linear(
            Offset(0, save.top),
            Offset(0, save.center.dy),
            [
              const Color.fromRGBO(255, 255, 255, .12),
              const Color.fromRGBO(255, 255, 255, 0),
            ],
          ),
      );
      final label = textPainter(
        'Save sampler',
        _sf(
          17,
          rgb(0xF6EEDF),
          weight: FontWeight.w600,
          lineHeight: 20.3,
          kerning: -.43,
        ),
      );
      label.paint(
        canvas,
        save.center - Offset(label.width / 2, label.height / 2),
      );
    });
  }

  void _chip(Canvas canvas, Rect r, StitchRGB c) {
    final o = Path()..addOval(r);
    canvas.drawOval(
      r.shift(const Offset(0, 1)),
      Paint()
        ..color = _brown.withValues(alpha: .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawOval(
      r.shift(const Offset(0, 4)),
      Paint()
        ..color = _brown.withValues(alpha: .14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawOval(r, Paint()..color = stitchColor(c));
    // Inner shadows: dark from below (y -3, radius 3), light from above (y 2, radius 1.5).
    canvas
      ..save()
      ..clipPath(o);
    for (final (dy, sigma, color) in const [
      (-3.0, 1.5, Color.fromRGBO(0, 0, 0, .22)),
      (2.0, .75, Color.fromRGBO(255, 255, 255, .28)),
    ]) {
      final ring = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(r.inflate(12))
        ..addOval(r.shift(Offset(0, dy)));
      canvas.drawPath(
        ring,
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
      );
    }
    canvas.restore();
    // The gloss: a small rounded bar, turned -20 degrees, at (8, 6) from the corner.
    final g = Rect.fromLTWH(r.left + 8, r.top + 6, 14, 8);
    paintAbout(canvas, g.center, rotation: -20 * math.pi / 180, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(g, const Radius.circular(4)),
        Paint()..color = const Color.fromRGBO(255, 255, 255, .28),
      );
    });
  }

  @override
  bool shouldRepaint(_ControlsPainter oldDelegate) => false;
}

/// The name's stitches, the needle, the counters, the thread's name, the chip ring and the field's
/// placeholder and count.
class _LivePainter extends CustomPainter {
  _LivePainter(this.s, Listenable repaint) : super(repaint: repaint);
  final CrossStitchInputState s;
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2;
  StitchGlyphs? _glyphs;

  @override
  void paint(Canvas canvas, Size size) {
    final c = s.column;
    final g = s.engine.geo;
    if (c == null || g == null || s.scene == null) return;
    final e = s.engine;
    final painter = s.stitches;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    switch (e.mode) {
      case StitchMode.auto:
      case StitchMode.still:
        painter.loopFrame(
          canvas,
          g,
          t: e.mode == StitchMode.auto ? e.loopT : 0,
          alpha: 1,
          withNeedle: true,
          rest: e.restL,
          second: e.secondL,
        );
      case StitchMode.user:
      case StitchMode.back:
        final u = e.user;
        final now = e.now;
        final k = e.returnK;
        final rgb = u.colour(now);
        u.update(now, whole: e.reduced);
        final gl = _glyphs;
        _glyphs =
            gl != null &&
                identical(gl.present, u.present) &&
                identical(gl.glyphOf, u.layout.glyphOf)
            ? gl
            : StitchGlyphs(
                u.sx,
                u.sy,
                u.layout.glyphOf,
                u.present,
                u.layout.first,
              );
        painter.stitches(
          canvas,
          g,
          u.layout.cx,
          u.layout.cy,
          present: u.layout.total.toDouble(),
          rgb: rgb,
          alpha: 1 - k,
          glyphs: _glyphs,
        );
        if (k > 0) {
          painter.loopFrame(
            canvas,
            g,
            t: 0,
            alpha: k,
            withNeedle: false,
            rest: e.restL,
            second: e.secondL,
          );
        }
        final n = e.needle;
        painter.needle(
          canvas,
          x: n.$1 + (g.parkX - n.$1) * k,
          y: n.$2 + (g.parkY - n.$2) * k,
          angle: -.95,
          lift: n.$5 * .5,
          fromX: n.$3,
          fromY: n.$4,
          rgb: rgb,
          alpha: 1,
        );
    }
    canvas.restore();

    // Counter: done / total, rolling.
    final counts = e.counts;
    final dy = c.statsTop + 14.3 + 2;
    var x = 20.0;
    x = _digits(canvas, counts.$1, x, dy);
    final slash = textPainter(
      ' / ',
      _sf(
        17,
        _S.muted,
        weight: FontWeight.w600,
        lineHeight: 20.3,
        kerning: -.43,
        tabular: true,
      ),
    );
    slash.paint(canvas, Offset(x, dy + _S.digitH / 2 - slash.height / 2));
    x += slash.width;
    _digits(canvas, counts.$2, x, dy);

    // Thread name, rolling to the chosen one.
    final pos = e.chipPos;
    final right = c.w - 20;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(right - 96, dy, 96, _S.digitH));
    for (var i = 0; i < StitchArt.threads.length; i++) {
      final d = i - pos;
      final a = math.max(0.0, 1 - d.abs() * 1.2);
      if (a <= .001) continue;
      final name = textPainter(
        StitchArt.threads[i].$1,
        _sf(
          17,
          _S.ink,
          weight: FontWeight.w700,
          lineHeight: 20.3,
          kerning: -.43,
        ),
      );
      final top = dy + d * _S.digitH;
      paintGroup(canvas, Rect.fromLTWH(right - 96, top, 96, _S.digitH), a, () {
        name.paint(
          canvas,
          Offset(right - name.width, top + _S.digitH / 2 - name.height / 2),
        );
      });
    }
    canvas.restore();

    // The chip ring.
    final rc = Offset(
      c.chipsLeft + _S.chip / 2 + pos * (_S.chip + _S.chipGap),
      c.chips.top + 4 + _S.chip / 2,
    );
    canvas.drawCircle(rc, (_S.chip + 10) / 2 - 1, _ring..color = _S.ink);

    // The field: placeholder and count.
    final f = c.field;
    final n = s.text.runes.length;
    if (n == 0) {
      final ph = textPainter(
        'Type a name',
        _sf(
          20,
          rgb(0xB3A594),
          weight: FontWeight.w600,
          lineHeight: 23.9,
          kerning: .38,
        ),
      );
      ph.paint(canvas, Offset(f.left + 16, f.top + 10 + 14.3 + 2));
    }
    final count = textPainter(
      '$n/${CrossStitchFont.maxLetters}',
      _sf(13, rgb(0xA8988A), lineHeight: 15.5, kerning: -.08, tabular: true),
    );
    count.paint(
      canvas,
      Offset(f.right - 16 - count.width, f.bottom - 12 - count.height),
    );
  }

  /// A rolling counter of three places, 12 pt each: a strip 0...9, 0 per place.
  double _digits(Canvas canvas, double value, double x, double y) {
    final v = math.max(0.0, value);
    for (var k = 2; k >= 0; k--) {
      final p = math.pow(10, k).toDouble();
      double pos;
      if (k == 0) {
        pos = v - (v / 10).floor() * 10;
      } else {
        final d = (v / p).floor() % 10;
        final lower = v - (v / p).floor() * p;
        pos = d + math.max(0.0, lower - (p - 1));
      }
      final a = k == 0 ? 1.0 : math.min(1.0, math.max(0.0, v - p + 1));
      if (a > .001) {
        final box = Rect.fromLTWH(x, y, 12, _S.digitH);
        canvas
          ..save()
          ..clipRect(box);
        paintGroup(canvas, box, a, () {
          final first = pos.floor();
          for (var n = first; n <= first + 1 && n <= 10; n++) {
            final digit = textPainter(
              '${n % 10}',
              _sf(
                18,
                _S.ink,
                weight: FontWeight.w700,
                lineHeight: 21.5,
                kerning: -.44,
                tabular: true,
              ),
            );
            final top = y + (n - pos) * _S.digitH;
            digit.paint(
              canvas,
              Offset(
                x + 6 - digit.width / 2,
                top + _S.digitH / 2 - digit.height / 2,
              ),
            );
          }
        });
        canvas.restore();
      }
      x += 12;
    }
    return x;
  }

  @override
  bool shouldRepaint(_LivePainter oldDelegate) => false;
}
