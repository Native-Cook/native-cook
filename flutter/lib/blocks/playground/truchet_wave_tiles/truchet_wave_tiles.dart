import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TwMetrics;

/// The block's grain shader, loaded once.
abstract final class TruchetWaveTilesResources {
  static ui.FragmentProgram? grain;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    grain = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/truchet_wave_tiles/grain.frag',
    );
  }();
}

/// A full-screen grid of Truchet tiles whose quarter-circle arcs join into continuous lines in two
/// colours. Tiles turn 90° on a spring in waves that travel out from the finger — a tap sends a
/// ring, a drag paints a trail of flips — so the pattern keeps re-knitting. A glass segmented
/// control morphs the tiles between arcs, diagonals and triangles; the swatch beside it crossfades
/// to the next palette, which grows out of the button as a circle.
///
/// [autoPlay] sends four waves (every tile turns a full turn), cycles the styles and the four
/// palettes on a 16 s loop; after a touch the script waits 4 s and starts over. Reduce Motion: no
/// script, tiles snap a quarter on without turning, the style changes on a short fade.
class TruchetWaveTiles extends StatefulWidget {
  const TruchetWaveTiles({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _M.loop;

  @override
  State<TruchetWaveTiles> createState() => TruchetWaveTilesState();
}

enum _Press { none, tiles, control }

class TruchetWaveTilesState extends State<TruchetWaveTiles>
    with SingleTickerProviderStateMixin, EngineClock {
  TwEngine engine = TwEngine();
  final _repaint = ValueNotifier(0);
  Size _size = Size.zero;
  EdgeInsets _padding = EdgeInsets.zero;
  double? _previewBuilt;
  int? _pointer;
  _Press _press = _Press.none;
  double _downAt = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void didUpdateWidget(TruchetWaveTiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _previewBuilt = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  /// Sets the screen size; a preview is a fresh grid played to the moment in 60 Hz frames.
  void _layout(Size size, EdgeInsets padding) {
    _padding = padding;
    final t = widget.previewTime;
    if (t != null) {
      if (_previewBuilt == t && size == _size) return;
      _previewBuilt = t;
      _size = size;
      engine = TwEngine()..resize(size.width, size.height);
      final frames = ((t % _M.loop) * 60).round();
      for (var i = 0; i < frames; i++) {
        engine.step(1 / 60, autoPlay: true, reduced: false);
      }
      return;
    }
    if (size != _size) {
      _size = size;
      engine.resize(size.width, size.height);
    }
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || _pointer != null || engine.active);

  @override
  void onTick(double now, double dt) {
    final selected = engine.selected;
    engine.step(dt, autoPlay: _auto, reduced: reducedMotion);
    // Only the segments' semantics depend on the build; rebuild when the choice changes.
    if (engine.selected != selected) setState(() {});
    _repaint.value++;
  }

  void _feel() {
    final f = engine.felt;
    engine.felt = 0;
    if (f & 2 != 0) HapticFeedback.selectionClick();
    if (f & 1 != 0) HapticFeedback.lightImpact();
  }

  // MARK: geometry of the controls (shared by touch, paint and semantics)

  Rect get _bar {
    final x = (_size.width - _M.controlsWidth) / 2;
    final y = _size.height - _padding.bottom - _M.controlsBottom - _M.swatch;
    return Rect.fromLTWH(x, y, _M.segmentWidth * 3 + _M.barPad * 2, _M.swatch);
  }

  Offset get swatchCentre {
    final b = _bar;
    return Offset(b.right + _M.controlsGap + _M.swatch / 2, b.center.dy);
  }

  int _segmentAt(Offset p) {
    final b = _bar;
    if (!b.contains(p)) return -1;
    final i = ((p.dx - b.left - _M.barPad) / _M.segmentWidth).floor();
    return i.clamp(0, 2);
  }

  bool _onSwatch(Offset p) => (p - swatchCentre).distance <= _M.swatch / 2 + 8;

  // MARK: touch

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    final p = e.localPosition;
    final segment = _segmentAt(p);
    if (segment >= 0) {
      _press = _Press.control;
      engine.pick(segment, reduced: reducedMotion);
    } else if (_onSwatch(p)) {
      _press = _Press.control;
      engine.cycle();
    } else if (_bar.contains(p)) {
      _press = _Press.control;
    } else {
      _press = _Press.tiles;
      _downAt = now;
      engine.touchDown(p.dx, p.dy);
    }
    _feel();
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _press != _Press.tiles) return;
    engine.touchMove(
      e.localPosition.dx,
      e.localPosition.dy,
      reduced: reducedMotion,
    );
    _feel();
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_press == _Press.tiles) {
      if (e is PointerCancelEvent) {
        engine.touchCancel();
      } else {
        engine.touchUp(e.localPosition.dx, e.localPosition.dy, now - _downAt);
      }
    }
    _press = _Press.none;
    _feel();
    setState(() {});
    _repaint.value++;
    wake();
  }

