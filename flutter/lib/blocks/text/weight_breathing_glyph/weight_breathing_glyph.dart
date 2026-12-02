import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = WeightBreathingGlyphMotion;
typedef _O = WeightBreathingGlyphOutline;

/// Weight Breathing Glyph: a type specimen of one giant capital S that breathes between hairline and
/// black along a weight axis (8 s loop, two 4 s breaths: 100 at 0, 4 and 8 s, 900 at 2 and 6 s), with
/// its skeleton (control polygon, on-curve dots, off-curve rings) drawn over it in white with a
/// difference blend, like a font editor.
///
/// Dragging sideways sets the weight (the axis's width spans 100 to 900), with a selection haptic at
/// each hundred; 2 s after the finger lifts the weight eases back to 100 over 0.8 s and the loop starts
/// over. Reduced motion: the S stands at 400 (Regular); a drag still sets the weight and it stays.
class WeightBreathingGlyph extends StatefulWidget {
  const WeightBreathingGlyph({
    super.key,
    this.badge = 'Type specimen 01',
    this.tag = 'Variable',
    this.caption = 'Drag sideways to set the weight',
    this.autoPlay = true,
    this.previewTime,
  });

  final String badge, tag, caption;
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [WeightBreathingGlyphMotion.loop]).
  final double? previewTime;

  @override
  State<WeightBreathingGlyph> createState() => WeightBreathingGlyphState();
}

class WeightBreathingGlyphState extends State<WeightBreathingGlyph>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The loop's own time; stands still while a finger owns the weight.
  double loopTime = 0;

  /// The weight a finger set; null while the loop (or the ease back) drives it.
  double? touched;
  double? _dragBase, _liftAt;
  double _downX = 0, _width = 393;

  bool get _previewing => widget.previewTime != null;
  bool get _settling => _liftAt != null && !reducedMotion;

  /// The weight shown now.
  double get weight {
    final preview = widget.previewTime;
    if (preview != null) return _M.weightAt(preview % _M.loop);
    final lift = _liftAt, from = touched;
    if (_settling && from != null && now - lift! >= _M.idle) {
      return from +
          (100 - from) * ease(_M.backCurve, (now - lift - _M.idle) / _M.back);
    }
    if (from != null) return from;
    if (reducedMotion) return 400;
    if (!widget.autoPlay) return 100;
    return _M.weightAt(loopTime);
  }

  @override
  bool get moving =>
      !_previewing &&
      !reducedMotion &&
      (_liftAt != null || (widget.autoPlay && touched == null));

  @override
  void onTick(double now, double dt) {
    final lift = _liftAt;
    if (lift != null && !reducedMotion) {
      if (now - lift >= _M.idle + _M.back) {
        touched = null;
        _liftAt = null;
        loopTime = 0;
      }
    } else if (touched == null && widget.autoPlay && !reducedMotion) {
      loopTime = (loopTime + dt) % _M.loop;
      if (_M.loop - loopTime < 1e-9) loopTime = 0;
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void didUpdateWidget(WeightBreathingGlyph oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (_previewing || _dragBase != null) return;
    final base = weight;
    _dragBase = base;
    _downX = e.localPosition.dx;
    _liftAt = null;
    touched = base;
    _repaint.value++;
  }

  void _move(PointerMoveEvent e) {
    final base = _dragBase;
    if (base == null) return;
    final next =
        (base +
                (e.localPosition.dx - _downX) *
                    800 /
                    (_width - 48).clamp(1.0, double.infinity))
            .clamp(100.0, 900.0);
    final previous = touched;
    if (previous != null && previous ~/ 100 != next ~/ 100)
      HapticFeedback.selectionClick();
    touched = next;
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (_dragBase == null) return;
    _dragBase = null;
    _liftAt = now;
    wake();
    setState(() {}); // the semantics value
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _M.paper,
      child: LayoutBuilder(
        builder: (context, box) {
          _width = box.maxWidth;
          return Semantics(
            container: true,
            label: 'The letter S',
            value: 'Weight ${weight.round()}',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: CustomPaint(
                size: box.biggest,
                painter: _Painter(this, safe, _repaint),
              ),
            ),
          );
        },
      ),
    );
  }
}

