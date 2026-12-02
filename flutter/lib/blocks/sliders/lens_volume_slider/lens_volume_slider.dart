import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = LensVolumeSliderMetrics;
typedef _F = LensVolumeSliderFrame;

const _dir = 'lib/blocks/sliders/lens_volume_slider';
const _font = 'LensVolumeSliderInterDisplaySemiBold';

/// The refraction shader and the speaker plate photo, loaded once.
abstract final class LensVolumeSliderResources {
  static ui.FragmentProgram? program;
  static ui.Image? plate;
  static Future<void>? _loading;
  static bool get ready => program != null && plate != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/lens_volume_slider.frag',
    );
    final data = await rootBundle.load('$_dir/assets/plate.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    plate = (await codec.getNextFrame()).image;
  }
}

/// A close-up speaker plate with a smoked-glass volume capsule. The capsule's leading ball is a lens:
/// it resamples the photo underneath it, flipped and dispersed. The autoPlay film nudges the value,
/// swipes it up, slides it to mute, flicks it to the end with a flash and springs back to 52; a
/// finger drags the value, a tap on the speaker mutes, and 2 s after the last touch it returns.
class LensVolumeSlider extends StatefulWidget {
  const LensVolumeSlider({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [LensVolumeSliderMetrics.loop]).
  final double? previewTime;

  @override
  State<LensVolumeSlider> createState() => LensVolumeSliderState();
}

class LensVolumeSliderState extends State<LensVolumeSlider>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _Painter(this, _frame);

  /// True while the film plays; false once a finger or Reduce Motion owns the value.
  bool automatic = true;
  double _loopStart = 0;

  // The manual value: a spring from [_from] to [_to] that started at [_at].
  double _from = 52, _to = 52, _at = -1e9;
  double _stiffness = 1, _damping = 1;
  double _dragStart = 52, lastNonzero = 52;
  bool holding = false, _dragged = false;
  _F? _takeover;
  double _takeoverAt = 0;
  double? _returnAt, _restartAt;
  Offset? _downAt;
  VelocityTracker? _tracker;
  double _scale = 1, _canvasHeight = 852;
  bool _loaded = false;

  bool get _plays => widget.autoPlay && !reducedMotion;

  /// The manual value now.
  double get value => _at < -1e8
      ? _to
      : spring(_from, _to, now - _at, stiffness: _stiffness, damping: _damping);

  /// The frame drawn now.
  _F get shown {
    final t = widget.previewTime;
    if (t != null) return _F.at(t % _K.loop);
    if (automatic && _plays) return _F.at(now - _loopStart);
    final live = _F.manual(value, _takeover?.time ?? 0, holding: holding);
    final from = _takeover;
    if (from == null) return live;
    return _F.blend(from, live, clamp01((now - _takeoverAt) / 0.18));
  }

  @override
  void initState() {
    super.initState();
    _loaded = LensVolumeSliderResources.ready;
    if (!_loaded) {
      LensVolumeSliderResources.load().then((_) {
        if (!mounted) return;
        _loaded = true;
        _frame.value++;
      });
    }
  }

