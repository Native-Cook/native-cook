import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

const _dir = 'lib/blocks/cards/violet_rocker_card/assets';

/// The face's day and night textures.
abstract final class VioletRockerCardResources {
  static ui.Image? day, night;
  static Future<void>? _loading;

  static bool get ready => day != null && night != null;

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/$name');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Future<void> load() => _loading ??= () async {
    day = await _image('rocker-day.png');
    night = await _image('rocker-night.png');
  }();
}

/// One moment of the rocker: night amount [n], camera return [c], scale, origin, snap, time.
class VrcFrame {
  double n = 0, c = 0, scale = 1.223, originX = 187, originY = 431, snap = 0;
  double? time, cameraZ, cameraX;
  bool flat = false;

  double get rock => flat ? 0 : -9 + 18 * n + snap;

  void set({
    double n = 0,
    double c = 0,
    double scale = 1.223,
    double originX = 187,
    double originY = 431,
    double snap = 0,
    double? time,
    bool flat = false,
    double? cameraZ,
    double? cameraX,
  }) {
    this.n = n;
    this.c = c;
    this.scale = scale;
    this.originX = originX;
    this.originY = originY;
    this.snap = snap;
    this.time = time;
    this.flat = flat;
    this.cameraZ = cameraZ;
    this.cameraX = cameraX;
  }
}

/// VioletRockerCardMath.
abstract final class VrcMath {
  static const loop = 10.0;
  static const events = [1.0, 2.2, 3.25, 4.45, 5.45, 6.65, 7.65, 8.85];

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.min(hi, math.max(lo, x));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double seg(double t, double a, double b) => smooth((t - a) / (b - a));

  static double _snap(double t, double a, double b) {
    final u = clamp((t - a) / (b - a));
    return 1.2 * 16 * u * u * (1 - u) * (1 - u) * math.sin(2 * math.pi * u);
  }

  static void automatic(double time, VrcFrame f) {
    final t = math.max(0.0, time) % loop;
    var n = 0.0, extra = 0.0;
    for (var i = 0; i < events.length; i++) {
      final direction = i.isEven ? 1.0 : -1.0, start = events[i];
      n += direction * seg(t, start - 0.09, start + 0.09);
      extra += direction * _snap(t, start - 0.09, start + 0.09);
    }
    if (t < 4.45) {
      f.set(n: n, snap: extra, time: t);
    } else if (t < 6.65) {
      f.set(
        n: n,
        scale: 2.7,
        originX: -40,
        originY: 350,
        snap: extra,
        time: t,
        cameraZ: 90,
        cameraX: 20,
      );
    } else {
      final c = 1 - seg(t, 9.1, 9.6);
      f.set(
        n: n,
        c: c,
        scale: 1.223 + 0.577 * c,
        originX: 187 - 13 * c,
        originY: 431 - 5 * c,
        snap: extra,
        time: t,
      );
    }
  }

  static Color color(int day, int night, double n, [double alpha = 1]) {
    final q = clamp(n);
    int ch(int shift) =>
        (((day >> shift) & 255) * (1 - q) + ((night >> shift) & 255) * q)
            .round();
    return Color.fromRGBO(ch(16), ch(8), ch(0), clamp(alpha));
  }

  static double spring(
    double age, {
    required double from,
    required double to,
    required double velocity,
  }) {
    if (age >= 0.64) return to;
    final t = math.max(0.0, age), omega = 2 * math.pi / 0.32, zeta = 0.78;
    final damp = omega * zeta,
        wd = omega * math.sqrt(1 - zeta * zeta),
        delta = from - to;
    final x =
        math.exp(-damp * t) *
        (delta * math.cos(wd * t) +
            (velocity + damp * delta) / wd * math.sin(wd * t));
    return clamp(to + x * (1 - seg(t, 0.48, 0.64)), -1 / 15, 16 / 15);
  }

