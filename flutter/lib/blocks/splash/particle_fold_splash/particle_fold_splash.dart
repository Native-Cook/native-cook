import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ParticleFoldMotion;

/// A deterministic particle plane folds into a rotating perspective cube.
///
/// Port of Swift's `ParticleFoldSplash`: an 8 s film on a 393×852 design canvas, letterboxed. A
/// drag scrubs the film by the finger's x (0...7.4 s) and a tap selects 4.8 s, with one light
/// haptic at touch-down; 2 s after the release it eases back to rest over 0.6 s and the loop
/// starts again. Reduce Motion holds the 4.8 s frame.
class ParticleFoldSplash extends StatefulWidget {
  const ParticleFoldSplash({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;
  final double? previewTime;

  @override
  State<ParticleFoldSplash> createState() => ParticleFoldSplashState();
}

class ParticleFoldSplashState extends State<ParticleFoldSplash>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _painter = _ParticleFoldPainter(this, _frame);

  double _epoch = 0;
  bool _touching = false;
  double _heldTime = 0;
  double? _releasedAt;
  double _downX = 0;
  double _width = 393;

  bool get _interactive => !reducedMotion && widget.previewTime == null;

  /// The film time to draw (Swift's `time(_:)`).
  double get time {
    final preview = widget.previewTime;
    if (preview != null) return math.max(0.0, preview) % _M.loop;
    if (reducedMotion) return _M.reducedTime;
    if (_touching) return _heldTime;
    final release = _releasedAt;
    if (release != null) {
      final elapsed = math.max(0.0, now - release);
      if (elapsed < _M.hold + _M.settle) return _M.released(_heldTime, elapsed);
      return widget.autoPlay ? (elapsed - _M.hold - _M.settle) % _M.loop : 0;
    }
    return widget.autoPlay ? math.max(0.0, now - _epoch) % _M.loop : 0;
  }

  @override
  bool get moving =>
      _interactive && (widget.autoPlay || _touching || _releasedAt != null);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_refresh);
  }

  /// Fonts arrived: the recorded labels are stale.
  void _refresh() {
    _painter.dropLabels();
    _frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    final release = _releasedAt;
    if (release != null && now - release >= _M.hold + _M.settle) {
      _epoch = release + _M.hold + _M.settle;
      _releasedAt = null;
      _heldTime = 0;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touching = false;
    _releasedAt = null;
    _frame.value++;
  }

  @override
  void didUpdateWidget(ParticleFoldSplash oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  double _scrub(double x) =>
      (x / _width * _M.scrubSpan).clamp(0.0, _M.scrubSpan);

  void _down(PointerDownEvent e) {
    if (!_interactive || _touching) return;
    _touching = true;
    _releasedAt = null;
    _downX = e.localPosition.dx;
    _heldTime = _scrub(_downX);
    HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (!_interactive || !_touching) return;
    _heldTime = _scrub(e.localPosition.dx);
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (!_interactive || !_touching) return;
    if ((e.localPosition.dx - _downX).abs() < _M.tapSlop) {
      _heldTime = _M.reducedTime;
    }
    _touching = false;
    _releasedAt = now;
    _frame.value++;
    wake();
  }

  /// The accessibility action "Replay splash".
  void replay() {
    if (!_interactive) return;
    _touching = false;
    _releasedAt = null;
    _epoch = now;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refresh);
    _painter.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _width = constraints.maxWidth;
      return Semantics(
        container: true,
        identifier: 'particle-fold-splash',
        label:
            'Forme. Small pieces. A bigger picture. Drag to fold the particles.',
        customSemanticsActions: _interactive
            ? {const CustomSemanticsAction(label: 'Replay splash'): replay}
            : null,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: _painter),
          ),
        ),
      );
    },
  );
}

class _ParticleFoldPainter extends CustomPainter {
  _ParticleFoldPainter(this.state, Listenable frame) : super(repaint: frame);
  final ParticleFoldSplashState state;

  static const _count = 486, _sprite = 32.0;

  /// Per point: cube x, y, z (unit), flat x, y (pt), edge flag.
  static final Float32List _points = _bake();
  final _transforms = Float32List(_count * 4);
  final _colors = Int32List(_count);
  final _fill = Paint();
  final _atlasPaint = Paint()..filterQuality = FilterQuality.low;
  ui.Image? _disc;
  ui.Picture? _labels;