  @override
  void didUpdateWidget(LensVolumeSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _restart();
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _restart();

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _restart() {
    _loopStart = now;
    _setValue(52, animated: false);
    _takeover = null;
    automatic = _plays;
    _frame.value++;
  }

  bool get _springing =>
      _at > -1e8 &&
      now - _at <
          springSettleTime(
            stiffness: _stiffness,
            damping: _damping,
            epsilon: 1e-4,
          );

  @override
  bool get moving =>
      widget.previewTime == null &&
      (automatic && _plays ||
          holding ||
          _springing ||
          _takeover != null && now - _takeoverAt < 0.18 ||
          _returnAt != null ||
          _restartAt != null);

  @override
  void onTick(double now, double dt) {
    final back = _returnAt;
    if (back != null && now >= back) {
      _returnAt = null;
      if (!automatic && !holding) {
        _spring(52, 0.55, 0.84);
        _restartAt = now + 0.72;
      }
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      if (!holding) _restart();
    }
    _frame.value++;
  }

  void _spring(double target, double response, double damping) {
    _from = value;
    _to = target;
    _at = now;
    _stiffness = springStiffness(response);
    _damping = damping;
  }

  void _setValue(double raw, {required bool animated}) {
    final v = raw.clamp(0.0, 100.0);
    if (v > 0.5) lastNonzero = v;
    if (animated) {
      _spring(v, 0.42, 0.72);
    } else {
      _from = _to = v;
      _at = -1e9;
    }
  }

  void _enterManual() {
    _returnAt = _restartAt = null;
    final frame = shown;
    _takeover = frame;
    _takeoverAt = now;
    _setValue(frame.value, animated: false);
    lastNonzero = math.max(frame.value, lastNonzero);
    automatic = false;
  }

  void _scheduleReturn() {
    if (!_plays) return;
    _returnAt = now + 2;
  }

  // MARK: touch

  ({double left, double top, double width, double height}) get _track =>
      _K.track(_canvasHeight);

  bool _inTouch(Offset p) {
    final t = _track;
    return p.dx >= t.left - 12 &&
        p.dx <= t.left + t.width + 12 &&
        p.dy >= t.top - 12 &&
        p.dy <= t.top + t.height + 12;
  }

  Offset _design(Offset local) => local / _scale;

  void _grab(Offset p) {
    _enterManual();
    _dragStart = value;
    holding = true;
    _dragged = false;
    HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _downAt = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    if (_inTouch(_design(e.localPosition))) _grab(_design(e.localPosition));
  }

  void _pointerMove(PointerMoveEvent e) {
    final down = _downAt;
    if (down == null) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    if (!holding) {
      if (!_inTouch(_design(e.localPosition))) return;
      _grab(_design(e.localPosition));
    }
    final dx = (e.localPosition.dx - down.dx) / _scale;
    if (dx.abs() > 4) _dragged = true;
    if (_dragged) {
      _setValue(_dragStart + dx / _K.pointsPerUnit, animated: false);
    }
    _frame.value++;
  }

  void _pointerUp(PointerUpEvent e) {
    final tracker = _tracker;
    _downAt = null;
    _tracker = null;
    if (!holding) return;
    holding = false;
    if (_dragged) {
      final v = (tracker?.getVelocity().pixelsPerSecond.dx ?? 0) / _scale;
      _setValue(
        (value + v / _K.pointsPerUnit * 0.12).roundToDouble(),
        animated: !reducedMotion,
      );
    } else {
      _tap(_design(e.localPosition));
    }
    _scheduleReturn();
    _frame.value++;
    wake();
  }

  void _pointerCancel(PointerCancelEvent e) {
    _downAt = null;
    _tracker = null;
    if (!holding) return;
    holding = false;
    _scheduleReturn();
    _frame.value++;
    wake();
  }

  void _tap(Offset p) {
    if (!_inTouch(p)) return;
    final t = _track;
    final midY = t.top + t.height / 2;
    final onGlyph =
        p.dx >= t.left + 12 &&
        p.dx <= t.left + 60 &&
        p.dy >= midY - 26 &&
        p.dy <= midY + 26;
    final v = value;
    if (onGlyph && v >= 0.5) {
      lastNonzero = v;
      _setValue(0, animated: !reducedMotion);
      HapticFeedback.selectionClick();
    } else if (v < 0.5 && p.dx < t.left + 108) {
      _setValue(lastNonzero, animated: !reducedMotion);
      HapticFeedback.selectionClick();
    } else {
      final target = (p.dx + 44 - (t.left + 8) - 88) / _K.pointsPerUnit;
      _setValue(target.roundToDouble(), animated: !reducedMotion);
    }
  }

  void _adjust(double change) {
    _enterManual();
    _setValue(value + change, animated: !reducedMotion);
    _scheduleReturn();
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _scale = box.maxWidth / _K.width;
        _canvasHeight = box.maxHeight / _scale;
        return ValueListenableBuilder<int>(
          valueListenable: _frame,
          builder: (context, _, child) {
            final v = automatic && _plays || widget.previewTime != null
                ? shown.value
                : value;
            final n = v.round().clamp(0, 100);
            return Semantics(
              container: true,
              label: 'Speaker volume',
              value: '$n percent',
              increasedValue: '${math.min(100, n + 5)} percent',
              decreasedValue: '${math.max(0, n - 5)} percent',
              hint:
                  'Drag left or right to change volume. Tap the speaker icon to mute.',
              onIncrease: () => _adjust(5),
              onDecrease: () => _adjust(-5),
              child: child,
            );
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerCancel,
            child: CustomPaint(painter: _painter, size: Size.infinite),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);

  final LensVolumeSliderState s;
  ui.FragmentShader? _shader;

  static final _paint = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _blur = Paint()
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 14,
      sigmaY: 14,
      tileMode: TileMode.clamp,
    );
  static final _glyphs = _Glyphs();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _K.width;
    final h = size.height / scale;
    canvas
      ..save()
      ..scale(scale)
      ..clipRect(Rect.fromLTWH(0, 0, _K.width, h));
    canvas.drawColor(const Color.fromRGBO(26, 27, 28, 1), BlendMode.src);
    final plate = LensVolumeSliderResources.plate;
    final f = s.shown;
    final t = _K.track(h);
    final track = Rect.fromLTWH(
      t.left,
      t.top,
      t.width + f.trackStretch,
      t.height,
    );
    final fill = _K.fill(f.value, f.lift, f.stretch);
    final ball = Offset(fill.maxX - fill.height / 2, track.center.dy);
    final r = fill.height / 2;
    if (plate != null) _plate(canvas, plate, f, h);
    _track(canvas, track, plate, f, h, scale);
    // The lens: the plate again, through the shader, inside the fill's capsule.
    final program = LensVolumeSliderResources.program;
    final rod = Rect.fromLTRB(fill.minX, ball.dy - r, fill.maxX, ball.dy + r);
    if (program != null && plate != null) {
      final shader = _shader ??= program.fragmentShader();
      final m = _plateMapping(plate, f, h);
      var i = 0;
      void set(double v) => shader.setFloat(i++, v);
      set(m.ox);
      set(m.oy);
      set(m.unit);
      set(_K.width);
      set(_K.width / 2);
      set(h / 2);
      set(m.zoom);
      set(f.dim);
      set(m.dx);
      set(m.dy);
      set(scale);
      set(0);
      set(ball.dx);
      set(ball.dy);
      set(r);
      set(1.8 + 0.3 * f.lift);
      set(f.marble);
      set(0);
      set(0);
      set(0);
      shader.setImageSampler(0, plate, filterQuality: FilterQuality.low);
      canvas
        ..save()
        ..clipRRect(RRect.fromRectAndRadius(rod, Radius.circular(r)));
      canvas.drawRect(
        rod,
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _paint.shader = null;
      canvas.restore();
    }
    _content(canvas, f, track);
    _glass(canvas, f, fill, ball);
    canvas.restore();
  }

  /// Where the plate is: a scaled-to-fill photo and its mirror image to the right, drifting by
  /// (dx - 26, dy) and zoomed about the centre.
  ({double ox, double oy, double unit, double zoom, double dx, double dy})
  _plateMapping(ui.Image plate, _F f, double h) {
    final unit = math.max(_K.width / plate.width, h / plate.height);
    final (x, y) = _F.drift(f.time);
    return (
      ox: (_K.width - plate.width * unit) / 2,
      oy: (h - plate.height * unit) / 2,
      unit: unit,
      zoom: 1.05 + 0.04 * f.zoomValue / 100,
      dx: x - 26,
      dy: y,
    );
  }

  void _plate(
    Canvas canvas,
    ui.Image plate,
    _F f,
    double h, {
    bool dim = true,
  }) {
    final m = _plateMapping(plate, f, h);
    final c = Offset(_K.width / 2, h / 2);
    final src = Rect.fromLTWH(
      0,
      0,
      plate.width.toDouble(),
      plate.height.toDouble(),
    );
    final dst = Rect.fromLTWH(
      m.ox,
      m.oy,
      plate.width * m.unit,
      plate.height * m.unit,
    );
    final tile = Rect.fromLTWH(0, 0, _K.width, h);
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (dim && f.dim > 0.001) {
      final k = 1 - 0.2 * f.dim, b = -0.12 * f.dim * 255;
      const lr = 0.2125, lg = 0.7154, lb = 0.0721;
      paint.colorFilter = ColorFilter.matrix([
        lr * (1 - k) + k, lg * (1 - k), lb * (1 - k), 0, b, //
        lr * (1 - k), lg * (1 - k) + k, lb * (1 - k), 0, b, //
        lr * (1 - k), lg * (1 - k), lb * (1 - k) + k, 0, b, //
        0, 0, 0, 1, 0,
      ]);
    }
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(m.zoom)
      ..translate(-c.dx + m.dx, -c.dy + m.dy)
      ..save()
      ..clipRect(tile)
      ..drawImageRect(plate, src, dst, paint)
      ..restore()
      ..translate(2 * _K.width, 0)
      ..scale(-1, 1)
      ..clipRect(tile)
      ..drawImageRect(plate, src, dst, paint)
      ..restore();
  }

  void _track(
    Canvas canvas,
    Rect track,
    ui.Image? plate,
    _F f,
    double h,
    double scale,
  ) {
    final shape = RRect.fromRectAndRadius(
      track,
      Radius.circular(track.height / 2),
    );
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 6)),
        _paint
          ..color = const Color.fromRGBO(0, 0, 0, .23)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      )
      ..drawRRect(
        shape.shift(const Offset(0, 1)),
        _paint
          ..color = const Color.fromRGBO(0, 0, 0, .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
      );
    _paint.maskFilter = null;
    // .ultraThinMaterial: the plate behind, out of focus, under a light veil.
    canvas
      ..save()
      ..clipRRect(shape);
    if (plate != null) {
      canvas.saveLayer(track.inflate(42), _blur);
      _plate(canvas, plate, f, h);
      canvas.restore();
    }
    canvas
      ..drawRect(
        track,
        _paint..color = const Color.fromRGBO(120, 120, 125, .35),
      )
      ..drawRect(track, _paint..color = const Color.fromRGBO(60, 52, 49, .55))
      ..restore();
    canvas.drawRRect(
      shape,
      _stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(track.topLeft, track.bottomRight, const [
          Color.fromRGBO(158, 171, 176, .72),
          Color.fromRGBO(255, 255, 255, .12),
        ]),
    );
    _stroke.shader = null;
    if (f.flash > 0.001) {
      canvas.drawRRect(
        shape,
        _stroke
          ..strokeWidth = 2
          ..color = Color.fromRGBO(255, 255, 255, .45 * f.flash),
      );
    }
  }

