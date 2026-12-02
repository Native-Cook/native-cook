import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = NoodleNetOrbitMotion;

/// An evening breathing session on warm black: one thin cream circle and a glowing red bead, with
/// the phase (Inhale, Hold, Exhale) set large in Instrument Serif in the middle. Breathing in, the
/// bead sinks towards the centre and drags the rim into a woven net while an amber warmth swells;
/// holding keeps it taut; breathing out lets the rim spring back.
///
/// [autoPlay] plays the 8 s loop. Dragging anywhere moves the bead (light haptic on touch-down);
/// 2 s after release it eases home over 0.8 s and the loop starts again. Reduce Motion: the rest
/// frame, still, and the drag is off (as in Swift). "End session" has no action in the source.
class NoodleNetOrbit extends StatefulWidget {
  const NoodleNetOrbit({
    super.key,
    this.brand = 'unwind',
    this.pattern = '4 · 7 · 8',
    this.round = 'ROUND 2 OF 4',
    this.session = 'Evening wind-down · 6 min',
    this.action = 'End session',
    this.autoPlay = true,
    this.previewTime,
  });

  final String brand, pattern, round, session, action;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<NoodleNetOrbit> createState() => NoodleNetOrbitState();
}

class NoodleNetOrbitState extends State<NoodleNetOrbit>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _NetPainter(this, _repaint);
  final frame = NoodleFrame();

  /// Clock seconds when the current loop began; the weave's phase counts from it.
  double loopOrigin = 0;
  bool touching = false;

  /// Clock seconds of the last release, until the bead is home again.
  double? released;
  double userAngle = _M.restAngle, userPress = 0;
  int _pointers = 0;
  Size _size = Size.zero;

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving =>
      !_previewing &&
      !reducedMotion &&
      (widget.autoPlay || touching || released != null);

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      touching = false;
      released = null;
      _pointers = 0;
    }
    _compute();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(NoodleNetOrbit old) {
    super.didUpdateWidget(old);
    _compute();
    _repaint.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final r = released;
    if (r != null && !touching && now >= r + _M.hold + _M.returnDuration) {
      loopOrigin = r + _M.hold + _M.returnDuration;
      released = null;
    }
    _compute();
    _repaint.value++;
  }

  /// Swift's `frame(at:)`.
  void _compute() {
    final f = frame;
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      _M.film(f, t, t);
      return;
    }
    if (reducedMotion) {
      _M.rest(f);
      return;
    }
    if (touching) {
      f
        ..angle = userAngle
        ..press = userPress
        ..time = 0
        ..phase = 4 * math.pi * (now - loopOrigin) / _M.loop
        ..touching = true;
      return;
    }
    var start = loopOrigin;
    final r = released;
    if (r != null) {
      final since = now - r;
      if (since < _M.hold + _M.returnDuration) {
        final k = _M.cubic(clamp01((since - _M.hold) / _M.returnDuration));
        final delta = math.atan2(
          math.sin(_M.restAngle - userAngle),
          math.cos(_M.restAngle - userAngle),
        );
        f
          ..angle = userAngle + delta * k
          ..press = userPress * (1 - k)
          ..time = 0
          ..phase = 0
          ..touching = false;
        return;
      }
      start = r + _M.hold + _M.returnDuration;
    }
    final duration = math.max(0.0, now - start);
    if (widget.autoPlay) {
      _M.film(f, duration % _M.loop, duration);
    } else {
      _M.rest(f);
    }
  }

  void _follow(Offset p) {
    final radius = _M.radius(_size.width);
    final dx = p.dx - _size.width / 2, dy = p.dy - _size.height * .47;
    userAngle = math.atan2(dy, dx);
    userPress =
        ((radius - _M.beadGap - math.sqrt(dx * dx + dy * dy)) / _M.inward)
            .clamp(0.0, 1.15);
  }

  void _down(PointerDownEvent e) {
    if (_previewing || reducedMotion) return;
    _pointers++;
    if (!touching) {
      final r = released;
      if (r != null) {
        loopOrigin = math.min(now, r + _M.hold + _M.returnDuration);
      }
      touching = true;
      released = null;
      HapticFeedback.lightImpact();
    }
    _follow(e.localPosition);
    _compute();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!touching) return;
    _follow(e.localPosition);
    _compute();
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (!touching) return;
    _pointers = math.max(0, _pointers - 1);
    if (_pointers > 0) return;
    touching = false;
    released = now;
    _compute();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _painter.insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: CustomPaint(size: _size, painter: _painter),
        );
      },
    );
  }
}

class _NetPainter extends CustomPainter {
  _NetPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final NoodleNetOrbitState state;
  EdgeInsets insets = EdgeInsets.zero;