TextStyle _mono(
  double size,
  Color color,
  FontWeight weight, {
  double tracking = 0,
}) => TextStyle(
  fontFamily: '.AppleSystemUIFontMonospaced',
  fontFamilyFallback: const ['SF Mono', 'Menlo', 'Courier'],
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: tracking,
);

class _Painter extends CustomPainter {
  _Painter(this.state, this.safe, Listenable repaint) : super(repaint: repaint);
  final WeightBreathingGlyphState state;
  final EdgeInsets safe;

  static final _points = Float64List(_O.count * 2);
  static final _screen = Float64List(_O.count * 2);
  static final _ghostScreen = Float64List(_O.count * 2);
  static final _outline = Path(), _polygon = Path();
  static Path? _ghost;
  static Object? _ghostKey;
  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _diffFill = Paint()
    ..blendMode = BlendMode.difference
    ..color = const Color(0xFFFFFFFF);
  static final _diffStroke = Paint()
    ..blendMode = BlendMode.difference
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke;

  /// The readout's number, laid out again only when the shown integer changes.
  static final _number = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  );
  static int _numberShown = -1;
  static int _numberFonts = -1;
  static int _fontGeneration = 0;
  static bool _watching = false;

  /// Draws [p] with its box's anchor ([ax], [ay] in 0…1) at ([x], [y]), as `context.draw(_:at:anchor:)`.
  static void _at(
    Canvas canvas,
    TextPainter p,
    double x,
    double y,
    double ax,
    double ay,
  ) => p.paint(canvas, Offset(x - ax * p.width, y - ay * p.height));

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(() => _fontGeneration++);
    }
    final w = size.width, h = size.height, top = safe.top, bottom = safe.bottom;
    final weight = state.weight;
    final widget = state.widget;
    final ink = _M.ink;
    canvas.drawRect(Offset.zero & size, _fill..color = _M.paper);

    // Header.
    final pill = textPainter(
      widget.badge.toUpperCase(),
      _mono(11, rgb(0xFFFFFF), FontWeight.w500, tracking: 1),
    );
    final pillRect = Rect.fromLTWH(24, top + 12, pill.width + 24, 26);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pillRect, const Radius.circular(13)),
      _fill..color = ink,
    );
    _at(canvas, pill, pillRect.center.dx, pillRect.center.dy, .5, .5);
    final tag = textPainter(
      widget.tag.toUpperCase(),
      _mono(11, ink, FontWeight.w500, tracking: 1),
    );
    _at(canvas, tag, w - 24, pillRect.center.dy, 1, .5);
    canvas.drawCircle(
      Offset(w - 24 - tag.width - 14 + 3, pillRect.center.dy),
      3,
      _fill..color = ink,
    );
    final smallStyle = _mono(10, ink.withValues(alpha: .45), FontWeight.w400);
    TextPainter small(String text) => textPainter(text, smallStyle);
    _at(canvas, small('U+0053'), 24, top + 56, 0, .5);
    _at(canvas, small('wght 100–900'), w - 24, top + 56, 1, .5);

    // Panel, laid out from the bottom up.
    final floor = h - bottom - 16;
    final trackY = floor - 44;
    final readout = floor - 76;
    final panelTop = readout - 56;

    // The glyph: fitted to the black advance and to the room above the panel, centred on its advance.
    final roomTop = top + 72, roomBottom = panelTop - 16;
    final k = ((w - 48) / _O.blackAdvance) < ((roomBottom - roomTop) / 1600)
        ? (w - 48) / _O.blackAdvance
        : (roomBottom - roomTop) / 1600;
    final baseline = (roomTop + roomBottom) / 2 + (1510 - 18) * k / 2;
    final advance = _O.at(weight, _points);
    final x0 = w / 2 - advance * k / 2;
    final ghostX0 = w / 2 - _O.blackAdvance * k / 2;

    // Guides at cap height and baseline.
    for (var g = 0; g < 2; g++) {
      final y = g == 0 ? baseline - 1490 * k : baseline;
      canvas.drawRect(
        Rect.fromLTWH(0, y - .25, w, .5),
        _fill..color = ink.withValues(alpha: .18),
      );
      _at(
        canvas,
        small(g == 0 ? 'Cap height 1490' : 'Baseline 0'),
        24,
        y - 4,
        0,
        1,
      );
    }

    final key = (w, h, top, bottom);
    var ghost = _ghost;
    if (ghost == null || _ghostKey != key) {
      _O.at(900, _ghostScreen);
      for (var i = 0; i < _O.count; i++) {
        _ghostScreen[i * 2] = ghostX0 + _ghostScreen[i * 2] * k;
        _ghostScreen[i * 2 + 1] = baseline - _ghostScreen[i * 2 + 1] * k;
      }
      ghost = _ghost = Path();
      _O.contour(ghost, _ghostScreen);
      _ghostKey = key;
    }
    canvas.drawPath(
      ghost,
      _stroke
        ..color = ink.withValues(alpha: .28)
        ..strokeWidth = .75,
    );
    for (var i = 0; i < _O.count; i++) {
      _screen[i * 2] = x0 + _points[i * 2] * k;
      _screen[i * 2 + 1] = baseline - _points[i * 2 + 1] * k;
    }
    _O.contour(_outline, _screen);
    canvas.drawPath(_outline, _fill..color = ink);

    // The skeleton, in white with a difference blend.
    _polygon
      ..reset()
      ..moveTo(_screen[0], _screen[1]);
    for (var i = 1; i < _O.count; i++) {
      _polygon.lineTo(_screen[i * 2], _screen[i * 2 + 1]);
    }
    _polygon.close();
    canvas.drawPath(_polygon, _diffStroke..strokeWidth = .75);
    _diffStroke.strokeWidth = 1;
    for (var i = 0; i < _O.count; i++) {
      final p = Offset(_screen[i * 2], _screen[i * 2 + 1]);
      if (_O.on[i]) {
        canvas.drawCircle(p, 3.2, _diffFill);
      } else {
        canvas.drawCircle(p, 2.4, _diffStroke);
      }
    }

    // Readout.
    final shown = weight.round();
    if (shown != _numberShown || _numberFonts != _fontGeneration) {
      _numberShown = shown;
      _numberFonts = _fontGeneration;
      _number
        ..text = TextSpan(
          text: '$shown',
          style: _mono(56, ink, FontWeight.w500),
        )
        ..layout();
    }
    paintBaseline(canvas, _number, 24, readout);
    paintBaseline(
      canvas,
      textPainter(_M.styleName(weight), _mono(17, ink, FontWeight.w500)),
      w - 24,
      readout,
      anchor: 1,
    );
    paintBaseline(canvas, small('wght'), w - 24, readout - 24, anchor: 1);

    // Axis: a hairline, a tick every 100 (taller at 100, 400 and 900) and the knob.
    final span = w - 48;
    canvas.drawRect(
      Rect.fromLTWH(24, trackY - .5, span, 1),
      _fill..color = ink.withValues(alpha: .3),
    );
    for (var step = 0; step <= 8; step++) {
      final x = 24 + span * step / 8;
      final major = step == 0 || step == 3 || step == 8;
      final th = major ? 10.0 : 6.0;
      canvas.drawRect(
        Rect.fromLTWH(x - .5, trackY - th, 1, th),
        _fill..color = ink.withValues(alpha: major ? .6 : .3),
      );
    }
    _at(canvas, small('100'), 24, floor - 26, 0, .5);
    _at(canvas, small('400'), 24 + span * 300 / 800, floor - 26, .5, .5);
    _at(canvas, small('900'), w - 24, floor - 26, 1, .5);
    final knobX = 24 + span * (weight - 100) / 800;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(knobX - 2, trackY - 16, 4, 24),
        const Radius.circular(2),
      ),
      _fill..color = ink,
    );
    final caption = textPainter(
      widget.caption,
      _mono(11, ink.withValues(alpha: .5), FontWeight.w400),
    );
    _at(canvas, caption, 24, floor, 0, 1);
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state || old.safe != safe;
}
