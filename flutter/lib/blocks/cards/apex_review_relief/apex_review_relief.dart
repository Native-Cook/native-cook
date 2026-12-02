import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ApexReviewReliefMotion;

/// A race journal card for "Ember Coast": three lacquer slabs lift into a circuit relief with a
/// gold rating badge above them, then settle; dragging the relief sideways lifts it by hand, and
/// five stars record a local rating. With [autoPlay] it lifts and settles on an 8-second loop.
class ApexReviewRelief extends StatefulWidget {
  const ApexReviewRelief({super.key, this.autoPlay = true, this.previewTime});

  static const loop = ApexReviewReliefMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<ApexReviewRelief> createState() => ApexReviewReliefState();
}

/// The design frame (393 × 760 points) the SwiftUI column is laid out in, then scaled into the
/// safe area. Heights are the system font's line boxes (1.193 em).
abstract final class ApexReviewReliefLayout {
  static const width = 393.0, height = 760.0;
  static double _lh(double size) => size * 1.193;

  static const header = Rect.fromLTWH(30, 0, 333, 44);
  static final titleTop = 44.0 + 18;
  static final subtitleTop = titleTop + _lh(34) + 9;
  static final reliefTop = subtitleTop + _lh(11);
  static final relief = Rect.fromLTWH(30, reliefTop, 333, 315);
  static final scoreTop = relief.bottom;
  static final scoreH = _lh(48);
  static final lineTop = scoreTop + scoreH + 5;
  static final metricsTop = lineTop + _lh(14) + 28;
  static final metricsH = _lh(24) + 5 + _lh(9);
  static final starsTop = metricsTop + metricsH + 28;
  static final stars = Rect.fromLTWH(196.5 - 154, starsTop, 308, 66);
  static final ratingTop = stars.bottom + 12;
  static final footTop = height - 15 - _lh(12);

  /// The star buttons, 44 × 54 each, 11 apart inside the capsule.
  static Rect star(int i) =>
      Rect.fromLTWH(stars.left + 22 + i * 55.0, stars.top + 6, 44, 54);
}