  void _content(Canvas canvas, _F f, Rect track) {
    final muted = f.marble > 0.55;
    _glyphs.paint(
      canvas,
      Offset(63 + f.marble * 13, track.center.dy),
      f,
      muted
          ? const Color.fromRGBO(46, 46, 46, 1)
          : const Color.fromRGBO(255, 255, 255, .94),
      muted,
    );
    final opacity = 1 - clamp01((f.marble - 0.28) / 0.45);
    if (opacity <= .001) return;
    final painter = textPainter(
      '${f.value.round()}',
      const TextStyle(
        fontFamily: _font,
        fontSize: 28,
        color: Color.fromRGBO(255, 255, 255, .95),
        fontFeatures: [ui.FontFeature.tabularFigures()],
      ),
    );
    final at = Offset(
      107 - painter.width / 2,
      track.center.dy - painter.height / 2,
    );
    paintGroup(
      canvas,
      (at & painter.size).inflate(2),
      opacity,
      () => painter.paint(canvas, at),
    );
  }

  void _glass(
    Canvas canvas,
    _F f,
    ({double minX, double maxX, double height}) fill,
    Offset ball,
  ) {
    final r = fill.height / 2;
    final body = Rect.fromLTRB(fill.minX, ball.dy - r, fill.maxX, ball.dy + r);
    final bodyShape = RRect.fromRectAndRadius(body, Radius.circular(r));
    final ballRect = Rect.fromCircle(center: ball, radius: r);
    // The rod's tint, cut away where the ball sits.
    canvas
      ..save()
      ..clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(body.inflate(2))
          ..addOval(
            Rect.fromLTWH(
              fill.maxX - fill.height,
              body.top,
              fill.height,
              fill.height,
            ),
          ),
      )
      ..drawRRect(
        bodyShape,
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = ui.Gradient.linear(body.topLeft, body.bottomRight, const [
            Color.fromRGBO(79, 84, 89, .58),
            Color.fromRGBO(61, 61, 64, .48),
          ]),
      );
    _paint.shader = null;
    canvas
      ..drawRRect(
        bodyShape.deflate(.5),
        _stroke
          ..strokeWidth = 1
          ..color = const Color.fromRGBO(255, 255, 255, .26),
      )
      ..restore();