  static const _cream = Color(0xFFF3EDE4);
  static final _dim = rgb(_M.cream, .5);
  static final _faint = rgb(_M.cream, .18);
  static const _italic = 'NoodleNetOrbitInstrumentSerifItalic';
  static const _regular = 'NoodleNetOrbitInstrumentSerifRegular';
  // Instrument Serif's line box: ascent .99 + descent .31 em.
  static const _ascent = .99, _box = 1.3;

  static final _brandStyle = TextStyle(
    fontFamily: _italic,
    fontSize: 30,
    color: _cream,
  );
  static final _wordStyle = TextStyle(
    fontFamily: _italic,
    fontSize: 58,
    color: _cream,
  );
  static final _sessionStyle = TextStyle(
    fontFamily: _regular,
    fontSize: 20,
    color: _dim,
  );
  static final _patternStyle = typeStyle(
    13,
    _cream,
    weight: FontWeight.w600,
    kerning: 1,
  );
  static final _roundStyle = typeStyle(
    12,
    _dim,
    weight: FontWeight.w600,
    kerning: 3,
  );
  static final _actionStyle = typeStyle(
    15,
    _cream,
    weight: FontWeight.w600,
    kerning: .3,
  );

  final _background = Paint();
  final _warm = Paint();
  final _rimPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _cream;
  final _weavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round;
  final _hairline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = _faint;
  final _fill = Paint();
  final _rim = Path(), _weave = Path();
  Size _shaded = Size.zero;

  // The band's shape for this frame.
  double _cx = 0, _cy = 0, _radius = 0, _angle = 0, _half = 0, _in = 0;
  double _out = 0;

  void _shade(Size size, Offset centre, double radius) {
    if (_shaded == size) return;
    _shaded = size;
    _background.shader = ui.Gradient.radial(centre, size.height * .6, [
      rgb(_M.lift),
      rgb(_M.background),
    ]);
    _warm.shader = ui.Gradient.radial(
      centre,
      radius,
      [rgb(_M.warm, .30), rgb(_M.warm, .08), rgb(_M.warm, 0)],
      [0, .6, 1],
    );
  }

  /// `bandPoint`: a point of the pulled-in band at arc fraction [s] and depth fraction [q].
  void _point(Path path, bool first, double s, double q) {
    final e = math.pow(math.sin(math.pi * clamp01(s)), 2).toDouble();
    final inner = _radius - _in * e;
    final outer = _radius + _out * e;
    final phi = _angle - _half + 2 * _half * s;
    final r = inner + (outer - inner) * q;
    final x = _cx + math.cos(phi) * r, y = _cy + math.sin(phi) * r;
    first ? path.moveTo(x, y) : path.lineTo(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.frame;
    final w = size.width, h = size.height;
    final radius = _M.radius(w);
    final centre = Offset(w / 2, h * .47);
    _shade(size, centre, radius);
    canvas.drawRect(Offset.zero & size, _background);
    _net(canvas, centre, radius, f);
    _text(canvas, size, centre, radius, f);
  }

  void _net(Canvas canvas, Offset centre, double radius, NoodleFrame f) {
    final p = math.max(0.0, f.press);
    _cx = centre.dx;
    _cy = centre.dy;
    _radius = radius;
    _angle = f.angle;
    _half = .55 + .25 * math.min(1.0, p);
    _in = _M.inward * p;
    _out = _M.bulge * p;
    final breath = math.min(1.0, p);

    final warmRadius = radius * (.7 + .3 * breath);
    _warm.color = Color.fromRGBO(255, 255, 255, .25 + .75 * breath);
    canvas.drawCircle(centre, warmRadius, _warm);

    _rim.reset();
    for (var i = 0; i <= 160; i++) {
      final phi = f.angle + _half + (2 * math.pi - 2 * _half) * i / 160;
      final x = _cx + math.cos(phi) * radius, y = _cy + math.sin(phi) * radius;
      i == 0 ? _rim.moveTo(x, y) : _rim.lineTo(x, y);
    }
    for (var edge = 0; edge < 2; edge++) {
      for (var i = 0; i <= 60; i++) {
        _point(_rim, i == 0, i / 60, edge.toDouble());
      }
    }
    canvas.drawPath(_rim, _rimPaint);

    final show = smoothstep(p / .25);
    if (show > .01) {
      _weave.reset();
      for (var k = 1; k < 5; k++) {
        final base = k / 5;
        for (var i = 0; i <= 60; i++) {
          final s = i / 60;
          final q = clamp01(
            base + .17 * math.sin(math.pi * 3 * s + k * 1.7 + f.phase),
          );
          _point(_weave, i == 0, s, q);
        }
      }
      for (var j = 0; j < 8; j++) {
        final s0 = (j + .5) / 8;
        for (var i = 0; i <= 20; i++) {
          final q = i / 20;
          final s = s0 + .035 * math.sin(math.pi * 2 * q + j * 1.1 + f.phase);
          _point(_weave, i == 0, s, q);
        }
      }
      _weavePaint.color = rgb(_M.cream, .85 * show);
      canvas.drawPath(_weave, _weavePaint);
    }

    final beadRadius = radius - _M.beadGap - _in;
    final bx = _cx + math.cos(f.angle) * beadRadius;
    final by = _cy + math.sin(f.angle) * beadRadius;
    _fill
      ..color = rgb(_M.bead, .45 + .35 * breath)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 + 8 * breath);
    canvas.drawCircle(Offset(bx, by), 10, _fill);
    _fill
      ..maskFilter = null
      ..color = rgb(_M.bead);
    canvas.drawCircle(Offset(bx, by), 7, _fill);
  }

