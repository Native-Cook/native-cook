import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = HeatShapePickerModel;

/// A heater's mode picker on black: one body of light (a superellipse filled with a fire-to-ice colour ramp,
/// rimmed in red, haloed in violet and orange) that deforms continuously between four shapes, one per mode:
/// Boost (a four-point star), Warm (a circle), Eco (a soft square), Breeze (a four-lobed flower). The mode's
/// name and caption sit under it, and four chips with the shapes as glyphs sit along the bottom with a
/// gradient ring that slides to the chosen one.
///
/// [autoPlay] walks the modes every 2 s (an 8 s loop): the body breathes, squeezes, overshoots into the next
/// shape and throws sparks while it morphs. Touch: tap a chip to pick its mode (the body springs there,
/// always forward); press and drag the body to pull it (it swells and bulges towards the finger), and a fling
/// sideways past 44 pt picks the neighbouring mode. 2 s after the last touch the loop carries on from the
/// chosen mode. Reduce Motion: no wobble, sparks or pulls; shapes and labels crossfade.
class HeatShapePicker extends StatefulWidget {
  const HeatShapePicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = HeatShapePickerModel.loop;

  @override
  State<HeatShapePicker> createState() => HeatShapePickerState();
}

class HeatShapePickerState extends State<HeatShapePicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = HeatShapePickerFrame();
  final _held = HeatShapePickerFrame();
  final _transition = HeatShapePickerTransition();
  final dragX = HeatShapePickerSpring(),
      dragY = HeatShapePickerSpring(),
      grip = HeatShapePickerSpring();
  final _repaint = ValueNotifier(0);
  late final _painter = _HeatPainter(this, _repaint);

  HeatShapePickerLayout layout = const HeatShapePickerLayout(393, 852, 59, 34);
  double _epoch = 0;
  bool _interacting = false, _holding = false, dragging = false, _live = false;
  double? _resumeAt;
  double direction = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  int _selected = 0;

  /// The mode on screen (or heading there).
  int get selected => frame.selected;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (widget.autoPlay ||
          _live ||
          grip.moving(now) ||
          dragX.moving(now) ||
          dragY.moving(now));

  @override
  void initState() {
    super.initState();
    _compute();
  }

  @override
  void onReducedMotion(bool reduced) => _reset();

  void _reset() {
    _epoch = now;
    _interacting = _holding = dragging = _live = false;
    _resumeAt = null;
    _pointer = null;
    for (final s in [dragX, dragY, grip]) {
      s
        ..from = 0
        ..target = 0
        ..velocity = 0
        ..at = 0;
    }
    _present();
  }

  @override
  void didUpdateWidget(HeatShapePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _frameAt(double t, HeatShapePickerFrame into) {
    final preview = widget.previewTime;
    if (preview != null) return into.automatic(preview, reduced: reducedMotion);
    if (_holding) return into.copy(_held);
    if (_interacting) return _transition.frame(t, reducedMotion, into);
    into.automatic(
      widget.autoPlay ? math.max(0, t - _epoch) : 0,
      reduced: reducedMotion,
    );
  }

  void _compute() => _frameAt(now, frame);

  @override
  void onTick(double now, double dt) {
    final at = _resumeAt;
    if (at != null && now >= at && !dragging) {
      _resumeAt = null;
      if (widget.autoPlay) {
        _epoch = _transition.at + 2 - _transition.target * 2;
        _interacting = false;
      }
      _live = !widget.autoPlay && !reducedMotion;
    }
    _present();
  }

  void _present() {
    _compute();
    if (frame.selected != _selected) {
      _selected = frame.selected;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  /// Picks mode [index] (chip taps, semantic taps, flings).
  void select(int index, {bool haptic = true}) {
    if (widget.previewTime != null) return;
    _compute();
    _transition.start(frame, index, now);
    _interacting = true;
    _live = true;
    if (haptic) HapticFeedback.lightImpact();
    if (!dragging) _resumeAt = now + 2;
    _present();
    wake();
  }

  bool _onBody(Offset p) =>
      (p - Offset(layout.cx, layout.cy)).distance <= 1.4 * 110 * layout.sx;

  int? _chipAt(Offset p) {
    for (var i = 0; i < 4; i++) {
      final r = Rect.fromLTWH(
        layout.x(28 + 87.0 * i) - 6,
        layout.y(676) - 6,
        88,
        88,
      );
      if (r.contains(p)) return i;
    }
    return null;
  }

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    if (!_onBody(e.localPosition)) return;
    _resumeAt = null;
    dragging = true;
    _live = true;
    _compute();
    _held.copy(frame);
    _holding = true;
    if (!reducedMotion) grip.retarget(1, now);
    HapticFeedback.mediumImpact();
    _present();
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || !dragging) return;
    final d = e.localPosition - _down;
    final length = d.distance,
        follow = length > 0 ? math.min(26, length * .22) / length : 0.0;
    dragX.retarget(d.dx * follow, now);
    dragY.retarget(d.dy * follow, now);
    if (length > 1) direction = math.atan2(d.dx, -d.dy);
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = e.localPosition - _down;
    if (!dragging) {
      final chip = _chipAt(e.localPosition);
      if (e is PointerUpEvent &&
          chip != null &&
          chip == _chipAt(_down) &&
          d.distance < 20)
        select(chip);
      return;
    }
    _compute();
    _holding = false;
    _transition.start(frame, frame.selected, now, settling: true);
    _interacting = true;
    dragging = false;
    grip.retarget(0, now, releasing: true);
    dragX.retarget(0, now, releasing: true);
    dragY.retarget(0, now, releasing: true);
    if (e is PointerUpEvent && d.dx.abs() > 44) {
      final step = d.dx < 0 ? 1 : 3;
      select((frame.selected + step) % 4, haptic: false);
      HapticFeedback.selectionClick();
    }
    _resumeAt = now + 2;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final live = widget.previewTime == null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final l = HeatShapePickerLayout(
          size.width,
          size.height,
          pad.top,
          pad.bottom,
        );
        if (l.width != layout.width ||
            l.height != layout.height ||
            l.top != layout.top ||
            l.bottom != layout.bottom) {
          layout = l;
        }
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Living room, 21 degrees. Heater mode',
                  value: '${_M.names[_selected]}. ${_M.captions[_selected]}',
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              for (var i = 0; i < 4; i++)
                Positioned(
                  left: l.x(28 + 87.0 * i),
                  top: l.y(676),
                  width: 76,
                  height: 76,
                  child: Semantics(
                    container: true,
                    button: true,
                    selected: _selected == i,
                    label: _M.names[i],
                    hint: _M.captions[i],
                    onTap: live ? () => select(i) : null,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _HeatPainter extends CustomPainter {
  _HeatPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final HeatShapePickerState state;
  final _body = Path();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _spark = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
  final _ramp = List<Color>.filled(5, const Color(0xFF000000));
  static const _stops = [0.0, .25, .5, .75, 1.0];
  static const _white = Color(0xFFFFFFFF);

  static final _kicker = typeStyle(
    12,
    _white,
    weight: FontWeight.w600,
    kerning: 1.8,
  );
  static final _title = typeStyle(30, _white, weight: FontWeight.w600);
  static final _name = typeStyle(36, _white, weight: FontWeight.w700);
  static final _caption = typeStyle(15, _white);
  static final _chipName = typeStyle(11, _white, weight: FontWeight.w500);

  static final _glyphs = List<Path?>.filled(4, null);
  static final _glyphShaders = List<Shader?>.filled(4, null);
  static final _ringShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(76, 76),
    [_M.color(0xFF2A12), _M.color(0x5546FF)],
  );
  static final _ringGlow = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6
    ..shader = _ringShader
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  static final _ringLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..shader = _ringShader;
  static final _chipRect = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 76, 76),
    const Radius.circular(24),
  );
  static final _chipRim = RRect.fromRectAndRadius(
    const Rect.fromLTWH(.5, .5, 75, 75),
    const Radius.circular(23.5),
  );

  /// The outline of [pose] into [path] (Swift's `HeatShapePickerArt.path`).
  static void outline(
    Path path,
    HeatShapePickerPose pose,
    double cx,
    double cy,
    double scale,
    double t, {
    bool wobble = true,
    double bulge = 0,
    double direction = 0,
  }) {
    path.reset();
    for (var j = 0; j < 240; j++) {
      final theta = j * 2 * math.pi / 240;
      var r = _M.radius(theta, pose, t, wobble: wobble) * scale;
      if (bulge != 0) {
        final delta = math.atan2(
          math.sin(theta - direction),
          math.cos(theta - direction),
        );
        r *= 1 + .10 * bulge * math.exp(-math.pow(delta / .6, 2));
      }
      final x = cx + r * math.sin(theta), y = cy - r * math.cos(theta);
      if (j == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
  }

  void _alpha(Canvas canvas, Rect bounds, double a) => canvas.saveLayer(
    bounds,
    _layer..color = Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0)),
  );

  void _gradient(double h) {
    for (var i = 0; i < 5; i++) {
      _ramp[i] = _M.ramp(h + .20 - .10 * i);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = state, f = s.frame, l = s.layout;
    final reduced = s.reducedMotion, now = s.now;
    canvas.drawRect(Offset.zero & size, _fill..color = const Color(0xFF000000));

    final g = reduced ? 0.0 : s.grip.value(now);
    final cx = l.cx + (reduced ? 0 : s.dragX.value(now)),
        cy = l.cy + (reduced ? 0 : s.dragY.value(now));
    final scale = l.sx * (1 + .08 * g);
    final r = 110 * l.sx, glow = f.glow * (1 + .4 * g);
    for (var k = 0; k < f.layerCount; k++) {
      final o = f.opacity[k];
      if (o <= .001) continue;
      final pose = f.layers[k];
      if (o < .999) _alpha(canvas, Offset.zero & size, o);
      outline(
        _body,
        pose,
        cx,
        cy,
        scale,
        f.time,
        wobble: !reduced,
        bulge: g,
        direction: s.direction,
      );
      final centre = Offset(cx, cy);
      canvas.drawOval(
        Rect.fromCircle(center: centre, radius: 250),
        _fill
          ..shader = ui.Gradient.radial(centre, 250, [
            _M.ramp(pose.h + .5, .22),
            _M.ramp(pose.h + .5, 0),
          ]),
      );
      _fill.shader = null;
      _blurred(canvas, _M.color(0x5546FF, math.min(1, .80 * glow)), 34, 20);
      _blurred(canvas, _M.color(0xFF4A1E, math.min(1, .90 * glow)), 14, 8);
      _gradient(pose.h);
      canvas.drawPath(
        _body,
        _fill
          ..shader = ui.Gradient.linear(
            Offset(cx, cy - 1.15 * r),
            Offset(cx, cy + 1.15 * r),
            _ramp,
            _stops,
          ),
      );
      canvas.save();
      canvas.clipPath(_body);
      final spot = Offset(cx - .22 * r, cy - .30 * r);
      canvas.drawPath(
        _body,
        _fill
          ..shader = ui.Gradient.radial(spot, .95 * r, [
            const Color(0x42FFFFFF),
            const Color(0x00FFFFFF),
          ]),
      );
      _fill.shader = null;
      _blurred(canvas, _M.ramp(pose.h - .25, .55), 22, 12);
      canvas.restore();
      _blurred(canvas, _M.color(0xFF2A12), 2.2, .8);
      final hot = _M.clamp(
        1 - ((pose.h - pose.h.floorToDouble()) - .56).abs() / .2,
      );
      if (hot > 0)
        _blurred(canvas, Color.fromRGBO(255, 255, 255, .55 * hot), 1, 0);
      if (!reduced && f.morph > 0 && f.morph < 1) {
        _spark.color = _M.ramp(pose.h + .1, math.sin(math.pi * f.morph) * .9);
        for (var j = 0; j < 16; j++) {
          final theta = j * math.pi / 8 + math.pi / 20;
          final delta = math.atan2(
            math.sin(theta - s.direction),
            math.cos(theta - s.direction),
          );
          final edge =
              _M.radius(theta, pose, f.time) *
              scale *
              (1 + .10 * g * math.exp(-math.pow(delta / .6, 2)));
          final distance = edge + 6 + 70 * _M.out(f.morph);
          final seed = math.sin(j * 12.9898 + 3.1) * 43758.5453;
          final dot = 1.4 + 1.2 * (seed - seed.floorToDouble());
          canvas.drawCircle(
            Offset(
              cx + distance * math.sin(theta),
              cy - distance * math.cos(theta),
            ),
            dot,
            _spark,
          );
        }
      }
      if (o < .999) canvas.restore();
    }
    _texts(canvas, f, l);
    _chips(canvas, f, l);
  }

  void _blurred(Canvas canvas, Color color, double width, double blur) {
    _stroke
      ..color = color
      ..strokeWidth = width
      ..maskFilter = switch (blur) {
        20 => const MaskFilter.blur(BlurStyle.normal, 20),
        12 => const MaskFilter.blur(BlurStyle.normal, 12),
        8 => const MaskFilter.blur(BlurStyle.normal, 8),
        .8 => const MaskFilter.blur(BlurStyle.normal, .8),
        _ => null,
      };
    canvas.drawPath(_body, _stroke);
  }

  void _centred(
    Canvas canvas,
    String text,
    TextStyle style,
    double y,
    double alpha,
    double width,
  ) {
    if (alpha <= .001) return;
    final p = textPainter(text, style);
    final at = Offset((width - p.width) / 2, y);
    if (alpha < .999) {
      _alpha(canvas, at & p.size, alpha);
      p.paint(canvas, at);
      canvas.restore();
    } else {
      p.paint(canvas, at);
    }
  }

  void _texts(Canvas canvas, HeatShapePickerFrame f, HeatShapePickerLayout l) {
    _centred(canvas, 'LIVING ROOM · 21°', _kicker, l.y(78), .55, l.width);
    _centred(canvas, 'Heater mode', _title, l.y(102), 1, l.width);
    for (var i = 0; i < 4; i++) {
      _centred(
        canvas,
        _M.names[i],
        _name,
        l.y(548) + f.labelY[i],
        f.labels[i],
        l.width,
      );
      _centred(
        canvas,
        _M.captions[i],
        _caption,
        l.y(598) + f.labelY[i],
        .55 * f.labels[i],
        l.width,
      );
    }
  }

  static Path _glyph(int i) {
    final cached = _glyphs[i];
    if (cached != null) return cached;
    final p = Path();
    outline(p, _M.modes[i], 38, 34, 15.0 / 110, 0, wobble: false);
    return _glyphs[i] = p;
  }

  void _chips(Canvas canvas, HeatShapePickerFrame f, HeatShapePickerLayout l) {
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(l.x(28 + 87.0 * i), l.y(676));
      canvas.drawRRect(_chipRect, _fill..color = const Color(0x0DFFFFFF));
      _stroke
        ..maskFilter = null
        ..strokeWidth = 1
        ..color = const Color(0x1AFFFFFF);
      canvas.drawRRect(_chipRim, _stroke);
      final sel = f.chips[i];
      final glyph = _glyph(i);
      if (sel < .999) {
        _stroke
          ..strokeWidth = 1.8
          ..color = Color.fromRGBO(255, 255, 255, .70 * (1 - sel));
        canvas.drawPath(glyph, _stroke);
      }
      if (sel > .001) {
        _alpha(canvas, const Rect.fromLTWH(0, 0, 76, 76), sel);
        canvas.drawPath(
          glyph,
          _fill
            ..shader = _glyphShaders[i] ??= ui.Gradient.linear(
              const Offset(38, 34 - 17.25),
              const Offset(38, 34 + 17.25),
              [
                for (var k = 0; k < 5; k++)
                  _M.ramp(_M.modes[i].h + .20 - .10 * k),
              ],
              _stops,
            ),
        );
        _fill.shader = null;
        _stroke
          ..strokeWidth = 1.2
          ..color = _M.color(0xFF2A12);
        canvas.drawPath(glyph, _stroke);
        canvas.restore();
      }
      final name = textPainter(_M.names[i], _chipName);
      final at = Offset((76 - name.width) / 2, 56);
      _alpha(canvas, at & name.size, .55 + .45 * sel);
      name.paint(canvas, at);
      canvas.restore();
      canvas.restore();
    }
    // The ring sliding to the chosen chip.
    canvas.save();
    canvas.translate(l.x(28 + 87 * f.ring), l.y(676));
    final ring = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 76, 76),
      const Radius.circular(24),
    );
    _alpha(canvas, const Rect.fromLTWH(-40, -40, 156, 156), .6);
    canvas.drawRRect(ring, _ringGlow);
    canvas.restore();
    canvas.drawRRect(ring, _ringLine);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeatPainter oldDelegate) => false;
}
