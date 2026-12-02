import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = TangramSnapModel;
typedef _E = TangramSnapEngine;

/// The lacquer shader, loaded once.
abstract final class TangramSnapResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/tangram_snap/lacquer.frag',
    );
  }
}

/// A tangram on a dark lacquered board: seven wooden pieces and the faint outline of a figure (a
/// cat, a boat, a runner, a swan). Drag a piece and it is drawn into its place when close; tap to
/// turn it 45°, double-tap to flip it, turn it with two fingers. When the last piece is in, colour
/// floods the figure. The figures along the bottom morph the outline, or the finished figure, into
/// the next. Autoplay sets the cat piece by piece, fills it, morphs it into the swan and takes it
/// apart, on a 13 s loop; a touch holds the loop for 5 s, as in Swift.
class TangramSnap extends StatefulWidget {
  const TangramSnap({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [TangramSnapModel.loop]).
  final double? previewTime;

  @override
  State<TangramSnap> createState() => TangramSnapState();
}

class TangramSnapState extends State<TangramSnap>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  late TangramSnapEngine engine = TangramSnapEngine(
    auto: widget.autoPlay,
    reduced: false,
  );
  final shaders = <ui.FragmentShader>[];
  TangramSnapEngine? _preview;
  (double, double, double, double, double)? _previewKey;
  int _puzzle = 0;
  bool _solved = false;
  final _samples = <int, List<(double, double, double)>>{};
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;

  /// The engine drawn: the live one, or a fresh one stepped to `previewTime`.
  TangramSnapEngine get shown {
    final t = widget.previewTime;
    if (t == null) return engine;
    final tt = t % _M.loop;
    final key = (tt, _size.width, _size.height, _insets.top, _insets.bottom);
    var p = _preview;
    if (p == null || key != _previewKey) {
      p = TangramSnapEngine(auto: true, reduced: false)
        ..setLayout(_size.width, _size.height, _insets.top, _insets.bottom);
      if (p.layout.width > 0) {
        p.setUp();
        final n = (tt / _E.tick).round();
        for (var i = 0; i < n; i++) {
          p.step();
        }
      }
      _preview = p;
      _previewKey = key;
    }
    return p;
  }

