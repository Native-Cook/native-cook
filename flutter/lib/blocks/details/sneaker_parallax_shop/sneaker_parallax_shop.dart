import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = SpsMotion;

/// The six shoe photos, loaded once.
abstract final class SpsPhotos {
  static final images = List<ui.Image?>.filled(6, null);
  static Future<void>? _loading;
  static bool get ready => images[5] != null;

  static Future<void> load() => _loading ??= () async {
    const names = ['red', 'yellow', 'gray', 'blue', 'olive', 'black'];
    for (var i = 0; i < names.length; i++) {
      final data = await rootBundle.load(
        'lib/blocks/details/sneaker_parallax_shop/assets/sneaker_${names[i]}.webp',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[i] = (await codec.getNextFrame()).image;
      codec.dispose();
    }
  }();
}

/// A shoe stays in one layer as its catalog surface becomes a curved detail header: swipe the
/// cards sideways, tap one to open it, drag the page down to put it back.
class SneakerParallaxShop extends StatefulWidget {
  const SneakerParallaxShop({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = SpsMotion.loop;

  /// Swipes to the third shoe, opens it, closes it and swipes back.
  final bool autoPlay;

  /// Freezes the loop at this many seconds (`% loop`).
  final double? previewTime;

  @override
  State<SneakerParallaxShop> createState() => SneakerParallaxShopState();
}

class SneakerParallaxShopState extends State<SneakerParallaxShop>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  double _epoch = 0;

  // The hand: a spring from one frame to another, then the way back to the loop.
  SpsFrame? _manualFrom;
  SpsFrame _manualTarget = const SpsFrame();
  double _eventAt = 0, _eventDuration = .42, _lastTouch = 0;
  bool _held = false;
  SpsFrame _panOrigin = const SpsFrame();

  // The page's own state.
  bool favorite = false, added = false, more = false;
  int sizeIndex = 3, filter = 0, colorway = 0;
  int _reducedDetail = 2;
  bool _reducedExpanded = true;

  // Touch.
  int? _pointer;
  Offset _down = Offset.zero;
  bool _panning = false;
  VelocityTracker? _tracker;
  double _scale = 1, _top = 0;

  bool get _previewing => widget.previewTime != null;

  /// The frame shown now.
  SpsFrame get frame {
    if (reducedMotion && !_previewing) {
      return SpsFrame(
        q: _reducedDetail.toDouble(),
        e: _reducedExpanded ? 1 : 0,
        detail: _reducedDetail,
      );
    }
    final from = _manualFrom;
    if (from != null) {
      final u = _eventDuration == 0
          ? 1.0
          : _M.spring((now - _eventAt) / _eventDuration);
      final current = from.mixed(_manualTarget, u);
      final recovery = (_held || !widget.autoPlay)
          ? 0.0
          : _M.smooth((now - _lastTouch - 2) / .55);
      return SpsFrame(
        q: current.q * (1 - recovery),
        e: current.e * (1 - recovery),
        detail: current.detail,
      );
    }
    final t = widget.previewTime;
    return _M.automatic(t ?? (widget.autoPlay ? now - _epoch : 0));
  }

  @override
  bool get moving {
    if (_previewing || reducedMotion) return false;
    if (_manualFrom == null) return widget.autoPlay;
    if (_held) return true;
    return widget.autoPlay || now - _eventAt < _eventDuration + .02;
  }

  @override
  void initState() {
    super.initState();
    if (!SpsPhotos.ready) {
      SpsPhotos.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void onTick(double now, double dt) {
    if (_manualFrom != null &&
        !_held &&
        widget.autoPlay &&
        now - _lastTouch >= 2.55)
      _reset();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SneakerParallaxShop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime)
      _reset();
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    _held = false;
    _manualFrom = null;
    _epoch = now;
    favorite = false;
    sizeIndex = 3;
    filter = 0;
    added = false;
    more = false;
    colorway = 0;
    _reducedDetail = 2;
    _reducedExpanded = true;
  }

  void _interact(SpsFrame target, {double duration = .42}) {
    final current = frame;
    if (reducedMotion) {
      _reducedDetail = math.min(
        2,
        math.max(0, target.e > .5 ? target.detail : target.q.round()),
      );
      _reducedExpanded = target.e > .5;
    }
    _held = false;
    _manualFrom = current;
    _manualTarget = target;
    _eventAt = now;
    _eventDuration = duration;
    _lastTouch = now;
    _repaint.value++;
    wake();
  }

  void _touchControl() => _interact(frame, duration: 0);

  void _open(int index) {
    final i = math.min(2, math.max(0, index));
    if (i != frame.detail) {
      colorway = 0;
      favorite = false;
      more = false;
      added = false;
    }
    _reducedDetail = i;
    _interact(SpsFrame(q: i.toDouble(), e: 1, detail: i), duration: .55);
    if (!reducedMotion) HapticFeedback.lightImpact();
  }

  void _adjacent(int direction) {
    final f = frame;
    final index = (f.q.round() + direction + 3) % 3;
    if (reducedMotion) _reducedDetail = index;
    _interact(SpsFrame(q: index.toDouble(), e: f.e, detail: index));
  }

  Offset _design(Offset p) => Offset(p.dx / _scale, (p.dy - _top) / _scale);

  void _pointerDown(PointerDownEvent e) {
    if (_previewing || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _panning = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    if (!_panning && (d.distance < 6 || reducedMotion)) return;
    if (!_panning) {
      _panning = true;
      final current = frame;
      _panOrigin = current;
      _manualFrom = current;
      _manualTarget = current;
      _held = true;
    }
    final dx = d.dx / _scale, dy = d.dy / _scale;
    var q = _panOrigin.q, ee = _panOrigin.e;
    if (_panOrigin.e > .5 && dy.abs() > dx.abs()) {
      ee = _M.clamp(_panOrigin.e - dy / 280);
    } else if (_panOrigin.e < .5) {
      final proposed = _panOrigin.q - dx / 349;
      final edge = _M.clamp(proposed, 0, 2);
      final over = (proposed - edge) * 349;
      q = edge + (over / (1 + over.abs() / 120)) / 349;
    }
    _manualTarget = SpsFrame(q: q, e: ee, detail: _panOrigin.detail);
    _eventDuration = 0;
    _eventAt = now;
    _lastTouch = now;
    _repaint.value++;
    wake();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      _panning = false;
      final v = _tracker!.getVelocity().pixelsPerSecond;
      // SwiftUI's predicted end translation is about a quarter second of the release velocity.
      final projected = v.dx * .25 / _scale * .18;
      _settle(projected, (e.localPosition.dy - _down.dy) / _scale);
    } else if (e is PointerUpEvent) {
      _tap(_design(e.localPosition));
    }
  }

  void _settle(double projected, double vertical) {
    if (!_held) return;
    var f = _manualTarget;
    if (_panOrigin.e > .5) {
      f = SpsFrame(
        q: f.detail.toDouble(),
        e: vertical > 80 ? 0 : 1,
        detail: f.detail,
      );
    } else {
      f = SpsFrame(
        q: _M.clamp((f.q - projected / 349).roundToDouble(), 0, 2),
        e: f.e,
        detail: f.detail,
      );
    }
    final changed =
        f.q.round() != _panOrigin.q.round() ||
        (f.e > .5) != (_panOrigin.e > .5);
    _interact(f);
    if (changed) HapticFeedback.lightImpact();
  }

  void _tap(Offset p) {
    final f = frame;
    bool at(double cx, double cy, double w, double h) =>
        (p.dx - cx).abs() <= w / 2 && (p.dy - cy).abs() <= h / 2;
    // The navigation.
    if (at(26, 76, 44, 44)) {
      if (f.e > .5)
        _interact(SpsFrame(q: f.detail.toDouble(), e: 0, detail: f.detail));
      return;
    }
    if (at(360, 76, 44, 44)) {
      if (f.e > .5) {
        favorite = !favorite;
        _touchControl();
      } else {
        filter = (filter + 1) % 5;
        _interact(SpsFrame(q: (filter % 3).toDouble()));
      }
      return;
    }
    if (f.e < .05) {
      var x = 15.0;
      for (var i = 0; i < SpsLayout.chipWidths.length; i++) {
        final w = SpsLayout.chipWidths[i];
        if (p.dx >= x && p.dx <= x + w && p.dy >= 140 && p.dy <= 184) {
          filter = i;
          _interact(SpsFrame(q: (i % 3).toDouble()));
          return;
        }
        x += w + 9;
      }
      for (var index = 2; index >= 0; index--) {
        final panelX = 18 + 349 * (index - f.q);
        if (at(panelX + 141, 367.5, 282, 325)) {
          if ((f.q - index).abs() < .05) {
            _open(index);
          } else {
            _interact(SpsFrame(q: index.toDouble()));
          }
          return;
        }
      }
      return;
    }
    if (f.e <= .96) return;
    if (at(346, 431, 50, 44)) {
      more = !more;
      _touchControl();
      return;
    }
    for (var slot = 0; slot < 3; slot++) {
      if (at(22 + 44 + slot * 99, 469 + 38.5, 88, 77)) {
        colorway = slot;
        _touchControl();
        return;
      }
    }
    for (var i = 0; i < 8; i++) {
      if (i == 5 || i == 7) continue;
      if (at(63.5 + (i % 4) * 90.5, 649 + (i ~/ 4) * 62, 73, 44)) {
        sizeIndex = i;
        _touchControl();
        return;
      }
    }
    if (at(199, 804.5, 344, 49)) {
      added = true;
      _touchControl();
      if (!reducedMotion) HapticFeedback.lightImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _scale = size.width / 393;
        _top = math.max(0, (size.height - 852 * _scale) / 2);
        return Semantics(
          container: true,
          label: 'Shoes, a catalog of three sneakers',
          hint: 'Swipe the cards sideways; tap one to open its details',
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Next shoe'): () => _adjacent(1),
            const CustomSemanticsAction(label: 'Previous shoe'): () =>
                _adjacent(-1),
            const CustomSemanticsAction(label: 'Open product details'): () =>
                _open(frame.q.round()),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              if (_panning) {
                _panning = false;
                _settle(0, 0);
              }
            },
            child: CustomPaint(
              size: size,
              painter: _Painter(this),
              isComplex: true,
            ),
          ),
        );
      },
    );
  }
}

