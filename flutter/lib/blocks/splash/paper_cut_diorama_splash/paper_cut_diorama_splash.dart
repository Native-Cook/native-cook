import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'home.dart';
import 'motion.dart';

/// Paper Cut Diorama Splash — the launch screen of a storytelling app ("Fable"). Six layers of cut
/// paper (dusk sky with a paper moon, far hills, pines, a meadow with a river, a grass edge, and a
/// cream front frame with an arched window) form a diorama lit from behind the logo and wordmark
/// cut out of the frame; the scene sways in parallax, the camera flies through the logo's little
/// door into the home screen, and the home screen recedes while the diorama rises back from below
/// as one piece (loop 9 s, [PaperCutMotion]). Every layer is baked once per size into an image
/// ([PaperCutArt]); a frame only draws the six images under their transforms, the lamp and the
/// bloom.
///
/// Touch: drag anywhere to tilt the diorama: each layer slides by its depth (±18 pt at full tilt,
/// rubber-banded) and springs back level on release (0.6 s, damping ratio 0.55, carrying the
/// finger's speed). A touch during any other phase brings the scene to the lit diorama first
/// (0.7 s): from home it flies back out through the door, during the rebuild it finishes rising.
/// 2 s after the last touch the tilt levels (0.4 s) and the loop restarts from its rest pose.
/// Reduced motion: the lit diorama, still; tilting still works.
class PaperCutDioramaSplash extends StatefulWidget {
  const PaperCutDioramaSplash({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  /// Plays the launch: the scene sways, the camera flies into home, the layers rise, the logo lights.
  final bool autoPlay;

  /// Freezes the loop at this time (taken `% loop`); for tests and stills.
  final double? previewTime;

  static const loop = PaperCutMotion.loop;

  @override
  State<PaperCutDioramaSplash> createState() => PaperCutDioramaSplashState();
}

class PaperCutDioramaSplashState extends State<PaperCutDioramaSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  final drive = PaperCutDrive();
  final pose = PaperCutPose();
  late final _scene = _ScenePainter(this);
  late final _backing = _BackingPainter(this);

  PaperCutLayout? layout;
  List<PaperCutLayer>? _layers;
  PaperCutLayer? _bloom;
  ui.Picture? _home;
  double _homeDpr = 0;
  double dpr = 3;

  int? _pointer;
  Offset _down = Offset.zero;
  VelocityTracker? _velocity;

  bool get _previewing => widget.previewTime != null;
  bool get _looping => widget.autoPlay && !reducedMotion;
  double get _riseDist => (layout?.h ?? 852) + 60;

  @override
  bool get moving {
    if (_previewing) return false;
    if (!drive.auto) return true;
    return _looping;
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _dropArt();
    frame.value++;
  }

  void _dropArt() {
    for (final l in _layers ?? const <PaperCutLayer>[]) {
      l.image.dispose();
    }
    _bloom?.image.dispose();
    _home?.dispose();
    _layers = null;
    _bloom = null;
    _home = null;
  }

  /// The baked layers for the current layout (made on first use).
  (List<PaperCutLayer>, PaperCutLayer) get art {
    final l = layout!;
    if (_layers == null) {
      final (layers, bloom) = PaperCutArt.bake(l);
      _layers = layers;
      _bloom = bloom;
    }
    return (_layers!, _bloom!);
  }

  ui.Picture home(double dpr) {
    if (_home == null || _homeDpr != dpr) {
      _home?.dispose();
      _home = PaperCutHome.record(layout!, dpr);
      _homeDpr = dpr;
    }
    return _home!;
  }

  void _setLayout(PaperCutLayout l) {
    if (layout != null && layout!.same(l)) return;
    layout = l;
    _dropArt();
    _computePose();
  }

  void _computePose() {
    final preview = widget.previewTime;
    if (preview != null) {
      PaperCutMotion.pose(
        reducedMotion
            ? PaperCutMotion.restScene
            : preview % PaperCutMotion.loop,
        _riseDist,
        pose,
      );
      pose
        ..tiltX = 0
        ..tiltY = 0;
    } else {
      drive.frame(now, 0, _looping, reducedMotion, _riseDist, pose);
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _computePose();
    frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    drive.frame(now, dt, _looping, reducedMotion, _riseDist, pose);
    frame.value++;
  }

  @override
  void didUpdateWidget(PaperCutDioramaSplash old) {
    super.didUpdateWidget(old);
    _computePose();
    frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _dropArt();
    frame.dispose();
    super.dispose();
  }

  // MARK: touch

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || _previewing) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    drive.touch(now, reducedMotion);
    drive.move(0, 0, now);
    wake();
    frame.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    drive.move(d.dx, d.dy, now);
    _computeLive();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = _velocity?.getVelocity().pixelsPerSecond ?? Offset.zero;
    _velocity = null;
    drive.release(now, v.dx, v.dy);
    wake();
    _computeLive();
  }