  void _semanticPick(int i) {
    engine.pick(i, reduced: reducedMotion);
    _feel();
    setState(() {});
    wake();
  }

  void _semanticCycle() {
    engine.cycle();
    _feel();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _layout(constraints.biggest, padding);
        final bar = _bar, swatch = swatchCentre;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Truchet tiles',
                  hint: 'Tap to send a wave, drag to flip tiles.',
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Tiles(this, _repaint)),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: bar,
                child: _Glass(
                  radius: bar.height / 2,
                  child: CustomPaint(painter: _Bar(this, _repaint)),
                ),
              ),
              for (var i = 0; i < 3; i++)
                Positioned(
                  left: bar.left + _M.barPad + i * _M.segmentWidth,
                  top: bar.top + _M.barPad,
                  width: _M.segmentWidth,
                  height: _M.segmentHeight,
                  child: Semantics(
                    button: true,
                    selected: engine.selected == i,
                    label: _M.styles[i],
                    onTap: () => _semanticPick(i),
                    child: const SizedBox.expand(),
                  ),
                ),
              Positioned.fromRect(
                rect: Rect.fromCircle(center: swatch, radius: _M.swatch / 2),
                child: Semantics(
                  button: true,
                  label: 'Next palette',
                  onTap: _semanticCycle,
                  child: _Glass(
                    radius: _M.swatch / 2,
                    child: CustomPaint(painter: _Swatch(this, _repaint)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Dark frosted glass with a hairline rim (SwiftUI's dark `.ultraThinMaterial` plus a tint).
class _Glass extends StatelessWidget {
  const _Glass({required this.radius, required this.child});
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: CustomPaint(
        painter: _GlassFill(radius),
        foregroundPainter: _GlassRim(radius),
        child: child,
      ),
    ),
  );
}

class _GlassFill extends CustomPainter {
  _GlassFill(this.radius);
  final double radius;
  static final _material = Paint()..color = const Color(0x52101216);
  static final _tint = Paint()..color = const Color.fromRGBO(10, 12, 18, .28);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..drawRRect(r, _material)
      ..drawRRect(r, _tint);
  }

  @override
  bool shouldRepaint(_GlassFill old) => old.radius != radius;
}

class _GlassRim extends CustomPainter {
  _GlassRim(this.radius);
  final double radius;
  static final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1 / 3
    ..color = const Color.fromRGBO(255, 255, 255, .18);

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(1 / 6),
      Radius.circular(radius - 1 / 6),
    );
    canvas.drawRRect(r, _rim);
  }

  @override
  bool shouldRepaint(_GlassRim old) => old.radius != radius;
}

