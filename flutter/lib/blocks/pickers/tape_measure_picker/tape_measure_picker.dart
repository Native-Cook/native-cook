import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

const _background = Color(0xFFEFEBE4),
    _ink = Color(0xFF1D1B17),
    _inkSoft = Color(0xFF6E685E);
const _digitSize = 84.0, _digitLine = 92.0, _digitW = 52.0, _weightKg = 72.0;

/// "Fitline · Your height": a height picker that is a tape measure. Pull the yellow tape out of its
/// case and the value under the red hairline is your height; let go and it springs to the nearest
/// centimetre; flick it left and it reels in to the minimum with a whip. The readout is a mechanical
/// counter whose units wheel turns with the tape. Two seconds after the last touch it eases back to
/// 178 cm (0.9 s) and the 8 s loop restarts.
class TapeMeasurePicker extends StatefulWidget {
  const TapeMeasurePicker({super.key, this.autoPlay = false, this.previewTime});

  static const loop = TapeMotion.loop;
  final bool autoPlay;
  final double? previewTime;

  @override
  State<TapeMeasurePicker> createState() => TapeMeasurePickerState();
}

class TapeMeasurePickerState extends State<TapeMeasurePicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = TapeEngine();
  final frame = ValueNotifier(0);
  final kit = TapePainterKit();
  bool active = false;
  TapeGeo? geo;
  int? _pointer;
  bool _backPressed = false, _continuePressed = false;
  (ui.Image, ui.Image)? art;
  Object? artKey;

  bool get auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving => widget.previewTime == null && (auto || active);

  @override
  void initState() {
    super.initState();
    engine
      ..onDetent = HapticFeedback.selectionClick
      ..onSnap = HapticFeedback.lightImpact;
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _preview();
  }

  void _fontsChanged() {
    _dropArt();
    frame.value++;
  }

  void _dropArt() {
    art?.$1.dispose();
    art?.$2.dispose();
    art = null;
  }

  void _preview() {
    final t = widget.previewTime;
    if (t == null) return;
    final tt = reducedMotion ? 0.0 : t % TapeMotion.loop;
    engine
      ..value = TapeMotion.loopValue(tt)
      ..amp = TapeMotion.loopWobble(tt)
      ..phase = (tt * TapeMotion.waveHz) % 1 * math.pi * 2;
  }

  @override
  void didUpdateWidget(TapeMeasurePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) engine.reset();
    _preview();
    wake();
    frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.reset();
    _preview();
  }

  @override
  void onTick(double now, double dt) {
    engine.step(now, auto: auto, reduced: reducedMotion);
    if (engine.idle) active = false;
    frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropArt();
    frame.dispose();
    super.dispose();
  }

  Rect _touchArea(TapeGeo g) =>
      Rect.fromLTWH(TapeGeo.caseX, g.tapeY - 80, g.w - TapeGeo.caseX, 160);

  void _down(PointerDownEvent e) {
    final g = geo;
    if (g == null ||
        _pointer != null ||
        widget.previewTime != null ||
        !_touchArea(g).contains(e.localPosition)) {
      return;
    }
    _pointer = e.pointer;
    active = true;
    engine.touch(e.localPosition.dx, _stamp(e), now);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    engine.touch(e.localPosition.dx, _stamp(e), now);
  }

  /// The event's own time for the finger's speed; synthetic events stamped zero use the block's clock.
  double _stamp(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    engine.release(now, reduced: reducedMotion);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final dpr = View.maybeOf(context)?.devicePixelRatio ?? 3;
    return ColoredBox(
      color: _background,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          if (geo?.w != size.width || geo?.h != size.height)
            geo = TapeGeo(size.width, size.height);
          final g = geo!;
          final area = _touchArea(g);
          final buttonTop = size.height - math.max(insets.bottom, 16) - 8 - 56;
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: ExcludeSemantics(
                    child: ClipRect(
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _TapePainter(this, insets, dpr),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: area,
                child: ValueListenableBuilder(
                  valueListenable: frame,
                  builder: (context, _, _) => Semantics(
                    label: 'Tape measure. Drag sideways to set your height.',
                    value: '${_cm()} centimetres',
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                top: insets.top + 6 + 2,
                width: 40,
                height: 40,
                child: Semantics(
                  button: true,
                  label: 'Back',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (_) => setState(() => _backPressed = true),
                    onTapUp: (_) => setState(() => _backPressed = false),
                    onTapCancel: () => setState(() => _backPressed = false),
                    onTap: () {},
                  ),
                ),
              ),
              Positioned(
                left: 20,
                top: buttonTop,
                width: size.width - 40,
                height: 56,
                child: Semantics(
                  button: true,
                  label: 'Continue',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (_) => setState(() => _continuePressed = true),
                    onTapUp: (_) => setState(() => _continuePressed = false),
                    onTapCancel: () => setState(() => _continuePressed = false),
                    onTap: () {},
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  int _cm() => TapeMotion.round(
    engine.value.clamp(TapeMotion.minValue, TapeMotion.maxValue),
  ).toInt();
}

class _TapePainter extends CustomPainter {
  _TapePainter(this.state, this.insets, this.dpr)
    : backPressed = state._backPressed,
      continuePressed = state._continuePressed,
      super(repaint: state.frame);
  final TapeMeasurePickerState state;
  final EdgeInsets insets;
  final double dpr;
  final bool backPressed, continuePressed;

  static final _fill = Paint();
  static final _shadowTight = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5);
  static final _shadow4 = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
  static final _shadow6 = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _shadow7 = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  static final _chevron = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.3
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _ink;
  static final _topFade = Paint(), _bottomFade = Paint();
  static double _fadeTop = double.nan;

  @override
  void paint(Canvas canvas, Size size) {
    final g = state.geo!;
    final e = state.engine;
    final key = (g.w, g.h, dpr);
    if (state.art == null || state.artKey != key) {
      state._dropArt();
      state.art = TapeArt.render(g, math.min(dpr, 3));
      state.artKey = key;
    }
    final (bg, body) = state.art!;
    final dst = Rect.fromLTWH(0, 0, g.w, g.h);
    _fill.filterQuality = FilterQuality.medium;
    canvas.drawImageRect(
      bg,
      Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
      dst,
      _fill,
    );
    state.kit.draw(canvas, g, e.value, e.amp, e.phase);
    canvas.drawImageRect(
      body,
      Rect.fromLTWH(0, 0, body.width.toDouble(), body.height.toDouble()),
      dst,
      _fill,
    );
    final cm = state._cm();
    _nav(canvas, size.width);
    _title(canvas, size.width);
    _readout(canvas, g, e.value, cm, size.width);
    final hint = textPainter(
      'Drag the tape · flick left to reel it in',
      typeStyle(13, _inkSoft, weight: FontWeight.w500),
      width: size.width - 48,
      align: TextAlign.center,
    );
    hint.paint(canvas, Offset(24, g.tapeY + TapeGeo.tapeH / 2 + 30));
    _stats(
      canvas,
      Rect.fromLTWH(20, g.tapeY + TapeGeo.tapeH / 2 + 62, size.width - 40, 0),
      cm,
    );
    _continue(
      canvas,
      Rect.fromLTWH(
        20,
        size.height - math.max(insets.bottom, 16) - 8 - 56,
        size.width - 40,
        56,
      ),
    );
  }

  void _pressed(Canvas canvas, Rect rect, bool pressed, void Function() draw) {
    if (!pressed) return draw();
    paintGroup(
      canvas,
      rect.inflate(16),
      .9,
      () => paintAbout(canvas, rect.center, scale: .97, draw),
    );
  }

  void _nav(Canvas canvas, double width) {
    final top = insets.top + 6;
    final back = Rect.fromLTWH(16, top + 2, 40, 40);
    _pressed(canvas, back, backPressed, () {
      final c = back.center;
      canvas.drawCircle(
        c.translate(0, 6),
        20,
        _shadow4..color = const Color.fromRGBO(60, 44, 20, .08),
      );
      canvas.drawCircle(
        c.translate(0, 1),
        20,
        _shadowTight..color = const Color.fromRGBO(60, 44, 20, .12),
      );
      canvas.drawCircle(c, 20, _fill..color = rgb(0xFFFDF8, .8));
      // SF Symbol chevron.left, 17 pt semibold, drawn as a path.
      final path = Path()
        ..moveTo(c.dx + 2.6, c.dy - 7.6)
        ..lineTo(c.dx - 4.4, c.dy)
        ..lineTo(c.dx + 2.6, c.dy + 7.6);
      canvas.drawPath(path, _chevron);
    });
    final skip = textPainter(
      'Skip',
      typeStyle(15, _inkSoft, weight: FontWeight.w500),
    );
    final right = 16 + width - 36;
    skip.paint(canvas, Offset(right - skip.width, top + 22 - skip.height / 2));
    final left = 16 + 40 + 16.0, end = right - skip.width - 16;
    final w = (end - left - 4 * 5) / 6;
    for (var i = 0; i < 6; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left + i * (w + 4), top + 20, w, 4),
          const Radius.circular(2),
        ),
        _fill..color = i < 3 ? _ink : _ink.withValues(alpha: .1),
      );
    }
  }

  void _title(Canvas canvas, double width) {
    final top = insets.top + 62;
    final kicker = textPainter(
      'STEP 3 OF 6 · BODY',
      typeStyle(
        11,
        const Color(0xFFB07D06),
        weight: FontWeight.w700,
        kerning: 1.6,
      ),
    );
    final title = textPainter(
      'How tall are you?',
      typeStyle(30, _ink, weight: FontWeight.w700, kerning: -.5),
    );
    final body = textPainter(
      'Pull the tape out to your height. It tunes your stride and calorie burn.',
      typeStyle(15, _inkSoft, lineHeight: 15 * 1.193 + 3),
      width: width - 48,
    );
    kicker.paint(canvas, Offset(24, top));
    title.paint(canvas, Offset(24, top + kicker.height + 6));
    body.paint(canvas, Offset(24, top + kicker.height + 6 + title.height + 6));
  }

  void _readout(Canvas canvas, TapeGeo g, double value, int cm, double width) {
    final top = math.max(insets.top + 174, g.caseY - _digitLine - 34);
    const x0 = 24.0;
    final digit = typeStyle(
      _digitSize,
      _ink,
      weight: FontWeight.w700,
      kerning: -2,
      tabular: true,
    );
    for (var place = 2; place >= 0; place--) {
      final unit = math.pow(10, place).toDouble();
      final q = math.max(0.0, value) / unit;
      final base = q.floorToDouble() % 10;
      final frac = q - q.floorToDouble();
      final roll = place == 0
          ? frac
          : (frac * unit - (unit - 1)).clamp(0.0, 1.0);
      final pos = base + roll;
      final rect = Rect.fromLTWH(
        x0 + (2 - place) * _digitW,
        top,
        _digitW,
        _digitLine,
      );
      canvas.save();
      canvas.clipRect(rect);
      final first = pos.floor();
      for (var i = first; i <= first + 1 && i <= 10; i++) {
        final t = textPainter('${i % 10}', digit);
        // A trailing letter space is part of SwiftUI's frame: centre the glyph with it.
        t.paint(
          canvas,
          Offset(
            rect.left + (_digitW - t.width) / 2,
            top + (i - pos) * _digitLine + (_digitLine - t.height) / 2,
          ),
        );
      }
      canvas.restore();
    }
    final wheels = Rect.fromLTWH(x0, top, _digitW * 3, _digitLine);
    if (_fadeTop != top) {
      _fadeTop = top;
      _topFade.shader = ui.Gradient.linear(
        Offset(0, top),
        Offset(0, top + 16),
        [_background, _background.withValues(alpha: 0)],
      );
      _bottomFade.shader = ui.Gradient.linear(
        Offset(0, top + _digitLine - 16),
        Offset(0, top + _digitLine),
        [_background.withValues(alpha: 0), _background],
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(wheels.left, top, wheels.width, 16),
      _topFade,
    );
    canvas.drawRect(
      Rect.fromLTWH(wheels.left, top + _digitLine - 16, wheels.width, 16),
      _bottomFade,
    );
    final unitLabel = textPainter(
      'cm',
      typeStyle(22, _ink, weight: FontWeight.w600),
    );
    final feet = textPainter(
      TapeMotion.feetInches(cm),
      typeStyle(14, _inkSoft, weight: FontWeight.w500, tabular: true),
    );
    final bottom = top + _digitLine - 16;
    final left = wheels.right + 10;
    feet.paint(canvas, Offset(left, bottom - feet.height));
    unitLabel.paint(
      canvas,
      Offset(left, bottom - feet.height - 2 - unitLabel.height),
    );
  }

  void _stats(Canvas canvas, Rect at, int cm) {
    final m = cm / 100;
    final bmi = _weightKg / (m * m);
    final items = [
      ('Weight', '${_weightKg.toInt()} kg'),
      ('Stride', '${TapeMotion.round(cm * .415).toInt()} cm'),
      ('BMI', bmi.toStringAsFixed(1)),
    ];
    final labelStyle = typeStyle(12, _inkSoft, weight: FontWeight.w500);
    final valueStyle = typeStyle(
      17,
      _ink,
      weight: FontWeight.w600,
      tabular: true,
    );
    final lh = textPainter('Weight', labelStyle).height,
        vh = textPainter('0', valueStyle).height;
    final rect = Rect.fromLTWH(
      at.left,
      at.top,
      at.width,
      14 + lh + 4 + vh + 14,
    );
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(18),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 10)),
      _shadow7..color = const Color.fromRGBO(60, 44, 20, .08),
    );
    canvas.drawRSuperellipse(
      shape.shift(const Offset(0, 1)),
      _shadowTight..color = const Color.fromRGBO(60, 44, 20, .1),
    );
    canvas.drawRSuperellipse(shape, _fill..color = rgb(0xFFFDF8, .72));
    _rim.shader = ui.Gradient.linear(
      rect.topLeft,
      Offset(rect.left, rect.top + rect.height * .08),
      const [Color(0xCCFFFFFF), Color(0x00FFFFFF)],
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        rect.deflate(.5),
        const Radius.circular(17.5),
      ),
      _rim,
    );
    _rim.shader = null;
    final col = rect.width / 3;
    for (var i = 0; i < 3; i++) {
      final cx = rect.left + col * (i + .5);
      final label = textPainter(items[i].$1, labelStyle),
          value = textPainter(items[i].$2, valueStyle);
      label.paint(canvas, Offset(cx - label.width / 2, rect.top + 14));
      value.paint(canvas, Offset(cx - value.width / 2, rect.top + 14 + lh + 4));
      if (i > 0) {
        canvas.drawRect(
          Rect.fromLTWH(rect.left + col * i, rect.top + 14, .5, lh + 4 + vh),
          _fill..color = _ink.withValues(alpha: .14),
        );
      }
    }
  }

  void _continue(Canvas canvas, Rect rect) {
    _pressed(canvas, rect, continuePressed, () {
      final capsule = RRect.fromRectAndRadius(rect, const Radius.circular(28));
      canvas.drawRRect(
        capsule.shift(const Offset(0, 12)),
        _shadow6..color = const Color.fromRGBO(20, 14, 6, .18),
      );
      canvas.drawRRect(
        capsule.shift(const Offset(0, 1)),
        _shadowTight..color = const Color.fromRGBO(20, 14, 6, .3),
      );
      canvas.drawRRect(capsule, _fill..color = const Color(0xFF22201B));
      _rim.shader = ui.Gradient.linear(
        rect.topLeft,
        Offset(rect.left, rect.top + 5.6),
        const [Color(0x1FFFFFFF), Color(0x00FFFFFF)],
      );
      canvas.drawRRect(capsule.deflate(.5), _rim);
      _rim.shader = null;
      final t = textPainter(
        'Continue',
        typeStyle(17, const Color(0xFFF7F3EA), weight: FontWeight.w600),
      );
      t.paint(canvas, rect.center - Offset(t.width / 2, t.height / 2));
    });
  }

  @override
  bool shouldRepaint(_TapePainter old) =>
      old.insets != insets ||
      old.dpr != dpr ||
      old.backPressed != backPressed ||
      old.continuePressed != continuePressed;
}
