import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'smoke.dart';

typedef _M = ScrvMotion;

/// The shader, the photos and the smoke sprite, loaded once.
abstract final class ScrvResources {
  static ui.FragmentProgram? program;
  static ui.Image? bowl, leafA, leafB, sprite;
  static Future<void>? _loading;

  static bool get ready => sprite != null;

  static Future<void> load() => _loading ??= _load();

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/details/smoked_cloche_reveal/assets/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/details/smoked_cloche_reveal/cloche.frag',
    );
    bowl = await _image('bowl.webp');
    leafA = await _image('leaf_a.webp');
    leafB = await _image('leaf_b.webp');
    sprite = await ScrvSmoke.sprite();
  }
}

/// A dish under a smoked glass cloche. Draw the cloche up to uncover it: the smoke rolls out from
/// under the rim and thins as it rises; a finger stirs what is left. Tap the uncovered dish to set
/// the cloche back down (it lands and rocks), and Add to Cart throws the bowl into the button.
class SmokedClocheReveal extends StatefulWidget {
  const SmokedClocheReveal({super.key, this.autoPlay = true, this.previewTime});

  static const loop = ScrvMotion.loop;

  /// Plays the reference's ten second script: lift, stir, add to cart, set the cloche down.
  final bool autoPlay;

  /// Freezes the script at this many seconds (`% loop`); the smoke is replayed from its last refill.
  final double? previewTime;

  @override
  State<SmokedClocheReveal> createState() => SmokedClocheRevealState();
}