/// The segmented control's thumb and labels.
class _Bar extends CustomPainter {
  _Bar(this.state, Listenable repaint) : super(repaint: repaint);
  final TruchetWaveTilesState state;
  static final _thumb = Paint()
    ..color = const Color.fromRGBO(255, 255, 255, .9);
  static final _shadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .25)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
  static final _on = typeStyle(
    14,
    rgb(0x141821),
    weight: FontWeight.w600,
    kerning: .1,
  );
  static final _off = typeStyle(
    14,
    const Color.fromRGBO(255, 255, 255, .78),
    weight: FontWeight.w600,
    kerning: .1,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.engine;
    final thumb = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        _M.barPad + e.thumb.value * _M.segmentWidth,
        _M.barPad,
        _M.segmentWidth,
        _M.segmentHeight,
      ),
      const Radius.circular(_M.segmentHeight / 2),
    );
    canvas
      ..drawRRect(thumb.shift(const Offset(0, 2)), _shadow)
      ..drawRRect(thumb, _thumb);
    for (var i = 0; i < 3; i++) {
      final p = textPainter(
        _M.styles[i],
        i == e.selected ? _on : _off,
        maxLines: 1,
      );
      p.paint(
        canvas,
        Offset(
          _M.barPad + (i + .5) * _M.segmentWidth - p.width / 2,
          _M.barPad + (_M.segmentHeight - p.height) / 2,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(_Bar old) => false;
}

/// The swatch: the next palette's ink with its ground in the middle.
class _Swatch extends CustomPainter {
  _Swatch(this.state, Listenable repaint) : super(repaint: repaint);
  final TruchetWaveTilesState state;
  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final next = _M.palette((state.engine.palette.value - .001).ceil() + 1);
    final c = size.center(Offset.zero);
    canvas
      ..drawCircle(c, 12, _fill..color = _M.color(next.ink, next.ink, 0))
      ..drawCircle(c, 6, _fill..color = _M.color(next.ground, next.ground, 0));
  }

  @override
  bool shouldRepaint(_Swatch old) => false;
}

/// The grid: resting tiles in one batch, turning tiles lifted as slabs, the palette's growing
/// circle, the grain and the rings on the wave fronts.
class _Tiles extends CustomPainter {
  _Tiles(this.state, Listenable repaint) : super(repaint: repaint);
  final TruchetWaveTilesState state;

  // Paths reused every frame.
  final _lines = Path(), _fills = Path(), _shadows = Path(), _faces = Path();
  final _edges = Path(), _liftedLines = Path(), _liftedFills = Path();
  double _most = 0, _fill = 0, _width = 0;
  ui.FragmentShader? _grain;

  static final _paint = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _blurStroke = Paint()..style = PaintingStyle.stroke;
  static final _shadowFill = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .34)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  static const _dim = Color.fromRGBO(0, 0, 0, .2);
  static const _sheen = Color.fromRGBO(255, 255, 255, .22);

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.engine;
    final count = e.count;
    if (count == 0 || e.angle.length != count) return;
    final side = e.side, top = e.top;
    final (reach, round, fill, width) = _M.style(e.morphValue);
    _lines.reset();
    _fills.reset();
    _shadows.reset();
    _faces.reset();
    _edges.reset();
    _liftedLines.reset();
    _liftedFills.reset();
    _most = 0;
    _fill = fill;
    _width = width * side;
    for (var i = 0; i < count; i++) {
      final rad = e.angle[i] * math.pi / 180;
      final cos = math.cos(rad), sin = math.sin(rad);
      final cx = (i % _M.columns + .5) * side;
      final cy = top + (i ~/ _M.columns + .5) * side;
      final off = (e.angle[i] - e.turns[i] * 90).abs();
      if (off <= .5) {
        _motif(_lines, cx, cy, side, cos, sin, 1, reach, round, false);
        if (fill > .001)
          _motif(_fills, cx, cy, side, cos, sin, 1, reach, round, true);
        continue;
      }
      final lift = math.sin(math.pi * _M.clamp01(1 - off / 90));
      _most = math.max(_most, lift);
      final scale = 1 + _M.lift * lift;
      final half = side * scale / 2;
      _square(
        _shadows,
        cx,
        cy + _M.liftShadow * lift,
        half * (.94 + .06 * lift),
        cos,
        sin,
      );
      _square(_faces, cx, cy, half, cos, sin);
      // Only a tile well off the ground gets a light edge; one settling in blends back in.
      if (lift > .3) _square(_edges, cx, cy, half, cos, sin);
      _motif(_liftedLines, cx, cy, side, cos, sin, scale, reach, round, false);
      if (fill > .001) {
        _motif(_liftedFills, cx, cy, side, cos, sin, scale, reach, round, true);
      }
    }

    // A new palette grows out of the swatch button as a circle over the old one.
    final p = e.palette.value;
    final from = p.floor();
    final grow = p - from;
    final a = _M.palette(from);
    _scene(canvas, size, a.ground, a.ink);
    if (grow > .001) {
      final b = _M.palette(from + 1);
      final s = state.swatchCentre;
      final far =
          math.sqrt(
            math.pow(math.max(s.dx, size.width - s.dx), 2) + s.dy * s.dy,
          ) +
          20;
      final r = math.max(.1, far * grow);
      final circle = Rect.fromCircle(center: s, radius: r);
      canvas
        ..save()
        ..clipRRect(RRect.fromRectXY(circle, r, r));
      _scene(canvas, size, b.ground, b.ink);
      canvas.restore();
      _blurStroke
        ..strokeWidth = 3
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
        ..color = _M.color(b.ink, b.ink, 0, .5 * (1 - grow));
      canvas.drawOval(circle, _blurStroke);
    }
    final ink = _M.palette(grow > .5 ? from + 1 : from).ink;
    final program = TruchetWaveTilesResources.grain;
    if (program != null) {
      final shader = (_grain ??= program.fragmentShader())
        ..setFloat(0, _M.grainStrength);
      canvas.drawRect(Offset.zero & size, _paint..shader = shader);
      _paint.shader = null;
    }

    // A faint ring rides each wave front.
    for (final w in e.waves) {
      final age = e.elapsed - w.at;
      if (age > _M.ringLife) continue;
      _blurStroke
        ..strokeWidth = 10
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
        ..color = _M.color(ink, ink, 0, .16 * (1 - age / _M.ringLife));
      canvas.drawCircle(Offset(w.x, w.y), age * _M.waveSpeed, _blurStroke);
    }
  }

  /// The whole grid in one palette: ground, resting ink, then the turning tiles as lifted slabs.
  void _scene(Canvas canvas, Size size, List<double> ground, List<double> ink) {
    canvas.drawRect(
      Offset.zero & size,
      _paint..color = _M.color(ground, ground, 0),
    );
    _ink(canvas, _lines, _fills, _width, ink);
    if (_most <= 0) return;
    canvas
      ..drawPath(_shadows, _shadowFill)
      ..drawPath(_faces, _paint..color = _M.color(ground, ink, .05 * _most));
    _stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter
      ..color = _M.color(ink, ink, 0, .14);
    canvas.drawPath(_edges, _stroke);
    _ink(canvas, _liftedLines, _liftedFills, _width * (1 + _M.lift * .5), ink);
  }

  /// A motif path as glazed ink: a soft shadow under it, the ink, and a sheen along its top.
  void _ink(
    Canvas canvas,
    Path lines,
    Path fills,
    double width,
    List<double> ink,
  ) {
    if (_fill > .001) {
      final solid = _M.color(ink, ink, 0, _fill);
      canvas
        ..save()
        ..translate(0, 1.2)
        ..drawPath(fills, _paint..color = _dim)
        ..restore()
        ..drawPath(fills, _paint..color = solid);
      // A hairline in the same colour closes the seams between neighbouring triangles.
      _stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter
        ..color = solid;
      canvas.drawPath(fills, _stroke);
    }
    if (width <= .2) return;
    _stroke
      ..strokeWidth = width + 1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter
      ..color = _dim;
    canvas
      ..save()
      ..translate(0, 1.4)
      ..drawPath(lines, _stroke)
      ..restore();
    _stroke
      ..strokeWidth = width
      ..strokeJoin = StrokeJoin.round
      ..color = _M.color(ink, ink, 0);
    canvas.drawPath(lines, _stroke);
    _stroke
      ..strokeWidth = width * .28
      ..strokeJoin = StrokeJoin.miter
      ..color = _sheen;
    canvas
      ..save()
      ..translate(-width * .12, -width * .18)
      ..drawPath(lines, _stroke)
      ..restore();
  }

  /// A tile's motif: the edges of two corner caps (top left and bottom right), turned by
  /// (cos, sin) about the centre and scaled. [closed] adds the first cap as a filled shape.
  static void _motif(
    Path path,
    double cx,
    double cy,
    double side,
    double cos,
    double sin,
    double scale,
    double reach,
    double round,
    bool closed,
  ) {
    final half = side / 2;
    final r = reach * side;
    double ax(double x, double y) => cx + x * scale * cos - y * scale * sin;
    double ay(double x, double y) => cy + x * scale * sin + y * scale * cos;
    for (var k = 0; k < (closed ? 1 : 2); k++) {
      final sign = k == 0 ? -1.0 : 1.0;
      final ox = sign * half, oy = sign * half;
      final p0x = ox - sign * r, p0y = oy;
      final p1x = ox, p1y = oy - sign * r;
      // Control points: along the tangents for a quarter circle, along the chord for a line.
      final a0x = p0x + ((p1x - p0x) / 3) * (1 - round);
      final a0y =
          p0y +
          (-sign * _M.kappa * r) * round +
          ((p1y - p0y) / 3) * (1 - round);
      final a1x =
          p1x +
          (-sign * _M.kappa * r) * round +
          ((p0x - p1x) / 3) * (1 - round);
      final a1y = p1y + ((p0y - p1y) / 3) * (1 - round);
      if (closed) {
        path
          ..moveTo(ax(ox, oy), ay(ox, oy))
          ..lineTo(ax(p0x, p0y), ay(p0x, p0y));
      } else {
        path.moveTo(ax(p0x, p0y), ay(p0x, p0y));
      }
      path.cubicTo(
        ax(a0x, a0y),
        ay(a0x, a0y),
        ax(a1x, a1y),
        ay(a1x, a1y),
        ax(p1x, p1y),
        ay(p1x, p1y),
      );
      if (closed) path.close();
    }
  }

  static void _square(
    Path path,
    double cx,
    double cy,
    double half,
    double cos,
    double sin,
  ) {
    for (var k = 0; k < 4; k++) {
      final x = k == 0 || k == 3 ? -half : half;
      final y = k < 2 ? -half : half;
      final px = cx + x * cos - y * sin, py = cy + x * sin + y * cos;
      if (k == 0) {
        path.moveTo(px, py);
      } else {
        path.lineTo(px, py);
      }
    }
    path.close();
  }

  @override
  bool shouldRepaint(_Tiles old) => false;
}
