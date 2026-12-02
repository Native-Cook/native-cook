import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'motion.dart';
import 'physics.dart';

typedef _M = ClayMetrics;
typedef _S = ClayStyle;
typedef _P = ClayPhysics;

/// The grain shader, loaded once.
abstract final class ClayPressBlobResources {
  static ui.FragmentProgram? grain;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    grain = await ui.FragmentProgram.fromAsset(
      'lib/blocks/playground/clay_press_blob/clay_grain.frag',
    );
  }
}

/// A glossy blob of modelling clay on a pale paper studio sweep, lit from the upper left. It is a
/// soft body that keeps what you do to it for a while: a press sinks a dent with a fingerprint in
/// it, a drag pulls out a lump, a flick throws it against the edge of the screen where it flattens
/// and wobbles back, and a pinch squeezes it. A tap recolours the clay from the finger.
///
/// [autoPlay] pokes, pulls, recolours, throws and pinches the clay on a [loop]; a real touch
/// pauses it for 3 s. Under Reduce Motion nothing plays and throws are off. [previewTime] shows
/// the loop at one moment (a fresh body that has played one silent loop first).
class ClayPressBlob extends StatefulWidget {
  const ClayPressBlob({
    super.key,
    this.palette = ClayMetrics.palette,
    this.autoPlay = true,
    this.onRecolour,
    this.previewTime,
  });

  static const double loop = ClayMetrics.loop;

  /// The clays a tap cycles through, in order; an empty one falls back to the six clays.
  final List<ClayPressBlobColour> palette;
  final bool autoPlay;

  /// Called with a clay when a tap recolours it.
  final ValueChanged<ClayPressBlobColour>? onRecolour;
  final double? previewTime;

  @override
  State<ClayPressBlob> createState() => _ClayPressBlobState();
}

