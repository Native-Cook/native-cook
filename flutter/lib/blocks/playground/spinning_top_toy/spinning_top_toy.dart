import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/playground/spinning_top_toy';

/// The shader and the photo of the top, loaded once.
abstract final class SpinningTopToyResources {
  static ui.FragmentProgram? program;
  static ui.Image? photo;
  static Future<void>? _loading;

  static bool get ready => program != null && photo != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset('$_dir/spinning_top_toy.frag');
    final data = await rootBundle.load('$_dir/assets/top.webp');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    codec.dispose();
    photo = frame.image;
  }
}

/// Spinning Top Toy — "Spin · Desk Toys": a black top with an orange band on a grey floor, from a
/// photo. Flick it (or tap it, or the pill) and it spins, wanders, slows and falls over; the timer
/// counts how long it stayed up against the best time. The top is the photo composited onto its
/// own clean plate by one shader (the Metal / GLES shader of the native versions): it leans about
/// its tip, three hot spots run round the band blurred by speed, the band lights a pool and a
/// trail of footprint rings on the floor, and a contact shadow stretches as it goes down.
///
/// autoPlay (loop = 7.6 s): a flick at 0.4 s, 5.2 s up, a fall, the top fades and stands again.
/// A touch takes over; 2 s after the top settles it fades back and the loop restarts. Reduced
/// motion: the top stands still, and a flick only runs the timer.
class SpinningTopToy extends StatefulWidget {
  const SpinningTopToy({super.key, this.autoPlay = true, this.previewTime});

  /// Plays the 7.6 s flick-and-fall loop until touched.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = SpinningTopToyMotion.loop;

  @override
  State<SpinningTopToy> createState() => SpinningTopToyState();
}