  /// A touch while the clock may sleep (Reduce Motion): show the finger's tilt at once.
  void _computeLive() {
    drive.frame(now, 0, _looping, reducedMotion, _riseDist, pose);
    frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    dpr = View.of(context).devicePixelRatio;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        _setLayout(
          PaperCutLayout(
            size.width,
            size.height,
            media.padding.top,
            media.padding.bottom,
          ),
        );
        return Semantics(
          container: true,
          label:
              'Fable. A paper-cut diorama of a river valley at dusk. Drag to tilt it.',
          child: ExcludeSemantics(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(child: CustomPaint(painter: _backing)),
                  RepaintBoundary(child: CustomPaint(painter: _scene)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Blank paper: the backing board the layers rise onto (static).
class _BackingPainter extends CustomPainter {
  _BackingPainter(this.state)
    : super(repaint: PaintingBinding.instance.systemFonts);
  final PaperCutDioramaSplashState state;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [rgb(0xF3EBDD), rgb(0xEDE3D2), rgb(0xE4D7C2)],
          [0, .6, 1],
        ),
    );
    PaperCutArt.drawGrain(canvas, full, .1);
    canvas.drawRect(
      full,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width / 2, size.height * .45),
          size.height * .7,
          [
            const Color.fromRGBO(80, 50, 20, 0),
            const Color.fromRGBO(80, 50, 20, .12),
          ],
          [.5, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(_BackingPainter old) => false;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.state) : super(repaint: state.frame);
  final PaperCutDioramaSplashState state;

  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _bloom = Paint()
    ..filterQuality = FilterQuality.medium
    ..blendMode = BlendMode.screen;
  final _lamp = Paint();
  double _lampR = -1;
  PaperCutLayout? _lampLayout;

  static final _lampColors = [
    rgb(0xFFF1D2),
    rgb(0xFFC274),
    rgb(0xF08A3E),
    const Color.fromRGBO(232, 120, 60, 0),
  ];
  static const _lampStops = [0.0, .22, .6, 1.0];

  void _place(Canvas c, PaperCutLayout l, PaperCutPose p, int i) {
    final k = (PaperCutMotion.depth[i] - .66) * 2.2;
    final s = p.scale[i];
    c.translate(
      l.ex + p.swayX[i] + p.tiltX * PaperCutMotion.tilt * k,
      l.ey + p.rise[i] + p.swayY[i] + p.tiltY * PaperCutMotion.tilt * .5 * k,
    );
    c.scale(s, s);
    c.translate(-l.ex, -l.ey);
  }

  void _draw(Canvas c, PaperCutLayer layer, Paint paint) {
    final img = layer.image;
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      layer.rect,
      paint,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    final p = state.pose;
    if (l == null) return;
    if (p.visible > 0) {
      final (layers, bloom) = state.art;
      const n = PaperCutMotion.layers;
      for (var i = 0; i < n - 1; i++) {
        canvas.save();
        _place(canvas, l, p, i);
        _draw(canvas, layers[i], _image);
        canvas.restore();
      }
      final light = math.min(1.0, p.light);
      canvas.save();
      _place(canvas, l, p, n - 1);
      // The lamp behind the front frame: seen only through its cut-outs.
      if (light > .001) {
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(-40, l.winBottom + 2, l.w + 80, l.h));
        final gy = (l.ey + l.wordY) / 2;
        final double r =
            130.0 + 60.0 * math.min(1.0, math.max(0.0, p.light - 1));
        final center = Offset(l.ex, gy);
        if (r != _lampR || l != _lampLayout) {
          _lampR = r;
          _lampLayout = l;
          _lamp.shader = ui.Gradient.radial(center, r, _lampColors, _lampStops);
        }
        _lamp.color = Color.fromRGBO(255, 255, 255, light);
        canvas.drawCircle(center, r, _lamp);
        canvas.restore();
      }
      _draw(canvas, layers[n - 1], _image);
      if (light > .001) {
        _bloom.color = Color.fromRGBO(255, 255, 255, light);
        _draw(canvas, bloom, _bloom);
      }
      canvas.restore();
    }
    if (p.home > 0) {
      final picture = state.home(state.dpr);
      paintGroup(canvas, Offset.zero & size, p.home, () {
        paintAbout(
          canvas,
          size.center(Offset.zero),
          () => canvas.drawPicture(picture),
          scale: p.homeScale,
        );
      });
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => false;
}
