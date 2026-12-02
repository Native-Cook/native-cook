import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GmbModel;

/// The mood check-in of Petalog, an invented journal app: a colour wash, a two-line title, a
/// layered glass flower, the mood word, a capsule slider from "Very unpleasant" to "Very pleasant"
/// and a Next button. The flower is six stacked glass plates whose outline is a function of angle;
/// petal count, valley depth, petal profile, twist, rotation and hue all follow the mood value, so
/// a calm blue circle (Neutral) becomes a green pentagon, a yellow star and an orange flower, or a
/// blue scalloped octagon and a violet eight-pointed star. Inner plates lead and outer ones follow
/// 45 ms each, so a change blooms out of the core.
///
/// Drag the slider, or across the flower (160 pt = half the range); a release springs to the
/// nearest mood, with a light haptic each time the word changes. [autoPlay] walks every mood in a
/// 10 s loop; 2 s after the last touch the flower eases back to Neutral and the loop restarts.
/// Reduce Motion: no loop, no breathing, no lag; dragging sets the shape directly.
class GlassMoodBloom extends StatefulWidget {
  const GlassMoodBloom({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onNext,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the mood (0 Very Unpleasant … 6 Very Pleasant) when Next is tapped.
  final ValueChanged<int>? onNext;

  static const double loop = GmbModel.loop;

  @override
  State<GlassMoodBloom> createState() => GlassMoodBloomState();
}

enum _Drag { slider, flower, next, none }

class GlassMoodBloomState extends State<GlassMoodBloom>
    with SingleTickerProviderStateMixin, EngineClock {
  final _driver = GmbDriver(), _previewDriver = GmbDriver();
  final frame = GmbFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  GmbLayout layout = GmbLayout(393, 852, 62, 34);

  double _liveUntil = -1;
  int? _pointer;
  _Drag? _drag;
  double _startV = 0;
  int _bucket = 3, _semantic = 3;
  Offset _down = Offset.zero;
  bool pressingNext = false;

  bool get held => _drag == _Drag.slider || _drag == _Drag.flower;
  bool get touching => _driver.touching;
  int get mood => frame.label;

  @override
  void initState() {
    super.initState();
    _configure();
  }

  void _configure() {
    _driver
      ..reset()
      ..auto = widget.autoPlay && !reducedMotion
      ..reduced = reducedMotion;
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_driver.auto ||
          _driver.touching ||
          (!reducedMotion && now < _liveUntil));

  @override
  void onReducedMotion(bool reduced) => _configure();

  @override
  void onTick(double now, double dt) => _present();

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _previewDriver.pin(0);
      frame.read(_previewDriver, preview % GlassMoodBloom.loop, false);
    } else {
      frame.read(_driver, now, reducedMotion);
    }
    if (frame.label != _semantic) {
      _semantic = frame.label;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(GlassMoodBloom oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _configure();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _wake() {
    _liveUntil = now + 4.5;
    wake();
  }

  void _move(Offset p) {
    final lay = layout;
    final v =
        (_drag == _Drag.slider
                ? lay.valueAt(p.dx)
                : _startV + (p.dx - _down.dx) / 160)
            .clamp(-1.0, 1.0);
    _driver.touchMove(now, v);
    final b = _M.bucket(v);
    if (b != _bucket) {
      _bucket = b;
      HapticFeedback.lightImpact();
    }
    _present();
  }

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    final p = e.localPosition, lay = layout;
    _down = p;
    if ((p.dy - lay.sliderY).abs() < 30 &&
        p.dx > lay.trackX0 - 12 &&
        p.dx < lay.trackX1 + 12) {
      _drag = _Drag.slider;
    } else if ((p - Offset(lay.cx, lay.cy)).distance < lay.radius * 1.15) {
      _drag = _Drag.flower;
    } else if ((p.dy - lay.nextY).abs() < 30 &&
        p.dx > lay.trackX0 &&
        p.dx < lay.trackX1) {
      _drag = _Drag.next;
      pressingNext = true;
      _present();
      return;
    } else {
      _drag = _Drag.none;
      return;
    }
    _startV = _driver.touchDown(now);
    _bucket = _M.bucket(_startV);
    _wake();
    _move(p);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer == _pointer && held) _move(e.localPosition);
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final kind = _drag;
    _drag = null;
    pressingNext = false;
    if (kind == _Drag.slider || kind == _Drag.flower) {
      _driver.touchUp(now);
      _wake();
    } else if (kind == _Drag.next && e is PointerUpEvent) {
      HapticFeedback.lightImpact();
      widget.onNext?.call(frame.label);
    }
    _present();
  }

  /// One step of the slider from the assistive technology.
  void _step(int by) {
    if (widget.previewTime != null) return;
    final v = _driver.value(now);
    _driver.touchDown(now);
    _driver.touchMove(now, (v * 3).roundToDouble() / 3 + by / 3);
    _driver.touchUp(now);
    _wake();
    _present();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _M.moods[3].bgTop.color(),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          if (layout.w != size.width ||
              layout.h != size.height ||
              layout.navY != padding.top + 29) {
            layout = GmbLayout(
              size.width,
              size.height,
              padding.top,
              padding.bottom,
            );
          }
          return Semantics(
            label: 'Choose how you’re feeling right now',
            value: _M.moods[_semantic].name,
            increasedValue: _semantic < 6 ? _M.moods[_semantic + 1].name : null,
            decreasedValue: _semantic > 0 ? _M.moods[_semantic - 1].name : null,
            onIncrease: _semantic < 6 ? () => _step(1) : null,
            onDecrease: _semantic > 0 ? () => _step(-1) : null,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: _pointerUp,
              onPointerCancel: _pointerUp,
              child: RepaintBoundary(
                child: CustomPaint(painter: _painter, size: size),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final GlassMoodBloomState state;
  final _fill = Paint();
  final _line = Paint()..style = PaintingStyle.stroke;
  final _tint = Paint();
  final _chevronPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.1
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = rgb(0xFFFFFF, .78);
  final _plates = List.generate(6, (_) => Path(), growable: false);
  final _core = Path();
  final _looks = List.generate(6, (_) => GmbLook(), growable: false);
  final _look = GmbLook();
  static final _shadowSoft = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75);
  static final _shadowWide = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
  static final _shadowButton = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  /// SF Symbols' `chevron.left`, 17 pt medium.
  static final _chevron = Path()
    ..moveTo(8.6, -8.4)
    ..lineTo(1.2, 0)
    ..lineTo(8.6, 8.4);
  static final _white = rgb(0xFFFFFF), _white78 = rgb(0xFFFFFF, .78);
  static final _nav = typeStyle(17, _white78);
  static final _navTitle = typeStyle(17, _white, weight: FontWeight.w600);
  static final _title = typeStyle(
    26,
    _white,
    weight: FontWeight.w600,
    lineHeight: 33,
  );
  static final _word = typeStyle(27, _white, weight: FontWeight.w700);
  static final _caption = typeStyle(
    11,
    _white,
    weight: FontWeight.w600,
    kerning: .5,
  );
  static final _next = typeStyle(17, _white, weight: FontWeight.w600);

  /// The folded facets: per petal count, a sweep that darkens the first half of each petal and one
  /// that lights the second half (Swift's conic gradient split in two, so its colours can change).
  static final _darkRamps = <int, ui.Gradient>{},
      _lightRamps = <int, ui.Gradient>{};

  static ui.Gradient _ramp(int n, {required bool light}) {
    const clear = Color(0x00FFFFFF), white = Color(0xFFFFFFFF);
    final colors = <Color>[], stops = <double>[];
    final w = 1 / n;
    for (var j = 0; j < n; j++) {
      final s = j * w;
      if (light) {
        colors.addAll(const [clear, clear, white]);
        stops.addAll([s, s + w * .5, s + w - .0005]);
      } else {
        colors.addAll(const [white, clear, clear]);
        stops.addAll([s, s + w * .5, s + w - .0005]);
      }
    }
    colors.add(light ? clear : white);
    stops.add(1);
    return ui.Gradient.sweep(Offset.zero, colors, stops);
  }

  void _tinted(Canvas canvas, Rect bounds, Color color) => canvas.saveLayer(
    bounds,
    _tint..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
  );

  void _text(
    Canvas canvas,
    String s,
    TextStyle style,
    double x,
    double y, {
    double anchor = .5,
    double? width,
  }) {
    final p = textPainter(s, style, width: width, align: TextAlign.center);
    p.paint(canvas, Offset(x - p.width * anchor, y - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.frame, lay = state.layout;
    GmbModel.look(f.v, _look);
    final look = _look;
    final rect = Offset.zero & size;
    final r = lay.radius;

    // The wash and the halo behind the flower.
    canvas.drawRect(
      rect,
      _fill
        ..color = _white
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, lay.h),
          [
            look.bgTop.color(),
            look.bgTop.mix(look.bgBottom, .55).color(),
            look.bgBottom.color(),
          ],
          const [0, .5, 1],
        ),
    );
    final center = Offset(lay.cx, lay.cy);
    final halo = r * 1.7;
    canvas.drawCircle(
      center,
      halo,
      _fill
        ..color = _white
        ..shader = ui.Gradient.radial(
          center,
          halo,
          [
            GmbRgb.white.color(.55),
            GmbRgb.white.color(.18),
            GmbRgb.white.color(0),
          ],
          const [0, .5, 1],
        ),
    );
    _fill.shader = null;

    canvas.save();
    canvas.translate(lay.cx, lay.cy);
    _flower(canvas, f, look, r);
    canvas.restore();
    _slider(canvas, f, look, lay);
    _button(canvas, look, lay);
    _texts(canvas, f, look, lay);
  }

  void _flower(Canvas canvas, GmbFrame f, GmbLook core, double R) {
    final glow = R * 1.25;
    canvas.drawCircle(
      Offset.zero,
      glow,
      _fill
        ..color = _white
        ..shader = ui.Gradient.radial(
          Offset.zero,
          glow,
          [core.deep.color(.30), core.deep.color(.16), core.deep.color(0)],
          const [0, .45, 1],
        ),
    );
    _fill.shader = null;

    for (var i = 0; i < 6; i++) {
      final v = f.layerV[i];
      final look = _looks[i];
      GmbModel.look(v, look);
      final k = i / 5;
      final side = i.isEven ? 1.0 : -1.0;
      final wob = 1.6 * side * GmbModel.wobble(f.loopT, i) * f.breath;
      final rotDeg = 24 * v - (i == 0 ? look.twist : 0) + wob;
      final rot = -math.pi / 2 + rotDeg * math.pi / 180;
      final radius =
          R *
          look.size *
          GmbModel.layerScale[i] *
          (1 + .012 * GmbModel.breathe(f.loopT, i) * f.breath + f.swell[i]);
      final path = _plates[i];
      GmbModel.shape(path, radius, look, rot);
      final col = GmbModel.layerColor(look, k);
      final a = GmbModel.layerAlpha[i];

      // The back edge: the plate's thickness, a thin darker outline just below and right.
      canvas.save();
      canvas.translate(1.2, 2);
      canvas.drawPath(
        path,
        _line
          ..strokeWidth = 1
          ..shader = null
          ..color = look.deep.color(.38),
      );
      canvas.restore();

      // The glass fill.
      canvas.drawPath(
        path,
        _fill
          ..color = _white
          ..shader = ui.Gradient.radial(Offset.zero, radius, [
            col.mix(GmbRgb.white, .35).color(a),
            col.color(math.min(1, a * 1.15)),
          ]),
      );
      _fill.shader = null;

      canvas.save();
      canvas.clipPath(path);
      // Folded facets: each petal lit on one side of its ridge, shaded on the other.
      final strength = (1 - GmbModel.valley(look)) * (.3 + .7 * k);
      if (strength > .01) {
        final n = look.n.round();
        canvas.save();
        canvas.rotate(rot);
        canvas.drawCircle(
          Offset.zero,
          radius * 1.2,
          _fill
            ..color = _white
            ..shader = _darkRamps[n] ??= _ramp(n, light: false)
            ..colorFilter = ColorFilter.mode(
              look.deep.color(.30 * strength),
              BlendMode.srcIn,
            ),
        );
        _fill.colorFilter = null;
        canvas.drawCircle(
          Offset.zero,
          radius * 1.2,
          _fill
            ..color = _white
            ..shader = _lightRamps[n] ??= _ramp(n, light: true)
            ..color = GmbRgb.white.color(.42 * strength),
        );
        _fill
          ..color = _white
          ..shader = null
          ..color = _white;
        canvas.restore();
      }
      // The inner glow along the rim.
      canvas.drawPath(
        path,
        _line
          ..strokeWidth = 12
          ..color = look.deep.color(.14 + .08 * k),
      );
      canvas.drawPath(
        path,
        _line
          ..strokeWidth = 5
          ..color = look.deep.color(.10),
      );
      canvas.restore();

      // The bright rim, lit from the top left.
      final bb = path.getBounds();
      canvas.drawPath(
        path,
        _line
          ..strokeWidth = 1.3
          ..color = _white
          ..shader = ui.Gradient.linear(
            bb.topLeft,
            bb.bottomRight,
            [
              GmbRgb.white.color(.95),
              GmbRgb.white.color(.55),
              GmbRgb.white.color(.30),
            ],
            const [0, .5, 1],
          ),
      );
      _line.shader = null;
    }

    // The glowing white core, in the same shape.
    const cg = 26.0;
    canvas.drawCircle(
      Offset.zero,
      cg,
      _fill
        ..color = _white
        ..shader = ui.Gradient.radial(
          Offset.zero,
          cg,
          [
            GmbRgb.white.color(.85),
            GmbRgb.white.color(.25),
            GmbRgb.white.color(0),
          ],
          const [0, .5, 1],
        ),
    );
    _fill.shader = null;
    GmbModel.shape(
      _core,
      6.5,
      core,
      -math.pi / 2 + 24 * f.v * math.pi / 180,
      samples: 80,
    );
    canvas.drawPath(_core, _fill..color = _white);
  }

  void _slider(Canvas canvas, GmbFrame f, GmbLook look, GmbLayout lay) {
    final track = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        lay.trackX0,
        lay.sliderY - 19,
        lay.trackX1 - lay.trackX0,
        38,
      ),
      const Radius.circular(19),
    );
    canvas.drawRRect(track, _fill..color = GmbRgb.white.color(.34));
    canvas.drawRRect(track, _fill..color = look.deep.color(.10));
    canvas.drawRRect(
      track,
      _line
        ..strokeWidth = .6
        ..color = GmbRgb.white.color(.55),
    );
    final kx = lay.knobX(f.v);
    final kr = state.held ? 18.4 : 17.0;
    canvas.drawCircle(
      Offset(kx, lay.sliderY + 1),
      kr,
      _shadowSoft..color = rgb(0, .10),
    );
    canvas.drawCircle(
      Offset(kx, lay.sliderY + 3),
      kr,
      _shadowWide..color = look.label.color(.16),
    );
    canvas.drawCircle(Offset(kx, lay.sliderY), kr, _fill..color = _white);
  }

  void _button(Canvas canvas, GmbLook look, GmbLayout lay) {
    final bw = lay.trackX1 - lay.trackX0;
    final s = state.pressingNext ? .97 : 1.0;
    final box = Rect.fromLTWH(
      lay.cx - bw * s / 2,
      lay.nextY - 26 * s,
      bw * s,
      52 * s,
    );
    final capsule = RRect.fromRectAndRadius(box, Radius.circular(26 * s));
    canvas.drawRRect(
      capsule.shift(const Offset(0, 6)),
      _shadowButton..color = look.button.color(.28),
    );
    canvas.drawRRect(capsule, _fill..color = look.button.color());
    canvas.drawRRect(
      capsule,
      _fill
        ..color = _white
        ..shader = ui.Gradient.linear(
          Offset(0, box.top),
          Offset(0, box.center.dy),
          [GmbRgb.white.color(.16), GmbRgb.white.color(0)],
        ),
    );
    _fill.shader = null;
  }

  void _texts(Canvas canvas, GmbFrame f, GmbLook look, GmbLayout lay) {
    final w = lay.w;
    final ink = GmbRgb.hex(0x2A3038);
    final nav = ink.mix(look.label, .35);

    // The navigation bar: ‹ Back, the app's name, Cancel.
    _tinted(canvas, Rect.fromLTWH(0, lay.navY - 16, w, 32), nav.color());
    final back = textPainter('Back', _nav);
    const chevronW = 10.0;
    final left = 38 - (chevronW + 3 + back.width) / 2;
    canvas.save();
    canvas.translate(left, lay.navY);
    canvas.drawPath(_chevron, _chevronPaint);
    canvas.restore();
    back.paint(canvas, Offset(left + chevronW + 3, lay.navY - back.height / 2));
    _text(canvas, 'Petalog', _navTitle, w / 2, lay.navY);
    _text(canvas, 'Cancel', _nav, w - 16, lay.navY, anchor: 1);
    canvas.restore();

    _tinted(
      canvas,
      Rect.fromLTWH(0, lay.titleY - 40, w, 80),
      GmbRgb.hex(0x23272E).mix(look.label, .25).color(),
    );
    _text(
      canvas,
      'Choose how you’re\nfeeling right now',
      _title,
      w / 2,
      lay.titleY,
      width: w,
    );
    canvas.restore();

    final labelColor = look.label;
    for (final (i, alpha, dy) in [
      (f.labelPrev, f.prevAlpha, f.prevDy),
      (f.label, f.nowAlpha, f.nowDy),
    ]) {
      if (alpha <= .001) continue;
      _tinted(
        canvas,
        Rect.fromLTWH(0, lay.labelY + dy - 24, w, 48),
        labelColor.color(alpha),
      );
      _text(canvas, GmbModel.moods[i].name, _word, w / 2, lay.labelY + dy);
      canvas.restore();
    }

    _tinted(
      canvas,
      Rect.fromLTWH(0, lay.captionY - 10, w, 20),
      GmbRgb.hex(0x3E4650).mix(look.label, .3).color(.72),
    );
    _text(canvas, 'VERY UNPLEASANT', _caption, 36, lay.captionY, anchor: 0);
    _text(canvas, 'VERY PLEASANT', _caption, w - 36, lay.captionY, anchor: 1);
    canvas.restore();

    canvas.save();
    canvas.translate(w / 2, lay.nextY);
    if (state.pressingNext) canvas.scale(.97);
    _text(canvas, 'Next', _next, 0, 0);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
