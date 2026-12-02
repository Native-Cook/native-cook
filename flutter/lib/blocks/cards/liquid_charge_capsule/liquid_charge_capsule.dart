import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

/// A glass charge cell on black: a green liquid sloshes once around the cell in 7.5 s and the metal
/// bolt is refracted where it is submerged. Drag to tilt and raise the liquid; 2 s after the finger
/// the slosh eases back to its rest phase and the loop starts again. Under Reduce Motion the cell
/// holds its rest frame.
class LiquidChargeCapsule extends StatefulWidget {
  const LiquidChargeCapsule({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = 7.5;

  @override
  State<LiquidChargeCapsule> createState() => LiquidChargeCapsuleState();
}

/// The bundled glass shell and metal bolt.
abstract final class LiquidChargeCapsuleResources {
  static ui.Image? glass, metal;
  static Future<void>? _loading;
  static bool get ready => glass != null && metal != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    glass = await _image('glass-shell.png');
    metal = await _image('metal-bolt.png');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/cards/liquid_charge_capsule/assets/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

double _smooth(double v) {
  final x = clamp01(v);
  return x * x * (3 - 2 * x);
}

class LiquidChargeCapsuleState extends State<LiquidChargeCapsule>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  double _epoch = 0;
  double? _lastTouch;
  bool held = false;
  double _touchStarted = 0, _touchPhase = 0, _returnPhase = 0;
  Offset drag = Offset.zero;
  double _scale = 1;
  int? _pointer;
  Offset _start = Offset.zero;

  /// The slosh phase (radians) and the drag's tilt and level, as drawn now.
  double phase = 0, tilt = 0, level = 0;

  @override
  void initState() {
    super.initState();
    if (!LiquidChargeCapsuleResources.ready) {
      LiquidChargeCapsuleResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _pose();
  }

  bool get _preview => widget.previewTime != null;

  @override
  bool get moving =>
      !_preview && !reducedMotion && (widget.autoPlay || _lastTouch != null);

  @override
  void onReducedMotion(bool reduced) {
    _epoch = now;
    _lastTouch = null;
    held = false;
    drag = Offset.zero;
    _pose();
  }

  @override
  void didUpdateWidget(LiquidChargeCapsule old) {
    super.didUpdateWidget(old);
    _pose();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    final last = _lastTouch;
    if (last != null && !held && now - last > 2.55) {
      _lastTouch = null;
      drag = Offset.zero;
      _epoch = now;
    }
    _pose();
  }

  void _pose() {
    final last = _lastTouch;
    final age = last == null ? 99.0 : now - last;
    final gain = held ? 1.0 : 1 - _smooth((age - 2) / .55);
    final t = reducedMotion
        ? 0.0
        : (widget.previewTime ?? math.max(0.0, now - _epoch)) %
              LiquidChargeCapsule.loop;
    final automatic = _smooth((t - .75) / 6) * math.pi * 2;
    final live =
        _touchPhase +
        (now - _touchStarted) * math.pi * 2 / LiquidChargeCapsule.loop;
    phase = reducedMotion
        ? 0
        : (last != null ? live * gain + _returnPhase * (1 - gain) : automatic);
    tilt = drag.dx / _scale * gain * .13;
    level = drag.dy / _scale * gain * .16;
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (_preview || reducedMotion || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _start;
    if (!held && d.distance < 3) return;
    if (!held) {
      _touchPhase = phase;
      _touchStarted = now;
      _lastTouch = now;
      held = true;
    }
    final s = _scale;
    drag = Offset(d.dx.clamp(-110 * s, 110 * s), d.dy.clamp(-130 * s, 130 * s));
    wake();
    _pose();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (!held) return;
    final future =
        _touchPhase +
        (now - _touchStarted + 2.55) * math.pi * 2 / LiquidChargeCapsule.loop;
    _returnPhase = (future / (math.pi * 2)).ceil() * math.pi * 2;
    _lastTouch = now;
    held = false;
    HapticFeedback.lightImpact();
    wake();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF000000),
    child: LayoutBuilder(
      builder: (context, box) {
        _scale = box.maxWidth / 393;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Semantics(
            label: 'Charge reserve',
            value: 'Half full',
            hint: 'Drag to stir the liquid',
            child: CustomPaint(
              painter: _Painter(this),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s._repaint);
  final LiquidChargeCapsuleState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _refracted = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = ColorFilter.mode(rgb(0xB5FFD0), BlendMode.modulate);
  static final _water = Path(), _top = Path(), _front = Path();
  static final _shell = RRect.fromRectAndRadius(
    const Rect.fromLTWH(1, 1, 138, 260),
    const Radius.circular(69),
  );
  static final _inside = RRect.fromRectAndRadius(
    const Rect.fromLTWH(6, 6, 128, 250),
    const Radius.circular(64),
  );
  static final _shellShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(140, 262),
    [rgb(0x121715, .5), const Color(0xFF000000), rgb(0x111713, .24)],
    const [0, .5, 1],
  );
  static final _topShader = ui.Gradient.linear(
    const Offset(14, 110),
    const Offset(128, 139),
    [rgb(0x64FA00), rgb(0xFFFF0A), rgb(0xD9FF00), rgb(0x5FFC00)],
    const [0, 1 / 3, 2 / 3, 1],
  );
  static final _tintShader = ui.Gradient.linear(
    const Offset(70, 120),
    const Offset(70, 262),
    [rgb(0x03F000, .1), rgb(0x001703, .5)],
  );
  static final _leftShader = ui.Gradient.linear(
    const Offset(4, 50),
    const Offset(4, 209),
    [
      rgb(0xE3F3E8, 0),
      rgb(0xB1C6B8, .18),
      rgb(0x44E84E, .27),
      rgb(0xA5C7B0, 0),
    ],
    const [0, 1 / 3, 2 / 3, 1],
  );
  static final _rimShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(140, 262),
    [
      rgb(0xF3FFF3, .05),
      const Color(0x00000000),
      rgb(0x1DFB20, .24),
      const Color(0x00000000),
    ],
    const [0, 1 / 3, 2 / 3, 1],
  );
  static double? _waterLevel;
  static ui.Shader? _waterShader;
  static final _bubble = Paint()
    ..shader = ui.Gradient.radial(Offset.zero, 1.4, [
      rgb(0x68FF40, .35),
      rgb(0x00A313, 0),
    ]);
  static const _metalRect = Rect.fromLTWH(-8.15, 3.9, 154.9, 280.13);
  static final _bubbleX = [
    for (var i = 0; i < 7; i++)
      25 + ((math.sin((i + 1) * 12.9898) * 43758.5453) % 1.0).abs() * 70,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final k = s._scale;
    final w = 138 * k, h = 259 * k;
    final c = Offset(size.width / 2 - 2.5 * k, size.height / 2 + 19 * k);
    canvas.save();
    canvas.translate(c.dx - w / 2, c.dy - h / 2);
    canvas.scale(w / 140, h / 262);
    _art(canvas);
    canvas.restore();
  }

  void _art(Canvas canvas) {
    const envelope = 1.0;
    final phase = s.phase, tilt = s.tilt, level = s.level;
    const tau = math.pi * 2;
    canvas.drawRRect(_shell, _fill..shader = _shellShader);
    _fill.shader = null;
    canvas.drawRRect(
      _shell,
      _stroke
        ..shader = null
        ..color = rgb(0xC6D4CC, .17)
        ..strokeWidth = .85,
    );
    canvas.save();
    canvas.clipRRect(_inside);
    double surface(double x) {
      final u = (x - 6) / 128;
      return 121 +
          level +
          2.3 * math.sin(u * tau) +
          envelope *
              (-14 * math.sin(u * tau + phase) +
                  3.2 * math.sin(u * tau * 2 - phase * 2)) +
          tilt * (u - .5);
    }

    _water
      ..reset()
      ..moveTo(4, surface(4));
    for (var n = 1; n <= 66; n++) {
      final x = 4.0 + n * 2;
      _water.lineTo(x, surface(x));
    }
    _water
      ..lineTo(136, 262)
      ..lineTo(4, 262)
      ..close();
    if (_waterLevel != level) {
      _waterLevel = level;
      _waterShader = ui.Gradient.linear(
        Offset(70, 111 + level),
        const Offset(70, 260),
        [rgb(0x78FF00), rgb(0x03CA08), rgb(0x00530C), rgb(0x000301)],
        const [0, .18, .40, 1],
      );
    }
    canvas.drawPath(_water, _fill..shader = _waterShader);
    double front(double x) {
      final u = (x - 5) / 130;
      return 141 + level + 8 * math.sin(u * tau + phase) + tilt * (u - .5);
    }

    _top
      ..reset()
      ..moveTo(5, surface(5));
    for (var n = 1; n <= 65; n++) {
      final x = 5.0 + n * 2;
      _top.lineTo(x, surface(x));
    }
    for (var n = 65; n >= 0; n--) {
      final x = 5.0 + n * 2;
      _top.lineTo(x, front(x));
    }
    _top.close();
    canvas.drawPath(_top, _fill..shader = _topShader);
    _fill.shader = null;
    final metal = LiquidChargeCapsuleResources.metal;
    if (metal != null)
      canvas.drawImageRect(metal, _src(metal), _metalRect, _image);
    // The submerged part: refracted bolt and the tint, clipped to the front water.
    _front
      ..reset()
      ..moveTo(4, 141 + level);
    for (var n = 1; n <= 66; n++) {
      final x = 4.0 + n * 2;
      _front.lineTo(x, front(x));
    }
    _front
      ..lineTo(136, 262)
      ..lineTo(4, 262)
      ..close();
    canvas.save();
    canvas.clipPath(_front);
    canvas.translate(envelope * math.sin(phase) * 1.2, 0);
    if (metal != null)
      canvas.drawImageRect(metal, _src(metal), _metalRect, _refracted);
    canvas.drawPath(_water, _fill..shader = _tintShader);
    _fill.shader = null;
    canvas.restore();
    for (var i = 0; i < 7; i++) {
      final x = _bubbleX[i];
      final cycle = phase / tau + i * .173;
      final rise = cycle - cycle.floorToDouble();
      final alpha = math.min(1.0, rise / .12) * math.min(1.0, (1 - rise) / .22);
      final y = 212 - rise * 67;
      final r = 1.1 + (i % 3) * .55;
      if (alpha <= 0) continue;
      // One unit gradient scaled per bubble; its alpha rides on the paint colour.
      canvas
        ..save()
        ..translate(x + r, y + r)
        ..scale(r)
        ..drawCircle(
          Offset.zero,
          1,
          _bubble..color = Color.fromRGBO(255, 255, 255, envelope * alpha),
        )
        ..restore();
    }
    canvas.restore();
    final glass = LiquidChargeCapsuleResources.glass;
    if (glass != null) {
      canvas.drawImageRect(
        glass,
        _src(glass),
        const Rect.fromLTWH(-27.2, -26.4, 196.5, 317),
        _image,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 50, 4, 159),
        const Radius.circular(2),
      ),
      _fill..shader = _leftShader,
    );
    _fill.shader = null;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(7, 7, 126, 248),
        const Radius.circular(63),
      ),
      _stroke
        ..strokeWidth = 1
        ..shader = _rimShader,
    );
    _stroke.shader = null;
  }

  static Rect _src(ui.Image i) =>
      Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble());

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
