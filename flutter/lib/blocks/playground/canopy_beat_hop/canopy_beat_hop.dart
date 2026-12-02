import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = CanopyBeatHopModel;

/// The four forest backdrops and the courier sprite, decoded once.
abstract final class CanopyBeatHopResources {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == 5;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final name in [..._M.artwork, 'courier']) {
      final data = await rootBundle.load(
        'lib/blocks/playground/canopy_beat_hop/assets/$name.png',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[name] = (await codec.getNextFrame()).image;
      codec.dispose();
    }
  }
}

/// An offline rhythm-hop course: a green courier hops across glowing tiles toward a forest horizon
/// that turns from day to night, violet and amber, with GREAT/PERFECT judgements and crystal motes,
/// all sampled from one 10 s clock. A drag steers (the course then runs on under the finger and a
/// release carries a short damped drift); 2.25 s after the last touch a veil resets the run. Silent.
class CanopyBeatHop extends StatefulWidget {
  const CanopyBeatHop({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [CanopyBeatHopModel.loop]).
  final double? previewTime;

  @override
  State<CanopyBeatHop> createState() => CanopyBeatHopState();
}

class CanopyBeatHopState extends State<CanopyBeatHop>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);

  // Swift's @State, on the engine clock (seconds).
  double epoch = 0;
  double? manualStart;
  double lastTouch = -1e9;
  double? releaseTime;
  double startTravel = 0;
  double steering = 0;
  double releaseVelocity = 0;
  bool dragging = false;
  bool resuming = false;
  double? _resumeAt, _resumeEnd;
  VelocityTracker? _velocity;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    if (!CanopyBeatHopResources.ready) {
      CanopyBeatHopResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  void didUpdateWidget(CanopyBeatHop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  bool get _paused =>
      reducedMotion ||
      widget.previewTime != null ||
      (!widget.autoPlay && manualStart == null && !resuming);

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!_paused || _resumeAt != null || _resumeEnd != null);

  @override
  void onTick(double now, double dt) {
    final at = _resumeAt;
    if (at != null && now >= at) {
      _resumeAt = null;
      manualStart = null;
      resuming = !reducedMotion;
      epoch = at;
      _resumeEnd = at + .25;
    }
    final end = _resumeEnd;
    if (end != null && now >= end) {
      _resumeEnd = null;
      resuming = false;
    }
    _repaint.value++;
  }

  /// The loop time drawn.
  double get time {
    if (reducedMotion) return 0;
    final p = widget.previewTime;
    if (p != null) return p % _M.loop;
    return widget.autoPlay ? math.max(0.0, now - epoch) % _M.loop : 0;
  }

  /// Tile spacings travelled.
  double get progress {
    final m = manualStart;
    if (m == null || widget.previewTime != null) return _M.progressAt(time);
    return startTravel +
        (reducedMotion ? 0 : math.max(0.0, now - m) * _M.manualSpeed);
  }

  /// The courier's lane under the finger, or null while the course steers.
  double? get steeringLane {
    if (manualStart == null || widget.previewTime != null) return null;
    final age = releaseTime == null ? 0.0 : math.max(0.0, now - releaseTime!);
    return dragging
        ? steering
        : steering + releaseVelocity * age * math.exp(-10 * age);
  }

  /// The green veil over a reset.
  double get veil {
    if (widget.previewTime != null) return 0;
    if (manualStart == null)
      return resuming ? 1 - _M.smooth(math.max(0.0, now - epoch) / .25) : 0;
    return dragging ? 0 : _M.smooth((math.max(0.0, now - lastTouch) - 2) / .25);
  }

  void _cancelResume() {
    _resumeAt = null;
    _resumeEnd = null;
  }

  void _scheduleResume() {
    lastTouch = now;
    _resumeAt = now + 2.25;
  }

  void _steerTo(Offset p) {
    final w = _size.width <= 0 ? _M.width : _size.width;
    steering = ((p.dx / w * _M.width - 196.5) / 100).clamp(-1.35, 1.35);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _cancelResume();
    if (!dragging) {
      if (manualStart == null) {
        startTravel = progress;
        manualStart = now;
      }
      HapticFeedback.lightImpact();
    }
    dragging = true;
    lastTouch = now;
    releaseTime = null;
    _steerTo(e.localPosition);
    _repaint.value++;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (widget.previewTime != null || !dragging) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    lastTouch = now;
    _steerTo(e.localPosition);
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (widget.previewTime != null || !dragging) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
    _velocity = null;
    // SwiftUI's predicted end minus the translation: about half a second of the release speed.
    final w = _size.width <= 0 ? _M.width : _size.width;
    releaseVelocity = (v * .5 / w * 2).clamp(-3.0, 3.0);
    dragging = false;
    releaseTime = now;
    _scheduleResume();
    _repaint.value++;
    wake();
  }

  void _accessibleMove(double lane) {
    _cancelResume();
    if (manualStart == null) {
      manualStart = now;
      startTravel = 0;
    }
    steering = lane;
    releaseTime = null;
    lastTouch = now;
    HapticFeedback.lightImpact();
    _scheduleResume();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        _size = box.biggest;
        return Semantics(
          label: 'Canopy Beat Hop game',
          value: reducedMotion
              ? 'Ready. Reduced motion'
              : 'Forest rhythm course',
          hint: 'Drag left or right to steer. Tap to hop.',
          container: true,
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Move Left'): () =>
                _accessibleMove(-.75),
            const CustomSemanticsAction(label: 'Move Right'): () =>
                _accessibleMove(.75),
            const CustomSemanticsAction(label: 'Hop'): () => _accessibleMove(0),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: CustomPaint(painter: _painter, size: Size.infinite),
          ),
        );
      },
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final CanopyBeatHopState s;

  static const _opaque = Color(0xFF000000);
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  final _path = Path();
  final _side = Path();
  final _imagePaint = Paint()..filterQuality = FilterQuality.medium;

  static Color _c(int hex, [double a = 1]) => rgb(hex, a);

  static const _rounded = '.AppleSystemUIFontRounded';

  @override
  void paint(Canvas canvas, Size size) {
    if (!CanopyBeatHopResources.ready || size.isEmpty) return;
    final images = CanopyBeatHopResources.images;
    final time = s.time;
    final still = s.reducedMotion;
    final travel = s.manualStart != null && s.widget.previewTime == null;
    final steering = s.steeringLane;

    canvas
      ..save()
      ..scale(size.width / _M.width, size.height / _M.height);
    const rect = Rect.fromLTWH(0, 0, _M.width, _M.height);

    final (theme, mix) = _M.palette(time);
    _drawImage(canvas, images[_M.artwork[theme % 4]]!, rect, 1);
    if (mix > 0)
      _drawImage(canvas, images[_M.artwork[(theme + 1) % 4]]!, rect, mix);
    final neon = _M.blend(_M.neons[theme], _M.neons[theme + 1], mix);
    final face = _M.blend(_M.faces[theme], _M.faces[theme + 1], mix);
    final ground = _M.blend(_M.grounds[theme], _M.grounds[theme + 1], mix);

    final p = s.progress;
    final step = p.floor();
    final f = p - step;
    final resting = !travel && (time <= .75 || time >= 9.25);
    final jump = still || resting ? 0.0 : 4 * f * (1 - f);
    final currentLane = _M.lane(step), nextLane = _M.lane(step + 1);
    final lane =
        steering ?? (currentLane + (nextLane - currentLane) * _M.smooth(f));
    final playerX = 196.5 + lane * 100;

    // Only five or six approaching platforms: the large spent rim owns the foreground.
    for (var i = step + 6; i >= step - 2; i--) {
      final d = i - p;
      if (d < -1.7 || d > 5.5) continue;
      final sc = d < 0 ? 1 - .8 * d : 1 / (1 + .8 * d);
      final y = d < 0 ? 615 - 270 * d : 225 + 390 * sc - 15 * d;
      final n = _M.index(i);
      final selected = _M.lane(i);
      final opacity = 1 - _M.smooth((d - 4.8) / .7);
      final triple = n >= 16 && n <= 21;
      final double_ = n >= 5 && n <= 10;
      final count = triple ? 3 : (double_ ? 2 : 1);
      for (var k = 0; k < count; k++) {
        final position = triple
            ? const [-1.6, 0.0, 1.6][k]
            : (k == 0 ? selected : selected + (selected > 0 ? -1.9 : 1.9));
        final x = 196.5 + position * 100 * sc;
        final active = (position - selected).abs() < .01;
        final hit = d <= .02;
        _tile(canvas, x, y, sc, active && !hit, neon, face, ground, d, opacity);
        if (active && !hit) {
          if (n % 5 == 3 && d > .15)
            _crystal(canvas, x, y - 22 * sc, 7 * sc, 17 * sc, opacity);
          if (n % 4 == 1) {
            _diamond(_path, x, y, 22 * sc, 9 * sc);
            _fill
              ..maskFilter = null
              ..shader = null
              ..color = Color.fromRGBO(255, 255, 255, .5 * opacity);
            canvas.drawPath(_path, _fill);
          }
        }
      }
    }

    final squash = still || resting
        ? 0.0
        : math.exp(-f * 22) * math.cos(f * 22) * .06;
    final lean = still || resting
        ? 0.0
        : (steering == null
              ? (nextLane - currentLane) * math.sin(f * math.pi) * .05
              : lane * .035);
    _courier(canvas, images['courier']!, playerX, jump, squash, lean);

    if (!still && !resting && step % 5 == 3 && f < .75) {
      final life = math.min(1.0, f / .75);
      final radius = 46 * _M.easeOutCubic(life);
      for (var j = 0; j < 12; j++) {
        final angle = j * math.pi / 6;
        _diamond(
          _path,
          playerX + math.cos(angle) * radius,
          533 - jump * 100 + math.sin(angle) * radius * .65 - life * 20,
          2.5 * (1 - life),
          4 * (1 - life),
        );
        _fill.color = _c(j.isEven ? 0xD5FFFF : 0x63B9FF, 1 - life);
        canvas.drawPath(_path, _fill);
      }
    }

    final n = _M.index(step);
    final perfect = !resting && _M.perfectRows.contains(n);
    final combo = n >= 2 && n <= 4 ? n - 1 : (n >= 9 && n <= 10 ? n - 8 : 1);
    if (perfect && !still) {
      final flash = .85 * math.exp(-f * 11);
      _fill
        ..color = _opaque
        ..shader = ui.Gradient.radial(
          const Offset(196.5, 86),
          83,
          [
            Color.fromRGBO(255, 255, 255, flash),
            Color.fromRGBO(255, 255, 255, flash * .5),
            const Color(0x00FFFFFF),
          ],
          const [2 / 83, 42.5 / 83, 1],
        );
      canvas.drawOval(const Rect.fromLTWH(114, 4, 165, 165), _fill);
      _fill.shader = null;
    }
    final alpha = resting ? 1.0 : .72 + .28 * math.exp(-f * 8);
    final grow = resting ? 1.0 : 1 + .08 * math.exp(-f * 12);
    _label(
      canvas,
      perfect ? 'PERFECT' : 'GREAT',
      196.5,
      86,
      perfect ? 39 : 34,
      grow,
      perfect ? 0xF020D9 : 0x159FD0,
      alpha,
    );
    if (perfect) _label(canvas, 'X$combo', 196.5, 133, 19, 1, 0xF43CE4, alpha);

    final v = s.veil;
    if (v > .001) {
      canvas.drawRect(
        rect,
        Paint()
          ..color = Color.from(
            alpha: v.clamp(0.0, 1.0),
            red: .03,
            green: .37,
            blue: .31,
          ),
      );
    }
    canvas.restore();
  }

  void _drawImage(Canvas canvas, ui.Image image, Rect dst, double opacity) {
    _imagePaint.color = Color.fromRGBO(0, 0, 0, opacity.clamp(0.0, 1.0));
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      _imagePaint,
    );
  }

  /// The tile's top face: a trapezoid with its corners rounded by quadratic curves.
  void _top(Path path, double x, double y, double s) {
    final xs = [x - 85 * s, x + 85 * s, x + 104 * s, x - 104 * s];
    final ys = [y - 60 * s, y - 60 * s, y + 60 * s, y + 60 * s];
    path.reset();
    for (var i = 0; i < 4; i++) {
      final a = (i + 3) % 4, c = (i + 1) % 4;
      final ex = xs[i] + (xs[a] - xs[i]) * .07,
          ey = ys[i] + (ys[a] - ys[i]) * .07;
      final ox = xs[i] + (xs[c] - xs[i]) * .07,
          oy = ys[i] + (ys[c] - ys[i]) * .07;
      if (i == 0) {
        path.moveTo(ex, ey);
      } else {
        path.lineTo(ex, ey);
      }
      path.quadraticBezierTo(xs[i], ys[i], ox, oy);
    }
    path.close();
  }

  void _tile(
    Canvas canvas,
    double x,
    double y,
    double s,
    bool active,
    int neon,
    int face,
    int ground,
    double distance,
    double opacity,
  ) {
    if (opacity <= .001) return;
    _side
      ..reset()
      ..moveTo(x - 103 * s, y + 57 * s)
      ..lineTo(x + 103 * s, y + 57 * s)
      ..lineTo(x + 101 * s, y + 102 * s)
      ..lineTo(x - 101 * s, y + 102 * s)
      ..close();
    _fill
      ..maskFilter = null
      ..color = Color.fromRGBO(0, 0, 0, opacity)
      ..shader = ui.Gradient.linear(
        Offset(x, y + 50 * s),
        Offset(x, y + 105 * s),
        [active ? _c(face, .8) : _c(neon, .3), _c(neon, .28), _c(ground, 0)],
        const [0, .5, 1],
      );
    canvas.drawPath(_side, _fill);
    _fill.shader = null;

    _top(_path, x, y, s);
    // The glow: SwiftUI's shadow filter under both the face and its neon rim.
    final glow = (active ? .9 : .5) * opacity;
    final sigma = 4 * s;
    _fill
      ..color = _c(neon, glow)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawPath(_path, _fill);
    _stroke
      ..color = _c(neon, glow * .8)
      ..strokeWidth = 6 * s
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawPath(_path, _stroke);
    _stroke.maskFilter = null;
    _fill
      ..maskFilter = null
      ..color = _c(active ? face : ground, opacity);
    canvas.drawPath(_path, _fill);
    _stroke.color = _c(neon, .8 * opacity);
    canvas.drawPath(_path, _stroke);
    _stroke
      ..color = Color.from(alpha: opacity, red: .92, green: 1, blue: .99)
      ..strokeWidth = 2.8 * s;
    canvas.drawPath(_path, _stroke);

    if (distance < -.04) {
      for (var j = 1; j <= 2; j++) {
        final a = math.max(0.0, (.43 + distance * .3) / j) * opacity;
        if (a <= .001) continue;
        _top(_path, x, y, s * (1 + j * .26));
        _stroke
          ..color = _c(neon, a)
          ..strokeWidth = 2 * s
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 * s);
        canvas.drawPath(_path, _stroke);
        _stroke.maskFilter = null;
      }
    }
  }

  void _courier(
    Canvas canvas,
    ui.Image sprite,
    double x,
    double jump,
    double squash,
    double lean,
  ) {
    final sw = 55 * (1 - jump * .3);
    _fill
      ..shader = null
      ..color = Color.fromRGBO(0, 0, 0, (.27 - jump * .17).clamp(0.0, 1.0))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawOval(Rect.fromLTWH(x - sw / 2, 615, sw, 13), _fill);
    _fill.maskFilter = null;
    final scale = .89 + jump * .11;
    canvas
      ..save()
      ..translate(x, 615 - jump * 170)
      ..rotate(lean)
      ..scale(scale * (1 + squash * .5), scale * (1 - squash));
    _drawImage(canvas, sprite, const Rect.fromLTWH(-50, -143, 100, 143), 1);
    canvas.restore();
  }

  static void _diamond(Path path, double x, double y, double w, double h) {
    path
      ..reset()
      ..moveTo(x, y - h)
      ..lineTo(x + w, y)
      ..lineTo(x, y + h)
      ..lineTo(x - w, y)
      ..close();
  }

  void _crystal(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    double opacity,
  ) {
    _diamond(_path, x, y, w, h);
    _fill
      ..maskFilter = null
      ..color = Color.fromRGBO(0, 0, 0, opacity)
      ..shader = ui.Gradient.linear(
        Offset(x - w, y - h),
        Offset(x + w, y + h),
        [_c(0xBCFFFF), _c(0x147AFF)],
      );
    canvas.drawPath(_path, _fill);
    _fill.shader = null;
    _path
      ..reset()
      ..moveTo(x, y - h)
      ..lineTo(x, y + h)
      ..lineTo(x - w, y)
      ..close();
    _fill.color = _c(0x9BEEFF, .7 * opacity);
    canvas.drawPath(_path, _fill);
  }

  /// A rounded heavy label with a white eight-way outline and a soft drop, centred on (x, y).
  void _label(
    Canvas canvas,
    String value,
    double x,
    double y,
    double size,
    double grow,
    int ink,
    double opacity,
  ) {
    // Alpha quantised to 1/50 keeps the painter cache bounded; growth scales the canvas, not the font.
    final q = (opacity * 50).round() / 50;
    TextPainter painter(Color color) => textPainter(
      value,
      TextStyle(
        fontFamily: _rounded,
        fontFamilyFallback: const ['CupertinoSystemDisplay'],
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
      ),
    );
    canvas
      ..save()
      ..translate(x, y)
      ..scale(grow);
    void at(double dx, double dy, TextPainter p) =>
        p.paint(canvas, Offset(dx - p.width / 2, dy - p.height / 2));
    at(1.5, 3, painter(Color.fromRGBO(0, 0, 0, .25 * q)));
    final white = painter(Color.fromRGBO(255, 255, 255, q));
    for (var j = 0; j < 8; j++) {
      final angle = j * math.pi / 4;
      at(math.cos(angle) * 1.5, math.sin(angle) * 1.5, white);
    }
    at(0, 0, painter(_c(ink, q)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