class _ClayPressBlobState extends State<ClayPressBlob>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  var _engine = ClayEngine();
  ClaySettings? _settings;
  late final _painter = _ClayPainter(this, _frame);

  // The preview: a fresh engine played to `previewTime`, kept until the time or the stage changes.
  ClayEngine? _preview;
  double? _previewAt;
  ClaySettings? _previewFor;
  int _shownLabel = 0;

  List<ClayPressBlobColour> get _clays =>
      widget.palette.isEmpty ? ClayMetrics.palette : widget.palette;
  late List<Hsl> _hsl = [for (final c in _clays) _S.hsl(c.hex)];

  ClayEngine get engine => _preview ?? _engine;

  @override
  void initState() {
    super.initState();
    if (ClayPressBlobResources.grain == null) {
      ClayPressBlobResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  bool get moving =>
      widget.previewTime == null && _engine.needsFrames(_settings);

  @override
  void onReducedMotion(bool reduced) {
    _engine = ClayEngine();
    _frame.value++;
  }

  @override
  void didUpdateWidget(ClayPressBlob oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.palette != widget.palette)
      _hsl = [for (final c in _clays) _S.hsl(c.hex)];
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final settings = _settings;
    if (settings == null || widget.previewTime != null) return;
    _engine.step(dt, settings);
    _consumeEvents(_engine);
    _frame.value++;
  }

  void _consumeEvents(ClayEngine e) {
    final events = e.feltEvents;
    if (events != 0) {
      e.feltEvents = 0;
      if (events & _P.eventThud != 0) {
        HapticFeedback.mediumImpact();
      } else if (events & _P.eventRecolour != 0) {
        HapticFeedback.selectionClick();
      } else if (events & _P.eventPress != 0) {
        HapticFeedback.lightImpact();
      } else if (events & _P.eventRelease != 0) {
        HapticFeedback.lightImpact();
      }
    }
    final recolour = e.userRecolour;
    if (recolour >= 0) {
      e.userRecolour = -1;
      final clays = _clays;
      final callback = widget.onRecolour;
      if (callback != null && recolour < clays.length)
        scheduleMicrotask(() => callback(clays[recolour]));
    }
    if (e.label != _shownLabel) {
      _shownLabel = e.label;
      scheduleMicrotask(() {
        if (mounted) setState(() {});
      });
    }
  }

  ClaySettings _settingsFor(
    Size size,
    EdgeInsets insets, {
    required bool preview,
  }) => ClaySettings(
    autoPlay: preview || (widget.autoPlay && !reducedMotion),
    reducedMotion: !preview && reducedMotion,
    paletteSize: _clays.length,
    width: size.width,
    height: size.height,
    top: insets.top + _M.header,
    bottom: size.height - insets.bottom - _M.footer,
  );

  bool _same(ClaySettings? a, ClaySettings b) =>
      a != null &&
      a.width == b.width &&
      a.height == b.height &&
      a.top == b.top &&
      a.bottom == b.bottom &&
      a.paletteSize == b.paletteSize;

  void _layout(Size size, EdgeInsets insets) {
    final preview = widget.previewTime;
    if (preview != null) {
      final settings = _settingsFor(size, insets, preview: true);
      final t = math.max(0.0, preview) % _M.loop;
      if (_preview == null ||
          _previewAt != t ||
          !_same(_previewFor, settings)) {
        // One silent loop first, so t = 0 is the frame every later loop starts on.
        final e = ClayEngine()..step(0, settings);
        final frames = (_M.loop * 60).round() + (t * 60).round();
        for (var i = 0; i < frames; i++) {
          e.step(1 / 60, settings);
        }
        e
          ..feltEvents = 0
          ..userRecolour = -1;
        _preview = e;
        _previewAt = t;
        _previewFor = settings;
      }
      _settings = settings;
      return;
    }
    _preview = null;
    final settings = _settingsFor(size, insets, preview: false);
    _settings = settings;
    // A new stage lays a fresh body down synchronously, so the first frame shows the clay.
    _engine.step(0, settings);
    // The clock may have been asleep with no stage yet.
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  Offset? _toStage(Offset local) => widget.previewTime == null ? local : null;

  void _down(PointerDownEvent e) {
    final p = _toStage(e.localPosition);
    if (p == null) return;
    _engine.touchDown(e.pointer + 100000, p.dx, p.dy);
    wake();
  }

  void _move(PointerMoveEvent e) {
    final p = _toStage(e.localPosition);
    if (p == null) return;
    _engine.touchMove(e.pointer + 100000, p.dx, p.dy);
    wake();
  }

  void _up(PointerEvent e, {required bool cancelled}) {
    if (widget.previewTime != null) return;
    _engine.touchUp(e.pointer + 100000, cancelled: cancelled);
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clays = _clays;
    final name = clays[math.min(engine.label, clays.length - 1)].name;
    final insets = MediaQuery.paddingOf(context);
    return Semantics(
      container: true,
      label: 'Clay study, $name clay',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            _layout(size, insets);
            _painter.insets = insets;
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: (e) => _up(e, cancelled: false),
              onPointerCancel: (e) => _up(e, cancelled: true),
              child: ClipRect(
                child: CustomPaint(painter: _painter, size: size),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ClayPainter extends CustomPainter {
  _ClayPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final _ClayPressBlobState state;
  EdgeInsets insets = EdgeInsets.zero;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _layer = Paint();
  static final _blurs = <double, MaskFilter>{};
  static final _layerBlurs = <double, ui.ImageFilter>{};
  static ui.FragmentShader? _paperGrain, _clayGrain;

  final _body = Path();
  final _outside = Path()..fillType = PathFillType.evenOdd;
  final _oval = Path();

  static MaskFilter _blur(double sigma) =>
      _blurs[sigma] ??= MaskFilter.blur(BlurStyle.normal, sigma);
  static ui.ImageFilter _layerBlur(double sigma) =>
      _layerBlurs[sigma] ??= ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.decal,
      );

  /// A smooth closed curve through the ring (Catmull-Rom as cubics).
  static void _ring(ClaySim s, Path path) {
    const n = _P.points;
    final x = s.x, y = s.y;
    path.moveTo(x[0], y[0]);
    for (var i = 0; i < n; i++) {
      final i0 = (i + n - 1) % n, i2 = (i + 1) % n, i3 = (i + 2) % n;
      path.cubicTo(
        x[i] + (x[i2] - x[i0]) / 6,
        y[i] + (y[i2] - y[i0]) / 6,
        x[i2] - (x[i3] - x[i]) / 6,
        y[i2] - (y[i3] - y[i]) / 6,
        x[i2],
        y[i2],
      );
    }
    path.close();
  }

  /// `path` filled with `color`, moved by (dx, dy) and blurred by `sigma`.
  void _shifted(
    Canvas c,
    Path path,
    double dx,
    double dy,
    Color color,
    double sigma,
  ) {
    _fill
      ..shader = null
      ..color = color
      ..maskFilter = sigma > 0 ? _blur(sigma) : null;
    c
      ..save()
      ..translate(dx, dy)
      ..drawPath(path, _fill)
      ..restore();
    _fill.maskFilter = null;
  }

  void _grain(
    ui.FragmentShader shader,
    double strength,
    double scale,
    double mottle,
    double ox,
    double oy,
  ) {
    shader
      ..setFloat(0, strength)
      ..setFloat(1, scale)
      ..setFloat(2, mottle)
      ..setFloat(3, 0)
      ..setFloat(4, ox)
      ..setFloat(5, oy);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.engine;
    final s = e.sim;
    final hsl = state._hsl;
    if (s == null || hsl.isEmpty) return;
    final width = size.width, height = size.height, r0 = s.r0;
    final all = Offset.zero & size;
    final program = ClayPressBlobResources.grain;
    if (program != null) {
      _paperGrain ??= program.fragmentShader();
      _clayGrain ??= program.fragmentShader();
    }

    final p = s.recolour;
    final from = hsl[math.min(math.max(s.colourFrom, 0), hsl.length - 1)];
    final to = hsl[math.min(math.max(s.colourTo, 0), hsl.length - 1)];
    final ez = _M.easeInOut(p);
    // The studio.
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, height),
        [
          _S.paperMix(from, to, _S.paperTop, ez),
          _S.paperMix(from, to, _S.paperMid, ez),
          _S.paperMix(from, to, _S.paperFloor, ez),
        ],
        const [0, .46, 1],
      );
    canvas.drawRect(all, _fill);
    _fill.shader = ui.Gradient.radial(
      Offset(s.homeX - r0 * .5, s.homeY - r0 * .9),
      width * .95,
      const [Color(0x9EFFFFFF), Color(0x00FFFFFF)],
    );
    canvas.drawRect(all, _fill);
    final paperGrain = _paperGrain;
    if (paperGrain != null) {
      _grain(paperGrain, _S.grain, 140, .5, 0, 0);
      canvas.drawRect(all, _fill);
    }
    _fill.shader = null;

    final fromTones = ClayTones.of(from),
        toTones = ClayTones.of(to),
        mixed = ClayTones(from, to, ez);
    Color shadowTone(double a) => _S.paperMix(from, to, _S.paperInk, ez, a);

    _body.reset();
    _ring(s, _body);
    _outside
      ..reset()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-width, -height, width * 3, height * 3));
    _ring(s, _outside);

    // Shadows on the floor.
    const sw = _S.shadowWide, bo = _S.bounce, st = _S.shadowTight;
    _shifted(canvas, _body, sw.x, sw.y, shadowTone(sw.alpha), sw.blur);
    _shifted(canvas, _body, bo.x, bo.y, mixed.base(bo.alpha), bo.blur);
    _shifted(canvas, _body, st.x, st.y, shadowTone(st.alpha), st.blur);

    // The body, with the new colour spreading from the tap as a soft-edged disc.
    canvas
      ..save()
      ..clipPath(_body);
    _fill.color = fromTones.base(1);
    canvas.drawPath(_body, _fill);
    if (p < 1) {
      final ox = s.cx + s.recolourX, oy = s.cy + s.recolourY;
      if (s.calm) {
        _fill.color = toTones.base(p);
        canvas.drawPath(_body, _fill);
      } else {
        _oval
          ..reset()
          ..addOval(
            Rect.fromCircle(
              center: Offset(ox, oy),
              radius: math.max(0, ez * r0 * 2.7),
            ),
          );
        _shifted(canvas, _oval, 0, 0, toTones.base(1), 12);
      }
    }

    // Where the sheen sits: part way out toward the upper-left ring point, so it rides the shape.
    const n = _P.points;
    final k = (((_S.sheenAngle + 360) % 360) / 360 * n).round() % n;
    final ax = s.cx + (s.x[k] - s.cx) * _S.sheenIn - s.cvx * .018;
    final ay = s.cy + (s.y[k] - s.cy) * _S.sheenIn - s.cvy * .018;
    // Volume: light falls off from the sheen; the far side turns into the shade.
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.radial(
        Offset(ax, ay),
        r0 * 2.1,
        [mixed.light(.5), mixed.light(0), mixed.shade(0), mixed.shade(.6)],
        const [0, .32, .5, 1],
      );
    canvas.drawPath(_body, _fill);
    final clayGrain = _clayGrain;
    if (clayGrain != null) {
      _grain(clayGrain, .09, 16, .28, s.cx, s.cy);
      canvas.drawPath(_body, _fill);
    }
    _fill.shader = null;

    for (final d in s.dents) {
      if (d.live) _dent(canvas, d, s.cx + d.x, s.cy + d.y, mixed);
    }

    // The rim: dark toward the lower right, lit toward the upper left, and a thin bounce of floor
    // light right on the lower edge.
    const so = _S.shadeOffset, lo = _S.lightOffset;
    _shifted(canvas, _outside, so.x, so.y, mixed.deep(.62), so.blur);
    _shifted(canvas, _outside, lo.x, lo.y, mixed.light(.6), lo.blur);
    _shifted(canvas, _outside, -1.5, -2, mixed.light(.28), 1.6);

    // The sheen: a broad soft glow and a small hot spot, turned along the surface.
    final tx = s.x[(k + 1) % n] - s.x[(k + n - 1) % n];
    final ty = s.y[(k + 1) % n] - s.y[(k + n - 1) % n];
    canvas
      ..save()
      ..translate(ax, ay)
      ..rotate(math.atan2(ty, tx));
    _fill
      ..color = rgb(0xFFFFFF, _S.sheenBroad)
      ..maskFilter = _blur(11);
    canvas.drawOval(
      Rect.fromLTWH(-r0 * .36, -r0 * .17, r0 * .72, r0 * .34),
      _fill,
    );
    _fill
      ..color = rgb(0xFFFFFF, _S.sheenHot)
      ..maskFilter = _blur(3.2);
    canvas.drawOval(
      Rect.fromLTWH(-r0 * .15, -r0 * .12, r0 * .24, r0 * .1),
      _fill,
    );
    _fill.maskFilter = null;
    canvas
      ..restore()
      ..restore();

    _labels(canvas, size, e, s, hsl);
  }

  /// One finger's dent: a soft hollow lit from the upper left, a raised lip, and fading ridges.
  void _dent(Canvas c, ClayDent dent, double cx, double cy, ClayTones t) {
    final depth = dent.depth;
    final d = depth * depth * (3 - 2 * depth);
    if (d < .01) return;
    final r = _P.dentRadius * (.6 + .4 * d);
    const lx = -.62, ly = -.78;
    // The lip: clay pushed up around the dent, lit on its outer upper-left side.
    _layer.imageFilter = _layerBlur(2.6);
    c.saveLayer(
      Rect.fromCircle(center: Offset(cx, cy), radius: r + 15),
      _layer,
    );
    _stroke
      ..strokeWidth = 7
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset(cx + lx * (r + 4), cy + ly * (r + 4)),
        Offset(cx - lx * (r + 4), cy - ly * (r + 4)),
        [t.light(.55 * d), t.light(0), t.shade(.35 * d)],
        const [0, .5, 1],
      );
    c
      ..drawCircle(Offset(cx, cy), r + 3, _stroke)
      ..restore();
    _stroke.shader = null;
    // The hollow: in shadow on the side facing the light, catching it on the far wall.
    _layer.imageFilter = _layerBlur(3.2);
    c.saveLayer(
      Rect.fromCircle(center: Offset(cx, cy), radius: r + 11),
      _layer,
    );
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        Offset(cx + lx * r, cy + ly * r),
        Offset(cx - lx * r, cy - ly * r),
        [t.deep(.5 * d), t.shade(.22 * d), t.base(0), t.light(.5 * d)],
        const [0, .35, .62, 1],
      );
    c
      ..drawCircle(Offset(cx, cy), r, _fill)
      ..restore();
    _fill.shader = null;
    _layer.imageFilter = null;
    if (dent.ridge < .02) return;
    // The fingerprint: broken, slightly oval loops, embossed by a dark and a light copy.
    final a = dent.ridge * dent.ridge;
    final loops = _loops(dent);
    final turn = (dent.seed * 180 - 30) * math.pi / 180;
    _stroke.strokeWidth = 1.1 / r;
    _ridges(c, loops, cx + .7, cy + .9, turn, r, t.light(.5 * a));
    _ridges(c, loops, cx - .4, cy - .5, turn, r, t.deep(.34 * a));
  }

  void _ridges(
    Canvas c,
    Path loops,
    double x,
    double y,
    double turn,
    double r,
    Color color,
  ) {
    _stroke.color = color;
    c
      ..save()
      ..translate(x, y)
      ..rotate(turn)
      ..scale(r)
      ..drawPath(loops, _stroke)
      ..restore();
  }

  /// The fingerprint's loops at a dent radius of 1 (they scale with the dent), built per seed.
  static Path _loops(ClayDent dent) {
    final cached = dent.loops;
    if (cached != null && dent.loopsSeed == dent.seed) return cached;
    final seed = dent.seed;
    final loops = Path();
    for (var k = 1; k <= _S.ridges; k++) {
      final rr = .12 + k * _S.ridgeStep;
      final start = seed * 360 + k * 47;
      final sweep = 290 - (k % 2) * 46 - (seed * 97 * k) % 30;
      const steps = 36;
      for (var step = 0; step <= steps; step++) {
        final ang = (start + sweep * step / steps) * math.pi / 180;
        final px = rr * math.cos(ang), py = rr * .8 * math.sin(ang);
        if (step == 0) {
          loops.moveTo(px, py);
        } else {
          loops.lineTo(px, py);
        }
      }
    }
    dent
      ..loops = loops
      ..loopsSeed = seed;
    return loops;
  }

  /// The header (kicker, the clay's name crossfading) and the hint, in the paper's ink.
  void _labels(
    Canvas canvas,
    Size size,
    ClayEngine e,
    ClaySim s,
    List<Hsl> hsl,
  ) {
    final from = hsl[math.min(math.max(s.colourFrom, 0), hsl.length - 1)];
    final to = hsl[math.min(math.max(s.colourTo, 0), hsl.length - 1)];
    // Quantised so the text cache stays small while the ink turns.
    final mix = (_M.easeInOut(s.recolour) * 40).round() / 40;
    final ink = _S.paperMix(from, to, _S.paperInk, mix);
    Color alpha(double a) =>
        ink.withValues(alpha: ((a * 50).round() / 50).clamp(0.0, 1.0));

    final top = insets.top + 18;
    final kicker = TextStyle(
      fontFamily: systemFamily(11),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 2.6,
      color: alpha(.72),
    );
    final left = textPainter('CLAY STUDY', kicker);
    left.paint(canvas, Offset(24, top));
    final right = textPainter('Nº 04', kicker);
    right.paint(canvas, Offset(size.width - 24 - right.width, top));

    final clays = state._clays;
    final nameTop = top + left.height + 10;
    final at = e.elapsed - e.labelAt;
    if (e.previousLabel >= 0 && e.previousLabel < clays.length) {
      final q = at / _M.labelOut;
      if (q < 1)
        _name(
          canvas,
          clays[e.previousLabel].name,
          nameTop,
          alpha(1 - _M.quadInOut(q)),
        );
    }
    final shown = _M.quadInOut((at - _M.labelDelay) / _M.labelIn);
    if (shown > 0)
      _name(
        canvas,
        clays[math.min(e.label, clays.length - 1)].name,
        nameTop,
        alpha(shown),
      );

    final hint = textPainter(
      'Press · Pull · Flick · Pinch · Tap to recolour',
      TextStyle(
        fontFamily: systemFamily(12),
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: .3,
        color: alpha(.6),
      ),
      width: math.max(0, size.width - 48),
      align: TextAlign.center,
    );
    hint.paint(
      canvas,
      Offset(24, size.height - insets.bottom - 26 - hint.height),
    );
  }

  void _name(Canvas canvas, String name, double top, Color color) {
    final painter = textPainter(
      name,
      TextStyle(
        fontFamily: 'Georgia',
        fontFamilyFallback: const ['Times New Roman', 'serif'],
        fontSize: _S.nameSize,
        fontWeight: FontWeight.w700,
        letterSpacing: -1,
        color: color,
      ),
      maxLines: 1,
    );
    painter.paint(canvas, Offset(24, top));
  }

  @override
  bool shouldRepaint(_ClayPainter old) => false;
}