  static bool contains(Offset p) {
    final x = p.dx.abs(), y = p.dy.abs();
    return x <= 50 &&
        y <= 130 &&
        (y <= 80 || x * x + (y - 80) * (y - 80) <= 2500);
  }
}

/// The exact planar projection of a rocker slice; u/v are the 0...100 / 0...260 face coordinates.
class VrcProjection {
  double a = 1,
      b = 0,
      d = 0,
      e = 1,
      g = 0,
      h = 0,
      tx = 0,
      ty = 0,
      w = 1,
      originX = 0,
      originY = 0;

  VrcProjection set(VrcFrame frame, double rock, double depth) {
    originX = frame.originX;
    originY = frame.originY;
    final az = (frame.cameraZ ?? (55 * (1 - frame.c))) * math.pi / 180;
    final ac = (frame.cameraX ?? (50.2 * (1 - frame.c))) * math.pi / 180;
    final ar = rock * math.pi / 180;
    final cz = math.cos(az),
        sz = math.sin(az),
        cc = math.cos(ac),
        sc = math.sin(ac),
        cr = math.cos(ar),
        sr = math.sin(ar);
    final scale = frame.scale;
    a = scale * cz;
    b = -scale * sz * cr;
    d = scale * cc * sz;
    e = scale * (cc * cz * cr + sc * sr);
    g = -sc * sz / 900;
    h = -(sc * cz * cr - cc * sr) / 900;
    tx = -50 * a - 130 * b;
    ty = -50 * d - 130 * e - scale * sc * depth;
    w = 1 - cc * depth / 900 - 50 * g - 130 * h;
    return this;
  }

  /// Writes the column-major 4x4 of `origin + projection` into [m] (row-vector SwiftUI matrix, transposed).
  void write(Matrix4 m, {double dy = 0}) {
    m
      ..setZero()
      ..setEntry(0, 0, a)
      ..setEntry(0, 1, b)
      ..setEntry(0, 3, tx)
      ..setEntry(1, 0, d)
      ..setEntry(1, 1, e)
      ..setEntry(1, 3, ty)
      ..setEntry(2, 2, 1)
      ..setEntry(3, 0, g)
      ..setEntry(3, 1, h)
      ..setEntry(3, 3, w);
    // Screen offset: x' + ox * w', y' + oy * w' (applied before the divide).
    final oy = originY + dy;
    for (var col = 0; col < 4; col++) {
      m.setEntry(0, col, m.entry(0, col) + originX * m.entry(3, col));
      m.setEntry(1, col, m.entry(1, col) + oy * m.entry(3, col));
    }
  }

  Offset point(double lx, double ly) {
    final u = lx + 50, v = ly + 130, divisor = g * u + h * v + w;
    return Offset(
      originX + (a * u + b * v + tx) / divisor,
      originY + (d * u + e * v + ty) / divisor,
    );
  }

  Offset? local(Offset screen) {
    final x = screen.dx - originX, y = screen.dy - originY;
    final aa = a - x * g, bb = b - x * h, dd = d - y * g, ee = e - y * h;
    final xx = x * w - tx, yy = y * w - ty, det = aa * ee - bb * dd;
    if (det.abs() <= 0.000001) return null;
    return Offset(
      (xx * ee - bb * yy) / det - 50,
      (aa * yy - xx * dd) / det - 130,
    );
  }
}