    // The ball, squashed about its centre with its shadow.
    canvas
      ..save()
      ..translate(ball.dx, ball.dy)
      ..scale(f.squash, 2 - f.squash)
      ..translate(-ball.dx, -ball.dy);
    final shadowAt = ball + Offset(0, 8 + 5 * f.lift);
    canvas
      ..drawCircle(
        shadowAt,
        r,
        _paint
          ..color = const Color.fromRGBO(0, 0, 0, .05)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawCircle(
        shadowAt,
        r - .75,
        _stroke
          ..strokeWidth = 3
          ..color = const Color.fromRGBO(0, 0, 0, .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    _paint.maskFilter = null;
    _stroke.maskFilter = null;
    canvas.drawCircle(
      ball,
      r,
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(
          ballRect.topLeft,
          ballRect.bottomRight,
          const [
            Color.fromRGBO(255, 255, 255, .07),
            Color.fromRGBO(46, 48, 51, .15),
            Color.fromRGBO(0, 0, 0, .15),
          ],
          const [0, .5, 1],
        ),
    );
    _paint.shader = null;
    canvas
      ..drawCircle(
        ball,
        r,
        _stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFFFFFFFF)
          ..shader = ui.Gradient.linear(
            ballRect.topLeft,
            ballRect.bottomRight,
            const [
              Color.fromRGBO(153, 189, 212, .88),
              Color.fromRGBO(255, 255, 255, .10),
              Color.fromRGBO(89, 117, 145, .70),
            ],
            const [0, .5, 1],
          ),
      )
      ..drawCircle(
        ball,
        r - 1.4,
        _stroke
          ..shader = null
          ..strokeWidth = 2.75
          ..color = const Color.fromRGBO(176, 138, 107, .35),
      )
      ..drawCircle(
        ballRect.topLeft + const Offset(27, 20.5),
        4.5,
        _paint
          ..color = const Color.fromRGBO(255, 255, 255, .24)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      )
      ..restore();
    final marbled = f.marble > 0.4;
    canvas.drawCircle(
      Offset(ball.dx + r + 21, ball.dy),
      marbled ? 9 : 13,
      _paint
        ..color = Color.fromRGBO(
          189,
          219,
          240,
          clamp01((0.10 + 0.24 * f.caustic) * (marbled ? 0.35 : 1)),
        )
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    _paint.maskFilter = null;
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => true;
}

/// SF Symbols `speaker.fill`, `wave.2.right` and `wave.3.right` drawn as paths in a 30-point box
/// (no icon font here), plus the mute slash.
class _Glyphs {
  final _speaker = Path()
    ..addRRect(
      RRect.fromLTRBR(-5.6, -3.4, -1.6, 3.4, const Radius.circular(1.1)),
    )
    ..moveTo(-2.4, -3.4)
    ..lineTo(3.4, -8.2)
    ..quadraticBezierTo(4.4, -8.9, 4.4, -7.6)
    ..lineTo(4.4, 7.6)
    ..quadraticBezierTo(4.4, 8.9, 3.4, 8.2)
    ..lineTo(-2.4, 3.4)
    ..close();
  final _wave2 = _arcs(-2, const [4.5, 9.0], 0.85);
  final _wave3 = _arcs(-4, const [4.0, 8.0, 12.0], 0.85);
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;

  static Path _arcs(double cx, List<double> radii, double half) {
    final p = Path();
    for (final r in radii) {
      p.addArc(
        Rect.fromCircle(center: Offset(cx, 0), radius: r),
        -half,
        2 * half,
      );
    }
    return p;
  }

  void paint(Canvas canvas, Offset c, _F f, Color ink, bool muted) {
    canvas
      ..save()
      ..translate(c.dx, c.dy);
    canvas
      ..save()
      ..scale(1.25)
      ..drawPath(_speaker, _fill..color = ink)
      ..restore();
    if (f.arcOne > .001) {
      canvas.drawPath(
        _wave2,
        _line
          ..strokeWidth = 1.9
          ..color = ink.withValues(alpha: ink.a * clamp01(f.arcOne)),
      );
    }
    if (f.arcTwo > .001) {
      canvas.drawPath(
        _wave3,
        _line
          ..strokeWidth = 1.9
          ..color = ink.withValues(alpha: ink.a * clamp01(f.arcTwo * .8)),
      );
    }
    final slash = (muted ? 1.0 : f.slashed) * f.slashed;
    if (slash > .001) {
      canvas
        ..rotate(-math.pi / 4)
        ..drawRect(
          const Rect.fromLTWH(-17, -1.2, 34, 2.4),
          _fill..color = Color.fromRGBO(255, 255, 255, clamp01(slash)),
        );
    }
    canvas.restore();
  }
}