  static Float32List _bake() {
    final out = Float32List(_count * 6);
    for (var face = 0; face < 6; face++) {
      for (var row = 0; row < 9; row++) {
        for (var col = 0; col < 9; col++) {
          final u = col / 4 - 1, v = row / 4 - 1;
          var x = u, y = v, z = -1.0;
          switch (face) {
            case 1:
              z = 1;
            case 2:
              x = -1;
              z = u;
            case 3:
              x = 1;
              z = u;
            case 4:
              y = -1;
              z = v;
            case 5:
              y = 1;
              z = v;
          }
          final index = face * 81 + row * 9 + col;
          final o = index * 6;
          out[o] = x;
          out[o + 1] = y;
          out[o + 2] = z;
          out[o + 3] = (index % 27 - 13) * _M.pitch;
          out[o + 4] = (index ~/ 27 - 8.5) * _M.pitch;
          out[o + 5] = (row == 0 || row == 8 || col == 0 || col == 8) ? 1 : 0;
        }
      }
    }
    return out;
  }

  ui.Image _makeDisc() {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawCircle(
      const Offset(_sprite / 2, _sprite / 2),
      _sprite / 2,
      Paint()..color = const Color(0xFFFFFFFF),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_sprite.toInt(), _sprite.toInt());
    picture.dispose();
    return image;
  }

  void dropLabels() {
    _labels?.dispose();
    _labels = null;
  }

  void dispose() {
    dropLabels();
    _disc?.dispose();
    _disc = null;
  }

  /// SwiftUI's `context.draw(Text, at:)`: the line box centred on (x, y).
  static void _label(
    Canvas c,
    String text,
    double x,
    double y,
    double size,
    Color ink, [
    FontWeight weight = FontWeight.w400,
  ]) {
    final painter = textPainter(text, typeStyle(size, ink, weight: weight));
    painter.paint(c, Offset(x - painter.width / 2, y - painter.height / 2));
  }

  static ui.Picture _recordLabels() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final grey = rgb(0x85888F), white = const Color(0xFFFFFFFF);
    _label(c, 'forme', 196.5, 175, 34, white, FontWeight.w700);
    _label(c, 'EVERY DETAIL FINDS ITS PLACE', 196.5, 488, 11, grey);
    _label(c, 'Small pieces.', 196.5, 568, 30, white, FontWeight.w700);
    _label(c, 'A bigger picture.', 196.5, 605, 30, white, FontWeight.w700);
    _label(
      c,
      'Give your next idea a little dimension.',
      196.5,
      649,
      14,
      rgb(0xA5A5AE),
    );
    c.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        const Rect.fromLTWH(28, 700, 337, 54),
        const Radius.circular(27),
      ),
      Paint()..color = white,
    );
    _label(
      c,
      'Bring it together',
      196.5,
      727,
      15,
      rgb(0x060708),
      FontWeight.w600,
    );
    _label(c, 'Made of possibilities', 196.5, 783, 11, grey);
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = state.time;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0x060708));
    final scale = math.min(size.width / 393, size.height / 852);
    canvas
      ..save()
      ..translate(
        (size.width - 393 * scale) / 2,
        (size.height - 852 * scale) / 2,
      )
      ..scale(scale);

    final fold = _M.fold(t), flat = 1 - fold;
    final yaw = -.55 * fold + _M.turn(t), pitch = -.35 * fold;
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final k = _M.half * fold;
    final p = _points;
    for (var i = 0; i < _count; i++) {
      final o = i * 6;
      final x = p[o + 3] * flat + p[o] * k;
      final y = p[o + 4] * flat + p[o + 1] * k;
      final z = p[o + 2] * k;
      final rx = x * cy + z * sy, rz = -x * sy + z * cy;
      final ry = y * cp - rz * sp;
      final depth = y * sp + rz * cp;
      final persp = _M.distance / (_M.distance + depth);
      final px = _M.cx + rx * persp, py = _M.cy + ry * persp;
      final near = (.5 - depth / 240).clamp(0.0, 1.0);
      final edge = p[o + 5] * fold;
      final radius = .9 + near * .7 + .35 * edge;
      final alpha = math.min(1.0, .18 + .72 * near + .18 * edge);
      final s = radius * 2 / _sprite;
      final q = i * 4;
      _transforms[q] = s;
      _transforms[q + 1] = 0;
      _transforms[q + 2] = px - radius;
      _transforms[q + 3] = py - radius;
      _colors[i] = (alpha * 255).round() << 24 | 0xFFFFFF;
    }
    final disc = _disc ??= _makeDisc();
    canvas.drawRawAtlas(
      disc,
      _transforms,
      _discRects,
      _colors,
      BlendMode.modulate,
      null,
      _atlasPaint,
    );
    canvas
      ..drawPicture(_labels ??= _recordLabels())
      ..restore();
  }

  static final Float32List _discRects = () {
    final r = Float32List(_count * 4);
    for (var i = 0; i < _count; i++) {
      r[i * 4 + 2] = _sprite;
      r[i * 4 + 3] = _sprite;
    }
    return r;
  }();

  @override
  bool shouldRepaint(_ParticleFoldPainter old) => false;
}