  /// Paints Instrument Serif text whose SwiftUI line box ([size] * 1.3) is centred in a frame
  /// [frame] tall at [top].
  static void _serif(
    Canvas canvas,
    TextPainter painter,
    double x,
    double top,
    double frame,
    double size,
  ) {
    final baseline = top + (frame - size * _box) / 2 + size * _ascent;
    paintBaseline(canvas, painter, x, baseline);
  }

  void _text(
    Canvas canvas,
    Size size,
    Offset centre,
    double radius,
    NoodleFrame f,
  ) {
    final s = state.widget;
    final w = size.width;

    // Header: the brand on the left, the pattern pill on the right.
    final top = insets.top + 8;
    _serif(canvas, textPainter(s.brand, _brandStyle), 24, top - 4 / 3, 36, 30);
    final pattern = textPainter(s.pattern, _patternStyle);
    final pill = Rect.fromLTWH(
      w - 24 - (pattern.width + 30),
      top + 3,
      pattern.width + 30,
      30,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill.deflate(.5), const Radius.circular(15)),
      _hairline,
    );
    pattern.paint(
      canvas,
      Offset(pill.left + 15, pill.center.dy - pattern.height / 2),
    );

    final round = textPainter(s.round, _roundStyle);
    round.paint(
      canvas,
      Offset(
        (w - round.width) / 2,
        centre.dy - radius - 56 + 8 - round.height / 2,
      ),
    );

    // The phase words cross-fade at 3, 4.6 and 7.2 s.
    final hold = smoothstep((f.time - 3) / .3);
    final out = smoothstep((f.time - 4.6) / .3);
    final inhale = smoothstep((f.time - 7.2) / .3);
    final wordTop = centre.dy - 34;
    _word(canvas, w, wordTop, 'Inhale', f.touching ? 0 : 1 - hold + inhale);
    _word(canvas, w, wordTop, 'Hold', f.touching ? 1 : hold * (1 - out));
    _word(canvas, w, wordTop, 'Exhale', f.touching ? 0 : out * (1 - inhale));

    // Round progress and the session line.
    final y0 = centre.dy + radius + 36;
    final barsLeft = 24 + (w - 48 - 136) / 2;
    for (var k = 0; k < 4; k++) {
      _fill.color = k < 2 ? _cream : _faint;
      canvas.drawRRect(
        RRect.fromLTRBR(
          barsLeft + k * 36,
          y0,
          barsLeft + k * 36 + 28,
          y0 + 3,
          const Radius.circular(2),
        ),
        _fill,
      );
    }
    final session = textPainter(s.session, _sessionStyle);
    _serif(canvas, session, (w - session.width) / 2, y0 + 17, 26, 20);

    // The action pill.
    final action = textPainter(s.action, _actionStyle);
    final button = actionRect(size, action.width);
    canvas.drawRRect(
      RRect.fromRectAndRadius(button.deflate(.5), const Radius.circular(26)),
      _hairline,
    );
    action.paint(
      canvas,
      Offset(
        button.center.dx - action.width / 2,
        button.center.dy - action.height / 2,
      ),
    );
  }

  Rect actionRect(Size size, double textWidth) => Rect.fromCenter(
    center: Offset(size.width / 2, size.height - insets.bottom - 44),
    width: textWidth + 70,
    height: 52,
  );

  void _word(Canvas canvas, double w, double top, String text, double opacity) {
    if (opacity <= .001) return;
    final painter = textPainter(text, _wordStyle);
    final x = (w - painter.width) / 2;
    final y = top + 8 * (1 - opacity) - 10 / 3;
    final clip = Rect.fromLTWH(x, y, painter.width, 68);
    canvas
      ..save()
      ..clipRect(clip);
    paintGroup(
      canvas,
      clip,
      opacity,
      () => _serif(canvas, painter, x, y, 68, 58),
    );
    canvas.restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final action = textPainter(state.widget.action, _actionStyle);
    return [
      CustomPainterSemantics(
        rect: Offset.zero & size,
        properties: const SemanticsProperties(
          label: 'Breathing circle. Drag the red bead to pull the net.',
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: actionRect(size, action.width),
        properties: SemanticsProperties(
          label: state.widget.action,
          button: true,
          textDirection: TextDirection.ltr,
        ),
      ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_NetPainter old) => false;

  @override
  bool shouldRepaint(_NetPainter old) => false;
}
