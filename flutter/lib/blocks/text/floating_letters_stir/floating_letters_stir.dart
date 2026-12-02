import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';
import 'motion.dart';

/// The water program, loaded once.
abstract final class FloatingLettersStirResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= ui.FragmentProgram.fromAsset(
    'lib/blocks/text/floating_letters_stir/water.frag',
  ).then((p) => program = p);
}

/// Floating Letters Stir — the opening screen of a meditation app. "let it settle" floats on a pale pool as
/// separate letters. A finger stirs the water: letters near its path are carried along, turn and drift, rings
/// run out from the stroke and lift each letter as they pass, and then every letter eases home on its own
/// spring until the phrase reads again.
///
/// The water is one fragment shader (depth gradient, caustics, rings, grain); over it the letters are drawn
/// in SF Rounded bold with a soft shadow on the pool floor, a contact shadow and the bright rim where water
/// clings to a floating thing. The self-playing loop is 10 s and every frame of it is a function of the loop
/// time. A drag (or a tap) anywhere takes over; 2 s after the finger lifts the letters spring home and the
/// loop starts again at t = 0. Under Reduce Motion the phrase rests, the water is still and touch does nothing.
class FloatingLettersStir extends StatefulWidget {
  const FloatingLettersStir({
    super.key,
    this.autoPlay = true,
    this.lines = const ['let it', 'settle'],
    this.previewTime,
  });

  final bool autoPlay;

  /// The phrase, one string per line.
  final List<String> lines;

  /// Freezes the loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  static const loop = FloatingLettersStirMotion.loop;

  @override
  State<FloatingLettersStir> createState() => FloatingLettersStirState();
}

const _ink = Color(0xFF173F47);
const _caption = 'Stir the water, then let it settle.';