// MARK: drawing

final _ink = rgb(0x202A33);
final _muted = rgb(0xA5A09D);
const _white = Color(0xFFFFFFFF);

TextStyle _sys(
  double size,
  Color color, {
  FontWeight? weight,
  double kerning = 0,
  double? line,
}) =>
    typeStyle(size, color, weight: weight, kerning: kerning, lineHeight: line);

/// Text in a frame whose centre is ([cx], [cy]): [align] 0 left, .5 centre, 1 right.
void _text(
  Canvas canvas,
  TextPainter p,
  double cx,
  double cy,
  double w,
  double h, {
  double align = 0,
}) {
  final left = cx - w / 2 + (w - p.width) * align;
  p.paint(canvas, Offset(left, cy - p.height / 2));
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._repaint);
  final SneakerParallaxShopState state;

  static final _paint = Paint()..filterQuality = FilterQuality.medium;
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _surface = Path();
  static final _blur12 = MaskFilter.blur(BlurStyle.normal, 12);
  static final _blur3 = MaskFilter.blur(BlurStyle.normal, 3);
  static final _heart = Path()
    ..moveTo(0, 8.5)
    ..cubicTo(-7.5, 3.3, -9.4, -.7, -9.4, -3.7)
    ..cubicTo(-9.4, -6.6, -7.2, -8.5, -4.7, -8.5)
    ..cubicTo(-2.7, -8.5, -1, -7.4, 0, -5.7)
    ..cubicTo(1, -7.4, 2.7, -8.5, 4.7, -8.5)
    ..cubicTo(7.2, -8.5, 9.4, -6.6, 9.4, -3.7)
    ..cubicTo(9.4, -.7, 7.5, 3.3, 0, 8.5)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _paint..color = rgb(0xF7F0EE));
    if (!SpsPhotos.ready) return;
    final s = state._scale;
    canvas
      ..save()
      ..translate(0, state._top)
      ..scale(s)
      ..clipRect(const Rect.fromLTWH(0, 0, 393, 852));
    final f = state.frame;
    paintGroup(
      canvas,
      const Rect.fromLTWH(0, 0, 393, 852),
      1 - f.e,
      () => _catalog(canvas),
    );
    for (var k = 0; k < 3; k++) {
      final index = k < 2
          ? [0, 1, 2].where((i) => i != f.detail).elementAt(k)
          : f.detail;
      _hero(canvas, f, index);
    }
    final details = _M.smooth((f.e - .35) / .65);
    if (details > .001) {
      canvas
        ..save()
        ..translate(0, 12 * (1 - details));
      paintGroup(
        canvas,
        const Rect.fromLTWH(0, 300, 393, 552),
        details,
        () => _details(canvas, f),
      );
      canvas.restore();
    }
    _navigation(canvas, f);
    canvas.restore();
  }

  void _image(
    Canvas canvas,
    int index,
    Rect box, {
    double rotation = 0,
    double opacity = 1,
  }) {
    final image = SpsPhotos.images[index];
    if (image == null || opacity <= .001) return;
    final w = image.width.toDouble(), h = image.height.toDouble();
    final k = math.min(box.width / w, box.height / h);
    final c = box.center;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(rotation * math.pi / 180)
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, w, h),
        Rect.fromCenter(center: Offset.zero, width: w * k, height: h * k),
        _paint..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0)),
      )
      ..restore();
  }

  void _catalog(Canvas canvas) {
    _text(
      canvas,
      textPainter('Shoes', _sys(27, _ink, weight: FontWeight.w600)),
      194,
      113,
      360,
      34,
    );
    var x = 15.0;
    for (var i = 0; i < SpsLayout.chipWidths.length; i++) {
      final w = SpsLayout.chipWidths[i];
      final chip = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, 145, w, 34),
        const Radius.circular(17),
      );
      final on = state.filter == i;
      if (on) {
        canvas.drawRRect(chip, _paint..color = _ink);
      } else {
        canvas.drawRRect(
          chip,
          _stroke
            ..strokeWidth = 1
            ..color = rgb(0xE5DFDC),
        );
      }
      final label = textPainter(
        SpsLayout.chips[i],
        _sys(14, on ? _white : _muted, weight: FontWeight.w500),
      );
      _text(canvas, label, x + w / 2, 162, w, 34, align: .5);
      x += w + 9;
    }
    _text(
      canvas,
      textPainter('243 OPTIONS', _sys(12, _muted, kerning: 1)),
      78,
      590,
      0,
      0,
      align: .5,
    );
    _image(
      canvas,
      2,
      Rect.fromCenter(center: const Offset(85.5, 665), width: 131, height: 90),
    );
    _image(
      canvas,
      3,
      Rect.fromCenter(center: const Offset(85.5, 780), width: 131, height: 90),
    );
    final title = _sys(17, _ink, weight: FontWeight.w500, line: 21.3);
    textPainter(
      'Cinder Pace\nLow Runner',
      title,
    ).paint(canvas, const Offset(182, 636));
    _text(
      canvas,
      textPainter('₹12,797', _sys(14, _muted)),
      277.5,
      692.5,
      191,
      19,
    );
    _text(
      canvas,
      textPainter('Lowtide Mesh', _sys(17, _ink, weight: FontWeight.w500)),
      277.5,
      763,
      191,
      24,
    );
    _text(
      canvas,
      textPainter('₹9,995', _sys(14, _muted)),
      277.5,
      787.5,
      191,
      19,
    );
  }

  void _surfacePath(double x, double e) {
    final fast = _M.clamp(2.29 * e);
    final px = x * (1 - fast),
        y = 205 - 473.9 * e,
        w = 282 + 111 * fast,
        r = 19 * (1 - fast);
    final right = 530 * (1 - e) + 240 * e, left = 530 * (1 - e) + 125 * e;
    _surface
      ..reset()
      ..moveTo(px + r, y)
      ..lineTo(px + w - r, y)
      ..quadraticBezierTo(px + w, y, px + w, y + r)
      ..lineTo(px + w, right - r)
      ..quadraticBezierTo(px + w, right, px + w - r, right)
      ..cubicTo(
        (px + w * .72) * (1 - e) + 289 * e,
        530 * (1 - e) + 300 * e,
        (px + w * .25) * (1 - e) + 103 * e,
        530 * (1 - e) + 287 * e,
        px + r,
        left,
      )
      ..quadraticBezierTo(px, left, px, left - r)
      ..lineTo(px, y + r)
      ..quadraticBezierTo(px, y, px + r, y)
      ..close();
  }

  void _hero(Canvas canvas, SpsFrame f, int index) {
    final expanded = index == f.detail ? f.e : 0.0;
    final alpha = index == f.detail ? 1.0 : 1 - f.e;
    if (alpha <= .001) return;
    final shift = 349 * (index - f.q);
    final panelX = 18 + shift;
    _surfacePath(panelX, expanded);
    canvas.drawPath(
      _surface,
      _paint..color = rgb(SpsLayout.colors[index], alpha),
    );

    final textAlpha = (1 - expanded) * alpha;
    if (textAlpha > .001) {
      final x = 45 + shift;
      final y = 233 - 191 * expanded;
      paintGroup(canvas, Rect.fromLTWH(x - 2, y - 2, 244, 184), textAlpha, () {
        final name = textPainter(
          SpsLayout.names[index],
          _sys(25, _white, weight: FontWeight.w600),
        );
        name.paint(canvas, Offset(x, y + (31 - name.height) / 2));
        final price = textPainter(
          SpsLayout.prices[index],
          _sys(19, rgb(0xFFFFFF, .64)),
        );
        price.paint(canvas, Offset(x, y + 36 + (25 - price.height) / 2));
        canvas.drawRect(
          Rect.fromLTWH(x, y + 68, .7, 179),
          _paint..color = rgb(0xFFFFFF, .22),
        );
      });
    }

    final shoeX = 72 + shift * .84;
    final base = SpsLayout.catalogCenters[index],
        target = SpsLayout.detailCenters[index];
    final centerX =
        (base.dx + shift * .84) * (1 - expanded) + target.dx * expanded;
    final centerY = base.dy * (1 - expanded) + target.dy * expanded;
    final imageSize =
        SpsLayout.catalogSizes[index] +
        (294.57 - SpsLayout.catalogSizes[index]) * expanded;
    final shadow = Offset(
      (shoeX + 163) * (1 - expanded) + 183 * expanded,
      504 * (1 - expanded) + 246 * expanded,
    );
    canvas
      ..drawOval(
        Rect.fromCenter(center: shadow, width: 188, height: 24),
        _paint
          ..color = rgb(0x3C3330, .15 * alpha)
          ..maskFilter = _blur12,
      )
      ..drawOval(
        Rect.fromCenter(center: shadow, width: 148, height: 8),
        _paint
          ..color = rgb(0x3C3330, .16 * alpha)
          ..maskFilter = _blur3,
      );
    _paint.maskFilter = null;
    final angle =
        (SpsLayout.catalogAngles[index] + 11 * math.sin(math.pi * f.q)) *
            (1 - expanded) +
        SpsLayout.detailAngles[index] * expanded;
    final box = Rect.fromCenter(
      center: Offset(centerX, centerY),
      width: imageSize,
      height: imageSize,
    );
    final colorway = state._previewing ? 0 : state.colorway;
    final swap = index == f.detail && colorway > 0;
    _image(
      canvas,
      index,
      box,
      rotation: angle,
      opacity: alpha * (swap ? 1 - expanded : 1),
    );
    if (swap)
      _image(
        canvas,
        colorway + 3,
        box,
        rotation: angle,
        opacity: alpha * expanded,
      );
  }

  void _details(Canvas canvas, SpsFrame f) {
    final item = math.min(2, math.max(0, f.detail));
    _text(
      canvas,
      textPainter(
        SpsLayout.names[item],
        _sys(24, _ink, weight: FontWeight.w700),
      ),
      144.5,
      340.5,
      235,
      31,
    );
    _text(
      canvas,
      textPainter(
        SpsLayout.prices[item],
        _sys(18, _ink, weight: FontWeight.w600),
      ),
      331.5,
      341.5,
      79,
      25,
      align: 1,
    );
    textPainter(
      'Built for the moments that move you most.\nLight on your feet, ready for every turn.\nSoft landings. A little more possibility.',
      _sys(16.5, _muted, line: 23.2),
    ).paint(canvas, const Offset(27, 372));
    final more = !state._previewing && state.more;
    _text(
      canvas,
      textPainter(
        more ? 'LESS' : 'MORE',
        _sys(11, _ink, weight: FontWeight.w600),
      ),
      346,
      431,
      0,
      0,
      align: .5,
    );
    if (more) {
      _text(
        canvas,
        textPainter('Choose your pace. Make it yours.', _sys(13, _muted)),
        160,
        452,
        0,
        0,
        align: .5,
      );
    }
    final colorway = state._previewing ? 0 : state.colorway;
    for (var slot = 0; slot < 3; slot++) {
      final box = Rect.fromLTWH(22 + slot * 99, 469, 88, 77);
      _image(
        canvas,
        slot == 0 ? item : slot + 3,
        box,
        rotation: slot == 0 ? SpsLayout.detailAngles[item] : 0,
      );
      if (colorway == slot) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(18)),
          _stroke
            ..strokeWidth = 1.6
            ..color = _ink,
        );
      }
    }
    _text(
      canvas,
      textPainter('Select Size', _sys(16, _ink, weight: FontWeight.w600)),
      127,
      602,
      200,
      24,
    );
    final size = state._previewing ? 3 : state.sizeIndex;
    for (var i = 0; i < 8; i++) {
      final disabled = i == 5 || i == 7;
      final c = Offset(63.5 + (i % 4) * 90.5, 649 + (i ~/ 4) * 62.0);
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: 73, height: 42),
        const Radius.circular(9),
      );
      canvas.drawRRect(rect, _paint..color = rgb(0xFFFCFA));
      if (size == i) {
        canvas.drawRRect(
          rect,
          _stroke
            ..strokeWidth = 1.5
            ..color = _ink,
        );
      }
      _text(
        canvas,
        textPainter(
          'UK ${i + 6}',
          _sys(14, _ink.withValues(alpha: disabled ? .3 : 1)),
        ),
        c.dx,
        c.dy,
        0,
        0,
        align: .5,
      );
    }
    final bag = RRect.fromRectAndRadius(
      Rect.fromCenter(center: const Offset(199, 804.5), width: 344, height: 49),
      const Radius.circular(13),
    );
    canvas.drawRRect(bag, _paint..color = _ink);
    final added = !state._previewing && state.added;
    _text(
      canvas,
      textPainter(
        added ? 'Added to Bag' : 'Add to Bag',
        _sys(16, _white, weight: FontWeight.w500),
      ),
      199,
      804.5,
      0,
      0,
      align: .5,
    );
  }

  void _navigation(Canvas canvas, SpsFrame f) {
    final tint = f.e > .5 ? _white : _ink;
    _stroke
      ..strokeWidth = 1.3
      ..color = tint;
    // arrow.left, light.
    canvas
      ..save()
      ..translate(26, 76)
      ..drawLine(const Offset(-8.5, 0), const Offset(8.5, 0), _stroke)
      ..drawPath(
        Path()
          ..moveTo(-1.6, -7.2)
          ..lineTo(-8.6, 0)
          ..lineTo(-1.6, 7.2),
        _stroke,
      )
      ..restore()
      ..save()
      ..translate(360, 76);
    if (f.e > .5) {
      final fav = !state._previewing && state.favorite;
      if (fav) canvas.drawPath(_heart, _paint..color = tint);
      canvas.drawPath(_heart, _stroke);
    } else {
      canvas
        ..drawCircle(const Offset(-1.6, -1.6), 6.9, _stroke)
        ..drawLine(const Offset(3.5, 3.5), const Offset(8.3, 8.3), _stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