/// A capsule rocker switch seen through a camera: its violet glowing underside shows as the face
/// seesaws between a pale day material (Off) and a dark night one (On), with "ER" / "SÜ" printed on
/// the ground and a strip of dots that light up in turn. The 10 s loop flips it eight times and cuts
/// from an oblique view to a macro and then an overhead one. Tap a half of the face or drag along
/// it to rock it yourself (the camera holds still); 2 s after the last touch it returns to the loop.
class VioletRockerCard extends StatefulWidget {
  const VioletRockerCard({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  static const loop = VrcMath.loop;

  @override
  State<VioletRockerCard> createState() => VioletRockerCardState();
}

class VioletRockerCardState extends State<VioletRockerCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = VrcFrame();
  final _probe = VrcFrame();
  final _projection = VrcProjection();
  final _repaint = ValueNotifier(0);

  double _epoch = 0;
  bool manual = false, held = false, _dragged = false, _moving = false;
  double _manualCamera = 0,
      _manualScale = 1.223,
      _manualOriginX = 187,
      _manualOriginY = 431,
      _manualSnap = 0;
  double _manualCameraZ = 55, _manualCameraX = 50.2;
  bool _originalOn = false;
  double heldNight = 0,
      _releaseFrom = 0,
      _releaseTarget = 0,
      _releaseVelocity = 0,
      _releaseAt = 0,
      _lastTouch = 0;
  double reducedNight = 1;
  double? _quietAt;

  bool get _preview => widget.previewTime != null;

  @override
  bool get moving {
    if (_preview || reducedMotion || held) return false;
    if (manual) return _moving || _quietAt != null;
    return widget.autoPlay;
  }

  @override
  void initState() {
    super.initState();
    if (!VioletRockerCardResources.ready) {
      VioletRockerCardResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    manual = held = _dragged = _moving = false;
    _quietAt = null;
    _epoch = now;
    reducedNight = 1;
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _reset();

  @override
  void didUpdateWidget(VioletRockerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime)
      _reset();
    _repaint.value++;
    wake();
  }

  /// The frame at [t] (this clock's seconds), written into [f].
  void frameAt(double t, VrcFrame f) {
    if (reducedMotion) {
      f.set(
        n: reducedNight,
        c: 1,
        scale: 1.8,
        originX: 174,
        originY: 426,
        flat: true,
      );
      return;
    }
    if (manual) {
      final n = held
          ? heldNight
          : VrcMath.spring(
              t - _releaseAt,
              from: _releaseFrom,
              to: _releaseTarget,
              velocity: _releaseVelocity,
            );
      final recovery = held || !widget.autoPlay
          ? 0.0
          : VrcMath.smooth((t - _lastTouch - 2) / 0.6);
      f.set(
        n: n * (1 - recovery),
        c: _manualCamera * (1 - recovery),
        scale: _manualScale + (1.223 - _manualScale) * recovery,
        originX: _manualOriginX + (187 - _manualOriginX) * recovery,
        originY: _manualOriginY + (431 - _manualOriginY) * recovery,
        snap:
            _manualSnap *
            (held ? 1 : 1 - VrcMath.seg(t - _releaseAt, 0, 0.32)) *
            (1 - recovery),
        cameraZ: _manualCameraZ + (55 - _manualCameraZ) * recovery,
        cameraX: _manualCameraX + (50.2 - _manualCameraX) * recovery,
      );
      return;
    }
    VrcMath.automatic(
      widget.previewTime ?? (widget.autoPlay ? t - _epoch : 0),
      f,
    );
  }

  @override
  void onTick(double now, double dt) {
    final quiet = _quietAt;
    if (quiet != null && now >= quiet) {
      _quietAt = null;
      if (manual && !held) {
        if (widget.autoPlay) {
          _reset();
        } else {
          _moving = false;
        }
      }
    }
    _repaint.value++;
  }

  void _capture(VrcFrame f) {
    manual = true;
    _manualCamera = f.c;
    _manualScale = f.scale;
    _manualOriginX = f.originX;
    _manualOriginY = f.originY;
    _manualSnap = f.snap;
    _manualCameraZ = f.cameraZ ?? 55 * (1 - f.c);
    _manualCameraX = f.cameraX ?? 50.2 * (1 - f.c);
  }

  void _schedule() {
    _moving = true;
    _quietAt = now + (widget.autoPlay ? 2.6 : 0.66);
    wake();
    _repaint.value++;
  }

  /// Turns the light on (1) or off (0): the accessibility action.
  void select(double target) {
    if (_preview) return;
    if (reducedMotion) {
      reducedNight = target;
      _repaint.value++;
      return;
    }
    frameAt(now, _probe);
    _capture(_probe);
    held = false;
    _releaseFrom = _probe.n;
    _releaseTarget = target;
    _releaseVelocity = 0;
    _releaseAt = _lastTouch = now;
    if ((_probe.n >= 0.5) != (target >= 0.5)) HapticFeedback.lightImpact();
    _schedule();
  }

  void _finish(double target, double velocity, {required bool haptic}) {
    if (!held) return;
    final changed = _originalOn != (target >= 0.5);
    _releaseFrom = heldNight;
    _releaseTarget = target;
    _releaseVelocity = VrcMath.clamp(velocity, -1.8, 1.8);
    held = false;
    _releaseAt = _lastTouch = now;
    if (haptic && changed) HapticFeedback.lightImpact();
    _schedule();
  }

  // Layout.
  double scale = 1, top = 0;
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;

  Offset _canonical(Offset p) => Offset(p.dx / scale, (p.dy - top) / scale);

  Offset? _local(Offset canonical) {
    frameAt(now, _probe);
    return _projection.set(_probe, _probe.rock, 18).local(canonical);
  }

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || _preview) return;
    _start = _canonical(e.localPosition);
    if (reducedMotion) {
      _pointer = e.pointer;
      return;
    }
    final p = _local(_start);
    if (p == null || !VrcMath.contains(p)) return;
    _pointer = e.pointer;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _capture(_probe);
    held = true;
    _dragged = false;
    _originalOn = _probe.n >= 0.5;
    heldNight = _probe.n;
    _quietAt = null;
    _lastTouch = now;
    _repaint.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || reducedMotion || !held) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final at = _canonical(e.localPosition);
    if ((at - _start).distance > 3) _dragged = true;
    if (_dragged) {
      final p = _local(at);
      if (p != null) heldNight = VrcMath.clamp((p.dy + 95) / 190);
    }
    _lastTouch = now;
    _repaint.value++;
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (e is PointerCancelEvent) {
      if (held) _finish(heldNight >= 0.5 ? 1 : 0, 0, haptic: false);
      return;
    }
    if (reducedMotion) {
      final p = _local(_start);
      if (p != null && VrcMath.contains(p)) {
        reducedNight = p.dy < 0 ? 0 : 1;
        _repaint.value++;
      }
      return;
    }
    if (!held) return;
    final end = _canonical(e.localPosition);
    if (!_dragged) {
      final p = _local(end);
      _finish((p?.dy ?? 0) < 0 ? 0 : 1, 0, haptic: true);
    } else {
      final v =
          (_tracker?.getVelocity().pixelsPerSecond ?? Offset.zero) / scale;
      final mappedP = _local(end),
          projectedP = _projection.local(end + v * 0.10);
      final mapped = mappedP == null
          ? heldNight
          : VrcMath.clamp((mappedP.dy + 95) / 190);
      final projected = projectedP == null
          ? heldNight
          : VrcMath.clamp((projectedP.dy + 95) / 190);
      _finish(
        projected >= 0.5 ? 1 : 0,
        (projected - mapped) / 0.10,
        haptic: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        scale = size.width / 393;
        top = math.max(0, (size.height - 852 * scale) / 2);
        frameAt(now, frame);
        final on = frame.n >= 0.5;
        return Semantics(
          button: true,
          label: 'Ambient light',
          value: on ? 'On' : 'Off',
          increasedValue: 'On',
          decreasedValue: 'Off',
          onTap: _preview ? null : () => select(on ? 0 : 1),
          onIncrease: _preview ? null : () => select(1),
          onDecrease: _preview ? null : () => select(0),
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: CustomPaint(
              size: size,
              painter: _VrcPainter(this, _repaint),
            ),
          ),
        );
      },
    );
  }
}