class FloatingLettersStirState extends State<FloatingLettersStir>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = FloatingLettersStirModel();
  final _frame = ValueNotifier(0);
  FloatingLettersStirLayout? layout;
  ui.FragmentShader? _shader;
  double _dpr = 3;
  EdgeInsets _insets = EdgeInsets.zero;
  int? _pointer;
  Offset _lastAt = Offset.zero;
  double _lastTime = 0, _vx = 0, _vy = 0;

  bool get _film => widget.autoPlay && !reducedMotion;

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void initState() {
    super.initState();
    model.restart(0);
    final program = FloatingLettersStirResources.program;
    if (program != null) {
      _shader = program.fragmentShader();
    } else {
      FloatingLettersStirResources.load().then((p) {
        if (mounted)
          setState(
            () => _shader = FloatingLettersStirResources.program!
                .fragmentShader(),
          );
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    if (mounted) setState(() => layout = null);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _shader?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    _frame.value++;
  }

  @override
  void didUpdateWidget(FloatingLettersStir oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) => _frame.value++;

  /// Builds the frame the painter draws (the painter calls it, so preview and live share one path).
  void prepare() {
    final l = layout;
    if (l == null) return;
    model.frame(
      now,
      l,
      film: _film,
      reduced: reducedMotion,
      preview: widget.previewTime,
    );
  }

  double _time(PointerEvent e) =>
      e.timeStamp == Duration.zero ? now : e.timeStamp.inMicroseconds / 1e6;

  void _sample(PointerEvent e, {bool first = false}) {
    final l = layout;
    if (l == null) return;
    final t = _time(e);
    if (first) {
      _vx = 0;
      _vy = 0;
    } else {
      final dt = math.max(1 / 240, t - _lastTime);
      final d = e.localPosition - _lastAt;
      _vx += (d.dx / dt - _vx) * .6;
      _vy += (d.dy / dt - _vy) * .6;
    }
    _lastAt = e.localPosition;
    _lastTime = t;
    if (model.touchAt(
      e.localPosition.dx,
      e.localPosition.dy,
      _vx,
      _vy,
      now,
      l,
      film: _film,
    )) {
      HapticFeedback.lightImpact();
    }
    wake();
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || reducedMotion || widget.previewTime != null) return;
    _pointer = e.pointer;
    _sample(e, first: true);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _pointer) _sample(e);
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    model.lift();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    _dpr = mq.devicePixelRatio;
    _insets = mq.padding;
    return ColoredBox(
      color: rgb(0xC5E3E1),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final key = (
            widget.lines.join('\n'),
            size.width,
            size.height,
            mq.padding.top,
          );
          if (layout?.key != key)
            layout = FloatingLettersStirLayout(
              widget.lines,
              size.width,
              size.height,
              mq.padding.top,
            );
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Semantics(
              header: true,
              label:
                  '${widget.lines.join(' ')}. Stir the water with a finger and the letters drift, then settle.',
              child: CustomPaint(
                size: size,
                painter: _Painter(this, _frame),
                child: Semantics(
                  container: true,
                  label: 'Stillwater. Evening unwind, 6 min. Begin',
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final FloatingLettersStirState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _blurred = Paint();
  static final _floor = Paint()
    ..color = const Color.fromRGBO(20, 74, 86, .2)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  static final _contact = Paint()
    ..color = const Color.fromRGBO(12, 52, 62, .3)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  static final _rim = Paint()
    ..color = const Color.fromRGBO(255, 255, 255, .6)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3.2
    ..strokeJoin = StrokeJoin.round
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .9);
  static final _letter = Paint()..color = _ink;

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    s.prepare();
    final m = s.model;
    _water(canvas, size, l, m);

    // The line under the phrase is drawn on the water, so drifting letters pass over it, not under.
    final caption = textPainter(
      _caption,
      typeStyle(17, _ink.withValues(alpha: .62), family: 'CupertinoSystemText'),
    );
    paintBaseline(
      canvas,
      caption,
      size.width / 2,
      l.bottom + l.size * .34 + 17,
      anchor: .5,
    );

    // Shadow on the pool floor (shifted by a passing ring's slope), contact shadow, the rim, the letter.
    _letters(canvas, l, m, _floor, 4, 11, refract: true);
    _letters(canvas, l, m, _contact, 0, 2.5);
    _letters(canvas, l, m, _rim, 0, 0);
    _letters(canvas, l, m, _letter, 0, 0);

    // The ghost finger of the script.
    final z = m.ghost[2];
    if (z > .001) {
      final r = 17 * (1.25 - .25 * z);
      final c = Offset(m.ghost[0], m.ghost[1]);
      _blurred
        ..color = Color.fromRGBO(255, 255, 255, .42 * z)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
      canvas.drawCircle(c, r, _blurred);
      _stroke
        ..color = Color.fromRGBO(255, 255, 255, .85 * z)
        ..strokeWidth = 1.2;
      canvas.drawCircle(c, r, _stroke);
    }
    _chrome(canvas, size);
  }

  void _water(
    Canvas canvas,
    Size size,
    FloatingLettersStirLayout l,
    FloatingLettersStirModel m,
  ) {
    final sh = s._shader;
    if (sh == null) {
      _fill.color = rgb(0xC5E3E1);
      canvas.drawRect(Offset.zero & size, _fill);
      return;
    }
    var i = 0;
    void f(double v) => sh.setFloat(i++, v);
    f(size.width);
    f(size.height);
    f(l.geo.cx);
    f(l.geo.cy);
    f(2 * math.pi * m.amb / FloatingLettersStirMotion.loop);
    f(m.touch[0]);
    f(m.touch[1]);
    f(m.touch[2]);
    f(s._dpr);
    for (var k = 0; k < m.rips.length; k++) {
      f(m.rips[k]);
    }
    // A paint keeps the alpha of its last colour: make it opaque before the shader.
    _fill
      ..color = const Color(0xFF000000)
      ..shader = sh;
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;
  }

  void _letters(
    Canvas canvas,
    FloatingLettersStirLayout l,
    FloatingLettersStirModel m,
    Paint paint,
    double ox,
    double oy, {
    bool refract = false,
  }) {
    final style = floatingLettersStirRounded(l.size, _ink, paint);
    for (var i = 0; i < l.chars.length; i++) {
      final p = m.poses[i];
      final x = l.homes[i].$1 + p.dx + ox + (refract ? p.sx : 0);
      final y = l.homes[i].$2 + p.dy + oy + (refract ? p.sy : 0);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.rot)
        ..scale(p.scale);
      paintBaseline(
        canvas,
        textPainter(l.chars[i], style),
        -l.widths[i] / 2,
        l.size * FloatingLettersStirLayout.pivotUp,
      );
      canvas.restore();
    }
  }

  void _chrome(Canvas canvas, Size size) {
    final ins = s._insets;
    final w = size.width;

    // Wordmark: a ring with a dot, then the name.
    final name = textPainter(
      'Stillwater',
      typeStyle(
        16,
        _ink.withValues(alpha: .82),
        weight: FontWeight.w600,
        kerning: .1,
      ),
    );
    final rowH = math.max(18.0, name.height);
    final rowW = 18 + 8 + name.width;
    final left = (w - rowW) / 2;
    final cy = ins.top + 18 + rowH / 2;
    _stroke
      ..color = _ink.withValues(alpha: .78)
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(left + 9, cy), 9 - .75, _stroke);
    _fill.color = _ink.withValues(alpha: .78);
    canvas.drawCircle(Offset(left + 9, cy), 3, _fill);
    name.paint(canvas, Offset(left + 26, cy - name.height / 2));

    // The button.
    final bw = math.min(w - 48, 420.0);
    final button = Rect.fromLTWH(
      (w - bw) / 2,
      size.height - ins.bottom - 22 - 54,
      bw,
      54,
    );
    final shape = RRect.fromRectAndRadius(button, const Radius.circular(27));
    _blurred
      ..color = const Color.fromRGBO(13, 50, 58, .22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5);
    canvas.drawRRect(shape.shift(const Offset(0, 14)), _blurred);
    _blurred
      ..color = const Color.fromRGBO(13, 50, 58, .32)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5);
    canvas.drawRRect(shape.shift(const Offset(0, 1)), _blurred);
    _fill.color = const Color(0xFF000000);
    _fill.shader = ui.Gradient.linear(
      button.topCenter,
      button.bottomCenter,
      [rgb(0x2C6C77), rgb(0x1F535D), _ink],
      const [0, .55, 1],
    );
    canvas.drawRRect(shape, _fill);
    _fill.shader = null;
    // Inset highlight along the top edge.
    final edge = Path.combine(
      PathOperation.difference,
      Path()..addRRect(shape),
      Path()..addRRect(shape.shift(const Offset(0, 1))),
    );
    _fill.color = const Color.fromRGBO(255, 255, 255, .22);
    canvas.drawPath(edge, _fill);
    final label = textPainter(
      'Begin',
      typeStyle(17, rgb(0xF2F8F6), weight: FontWeight.w600),
    );
    label.paint(
      canvas,
      button.center - Offset(label.width / 2, label.height / 2),
    );

    // The session above it.
    final session = textPainter(
      'Evening unwind · 6 min',
      typeStyle(
        14,
        _ink.withValues(alpha: .6),
        weight: FontWeight.w500,
        tabular: true,
      ),
    );
    session.paint(
      canvas,
      Offset((w - session.width) / 2, button.top - 14 - session.height),
    );
  }

  @override
  bool shouldRepaint(_Painter old) => true;
}