  @override
  void initState() {
    super.initState();
    if (TangramSnapResources.ready) {
      _makeShaders();
    } else {
      TangramSnapResources.load().then((_) {
        if (!mounted) return;
        _makeShaders();
        _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _makeShaders() {
    for (var i = 0; i < 7; i++) {
      shaders.add(TangramSnapResources.program!.fragmentShader());
    }
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void onReducedMotion(bool reduced) {
    engine = TangramSnapEngine(
      auto: widget.autoPlay && !reduced,
      reduced: reduced,
    );
    _syncLayout();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(TangramSnap oldWidget) {
    super.didUpdateWidget(oldWidget);
    engine.setAuto(widget.autoPlay && !reducedMotion);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    for (final s in shaders) {
      s.dispose();
    }
    _painter.drop();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!engine.ready || !engine.still);

  @override
  void onTick(double now, double dt) {
    engine.frame(dt);
    final ev = engine.events;
    engine.events = 0;
    if (ev & _E.buzzSnap != 0) HapticFeedback.lightImpact();
    if (ev & _E.buzzSolved != 0) HapticFeedback.mediumImpact();
    if (ev & _E.buzzSelect != 0) HapticFeedback.selectionClick();
    if (ev & _E.buzzSoft != 0) HapticFeedback.lightImpact();
    if (engine.puzzle != _puzzle || engine.solved != _solved) {
      setState(() {
        _puzzle = engine.puzzle;
        _solved = engine.solved;
      });
    }
    _repaint.value++;
  }

  void _syncLayout() {
    if (_size.isEmpty) return;
    engine.setLayout(_size.width, _size.height, _insets.top, _insets.bottom);
    if (!engine.ready) engine.setUp();
  }

  double _stamp(PointerEvent e) => e.timeStamp == Duration.zero
      ? engine.realTime
      : e.timeStamp.inMicroseconds / 1e6;

  /// Records a sample and returns the speed over the last 100 ms, as the Swift touch reader.
  (double, double) _record(PointerEvent e) {
    final t = _stamp(e);
    final p = e.localPosition;
    final list = _samples[e.pointer] ??= [];
    list.add((t, p.dx, p.dy));
    while (list.length > 2 && t - list.first.$1 > .1) {
      list.removeAt(0);
    }
    for (final s in list) {
      if (t - s.$1 <= .1) {
        if (t - s.$1 <= .008) return (0, 0);
        return ((p.dx - s.$2) / (t - s.$1), (p.dy - s.$3) / (t - s.$1));
      }
    }
    return (0, 0);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _samples[e.pointer] = [];
    _record(e);
    engine.touchDown(e.pointer, e.localPosition.dx, e.localPosition.dy);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (widget.previewTime != null) return;
    final v = _record(e);
    engine.touchMove(
      e.pointer,
      e.localPosition.dx,
      e.localPosition.dy,
      v.$1,
      v.$2,
    );
    wake();
  }

  void _up(PointerUpEvent e) {
    if (widget.previewTime != null) return;
    final v = _record(e);
    _samples.remove(e.pointer);
    engine.touchUp(
      e.pointer,
      e.localPosition.dx,
      e.localPosition.dy,
      v.$1,
      v.$2,
    );
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (widget.previewTime != null) return;
    _samples.clear();
    engine.touchCancel();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final e = widget.previewTime == null ? engine : null;
    final name = _M.silhouettes[e?.puzzle ?? 0].name;
    return ColoredBox(
      color: _Painter.board[2],
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          _insets = insets;
          _syncLayout();
          return Semantics(
            label:
                'Tangram, $name. Drag the pieces into the outline; tap to turn a piece, double-tap to flip it.',
            container: true,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _cancel,
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final TangramSnapState s;

  // Bevel width (pt), the gap between pieces (pt) and how much a lifted piece grows.
  static const _bevel = 3.4;
  static const _gap = .9;
  static const _liftGrow = .05;

  static final ink = rgb(0xF2E9DC);
  static final muted = rgb(0xA29483);
  static final board = [rgb(0x2A231D), rgb(0x171310), rgb(0x0C0A08)];

  /// Lacquer colours, in piece order.
  static const _lacquer = <List<double>>[
    [196, 64, 42],
    [44, 62, 116],
    [210, 154, 44],
    [46, 126, 98],
    [122, 50, 88],
    [42, 136, 152],
    [222, 200, 160],
  ];
  static const _lightX = -.6, _lightY = -.8;

  static Color _rgba(double r, double g, double b, double a) => Color.from(
    alpha: a.clamp(0.0, 1.0),
    red: r / 255,
    green: g / 255,
    blue: b / 255,
  );

  static Color _rgbaL(List<double> c, double a) => _rgba(c[0], c[1], c[2], a);

  static final _mix = List<double>.filled(3, 0);
  static final _mix2 = List<double>.filled(3, 0);

  static List<double> _mixInto(
    List<double> out,
    List<double> a,
    List<double> b,
    double t,
  ) {
    for (var i = 0; i < 3; i++) {
      out[i] = a[i] + (b[i] - a[i]) * t;
    }
    return out;
  }

  static const _white = <double>[255, 255, 255];
  static const _black = <double>[0, 0, 0];

  // Reused geometry.
  final _figure = Path();
  final _body = Path();
  final _strip = Path();
  final _pts = List<double>.filled(8, 0);
  final _inner = List<double>.filled(8, 0);
  final _pose = TangramSnapPose();
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shaderPaint = Paint();
  final _solid = List<double>.filled(3, 0);
  final _tint = List<double>.filled(3, 0);

  // Static layers, per layout.
  ui.Picture? _back;
  final _thumbs = <Path>[];
  TangramSnapLayout? _backFor;

  void drop() {
    _back?.dispose();
    _back = null;
    _backFor = null;
  }

  static void _poly(Path path, List<double> p, int n) {
    path.moveTo(p[0], p[1]);
    for (var i = 2; i < n; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    path.close();
  }

  void _statics(TangramSnapLayout l) {
    if (_backFor != null && _backFor!.same(l)) return;
    drop();
    _backFor = l;
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    // The board: dark lacquered wood, lit in a soft pool over the figure, and a felt-lined well.
    c.drawRect(
      Rect.fromLTWH(0, 0, l.width, l.height),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(l.boardX, l.boardY),
          math.max(l.width, l.height) * .8,
          board,
          const [0, .5, 1],
        ),
    );
    final w = (_M.looseHalfW + .55) * l.unit;
    final h = (_M.looseHalfH + .4) * l.unit;
    final rect = Rect.fromLTRB(
      l.looseX - w,
      l.looseY - h,
      l.looseX + w,
      l.looseY + h,
    );
    final well = RRect.fromRectAndRadius(rect, const Radius.circular(22));
    c.drawRRect(well, Paint()..color = _rgba(0, 0, 0, .22));
    c.save();
    c.clipRRect(well);
    c.drawRRect(
      RRect.fromRectAndRadius(rect.inflate(4), const Radius.circular(26)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = _rgba(0, 0, 0, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.restore();
    c.drawRRect(
      well,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _rgba(255, 236, 210, .07),
    );
    _back = r.endRecording();

    // The figures to choose from, along the bottom.
    _thumbs.clear();
    final scale = 40 / (2 * math.max(_M.maxHalfW, _M.maxHalfH));
    for (var f = 0; f < _M.silhouettes.length; f++) {
      final cx = l.width / 2 + (f - 1.5) * 64;
      final sil = _M.silhouettes[f];
      final mini = Path();
      for (var k = 0; k < 7; k++) {
        final slot = sil.slots[k];
        final n = _E.corners(
          k,
          cx + slot.x * scale,
          l.thumbY + slot.y * scale,
          slot.turns[0] * math.pi / 4,
          slot.flips[0].toDouble(),
          scale,
          1,
          _pts,
        );
        _poly(mini, _pts, n);
      }
      _thumbs.add(mini);
    }
  }

  static TextStyle _avenir(
    double size,
    Color color,
    FontWeight w,
    String ps, {
    double kerning = 0,
  }) => TextStyle(
    fontFamily: ps,
    fontFamilyFallback: const ['Avenir Next'],
    fontWeight: w,
    fontSize: size,
    color: color,
    letterSpacing: kerning,
  );

  static final _caps = _avenir(
    10.5,
    muted,
    FontWeight.w600,
    'AvenirNext-DemiBold',
    kerning: 2.4,
  );
  static final _capsPlain = _avenir(
    10.5,
    muted,
    FontWeight.w600,
    'AvenirNext-DemiBold',
  );
  static final _count = _avenir(
    22,
    ink,
    FontWeight.w600,
    'AvenirNext-DemiBold',
  );
  static final _sub = _avenir(
    12.5,
    muted,
    FontWeight.w500,
    'AvenirNext-Medium',
  );
  static final _title = TextStyle(
    fontFamily: 'Baskerville-SemiBold',
    fontFamilyFallback: const ['Baskerville'],
    fontWeight: FontWeight.w600,
    fontSize: 30,
    color: ink,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final e = s.shown;
    final l = e.layout;
    if (!e.ready || l.width <= 0) return;
    final unit = l.unit;
    final p = e.pieces;
    _statics(l);
    canvas.drawPicture(_back!);

    // The figure: the union of its slots, wherever the morph has them.
    _figure.reset();
    for (var k = 0; k < 7; k++) {
      final at = e.slotNow(k, _pose);
      final n = _E.corners(k, at.x, at.y, at.angle, at.flip, unit, 1, _pts);
      _poly(_figure, _pts, n);
    }
    final fillShow = _E.smooth(e.fill);
    final from = _M.silhouettes[e.from].color;
    final to = _M.silhouettes[e.puzzle].color;
    if (e.morph < 1) {
      _mixInto(_solid, from, to, _E.easeInOut(e.morph));
    } else {
      _solid.setAll(0, to);
    }

    // The empty outline: a faint inlay and a fine line around its outer edge only.
    final outlineA = 1 - fillShow;
    if (outlineA > .01) {
      canvas.drawPath(
        _figure,
        _fill..color = _rgba(255, 238, 214, .06 * outlineA),
      );
      final bounds = _figure.getBounds().inflate(4);
      canvas.saveLayer(
        bounds,
        Paint()..color = Color.from(alpha: outlineA, red: 1, green: 1, blue: 1),
      );
      canvas.drawPath(
        _figure,
        _stroke
          ..color = _rgba(255, 232, 204, .55)
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.drawPath(
        _figure,
        Paint()
          ..blendMode = BlendMode.clear
          ..color = const Color(0xFF000000),
      );
      canvas.restore();
    }
    // The slot a held piece is being drawn into glows.
    if (e.magnetSlot >= 0) {
      final at = e.slotNow(e.magnetSlot, _pose);
      final n = _E.corners(
        e.magnetSlot,
        at.x,
        at.y,
        at.angle,
        at.flip,
        unit,
        1,
        _pts,
      );
      _body.reset();
      _poly(_body, _pts, n);
      canvas.drawPath(
        _body,
        Paint()
          ..color = _rgbaL(_lacquer[e.held >= 0 ? e.held : 0], .28)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }

    // Pieces, bottom first.
    for (var o = 0; o < 7; o++) {
      final i = p.order[o];
      final grow = 1 + _liftGrow * p.lift[i] - _gap * (1 - fillShow) / unit;
      final n = _E.corners(
        i,
        p.x[i],
        p.y[i],
        p.angle[i],
        p.flip[i],
        unit,
        grow,
        _pts,
      );
      _piece(
        canvas,
        i,
        n,
        p.x[i],
        p.y[i],
        p.angle[i],
        p.flip[i],
        p.lift[i],
        p.slot[i] >= 0 ? fillShow : 0,
      );
    }

    // A snap sends a ring of light out from the slot.
    for (var k = 0; k < 7; k++) {
      if (e.pulse[k] < 0) continue;
      final u = e.pulse[k] / .6;
      final at = e.slotNow(k, _pose);
      final n = _E.corners(
        k,
        at.x,
        at.y,
        at.angle,
        at.flip,
        unit,
        1 + .18 * _E.smooth(u),
        _pts,
      );
      _body.reset();
      _poly(_body, _pts, n);
      canvas.drawPath(
        _body,
        _stroke
          ..color = _rgba(255, 240, 214, .6 * (1 - u))
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Solved: the colour floods out from the last piece and the figure becomes one shape.
    if (fillShow > .001) {
      final reach = math.max(_M.maxHalfW, _M.maxHalfH) * unit * 2.6;
      canvas.save();
      if (fillShow < 1) {
        canvas.clipPath(
          Path()..addOval(
            Rect.fromCircle(
              center: Offset(e.revealX, e.revealY),
              radius: reach * fillShow,
            ),
          ),
        );
      }
      canvas.save();
      canvas.translate(0, 6);
      canvas.drawPath(
        _figure,
        Paint()
          ..color = _rgba(0, 0, 0, .4 * fillShow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5),
      );
      canvas.restore();
      final a = _E.smooth(fillShow * 1.4);
      final topLeft = Offset(
        l.boardX - _M.maxHalfW * unit,
        l.boardY - _M.maxHalfH * unit,
      );
      canvas.drawPath(
        _figure,
        Paint()
          ..shader = ui.Gradient.linear(
            topLeft,
            Offset(
              l.boardX + _M.maxHalfW * unit,
              l.boardY + _M.maxHalfH * unit,
            ),
            [
              _rgbaL(_mixInto(_mix, _solid, _white, .16), a),
              _rgbaL(_mixInto(_mix2, _solid, _black, .18), a),
            ],
          ),
      );
      // A lacquer sheen over the whole figure.
      canvas.drawPath(
        _figure,
        Paint()
          ..shader = ui.Gradient.linear(topLeft, Offset(l.boardX, l.boardY), [
            _rgba(255, 255, 255, .22),
            _rgba(255, 255, 255, 0),
          ]),
      );
      canvas.restore();
    }

    // The figures to choose from, along the bottom.
    for (var f = 0; f < _thumbs.length; f++) {
      final current = f == e.puzzle;
      canvas.drawPath(
        _thumbs[f],
        _fill
          ..color = current
              ? _rgbaL(_M.silhouettes[f].color, .95)
              : _rgba(242, 233, 220, .28),
      );
      if (current) {
        final cx = l.width / 2 + (f - 1.5) * 64;
        canvas.drawCircle(
          Offset(cx, l.thumbY + 27),
          2,
          _fill..color = _rgba(242, 233, 220, .8),
        );
      }
    }

    // The header: a VStack of three lines, 3 pt apart.
    final name = _M.silhouettes[e.puzzle].name;
    final w = math.max(0.0, l.width - 144);
    var y = l.insetTop + 18;
    final caps = textPainter(
      'Tangram · No. ${e.puzzle + 1} of ${_M.silhouettes.length}'.toUpperCase(),
      _caps,
    );
    caps.paint(canvas, Offset(24, y));
    y += caps.height + 3;
    final title = textPainter(name, _title);
    title.paint(canvas, Offset(24, y));
    y += title.height + 3;
    final sub = textPainter(
      e.solved
          ? 'Seven pieces, one shape.'
          : 'Drag · Tap to turn · Double-tap to flip',
      _sub,
    );
    if (sub.width <= w || w <= 0) {
      sub.paint(canvas, Offset(24, y));
    } else {
      textPainter(sub.plainText, _sub, width: w).paint(canvas, Offset(24, y));
    }

    // Pieces in place, top right: right-aligned, on the Swift baselines.
    final right = l.width - 24;
    final readTop = l.insetTop + 12;
    paintBaseline(
      canvas,
      textPainter('${e.placedCount} / 7', _count),
      right,
      readTop + 38,
      anchor: 1,
    );
    paintBaseline(
      canvas,
      textPainter('IN PLACE', _capsPlain),
      right,
      readTop + 11,
      anchor: 1,
    );
  }

  /// One lacquered piece: its shadow, the wood under the lacquer, bevels, gloss and edge.
  void _piece(
    Canvas canvas,
    int k,
    int n,
    double x,
    double y,
    double angle,
    double flip,
    double lift,
    double solid,
  ) {
    final points = _pts;
    _body.reset();
    _poly(_body, points, n);
    // The shadow, further and softer as the piece lifts.
    canvas.save();
    canvas.translate(2 + 8 * lift, 3 + 13 * lift);
    canvas.drawPath(
      _body,
      Paint()
        ..color = _rgba(0, 0, 0, .5 - .15 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, (2.2 + 7 * lift) / 2),
    );
    canvas.restore();

    final tint = _mixInto(_tint, _lacquer[k], _solid, solid);
    if (s.shaders.length == 7) {
      final sh = s.shaders[k]
        ..setFloat(0, x)
        ..setFloat(1, y)
        ..setFloat(2, angle)
        ..setFloat(3, tint[0] / 255)
        ..setFloat(4, tint[1] / 255)
        ..setFloat(5, tint[2] / 255)
        ..setFloat(6, k * 3.7 + 1.3)
        ..setFloat(7, 1 - solid);
      canvas.drawPath(_body, _shaderPaint..shader = sh);
    } else {
      canvas.drawPath(_body, _fill..color = _rgbaL(tint, 1));
    }

    // Bevels: each edge's slope lit or shaded by how it faces the light.
    final fade = 1 - solid;
    if (fade > .01 && math.cos(math.pi * flip).abs() > .2) {
      _M.inset(points, _bevel, _inner, n);
      final m = n ~/ 2;
      var area = 0.0;
      for (var i = 0; i < m; i++) {
        final j = (i + 1) % m;
        area +=
            points[i * 2] * points[j * 2 + 1] -
            points[j * 2] * points[i * 2 + 1];
      }
      final side = area > 0 ? 1.0 : -1.0;
      for (var i = 0; i < m; i++) {
        final j = (i + 1) % m;
        final ex = points[j * 2] - points[i * 2];
        final ey = points[j * 2 + 1] - points[i * 2 + 1];
        final len = math.sqrt(ex * ex + ey * ey);
        final ll = len == 0 ? 1 : len;
        final nx = ey / ll * side, ny = -ex / ll * side;
        final facing = nx * _lightX + ny * _lightY;
        _strip
          ..reset()
          ..moveTo(points[i * 2], points[i * 2 + 1])
          ..lineTo(points[j * 2], points[j * 2 + 1])
          ..lineTo(_inner[j * 2], _inner[j * 2 + 1])
          ..lineTo(_inner[i * 2], _inner[i * 2 + 1])
          ..close();
        canvas.drawPath(
          _strip,
          _fill
            ..color = facing > 0
                ? _rgba(255, 244, 226, .36 * facing * fade)
                : _rgba(20, 8, 2, .42 * -facing * fade),
        );
      }
    }
    // Gloss: the lacquer catches the light across its upper left.
    final b = _body.getBounds();
    canvas.drawPath(
      _body,
      Paint()
        ..shader = ui.Gradient.linear(
          b.topLeft,
          Offset(b.left + b.width * .7, b.top + b.height * .7),
          [
            _rgba(255, 255, 255, .24),
            _rgba(255, 255, 255, .04),
            _rgba(255, 255, 255, 0),
          ],
          const [0, .45, 1],
        ),
    );
    canvas.drawPath(
      _body,
      _stroke
        ..color = _rgba(12, 6, 2, .45 * fade + .1)
        ..strokeWidth = .8
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
