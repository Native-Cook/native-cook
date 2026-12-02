import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/cards/zodiac_jelly_dish';

/// The slab shader, the dish photo and the label printed on the glass (drawn once at 3 px per pt).
abstract final class ZodiacJellyDishResources {
  static ui.FragmentProgram? slab;
  static ui.Image? dish, label;
  static Future<void>? _loading;
  static const labelScale = 3.0;

  static bool get ready => slab != null && dish != null && label != null;

  static Future<void> load() => _loading ??= () async {
    slab = await ui.FragmentProgram.fromAsset('$_dir/slab.frag');
    final data = await rootBundle.load('$_dir/assets/dish.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    dish = (await codec.getNextFrame()).image;
    label = await _label();
  }();

  /// CHEESE / PANCAKES in white with a pink glow, VIRGO / 1.09–7.09 in yellow with an orange glow.
  static Future<ui.Image> _label() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(labelScale)
      ..translate(143.5, 209.5);
    void put(
      String text,
      String family,
      double size,
      double cx,
      double base,
      Color color,
      Color glow,
    ) {
      for (final paint in [
        Paint()
          ..color = glow.withValues(alpha: 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        Paint()..color = color,
      ]) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(
              fontFamily: family,
              fontSize: size,
              foreground: paint,
            ),
          ),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final ascent = painter.computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        painter
          ..paint(canvas, Offset(cx - painter.width / 2, base - ascent))
          ..dispose();
      }
    }

    const white = Color(0xFFFFFFFF),
        pink = Color(0xFFFF5FB4),
        yellow = Color(0xFFFFD23A),
        orange = Color(0xFFFF9A1F);
    put('CHEESE', 'ZodiacJellyDishNunitoBlack', 30, 27, -148, white, pink);
    put('PANCAKES', 'ZodiacJellyDishNunitoBlack', 30, 27, -99, white, pink);
    put('VIRGO', 'ZodiacJellyDishNunitoBlack', 29, 8, 113, yellow, orange);
    put(
      '1.09–7.09',
      'ZodiacJellyDishNunitoExtraBold',
      21,
      15,
      146,
      yellow,
      orange,
    );
    final picture = recorder.endRecording();
    return picture
        .toImage((287 * labelScale).ceil(), (419 * labelScale).ceil())
        .whenComplete(picture.dispose);
  }
}