class _VrcPainter extends CustomPainter {
  _VrcPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final VioletRockerCardState s;

  static final _paint = Paint()..isAntiAlias = true;
  static final _matrix = Matrix4.zero();
  static final _projection = VrcProjection();
  static final _capsule = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 100, 260),
    const Radius.circular(50),
  );
  static const _faceRect = Rect.fromLTWH(0, 0, 100, 260);
  static final _sides = List<Shader?>.filled(20, null);
  static double _sidesN = -1;
  static Shader? _rim;
  static double _rimN = -1;

  void _project(
    Canvas canvas,
    VrcFrame f,
    double rock,
    double depth, {
    double dy = 0,
  }) {
    _projection.set(f, rock, depth).write(_matrix, dy: dy);
    canvas.transform(_matrix.storage);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame;
    s.frameAt(s.now, f);
    final n = VrcMath.clamp(f.n);
    canvas.drawRect(
      Offset.zero & size,
      _paint..color = VrcMath.color(0xC2C2C2, 0x111113, f.n),
    );
    canvas
      ..save()
      ..translate(0, s.top)
      ..scale(s.scale)
      ..clipRect(const Rect.fromLTWH(0, 0, 393, 852));

    _groundLight(canvas, f, n);

    // Ground shadows and outline (rock 0, depth 0).
    canvas.save();
    _project(canvas, f, 0, 0, dy: 10);
    canvas.drawRRect(
      _capsule,
      _paint
        ..color = Color.fromRGBO(0, 0, 0, 0.12 - 0.04 * n)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas
      ..restore()
      ..save();
    _project(canvas, f, 0, 0, dy: 1.5);
    canvas.drawRRect(
      _capsule,
      _paint
        ..color = const Color.fromRGBO(0, 0, 0, 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    _paint.maskFilter = null;
    canvas
      ..restore()
      ..save();
    _project(canvas, f, 0, 0);
    canvas
      ..drawRRect(
        _capsule,
        _paint
          ..color = VrcMath.color(0x8C8C8C, 0x080809, n)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.5,
      )
      ..restore();
    _paint.style = PaintingStyle.fill;

    // Twenty depth slices.
    if (n != _sidesN) {
      _sidesN = n;
      for (var i = 0; i < 20; i++) {
        final back = 0.52 + 0.48 * i / 19;
        _sides[i] = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 260),
          [
            VrcMath.color(0x45138F, 0xF7CAFF, n, back),
            VrcMath.color(0x8934D4, 0xDB8EFF, n, back),
            VrcMath.color(0xC15CF1, 0x45138F, n, back),
          ],
          const [0, .5, 1],
        );
      }
    }
    _paint.color = const Color(0xFFFFFFFF);
    for (var i = 0; i < 20; i++) {
      final fraction = i / 19;
      canvas.save();
      _project(canvas, f, f.rock * fraction, fraction * 18);
      canvas
        ..drawRRect(_capsule, _paint..shader = _sides[i])
        ..restore();
    }
    _paint.shader = null;

    // The top: glow rim, face, rim light.
    canvas.save();
    _project(canvas, f, f.rock, 18);
    if (n > 0.001) {
      canvas.drawRRect(
        _capsule,
        _paint
          ..color = Color.fromRGBO(179, 46, 255, 0.75 * n)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      _paint
        ..maskFilter = null
        ..style = PaintingStyle.fill;
    }
    _face(canvas, n);
    if (n != _rimN) {
      _rimN = n;
      _rim = ui.Gradient.linear(Offset.zero, const Offset(0, 260), [
        VrcMath.color(0xDDD9DD, 0xF7CAFF, n, 0.28 + 0.62 * n),
        VrcMath.color(0xBD69E6, 0x8934D4, n, 0.18),
      ]);
    }
    canvas
      ..drawRRect(
        _capsule,
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = _rim
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      )
      ..restore();
    _paint
      ..shader = null
      ..style = PaintingStyle.fill;

    _markers(canvas, f, n);
    canvas.restore();
  }

  void _face(Canvas canvas, double n) {
    final day = VioletRockerCardResources.day,
        night = VioletRockerCardResources.night;
    canvas
      ..saveLayer(_faceRect, Paint())
      ..clipRRect(_capsule);
    if (day == null || night == null) {
      canvas.drawRect(
        _faceRect,
        Paint()..color = VrcMath.color(0xBDBDBD, 0x1C1C1C, n),
      );
    } else {
      final image = Paint()..filterQuality = FilterQuality.high;
      if (n < 0.999) {
        canvas.drawImageRect(
          day,
          Rect.fromLTWH(0, 0, day.width.toDouble(), day.height.toDouble()),
          Rect.fromLTWH(
            -22 * 100 / 187,
            -40 * 260 / 526,
            231 * 100 / 187,
            600 * 260 / 526,
          ),
          image..color = Color.fromRGBO(0, 0, 0, 1 - n),
        );
      }
      if (n > 0.001) {
        canvas.drawImageRect(
          night,
          Rect.fromLTWH(0, 0, night.width.toDouble(), night.height.toDouble()),
          Rect.fromLTWH(
            -21 * 100 / 189,
            -40 * 260 / 525,
            231 * 100 / 189,
            600 * 260 / 525,
          ),
          image
            ..color = Color.fromRGBO(0, 0, 0, n)
            ..blendMode = BlendMode.plus,
        );
      }
    }
    canvas.restore();
  }

  void _groundLight(Canvas canvas, VrcFrame f, double n) {
    final p = _projection.set(f, f.rock, 8).point(0, 130 * (1 - 2 * n));
    final radius = (84 + 11 * f.c) * math.min(1.7, f.scale / 1.223);
    final outer = Rect.fromCenter(
      center: p,
      width: radius * 2.4,
      height: radius * 1.8,
    );
    canvas.drawOval(
      outer,
      _paint
        ..shader = ui.Gradient.radial(p, radius, [
          VrcMath.color(0x8C2DE5, 0x8C2DE5, n, 0.12 + 0.83 * n),
          const Color(0x008C2DE5),
        ])
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 + 8 * n),
    );
    canvas.drawOval(
      Rect.fromCenter(center: p, width: 90, height: 70),
      _paint
        ..shader = ui.Gradient.radial(p, 35, [
          VrcMath.color(0xC15CF1, 0xF7CAFF, n, 0.08 + 0.65 * n),
          const Color(0x00F7CAFF),
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    _paint
      ..shader = null
      ..maskFilter = null;
  }

  void _markers(Canvas canvas, VrcFrame f, double n) {
    canvas.save();
    _project(canvas, f, 0, 0);
    final ink = VrcMath.color(0x727272, 0xF1F1F1, n);
    for (final (label, y) in const [('ER', 11.0), ('SÜ', 260.0)]) {
      final t = textPainter(label, typeStyle(18, ink));
      t.paint(canvas, Offset(119 - t.width / 2, y - t.height / 2));
    }
    final rim = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.35
      ..color = Color.fromRGBO(0, 0, 0, 0.10 * (1 - n));
    for (var i = 0; i < 19; i++) {
      final c = Offset(119, 33 + i * 197 / 18);
      canvas
        ..drawCircle(
          c,
          1.2,
          _paint..color = VrcMath.color(0xA9ADB3, 0xF1F1F1, _dot(f, n, i)),
        )
        ..drawCircle(c, 1.2, rim);
    }
    canvas.restore();
  }

  static double _dot(VrcFrame f, double n, int index) {
    final base = index == 18 ? 0.25 : 0.04;
    final t = f.time;
    if (t == null) return base + (1 - base) * n;
    var active = 0.0;
    for (var i = 0; i < VrcMath.events.length; i++) {
      final delay = 0.008 + (18 - index) * 0.004, start = VrcMath.events[i];
      active +=
          (i.isEven ? 1.0 : -1.0) *
          VrcMath.seg(t, start - 0.09 + delay, start - 0.09 + delay + 0.1);
    }
    return base + (1 - base) * active;
  }

  @override
  bool shouldRepaint(_VrcPainter old) => true;
}