class SpinningTopToyState extends State<SpinningTopToy>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final motion = SpinningTopToyMotion();
  final _preview = SpinningTopToyFrame();
  int _flicksSeen = 0, _landsSeen = 0;
  bool _loaded = SpinningTopToyResources.ready;
  bool _configured = false;

  // The finger on the top or on the pill.
  int? _pointer;
  bool _onPill = false;
  Offset _start = Offset.zero;
  Duration _startStamp = Duration.zero;
  VelocityTracker? _tracker;
  Size _size = Size.zero;

  bool get _auto => widget.autoPlay;

  /// The frame on screen.
  SpinningTopToyFrame get shown {
    final preview = widget.previewTime;
    if (preview == null) return motion.frame;
    var t = preview % SpinningTopToyMotion.loop;
    if (t < 0) t += SpinningTopToyMotion.loop;
    SpinningTopToyMotion.loopFrame(_preview, t);
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_bump);
    if (!_loaded) {
      SpinningTopToyResources.load().then((_) {
        if (!mounted) return;
        _loaded = true;
        _bump();
        wake();
      });
    }
  }

  void _bump() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    // Configure before EngineClock wakes, so `moving` already reads the right state.
    final reduced = MediaQuery.disableAnimationsOf(context);
    motion.setStill(reduced);
    if (!_configured) {
      _configured = true;
      motion.step(0, _auto);
      _flicksSeen = motion.flicks;
      _landsSeen = motion.lands;
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(SpinningTopToy oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    motion.setStill(reduced);
    _repaint.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && _loaded && !motion.resting(_auto);

  @override
  void onTick(double now, double dt) {
    motion.step(now, _auto);
    if (motion.flicks != _flicksSeen) {
      _flicksSeen = motion.flicks;
      HapticFeedback.lightImpact();
    }
    if (motion.lands != _landsSeen) {
      _landsSeen = motion.lands;
      HapticFeedback.lightImpact();
    }
    _repaint.value++;
  }

  static const _topRect = Rect.fromLTWH(62, 288, 294, 318);

  Rect _pillRect(Size size) => Rect.fromCenter(
    center: Offset(size.width / 2, 799 * size.height / 852),
    width: 329,
    height: 58,
  );

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    if (_topRect.contains(p)) {
      _onPill = false;
      motion.touchDown();
    } else if (_pillRect(_size).contains(p)) {
      _onPill = true;
      motion.touchDown(onPill: true);
    } else {
      return;
    }
    _pointer = e.pointer;
    _start = p;
    _startStamp = e.timeStamp;
    _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    _repaint.value++;
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    if (e is PointerUpEvent) {
      if (_onPill) {
        if (_pillRect(_size).contains(p)) motion.spin();
      } else {
        _tracker?.addPosition(e.timeStamp, p);
        final d = p - _start;
        var v = _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
        if (v.distance < .001) {
          final dt = math.max(
            .016,
            (e.timeStamp - _startStamp).inMicroseconds / 1e6,
          );
          v = d / dt;
        }
        final speed = v.distance;
        motion.spin(
          speed: d.distance >= 12 && speed >= 300 ? speed : 0,
          onTop: true,
        );
      }
    }
    motion.touchUp();
    _tracker = null;
    _repaint.value++;
    wake();
  }

  void _activate() {
    if (widget.previewTime != null) return;
    motion.spin();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = _size = Size(constraints.maxWidth, constraints.maxHeight);
        final pill = _pillRect(size);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  size: size,
                  painter: _Painter(this, _repaint),
                ),
              ),
              Positioned.fromRect(
                rect: _topRect,
                child: Semantics(
                  button: true,
                  container: true,
                  label: 'Spin the top',
                  onTap: _activate,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: pill,
                child: Semantics(
                  button: true,
                  container: true,
                  label: 'Flick to spin',
                  onTap: _activate,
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

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final SpinningTopToyState state;

  static const _serif = 'SpinningTopToyDMSerifDisplayRegular';
  static const _medium = 'SpinningTopToyInterMedium';
  static const _semi = 'SpinningTopToyInterSemiBold';

  static final _eyebrow = _style(12, 0x3A322C, _semi, 4);
  static final _timer = _style(96, 0x17130F, _serif, -3);
  static final _unit = _style(44, 0x17130F, _serif);
  static final _copy = _style(15, 0x2F2925, _medium);
  static final _best = _style(13, 0x2B2622, _semi);
  static final _pillCopy = _style(17, 0xFFFFFF, _semi);

  static TextStyle _style(
    double size,
    int color,
    String family, [
    double tracking = 0,
  ]) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: rgb(color),
    letterSpacing: tracking,
  );

  static final _fill = Paint();
  static final _shaderPaint = Paint();
  static ui.FragmentShader? _shader;

  static String _tenths(double s) =>
      ((s * 10).round().clamp(0, 99) / 10).toStringAsFixed(1);

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.shown;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x8E8780));
    final program = SpinningTopToyResources.program;
    final photo = SpinningTopToyResources.photo;
    if (program != null && photo != null) {
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, f.x)
        ..setFloat(1, f.y)
        ..setFloat(2, f.angle)
        ..setFloat(3, f.spin)
        ..setFloat(4, f.speed)
        ..setFloat(5, f.glow)
        ..setFloat(6, f.alpha)
        ..setFloat(7, f.fall);
      final tr = f.trail;
      for (var i = 0; i < 24; i++) {
        final o = 8 + i * 4;
        shader
          ..setFloat(o, tr[i * 3])
          ..setFloat(o + 1, tr[i * 3 + 1])
          ..setFloat(o + 2, tr[i * 3 + 2])
          ..setFloat(o + 3, 0);
      }
      shader.setImageSampler(0, photo, filterQuality: FilterQuality.low);
      canvas.drawRect(
        Offset.zero & size,
        _shaderPaint
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
    }
    _copyLayer(canvas, size, f);
  }

  void _copyLayer(Canvas canvas, Size size, SpinningTopToyFrame f) {
    final sy = size.height / 852, cx = size.width / 2, tx = cx - 12;
    final eyebrow = textPainter('SPIN · DESK TOYS', _eyebrow);
    paintBaseline(canvas, eyebrow, cx - eyebrow.width / 2, 90 * sy);
    final timer = textPainter(_tenths(f.seconds), _timer);
    paintBaseline(canvas, timer, tx - timer.width / 2, 172 * sy);
    paintBaseline(
      canvas,
      textPainter('s', _unit),
      tx + timer.width / 2 + 4,
      172 * sy,
    );
    final copy = textPainter(
      f.down
          ? 'Down after ${_tenths(f.seconds)} s. Flick again.'
          : 'Flick it. Keep it up longer than ${_tenths(f.best)} s.',
      _copy,
    );
    paintBaseline(canvas, copy, cx - copy.width / 2, 214 * sy);

    canvas.save();
    canvas.translate(cx, 700 * sy + 15);
    canvas.scale(f.bestPop);
    canvas.drawRRect(
      RRect.fromLTRBR(-57.5, -15, 57.5, 15, const Radius.circular(15)),
      _fill..color = rgb(0xFFFFFF, .5),
    );
    final best = textPainter('Best · ${_tenths(f.best)} s', _best);
    paintBaseline(canvas, best, -best.width / 2, 4);
    canvas.restore();

    canvas.save();
    canvas.translate(cx, 799 * sy);
    if (f.pill) canvas.scale(.97);
    canvas.drawRRect(
      RRect.fromLTRBR(-164.5, -29, 164.5, 29, const Radius.circular(29)),
      _fill..color = rgb(0x141210),
    );
    final pill = textPainter('Flick to spin', _pillCopy);
    paintBaseline(canvas, pill, -pill.width / 2, 6);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