/// The dish-of-the-week card of an invented food-delivery app, picked for the star sign: a slab of
/// liquid glass with a wobbly outline, pastel jelly drifting inside it and silver light on its
/// bevel, a window onto cheese pancakes and the sign printed on the glass, a joke line, an orange
/// price button and Save for later. Grab the slab and pull: it stretches toward the finger and
/// jiggles when let go. Add drops the slab onto a bounce and reads "Added to your order". The 8 s
/// loop pulls the slab, turns the jelly and presses Add; 2 s after the last touch it resumes.
/// (The source's three sound cues are left out.)
class ZodiacJellyDish extends StatefulWidget {
  const ZodiacJellyDish({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`; the jelly is replayed to it); touch is off.
  final double? previewTime;

  static const loop = ZjdMotion.loop;

  @override
  State<ZodiacJellyDish> createState() => ZodiacJellyDishState();
}

class ZodiacJellyDishState extends State<ZodiacJellyDish>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ZjdFrame();
  final _buy = ZjdPress(), _save = ZjdPress();
  final _repaint = ValueNotifier(0);
  double _uiNow = 0, _last = -10;
  bool held = false, _awake = false, _tapValid = true;
  int _target = 0;
  double _began = 0;
  double? _tapDeadline;
  Offset _start = Offset.zero;

  bool get _preview => widget.previewTime != null;

  @override
  bool get moving =>
      !_preview && ((widget.autoPlay && !reducedMotion) || _awake);

  @override
  void initState() {
    super.initState();
    _pin();
    if (!ZodiacJellyDishResources.ready) {
      ZodiacJellyDishResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _pin() {
    final p = widget.previewTime;
    if (p == null) return;
    frame
      ..t = math.max(0.0, p % ZjdMotion.loop)
      ..clock = 0
      ..addedAt = -10
      ..buyPress = 0
      ..savePress = 0;
    frame.jelly.replay(frame.t);
  }

  @override
  void didUpdateWidget(ZodiacJellyDish oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pin();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    final raw = dt;
    dt = math.min(raw, 0.05);
    _uiNow += dt;
    final deadline = _tapDeadline;
    if (deadline != null && _uiNow >= deadline) {
      _tapDeadline = null;
      if (_tapValid) {
        _tapValid = false;
        if (_target == 2) _buy.set(0, _uiNow, reduced: reducedMotion);
        if (_target == 3) _save.set(0, _uiNow, reduced: reducedMotion);
      }
    }
    frame
      ..buyPress = _buy.sample(_uiNow)
      ..savePress = _save.sample(_uiNow);
    final j = frame.jelly;
    if (!reducedMotion) {
      frame.clock += dt;
      final touched = held || frame.clock - _last < 2;
      if (widget.autoPlay && !touched) {
        final before = frame.t;
        frame.t += math.min(raw, 0.5);
        if (frame.t >= ZjdMotion.loop) frame.t -= ZjdMotion.loop;
        j.script(before, frame.t);
      }
      j.step(dt);
    }
    final quietButtons = _uiNow - math.max(_buy.at, _save.at) > 2;
    if (_awake && !held && frame.clock - _last >= 2 && quietButtons) {
      final still =
          j.px.abs() +
              j.py.abs() +
              j.vx.abs() +
              j.vy.abs() +
              j.sq.abs() +
              j.sv.abs() <
          0.001;
      if (still || reducedMotion && _target == 0) _awake = false;
    } else if (reducedMotion && _awake && _target == 0 && quietButtons) {
      _awake = false;
    }
    _repaint.value++;
  }

  void _wake() {
    _awake = true;
    wake();
  }

  /// Add: bounces the slab and reads "Added to your order".
  void add() {
    if (_preview) return;
    _wake();
    frame.addedAt = frame.clock;
    _last = frame.clock;
    if (!reducedMotion) frame.jelly.sv += 1.6;
    HapticFeedback.mediumImpact();
  }

  void saveForLater() {
    if (_preview) return;
    HapticFeedback.lightImpact();
  }

  // Layout, in points.
  Size size = Size.zero;
  double top = 0, bottom = 0;

  double get cx => size.width / 2 - 2;
  double get cy => top + 293;
  double get buyY => size.height - bottom - 121;

  bool _inside(Offset p, int button) {
    final y = button == 2 ? buyY : buyY + 61;
    final scale = button == 2 ? frame.buyScale : 1 - frame.savePress * 0.04;
    return (p.dx - size.width / 2).abs() <= 142.5 * scale &&
        (p.dy - (y + 23)).abs() <= 23 * scale;
  }

  void _onDown(PointerDownEvent e) {
    if (_preview || _target != 0) return;
    final p = e.localPosition;
    _tapDeadline = null;
    _tapValid = true;
    _start = p;
    _began = _uiNow;
    final j = frame.jelly;
    if (_inside(p, 2)) {
      _target = 2;
      _buy.set(1, _uiNow, reduced: reducedMotion);
    } else if (_inside(p, 3)) {
      _target = 3;
      _save.set(1, _uiNow, reduced: reducedMotion);
    } else if ((p.dx - cx).abs() <= 159.5 && (p.dy - cy).abs() <= 225.5) {
      _target = 1;
      held = true;
      j
        ..gx = p.dx - cx
        ..gy = p.dy - cy
        ..hold = true
        ..tx = j.px
        ..ty = j.py;
      _last = frame.clock;
    }
    if (_target != 0 && (!reducedMotion || _target != 1)) _wake();
    if (_target == 2 || _target == 3) _tapDeadline = _uiNow + 2;
    _repaint.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (_target == 0) return;
    final p = e.localPosition;
    if ((_target == 2 || _target == 3) && _tapValid && !_inside(p, _target)) {
      _tapValid = false;
      _tapDeadline = null;
      (_target == 2 ? _buy : _save).set(0, _uiNow, reduced: reducedMotion);
    }
    if (_target == 1 && held) {
      final dx = p.dx - _start.dx,
          dy = p.dy - _start.dy,
          d = math.sqrt(dx * dx + dy * dy);
      final k = d > 0 ? 70 * _tanh(d / 90) / d : 0.0;
      final r = reducedMotion ? 0.3 : 1.0;
      frame.jelly
        ..tx = dx * k * r
        ..ty = dy * k * r;
      _last = frame.clock;
    }
    _repaint.value++;
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  void _onUp(PointerEvent e) {
    if (_target == 0) return;
    _tapDeadline = null;
    final hit = _target;
    _target = 0;
    final j = frame.jelly;
    if (hit == 1 && held) {
      j.hold = false;
      held = false;
      _last = frame.clock;
      if (math.sqrt(j.px * j.px + j.py * j.py) > 12)
        HapticFeedback.lightImpact();
    } else if (hit == 2 || hit == 3) {
      if (_tapValid)
        (hit == 2 ? _buy : _save).set(0, _uiNow, reduced: reducedMotion);
      final ok = _tapValid && e is PointerUpEvent && _uiNow - _began <= 2;
      if (ok) hit == 2 ? add() : saveForLater();
    }
    _wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        size = box.biggest;
        top = insets.top;
        bottom = insets.bottom;
        Widget at(Rect r, Widget child) =>
            Positioned.fromRect(rect: r, child: child);
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onUp,
                child: CustomPaint(painter: _ZjdPainter(this, _repaint)),
              ),
            ),
            at(
              Rect.fromCircle(
                center: Offset(size.width - 36, top + 44),
                radius: 18,
              ),
              Semantics(
                button: true,
                label: 'Close',
                child: const SizedBox.expand(),
              ),
            ),
            at(
              Rect.fromCenter(center: Offset(cx, cy), width: 287, height: 419),
              Semantics(
                image: true,
                label: 'Cheese pancakes. Virgo, 1.09 to 7.09.',
                child: const SizedBox.expand(),
              ),
            ),
            at(
              Rect.fromLTWH(
                40,
                size.height - bottom - 174,
                size.width - 80,
                38,
              ),
              Semantics(
                label:
                    "Virgos, don't let anyone crush your raspberries — keep them safe inside.",
                child: const SizedBox.expand(),
              ),
            ),
            at(
              Rect.fromLTWH(size.width / 2 - 142.5, buyY, 285, 46),
              Semantics(
                button: true,
                label: r'+ $3.20 $4.00 Added to your order',
                onTap: add,
                child: const SizedBox.expand(),
              ),
            ),
            at(
              Rect.fromLTWH(size.width / 2 - 142.5, buyY + 61, 285, 46),
              Semantics(
                button: true,
                label: 'Save for later',
                onTap: saveForLater,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ZjdPainter extends CustomPainter {
  _ZjdPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final ZodiacJellyDishState s;

  static final _paint = Paint()..isAntiAlias = true;
  static ui.FragmentShader? _shader;

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame,
        w = size.width,
        h = size.height,
        top = s.top,
        cx = s.cx,
        cy = s.cy;
    canvas.drawRect(Offset.zero & size, _paint..color = rgb(0x07080D));
    for (var i = 0; i < 70; i++) {
      final s1 = math.sin(i * 12.9898 + 78.233) * 43758.5453;
      final s2 = math.sin(i * 7.31 + 3.1) * 24634.6345;
      final tw =
          0.35 +
          0.65 *
              math.max(0.0, math.sin(2 * math.pi * (1 + i % 3) * f.t / 8 + i));
      final side = i % 7 == 0 ? 1.4 : 0.9;
      canvas.drawRect(
        Rect.fromLTWH(
          (s1 - s1.floorToDouble()) * w,
          (s2 - s2.floorToDouble()) * h,
          side,
          side,
        ),
        _paint..color = rgb(0xFFFFFF, 0.08 + 0.3 * tw * (i % 5 / 5)),
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, top + 2, w, h - top - 2 + 40),
        const Radius.circular(34),
      ),
      _paint..color = rgb(0x15161C),
    );
    final frameRect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: 467,
      height: 599,
    );
    canvas
      ..save()
      ..clipRect(frameRect)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(frameRect.left + 100, frameRect.top + 118, 267, 409),
          const Radius.circular(64),
        ),
        _paint
          ..color = const Color.fromRGBO(0, 0, 0, 0.55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
      )
      ..restore();
    _paint.maskFilter = null;

    final program = ZodiacJellyDishResources.slab;
    final dish = ZodiacJellyDishResources.dish,
        label = ZodiacJellyDishResources.label;
    if (program != null && dish != null && label != null) {
      final j = f.jelly;
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, cx)
        ..setFloat(1, cy)
        ..setFloat(2, f.t)
        ..setFloat(3, j.gx)
        ..setFloat(4, j.gy)
        ..setFloat(5, j.px)
        ..setFloat(6, j.py)
        ..setFloat(7, j.sq)
        ..setFloat(8, f.swirl)
        ..setFloat(9, f.lx)
        ..setFloat(10, f.ly)
        ..setFloat(11, dish.width.toDouble())
        ..setFloat(12, dish.height.toDouble())
        ..setFloat(13, label.width.toDouble())
        ..setFloat(14, label.height.toDouble())
        ..setFloat(15, ZodiacJellyDishResources.labelScale)
        ..setFloat(16, f.pulse);
      shader
        ..setImageSampler(0, dish)
        ..setImageSampler(1, label);
      canvas.drawRect(
        frameRect,
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _paint.shader = null;
    }

    // Close.
    final close = Offset(w - 36, top + 44);
    canvas
      ..drawCircle(close, 18, _paint..color = rgb(0x24252C))
      ..drawCircle(
        close,
        17.75,
        _paint
          ..color = rgb(0xFFFFFF, 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5,
      );
    _paint.style = PaintingStyle.fill;
    final x = textPainter(
      '×',
      typeStyle(24, rgb(0xFFFFFF), weight: FontWeight.w300),
    );
    x.paint(canvas, close - Offset(x.width / 2, x.height / 2 + 7 / 3));

    final note = textPainter(
      "Virgos, don't let anyone crush your raspberries — keep them safe inside.",
      typeStyle(13.5, rgb(0xFFFFFF, 0.78), lineHeight: 19),
      width: w - 80,
      align: TextAlign.center,
    );
    note.paint(canvas, Offset(40, h - s.bottom - 174 + 4 / 3));

    // Add.
    final buyY = s.buyY, mid = w / 2;
    canvas
      ..save()
      ..translate(mid, buyY + 23)
      ..scale(f.buyScale)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 285, height: 46),
          const Radius.circular(23),
        ),
        _paint..color = rgb(0xF26A1B),
      );
    final added = f.added;
    if (added < 0.999) {
      final a = 1 - added;
      final plus = textPainter(
        '+',
        typeStyle(22, rgb(0xFFFFFF, a), weight: FontWeight.w300),
      );
      final price = textPainter(
        r'$3.20',
        typeStyle(16, rgb(0xFFFFFF, a), weight: FontWeight.w600),
      );
      final was = textPainter(
        r'$4.00',
        typeStyle(15, rgb(0xFFFFFF, 0.7 * a), weight: FontWeight.w500).copyWith(
          decoration: TextDecoration.lineThrough,
          decorationColor: rgb(0xFFFFFF, 0.7 * a),
        ),
      );
      final total = plus.width + 8 + price.width + 8 + was.width;
      var left = -total / 2;
      final dy = -added * 10;
      plus.paint(canvas, Offset(left, dy - 1 - plus.height / 2));
      left += plus.width + 8;
      price.paint(canvas, Offset(left, dy - price.height / 2));
      left += price.width + 8;
      was.paint(canvas, Offset(left, dy - was.height / 2));
    }
    if (added > 0.001) {
      final done = textPainter(
        'Added to your order',
        typeStyle(16, rgb(0xFFFFFF, added), weight: FontWeight.w600),
      );
      done.paint(
        canvas,
        Offset(-done.width / 2, (1 - added) * 10 - done.height / 2),
      );
    }
    canvas.restore();

    // Save for later.
    canvas
      ..save()
      ..translate(mid, buyY + 84)
      ..scale(1 - f.savePress * 0.04);
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 285, height: 46),
      const Radius.circular(23),
    );
    canvas
      ..drawRRect(pill, _paint..color = rgb(0x2A2B31))
      ..drawRRect(
        pill.deflate(0.25),
        _paint
          ..color = rgb(0xFFFFFF, 0.12)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5,
      );
    _paint.style = PaintingStyle.fill;
    final save = textPainter(
      'Save for later',
      typeStyle(16, rgb(0xFFFFFF), weight: FontWeight.w500),
    );
    save.paint(canvas, Offset(-save.width / 2, -save.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ZjdPainter old) => true;
}