class SmokedClocheRevealState extends State<SmokedClocheReveal>
    with SingleTickerProviderStateMixin, EngineClock {
  final clock = ScrvClock();
  final smoke = ScrvSmoke();
  final _repaint = ValueNotifier(0);
  ScrvLayout? _layout;
  bool _warm = false;

  // The frozen frame.
  final _previewFrame = ScrvFrame();
  final _previewSmoke = ScrvSmoke();
  (double, ScrvLayout)? _previewKey;

  // Press scales of back, more, save and Add to Cart: (target, start time, start value).
  final _pressTo = List.filled(4, 0.0),
      _pressAt = List.filled(4, -10.0),
      _pressFrom = List.filled(4, 0.0);
  int _target = -1, _pointer = -1;
  Offset _start = Offset.zero, _last = Offset.zero;
  double _maxDistance = 0, _velocity = 0, _stamp = 0;
  bool _dragged = false;

  bool get _previewing => widget.previewTime != null;
  bool get _pressing {
    for (var i = 0; i < 4; i++) {
      if (now - _pressAt[i] < .2) return true;
    }
    return false;
  }

  @override
  bool get moving =>
      !_previewing &&
      ScrvResources.ready &&
      (!reducedMotion || clock.busy || _pressing);

  @override
  void initState() {
    super.initState();
    if (!ScrvResources.ready) {
      ScrvResources.load().then((_) {
        if (!mounted) return;
        _repaint.value++;
        wake();
      });
    }
  }

  @override
  void didChangeDependencies() {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced != clock.reduced || clock.now == 0)
      clock.reset(widget.autoPlay, reduced);
    super.didChangeDependencies();
  }

  @override
  void onTick(double now, double dt) {
    final l = _layout;
    if (l == null) return;
    clock.sample(math.min(dt, .5), l);
    if (!reducedMotion) smoke.step(l, clock.result);
    final kind = clock.haptic;
    if (kind >= 0) {
      clock.haptic = -1;
      switch (kind) {
        case 0:
          HapticFeedback.selectionClick();
        case 1:
          HapticFeedback.lightImpact();
        default:
          HapticFeedback.mediumImpact();
      }
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void didUpdateWidget(SmokedClocheReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay)
      clock.reset(widget.autoPlay, reducedMotion);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// The smoke [t] seconds into the loop: replayed from the last refill at 8.7 s, which every loop
  /// starts from, so the frame at 0 and at the loop's end are the same.
  static void replay(ScrvSmoke smoke, ScrvLayout l, double t) {
    final f = ScrvFrame();
    final steps = (((t - _M.refill) % _M.loop) * 60).round();
    var px = -999.0, py = -999.0;
    for (var i = 0; i <= steps; i++) {
      final time = (_M.refill + i / 60) % _M.loop;
      _M.at(time, f);
      if (i == 0) f.mode = 3;
      f.dt = i == 0 ? 0 : 1 / 60;
      final down = f.fingerAt == 1 && f.finger > .5;
      f.down = down;
      if (down) {
        f
          ..fx = _M.fingerX(f, l)
          ..fy = _M.fingerY(f, l)
          ..dx = px > -900 ? f.fx - px : 0
          ..dy = px > -900 ? f.fy - py : 0;
        px = f.fx;
        py = f.fy;
      } else {
        px = py = -999;
      }
      smoke.step(l, f);
    }
  }

  void _setLayout(ScrvLayout l) {
    if (_layout == l) return;
    _layout = l;
    if (!_warm && !reducedMotion) {
      // The live block starts on the loop's first frame, smoke included.
      replay(smoke, l, 0);
      _warm = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  ({ScrvFrame frame, ScrvSmoke smoke}) _view(ScrvLayout l) {
    final t = widget.previewTime;
    if (t == null) return (frame: clock.result, smoke: smoke);
    final key = (t % _M.loop, l);
    if (_previewKey != key) {
      _M.at(key.$1, _previewFrame);
      if (!reducedMotion) replay(_previewSmoke, l, key.$1);
      _previewKey = key;
    }
    return (frame: _previewFrame, smoke: _previewSmoke);
  }

  double press(int i) {
    final p = ease(const Cubic(.23, 1, .32, 1), (now - _pressAt[i]) / .15);
    return _pressFrom[i] + (_pressTo[i] - _pressFrom[i]) * p;
  }

  void _press(int i, bool down) {
    if (i < 0 || i > 3) return;
    _pressFrom[i] = press(i);
    _pressTo[i] = down ? 1 : 0;
    _pressAt[i] = now;
  }

  // MARK: touch

  int _hit(ScrvLayout l, Offset p) {
    bool icon(double cx, double cy, [double r = 22]) =>
        p.dx >= cx - r && p.dx <= cx + r && p.dy >= cy - r && p.dy <= cy + r;
    if (p.dx >= 236 * l.sx &&
        p.dx <= 426 * l.sx &&
        p.dy >= l.y(772) &&
        p.dy <= l.y(772) + 70 * l.k)
      return 3;
    if (icon(200 * l.sx, l.y(808), 23)) return 2;
    if (icon(37 * l.sx, l.y(63))) return 0;
    if (icon(364 * l.sx, l.y(63))) return 1;
    if ((p - Offset(l.cx, l.cy)).distance <= l.radius * math.sqrt2 &&
        p.dx >= l.cx - l.radius &&
        p.dx <= l.cx + l.radius &&
        p.dy >= l.cy - l.radius &&
        p.dy <= l.cy + l.radius) {
      return 4;
    }
    return -1;
  }

  void _down(PointerDownEvent e) {
    final l = _layout;
    if (_previewing || l == null || _pointer >= 0 || !ScrvResources.ready)
      return;
    final target = _hit(l, e.localPosition);
    if (target < 0) return;
    _pointer = e.pointer;
    _target = target;
    _start = _last = e.localPosition;
    _maxDistance = 0;
    _velocity = 0;
    _dragged = false;
    _stamp = e.timeStamp.inMicroseconds / 1e6;
    if (target == 4) {
      clock.touch(0, _start.dx, _start.dy, 0, 0, l);
    } else {
      _press(target, true);
    }
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    final l = _layout;
    if (e.pointer != _pointer || l == null) return;
    final p = e.localPosition;
    final stamp = e.timeStamp.inMicroseconds / 1e6;
    _velocity = (p.dy - _last.dy) / math.max(.001, stamp - _stamp);
    _stamp = stamp;
    _last = p;
    _maxDistance = math.max(_maxDistance, (p - _start).distance);
    if (_target == 4) {
      final dy = p.dy - _start.dy;
      if (!_dragged && (p - _start).distance >= 4) {
        _dragged = true;
        clock.touch(1, p.dx, p.dy, dy, _velocity, l);
      } else if (_dragged) {
        clock.touch(2, p.dx, p.dy, dy, _velocity, l);
      }
    }
    _repaint.value++;
    wake();
  }

  void _up(PointerEvent e) {
    final l = _layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = -1;
    final p = e.localPosition;
    if (_target == 4) {
      if (e is PointerUpEvent) {
        if (e.timeStamp.inMicroseconds / 1e6 - _stamp > .1) _velocity = 0;
        clock.touch(3, p.dx, p.dy, p.dy - _start.dy, _velocity, l);
      } else {
        clock.touch(4, _last.dx, _last.dy, 0, 0, l);
      }
    } else {
      _press(_target, false);
      // The button's 16 pt retention region, including a small release outside it.
      if (e is PointerUpEvent &&
          _target == 3 &&
          p.dx >= 236 * l.sx - 16 &&
          p.dy >= l.y(772) - 16 &&
          p.dy <= l.y(772) + 70 * l.k + 16) {
        clock.toCart(l);
      }
    }
    _target = -1;
    _repaint.value++;
    wake();
  }

  void _semantic(void Function(ScrvLayout l) action) {
    final l = _layout;
    if (l == null) return;
    action(l);
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final l = ScrvLayout(
          size.width,
          size.height,
          padding.top,
          padding.bottom,
        );
        _setLayout(l);
        final off = _view(l).frame.lift > .98;
        Widget button(Rect rect, String label, VoidCallback onTap) =>
            Positioned.fromRect(
              rect: rect,
              child: Semantics(
                container: true,
                button: true,
                label: label,
                onTap: onTap,
                child: const SizedBox.expand(),
              ),
            );
        return Semantics(
          container: true,
          label: 'Eggs Curry under a smoked glass cloche',
          hint: 'Draw the cloche up to uncover the dish',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _Painter(this, l),
                    isComplex: true,
                  ),
                ),
                button(
                  Rect.fromCircle(
                    center: Offset(37 * l.sx, l.y(63)),
                    radius: 22,
                  ),
                  'Back',
                  () {},
                ),
                button(
                  Rect.fromCircle(
                    center: Offset(364 * l.sx, l.y(63)),
                    radius: 22,
                  ),
                  'More',
                  () {},
                ),
                button(
                  Rect.fromCircle(center: Offset(l.cx, l.cy), radius: l.radius),
                  off
                      ? 'Eggs Curry. Tap to cover it again'
                      : 'Cloche. Draw it up to uncover the dish',
                  () => _semantic(clock.accessibilityToggle),
                ),
                button(
                  Rect.fromCircle(
                    center: Offset(200 * l.sx, l.y(808)),
                    radius: 23,
                  ),
                  'Save',
                  () {},
                ),
                button(
                  Rect.fromLTWH(
                    236 * l.sx,
                    l.y(772),
                    size.width - 236 * l.sx,
                    70 * l.k,
                  ),
                  clock.count > 0
                      ? 'Add to cart, ${clock.count} in the cart'
                      : 'Add to cart',
                  () => _semantic(clock.toCart),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// MARK: drawing

const _family = 'SmokedClocheRevealOutfit';
final _ink = rgb(0x1d1b19);
final _button = rgb(0x3a3632);

TextStyle _outfit(String weight, double size, Color color, [double? line]) =>
    TextStyle(
      fontFamily: '$_family$weight',
      fontSize: size,
      color: color,
      height: line == null ? null : line / size,
      leadingDistribution: TextLeadingDistribution.even,
    );

const _body =
    'Eggs Curry with tomato and cucumbers, our chefs’ healthy, low-fat dish, smoked over applewood before it reaches you.';

class _Painter extends CustomPainter {
  _Painter(this.state, this.l) : super(repaint: state._repaint);

  final SmokedClocheRevealState state;
  final ScrvLayout l;

  static ui.Picture? _back, _copy;
  static ScrvLayout? _pictureLayout;
  static bool _watching = false;
  static ui.FragmentShader? _shader;
  static final _paint = Paint()..filterQuality = FilterQuality.medium;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _atlasPaint = Paint()..filterQuality = FilterQuality.low;

  static final _arrow = Path()
    ..moveTo(4, -9)
    ..lineTo(-4, 0)
    ..lineTo(4, 9);
  static final _heart = Path()
    ..moveTo(11, 18.2)
    ..cubicTo(4, 13.4, 1.6, 10.2, 1.6, 6.6)
    ..cubicTo(1.6, 1.3, 8, .2, 11, 4.6)
    ..cubicTo(14, .2, 20.4, 1.3, 20.4, 6.6)
    ..cubicTo(20.4, 10.2, 18, 13.4, 11, 18.2)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(() => _copy = null);
    }
    if (!ScrvResources.ready) {
      canvas.drawRect(Offset.zero & size, _paint..color = rgb(0xd9d4ce));
      return;
    }
    if (_pictureLayout != l || _back == null || _copy == null) {
      _back = _record(_drawBackground);
      _copy = _record(_drawCopy);
      _pictureLayout = l;
    }
    final view = state._view(l);
    final f = view.frame;
    final reduced = state.reducedMotion;
    canvas.drawPicture(_back!);

    // The bowl, on its way to the cart.
    final bowl = ScrvResources.bowl!;
    final c = f.cart;
    final alpha = 1 - math.max(0.0, (c - .85) / .15);
    if (alpha > 0) {
      canvas
        ..save()
        ..translate(
          l.cx + (l.ctaX - l.cx) * c,
          l.cy + (l.ctaY - l.cy) * c - math.sin(math.pi * c) * 120,
        )
        ..rotate(c * 160 * math.pi / 180)
        ..scale(1 - .88 * c)
        ..drawImageRect(
          bowl,
          Rect.fromLTWH(0, 0, bowl.width.toDouble(), bowl.height.toDouble()),
          Rect.fromCenter(
            center: Offset.zero,
            width: l.half * 2,
            height: l.half * 2,
          ),
          _paint
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              alpha.clamp(0.0, 1.0).toDouble(),
            ),
        )
        ..restore();
    }

    if (!reduced) {
      _glass(canvas, f);
      view.smoke.draw(canvas, ScrvResources.sprite!, _atlasPaint);
    } else {
      _flat(canvas, f);
    }

    canvas.drawPicture(_copy!);
    _controls(canvas, reduced);

    // The demo finger.
    if (f.finger > .001) {
      final x = f.hasDemoPoint ? f.demoX : _M.fingerX(f, l);
      final y = f.hasDemoPoint ? f.demoY : _M.fingerY(f, l);
      final r = 22 * (1 - .12 * f.press);
      canvas
        ..drawCircle(
          Offset(x, y),
          r,
          _paint..color = rgb(0x141414, .08 * f.finger),
        )
        ..drawCircle(
          Offset(x, y),
          r,
          _stroke
            ..strokeWidth = 1.5
            ..color = Color.fromRGBO(255, 255, 255, .8 * f.finger),
        );
    }
  }

  void _glass(Canvas canvas, ScrvFrame f) {
    final lift = f.lift;
    if (1 - _smoothstep(.5, .98, lift) <= 0) return;
    final shader = _shader ??= ScrvResources.program!.fragmentShader();
    shader
      ..setFloat(0, l.cx)
      ..setFloat(1, l.cy)
      ..setFloat(2, l.half)
      ..setFloat(3, l.radius)
      ..setFloat(4, lift)
      ..setImageSampler(
        0,
        ScrvResources.bowl!,
        filterQuality: FilterQuality.low,
      );
    final r = l.radius * (1 + .35 * lift * lift) * 1.02 + 2;
    final rect = Rect.fromCircle(
      center: Offset(l.cx, l.cy - 18 * lift),
      radius: r,
    );
    canvas.drawRect(
      rect,
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = shader,
    );
    _paint.shader = null;
  }

  /// Reduce Motion: the source's quiet presentation, a pale disc and rim with a still cloud.
  void _flat(Canvas canvas, ScrvFrame f) {
    final opacity = 1 - f.lift;
    final centre = Offset(l.cx, l.cy);
    canvas
      ..drawCircle(
        centre,
        l.radius,
        _paint..color = Color.fromRGBO(255, 255, 255, .18 * opacity),
      )
      ..drawCircle(
        centre,
        l.radius,
        _stroke
          ..strokeWidth = 3
          ..color = Color.fromRGBO(255, 255, 255, .7 * opacity),
      );
    final smokeAlpha = f.mode == 1 ? .6 * (1 - f.lift) : .6;
    canvas.drawCircle(
      centre,
      l.radius * .92,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, smokeAlpha.clamp(0.0, 1.0))
        ..shader = ui.Gradient.radial(centre, l.radius * .92, const [
          Color(0xB3F0EEEA),
          Color(0x40F0EEEA),
        ]),
    );
  }

  static double _smoothstep(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  void _control(
    Canvas canvas,
    int i,
    Offset c,
    bool reduced,
    double pressScale,
    void Function() draw,
  ) {
    final p = state.press(i);
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    if (reduced) {
      final alpha = 1 - .28 * p;
      if (alpha < .999)
        canvas.saveLayer(
          null,
          Paint()..color = Color.fromRGBO(255, 255, 255, alpha),
        );
      draw();
      if (alpha < .999) canvas.restore();
    } else {
      final s = 1 - (1 - pressScale) * p;
      canvas.scale(s);
      draw();
    }
    canvas.restore();
  }

  void _controls(Canvas canvas, bool reduced) {
    _control(canvas, 0, Offset(37 * l.sx, l.y(63)), reduced, .96, () {
      canvas.drawPath(
        _arrow,
        _stroke
          ..strokeWidth = 2
          ..color = _button,
      );
    });
    _control(canvas, 1, Offset(364 * l.sx, l.y(63)), reduced, .96, () {
      for (final y in const [-7.0, 0.0, 7.0]) {
        canvas.drawCircle(Offset(0, y), 2.4, _paint..color = _button);
      }
    });
    _control(canvas, 2, Offset(200 * l.sx, l.y(808)), reduced, .96, () {
      canvas
        ..drawCircle(Offset.zero, 23, _paint..color = rgb(0xe3dcd5))
        ..save()
        ..translate(-11, -10)
        ..drawPath(
          _heart,
          _stroke
            ..strokeWidth = 1.7
            ..color = _ink,
        )
        ..restore();
    });
    final w = 190 * l.sx, h = 70 * l.k;
    _control(
      canvas,
      3,
      Offset(236 * l.sx + w / 2, l.y(772) + h / 2),
      reduced,
      .97,
      () {
        canvas
          ..translate(-w / 2, -h / 2)
          ..drawRRect(
            RRect.fromLTRBAndCorners(
              0,
              0,
              w,
              h,
              topLeft: const Radius.circular(26),
              bottomLeft: const Radius.circular(26),
            ),
            _paint..color = rgb(0x050505),
          );
        final label = textPainter(
          'Add to Cart',
          _outfit('SemiBold', 15, const Color(0xFFFFFFFF)),
        );
        label.paint(canvas, Offset(22, (h - label.height) / 2));
        final px = ((22 + label.width + 12) * 3).roundToDouble() / 3 + 16;
        canvas
          ..drawCircle(
            Offset(px, h / 2),
            16,
            _paint..color = const Color(0xFFFFFFFF),
          )
          ..drawLine(
            Offset(px, h / 2 - 5.5),
            Offset(px, h / 2 + 5.5),
            _stroke
              ..strokeWidth = 2
              ..color = rgb(0x050505),
          )
          ..drawLine(Offset(px - 5.5, h / 2), Offset(px + 5.5, h / 2), _stroke);
        final count = state.clock.count;
        if (count > 0 && !state._previewing) {
          final text = textPainter(
            '$count',
            _outfit('SemiBold', 11, const Color(0xFFFFFFFF)),
          );
          final bw = math.max(18.0, text.width + 8);
          final badge = Rect.fromLTWH(
            px - 16 + 32 + 6 - bw,
            h / 2 - 16 - 6,
            bw,
            18,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(badge, const Radius.circular(9)),
            _paint..color = rgb(0xf26b3a),
          );
          text.paint(
            canvas,
            badge.center - Offset(text.width / 2, text.height / 2),
          );
        }
      },
    );
  }

  ui.Picture _record(void Function(Canvas canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  void _drawBackground(Canvas canvas) {
    final rect = Rect.fromLTWH(0, 0, l.w, l.h);
    canvas
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(l.w * .3, l.h),
            [rgb(0xd9d4ce), rgb(0xddd6ce), rgb(0xedd7bf)],
            const [0, .5, 1],
          ),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(Offset(-20, l.h * .95), l.w * .7, [
            rgb(0xf3c9a0, .55),
            rgb(0xf3c9a0, 0),
          ]),
      );
    final leaves = [
      (ScrvResources.leafA!, 18.0, 560.0, 64.0, -20.0),
      (ScrvResources.leafB!, 380.0, 425.0, 58.0, 35.0),
    ];
    for (final (image, x, y, s, rot) in leaves) {
      canvas
        ..save()
        ..translate(x * l.sx, l.y(y))
        ..rotate(rot * math.pi / 180)
        ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: s, height: s),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
    }
  }

  void _drawCopy(Canvas canvas) {
    void text(
      String value,
      String weight,
      double size,
      Color color,
      double x,
      double top, [
      double? height,
    ]) {
      final h = height ?? size * 1.2;
      final p = textPainter(value, _outfit(weight, size, color));
      p.paint(canvas, Offset(x, top + (h - p.height) / 2));
    }

    text('Eggs Curry', 'Bold', 28, _ink, 33 * l.sx, l.y(636) - 20, 36);
    const time = '25 Mins';
    final tw = textPainter(time, _outfit('Medium', 16.5, _ink)).width;
    final tx = 360 * l.sx - tw - 26;
    final ty = l.y(637) - 12;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _ink;
    canvas
      ..drawCircle(Offset(tx + 9, ty + 9), 7.6, stroke)
      ..drawPath(
        Path()
          ..moveTo(tx + 9, ty + 4.8)
          ..lineTo(tx + 9, ty + 9)
          ..lineTo(tx + 11.8, ty + 10.6),
        stroke,
      );
    text(time, 'Medium', 16.5, _ink, tx + 26, ty, 19.8);
    textPainter(
      _body,
      _outfit('Regular', 14.2, rgb(0x4a4541), 22.5),
      width: 330 * l.sx,
    ).paint(canvas, Offset(33 * l.sx, l.y(682) - 11));
    text(
      'Total Price',
      'Regular',
      13.2,
      rgb(0x5e5853),
      33 * l.sx,
      l.y(780) - 9,
    );
    text(r'$ 15.00', 'Bold', 20.5, _ink, 33 * l.sx, l.y(812) - 14);
  }

  @override
  bool shouldRepaint(_Painter old) => old.l != l || old.state != state;
}