class ApexReviewReliefState extends State<ApexReviewRelief>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  double _loopTime = 0;
  double? _manual;
  bool _touching = false;
  double _release = 0, _dragStart = 0;
  int rating = 4;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _onRelief = false;
  int _star = -1;
  Offset _origin = Offset.zero;
  double _scale = 1;

  bool get _previewing => widget.previewTime != null;

  /// The relief's lift, 0 (flat) ... 1 (fully lifted), on this frame.
  double get pose {
    if (reducedMotion) return _M.reducedPose;
    final preview = widget.previewTime;
    if (preview != null) return _M.pose(preview % _M.loop);
    final manual = _manual;
    if (manual != null) {
      return _touching ? manual : _M.released(manual, now - _release);
    }
    return widget.autoPlay ? _M.pose(_loopTime) : 0;
  }

  @override
  bool get moving =>
      !_previewing &&
      !reducedMotion &&
      (_manual == null ? widget.autoPlay : !_touching);

  @override
  void initState() {
    super.initState();
    // The layout exists from the first build; wake once it is on screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void onTick(double now, double dt) {
    if (_manual == null) {
      if (widget.autoPlay) _loopTime = (_loopTime + dt) % _M.loop;
    } else if (!_touching && now - _release >= _M.hold + _M.settle) {
      _manual = null;
      _loopTime = 0;
    }
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _manual = null;
    _touching = false;
    _loopTime = 0;
    _frame.value++;
  }

  @override
  void didUpdateWidget(ApexReviewRelief oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  Offset _design(Offset p) => (p - _origin) / _scale;

  void _pointerDown(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    _pointer = event.pointer;
    final p = _design(event.localPosition);
    _down = p;
    _onRelief = ApexReviewReliefLayout.relief.contains(p);
    _star = -1;
    for (var i = 0; i < 5; i++) {
      if (ApexReviewReliefLayout.star(i).contains(p)) _star = i;
    }
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer || !_onRelief) return;
    final p = _design(event.localPosition);
    final dx = p.dx - _down.dx;
    if (!_touching) {
      if ((p - _down).distance < 1) return;
      _dragStart = pose;
      _touching = true;
      HapticFeedback.lightImpact();
    }
    _manual = (_dragStart + dx / _M.dragSpan).clamp(0.0, 1.0);
    _frame.value++;
  }

  void _pointerUp(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_touching) {
      _touching = false;
      _release = now;
    } else if (_star >= 0 &&
        event is PointerUpEvent &&
        ApexReviewReliefLayout.star(
          _star,
        ).contains(_design(event.localPosition))) {
      rate(_star + 1);
    }
    _frame.value++;
    wake();
  }

  /// A star's action: records [stars] and holds the relief where it is for the quiet period.
  void rate(int stars) {
    final current = pose;
    setState(() => rating = stars);
    _manual = current;
    _touching = false;
    _release = now;
    HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _lift(bool up) {
    if (_previewing) return;
    _manual = up ? 1 : 0;
    _touching = false;
    _release = now;
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final w = size.width - padding.horizontal;
        final h = size.height - padding.vertical;
        _scale = math.min(
          w / ApexReviewReliefLayout.width,
          h / ApexReviewReliefLayout.height,
        );
        _origin = Offset(
          padding.left + (w - ApexReviewReliefLayout.width * _scale) / 2,
          padding.top + (h - ApexReviewReliefLayout.height * _scale) / 2,
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _pointerDown,
          onPointerMove: _pointerMove,
          onPointerUp: _pointerUp,
          onPointerCancel: _pointerUp,
          child: CustomPaint(
            size: size,
            painter: _Painter(this, _origin, _scale, rating),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }
}

const _cream = 0xFFF1EA, _gold = 0xFFC66D;

class _Painter extends CustomPainter {
  _Painter(this.state, this.origin, this.scale, this.rating)
    : super(repaint: state._frame);
  final ApexReviewReliefState state;
  final Offset origin;
  final double scale;
  final int rating;

  static final _background = Paint();
  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _shadowTight = Paint()
    ..color = rgb(0, .25)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
  static final _shadowWide = Paint()
    ..color = rgb(0, .25)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _badgeShadow = Paint()
    ..color = rgb(0, .3)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  static final _glow = Paint()
    ..color = rgb(0xFF4C50, .25)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40);
  static final _slabShader = ui.Gradient.linear(
    const Offset(-112.5, -112.5),
    const Offset(112.5, 112.5),
    [rgb(0xC52739), rgb(0x651421)],
  );
  static final _badgeShader = ui.Gradient.linear(
    const Offset(0, -14),
    const Offset(0, 14),
    [rgb(0xD9394C), rgb(0x670F23)],
  );
  static final _circuitPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 17
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _circuitShadow = Paint()
    ..color = rgb(0, .35)
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 3.5,
      sigmaY: 3.5,
      tileMode: TileMode.decal,
    );
  Size? _backgroundSize;

  static final Path circuit = () {
    const points = [
      (.05, .82), (.28, .12), (.48, .12), (.45, .43), (.70, .31), (.77, .08), //
      (.93, .24), (.84, .62), (.56, .68), (.39, .9),
    ];
    final path = Path()..moveTo(points[0].$1 * 145, points[0].$2 * 100);
    for (final (x, y) in points.skip(1)) {
      path.lineTo(x * 145, y * 100);
    }
    return path..close();
  }();

  /// SF Symbol `star.fill` at 1 pt of font size, centred on the origin.
  static final Path star = () {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? .52 : .25;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(r * math.cos(a), r * math.sin(a) + .03);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }();

  /// SF Symbol `laurel.leading` (30 pt) in a 16 × 32 box, after the Kotlin drawing.
  static final Path laurel = () {
    final path = Path()
      ..moveTo(14, 30)
      ..quadraticBezierTo(1, 19, 9, 2)
      ..quadraticBezierTo(1.6, 19.4, 13.6, 30.6)
      ..close();
    for (var i = 0; i < 5; i++) {
      final left = Offset(5 + i * .9, 6 + i * 4.8);
      final right = Offset(10 + i * .3, 4 + i * 4.8);
      final leaf = Path()
        ..addOval(Rect.fromCenter(center: Offset.zero, width: 3.6, height: 7));
      path.addPath(
        leaf,
        Offset.zero,
        matrix4: (Matrix4.translationValues(
          left.dx,
          left.dy,
          0,
        )..multiply(Matrix4.rotationZ(-42 * math.pi / 180))).storage,
      );
      final leaf2 = Path()
        ..addOval(
          Rect.fromCenter(center: Offset.zero, width: 3.2, height: 6.4),
        );
      path.addPath(
        leaf2,
        Offset.zero,
        matrix4: (Matrix4.translationValues(
          right.dx,
          right.dy,
          0,
        )..multiply(Matrix4.rotationZ(36 * math.pi / 180))).storage,
      );
    }
    return path;
  }();

  /// SF Symbol `flag.checkered` (15 pt) in a 16 × 15 box: a pole and a chequered flag.
  static final Path flagCloth = Path()
    ..moveTo(2.4, 1.6)
    ..cubicTo(6, -.2, 9, 3.4, 14.4, 1.6)
    ..lineTo(14.4, 9.4)
    ..cubicTo(9, 11.2, 6, 7.6, 2.4, 9.4)
    ..close();
  static final Path flagChecks = () {
    final path = Path();
    for (var col = 0; col < 4; col++) {
      for (var row = 0; row < 2; row++) {
        if ((col + row).isOdd) continue;
        path.addRect(Rect.fromLTWH(2.4 + col * 3, 1 + row * 4.2, 3, 4.2));
      }
    }
    return path;
  }();

  TextStyle _style(
    double size,
    double alpha, {
    FontWeight? weight,
    double kerning = 0,
    int color = _cream,
    bool mono = false,
  }) {
    final style = typeStyle(
      size,
      rgb(color, alpha),
      weight: weight,
      kerning: kerning,
      family: mono ? '.AppleSystemUIFontMonospaced' : null,
    );
    return mono
        ? style.copyWith(fontFamilyFallback: ['Menlo', systemFamily(size)])
        : style;
  }

  /// [text] centred vertically in the line box at [top] of [height], anchored at [x].
  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double top,
    double height, {
    double anchor = .5,
  }) {
    final painter = textPainter(text, style);
    // Tracking trails the last glyph as in SwiftUI; centre the visible run.
    final width = painter.width - (anchor == .5 ? style.letterSpacing ?? 0 : 0);
    painter.paint(
      canvas,
      Offset(x - anchor * width, top + (height - painter.height) / 2),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_backgroundSize != size) {
      _backgroundSize = size;
      _background.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        [rgb(0xB91529), rgb(0x390911), rgb(0x100B10), rgb(0x100B10)],
        [0, .45, .8, 1],
      );
    }
    canvas.drawRect(Offset.zero & size, _background);
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    final p = state.pose;
    _chrome(canvas);
    _relief(canvas, p);
    canvas.restore();
  }

  void _chrome(Canvas canvas) {
    const l = ApexReviewReliefLayout.header;
    // Header: flag, label, the round number.
    canvas
      ..save()
      ..translate(l.left, l.center.dy - 7.5);
    _fill.color = rgb(_cream);
    _stroke
      ..color = rgb(_cream)
      ..strokeWidth = 1.4;
    canvas.drawLine(const Offset(2.4, 1), const Offset(2.4, 15), _stroke);
    _stroke.strokeWidth = 1;
    canvas.drawPath(flagCloth, _stroke);
    canvas
      ..save()
      ..clipPath(flagCloth);
    canvas.drawPath(flagChecks, _fill);
    canvas
      ..restore()
      ..restore();
    _text(
      canvas,
      'APEX / RACE JOURNAL',
      _style(11, 1, weight: FontWeight.w600, kerning: 2),
      l.left + 16 + 8,
      l.top,
      l.height,
      anchor: 0,
    );
    _text(
      canvas,
      '08',
      _style(13, 1, mono: true),
      l.right,
      l.top,
      l.height,
      anchor: 1,
    );

    _text(
      canvas,
      'Ember Coast',
      _style(34, 1, weight: FontWeight.bold),
      196.5,
      ApexReviewReliefLayout.titleTop,
      34 * 1.193,
    );
    _text(
      canvas,
      'ROUND 08  ·  SUNDAY SESSION',
      _style(11, .65, weight: FontWeight.w500, kerning: 1.7),
      196.5,
      ApexReviewReliefLayout.subtitleTop,
      11 * 1.193,
    );

    // The score between two laurels.
    final scoreTop = ApexReviewReliefLayout.scoreTop;
    final scoreH = ApexReviewReliefLayout.scoreH;
    final score = textPainter('4.8', _style(48, 1, weight: FontWeight.w600));
    final scoreX = 196.5 - score.width / 2;
    score.paint(canvas, Offset(scoreX, scoreTop + (scoreH - score.height) / 2));
    _fill.color = rgb(_gold);
    final laurelY = scoreTop + scoreH / 2 - 16;
    canvas
      ..save()
      ..translate(scoreX - 15 - 16, laurelY)
      ..drawPath(laurel, _fill)
      ..restore()
      ..save()
      ..translate(scoreX + score.width + 15 + 16, laurelY)
      ..scale(-1, 1)
      ..drawPath(laurel, _fill)
      ..restore();
    _text(
      canvas,
      'A weekend worth remembering.',
      _style(14, .65),
      196.5,
      ApexReviewReliefLayout.lineTop,
      14 * 1.193,
    );

    // Metrics: three equal columns between hairlines.
    final top = ApexReviewReliefLayout.metricsTop;
    final columnW = (343 - 2 - 32) / 3;
    const metrics = [('129', 'RATINGS'), ('2.4k', 'REVIEWS'), ('08', 'ROUND')];
    for (var i = 0; i < 3; i++) {
      final x = 25 + i * (columnW + 17) + columnW / 2;
      _text(
        canvas,
        metrics[i].$1,
        _style(24, 1, weight: FontWeight.w500),
        x,
        top,
        24 * 1.193,
      );
      _text(
        canvas,
        metrics[i].$2,
        _style(9, .5, weight: FontWeight.w500, kerning: 1.6),
        x,
        top + 24 * 1.193 + 5,
        9 * 1.193,
      );
      if (i < 2) {
        _fill.color = rgb(_cream, .12);
        canvas.drawRect(
          Rect.fromLTWH(
            25 + columnW + 8 + i * (columnW + 17),
            top + ApexReviewReliefLayout.metricsH / 2 - 16,
            1,
            32,
          ),
          _fill,
        );
      }
    }

    // The rating capsule.
    final stars = ApexReviewReliefLayout.stars;
    final capsule = RRect.fromRectAndRadius(
      stars,
      Radius.circular(stars.height / 2),
    );
    _fill.color = rgb(0, .22);
    canvas.drawRRect(capsule, _fill);
    _stroke
      ..color = rgb(_cream, .12)
      ..strokeWidth = 1;
    canvas.drawRRect(capsule, _stroke);
    for (var i = 0; i < 5; i++) {
      _fill.color = i < rating ? rgb(_gold) : rgb(_cream, .16);
      final c = ApexReviewReliefLayout.star(i).center;
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..scale(26)
        ..drawPath(star, _fill)
        ..restore();
    }
    _text(
      canvas,
      'YOUR RATING  /  $rating OF 5',
      _style(10, .5, weight: FontWeight.w500, kerning: 2),
      196.5,
      ApexReviewReliefLayout.ratingTop,
      10 * 1.193,
    );
    _text(
      canvas,
      'Drag the circuit. Relive the race.',
      _style(12, .5),
      196.5,
      ApexReviewReliefLayout.footTop,
      12 * 1.193,
    );
  }

  static final _turnX = Matrix4.identity(), _turnY = Matrix4.identity();
  static final _rotation = Matrix4.identity(), _shift = Matrix4.identity();
  static final _slab = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: 225, height: 225),
    const Radius.circular(44),
  );
  static final _slabWide = _slab.shift(const Offset(0, 22));
  static final _slabTight = _slab.shift(const Offset(0, 2));
  static final _badge = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: 80, height: 28),
    const Radius.circular(12),
  );

  /// One SwiftUI `rotation3DEffect` about the relief's centre into [m], flattened (each is a 2D
  /// projection). [_rotation] holds the turn.
  static void _turn(Matrix4 m, Offset c) {
    _shift
      ..setIdentity()
      ..setEntry(3, 2, -.45 / 225);
    m
      ..setIdentity()
      ..setTranslationRaw(c.dx, c.dy, 0)
      ..multiply(_shift)
      ..multiply(_rotation);
    _shift
      ..setIdentity()
      ..setTranslationRaw(-c.dx, -c.dy, 0);
    m.multiply(_shift);
    for (var i = 0; i < 4; i++) {
      m.setEntry(2, i, 0);
      m.setEntry(i, 2, 0);
    }
    m.setEntry(2, 2, 1);
  }

  static void _drawAt(Canvas canvas, Path path, double dy, Paint paint) {
    canvas
      ..save()
      ..translate(0, dy)
      ..drawPath(path, paint)
      ..restore();
  }

  void _relief(Canvas canvas, double p) {
    final c = ApexReviewReliefLayout.relief.center;
    _rotation.setRotationX(p * 14 * math.pi / 180);
    _turn(_turnX, c);
    _rotation.setRotationY(-p * 18 * math.pi / 180);
    _turn(_turnY, c);
    _turnY.multiply(_turnX); // the x turn first, then the y turn
    canvas
      ..save()
      ..transform(_turnY.storage)
      ..translate(c.dx, c.dy);

    canvas.drawCircle(Offset.zero, 110, _glow);

    final angle = (-12 + p * 7) * math.pi / 180;
    for (var layer = 0; layer < 3; layer++) {
      final depth = 2.0 - layer;
      canvas
        ..save()
        ..rotate(angle)
        ..translate(depth * (8 + p * 9), depth * (11 + p * 8))
        ..drawRRect(_slabWide, _shadowWide)
        ..drawRRect(_slabTight, _shadowTight);
      _fill
        ..color = rgb(0)
        ..shader = _slabShader;
      canvas.drawRRect(_slab, _fill);
      _fill.shader = null;
      _stroke
        ..color = rgb(_cream, layer == 2 ? .18 : .07)
        ..strokeWidth = 1;
      canvas
        ..drawRRect(_slab, _stroke)
        ..restore();
    }

    // The circuit and its name: a 161-point column turned with the slabs, then lifted.
    canvas
      ..save()
      ..translate(-5, -6 - p * 9)
      ..rotate(angle)
      ..translate(-72.5, -80.5);
    final rise = 1.1 + p * 1.2;
    canvas.saveLayer(const Rect.fromLTWH(-40, -60, 225, 220), _circuitShadow);
    _circuitPaint.color = rgb(0);
    for (var step = 0; step < 9; step++) {
      _drawAt(canvas, circuit, 10 + p * 12 - step * rise, _circuitPaint);
    }
    canvas.restore();
    for (var step = 0; step < 9; step++) {
      _circuitPaint.color = step == 8 ? rgb(0xF04E59) : rgb(0x6A1023);
      _drawAt(canvas, circuit, -step * rise, _circuitPaint);
    }
    _stroke
      ..color = rgb(_cream, .25)
      ..strokeWidth = 1.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    _drawAt(canvas, circuit, -8.8 - p * 9.6, _stroke);
    _stroke
      ..strokeJoin = StrokeJoin.miter
      ..strokeCap = StrokeCap.butt;
    _text(
      canvas,
      'EMBER GP',
      _style(22, 1, weight: FontWeight.w900, color: 0xF2A1A6),
      72.5,
      112,
      22 * 1.193,
    );
    _text(
      canvas,
      'CIRCUIT NO. 08',
      _style(9, 1, weight: FontWeight.bold, kerning: 2, color: 0xE58A94),
      72.5,
      112 + 22 * 1.193 + 12,
      9 * 1.193,
    );
    canvas.restore();

    // The rating badge (sized as the recording shows it); its shadow falls 8 points straight down after the turn.
    final lift = -83 - p * 16, grow = 1 + p * .06;
    const tilt = -16 * math.pi / 180;
    canvas
      ..save()
      ..translate(96, lift + 8)
      ..scale(grow)
      ..rotate(tilt)
      ..drawRRect(_badge, _badgeShadow)
      ..restore()
      ..save()
      ..translate(96, lift)
      ..scale(grow)
      ..rotate(tilt);
    _fill
      ..color = rgb(0)
      ..shader = _badgeShader;
    canvas.drawRRect(_badge, _fill);
    _fill
      ..shader = null
      ..color = rgb(_gold);
    _stroke
      ..color = rgb(_cream, .18)
      ..strokeWidth = 1;
    canvas.drawRRect(_badge, _stroke);
    for (var i = 0; i < 5; i++) {
      canvas
        ..save()
        ..translate(-26 + i * 13, 0)
        ..scale(11.5)
        ..drawPath(star, _fill)
        ..restore();
    }
    canvas
      ..restore()
      ..restore();
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.origin != origin || old.scale != scale || old.rating != rating;

  @override
  bool shouldRebuildSemantics(_Painter old) => shouldRepaint(old);

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    Rect box(Rect r) => Rect.fromLTWH(
      origin.dx + r.left * scale,
      origin.dy + r.top * scale,
      r.width * scale,
      r.height * scale,
    );
    final lifted = state.pose > .5;
    return [
      CustomPainterSemantics(
        rect: box(ApexReviewReliefLayout.relief),
        properties: SemanticsProperties(
          label: 'Ember Coast circuit relief',
          hint: 'Drag right to lift the circuit',
          value: lifted ? 'Lifted' : 'Resting',
          increasedValue: 'Lifted',
          decreasedValue: 'Resting',
          textDirection: TextDirection.ltr,
          onIncrease: () => state._lift(true),
          onDecrease: () => state._lift(false),
        ),
      ),
      for (var i = 0; i < 5; i++)
        CustomPainterSemantics(
          rect: box(ApexReviewReliefLayout.star(i)),
          properties: SemanticsProperties(
            label: 'Rate ${i + 1} stars',
            button: true,
            selected: i + 1 == rating,
            textDirection: TextDirection.ltr,
            onTap: () => state.rate(i + 1),
          ),
        ),
    ];
  };
}
