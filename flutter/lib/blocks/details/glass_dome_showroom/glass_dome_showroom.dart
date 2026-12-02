import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlassDomeShowroomMotion;

/// One car of the invented Nuvra line-up, with the colour wash it brings to the screen.
class GlassDomeShowroomCar {
  const GlassDomeShowroomCar(
    this.model,
    this.trim,
    this.info,
    this.file,
    this.top,
    this.mid,
    this.bottom,
  );
  final String model, trim, info, file;
  final int top, mid, bottom;
}

abstract final class GlassDomeShowroomArt {
  static const cars = [
    GlassDomeShowroomCar(
      'Kite 3',
      'Spark',
      '268 mi range · from \$219/mo',
      'cobalt',
      0x5A93DA,
      0x2B5FAA,
      0x0D2246,
    ),
    GlassDomeShowroomCar(
      'Torva',
      'Line',
      '301 mi range · from \$259/mo',
      'red',
      0xCF4A57,
      0x9C1D2C,
      0x36060D,
    ),
    GlassDomeShowroomCar(
      'Orla 4',
      'Pro',
      '322 mi range · from \$289/mo',
      'aqua',
      0x3DB8CF,
      0x14879E,
      0x063A47,
    ),
    GlassDomeShowroomCar(
      'Nimbus',
      'Lux Pro',
      '347 mi range · from \$339/mo',
      'pearl',
      0xA8B3BE,
      0x75818E,
      0x252C34,
    ),
    GlassDomeShowroomCar(
      'Zest',
      'Sport',
      '244 mi range · from \$199/mo',
      'lime',
      0xADBD3A,
      0x78881D,
      0x262E08,
    ),
  ];
  static const heartRed = 0xFF3B4E;
  static const heartPink = 0xFF8A9A;

  static int mix(int a, int b, double f) {
    int c(int s) {
      final x = (a >> s) & 255, y = (b >> s) & 255;
      return (x + (y - x) * f).round().clamp(0, 255);
    }

    return 0xFF000000 | c(16) << 16 | c(8) << 8 | c(0);
  }

  static double hash(double i) {
    final v = math.sin(i * 12.9898) * 43758.5453;
    return v - v.floorToDouble();
  }

  /// A 20-pt-wide heart centred on the origin (the 24-pt "favourite" glyph, redrawn); scale it.
  static final heart = () {
    Offset p(double x, double y) => Offset(x - 12, y - 12.18);
    final a = p(12, 21.35), path = Path()..moveTo(a.dx, a.dy);
    void line(double x, double y) {
      final o = p(x, y);
      path.lineTo(o.dx, o.dy);
    }

    void curve(double x, double y, double x1, double y1, double x2, double y2) {
      final o = p(x, y), c1 = p(x1, y1), c2 = p(x2, y2);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, o.dx, o.dy);
    }

    line(10.55, 20.03);
    curve(2, 8.5, 5.4, 15.36, 2, 12.28);
    curve(7.5, 3, 2, 5.42, 4.42, 3);
    curve(12, 5.09, 9.24, 3, 10.91, 3.81);
    curve(16.5, 3, 13.09, 3.81, 14.76, 3);
    curve(22, 8.5, 19.58, 3, 22, 5.42);
    curve(13.45, 20.04, 22, 12.28, 18.6, 15.36);
    return path..close();
  }();
}

typedef _Art = GlassDomeShowroomArt;

/// The five car artworks (720 x 280 WebP).
abstract final class GlassDomeShowroomResources {
  static final images = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => images.length == 5;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final car in _Art.cars) {
      final data = await rootBundle.load(
        'lib/blocks/details/glass_dome_showroom/assets/car-${car.file}.webp',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images.add((await codec.getNextFrame()).image);
    }
  }
}

/// The line-up of Nuvra, an invented electric car maker. Each car stands under a tall glass bell
/// jar; the jars ride a carousel with the featured car in the middle and its neighbours peeking in
/// at the edges. Each car brings its own full-screen colour wash, the giant MORE stack rolls up
/// one row per car, and the carousel smears with its speed.
///
/// Swipe to change car; tap a side jar to bring it to the middle; tap the heart to like the car.
/// 2 s after the last touch the carousel springs back to the first car and the loop restarts.
/// Reduced motion: the first car, still.
class GlassDomeShowroom extends StatefulWidget {
  const GlassDomeShowroom({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [GlassDomeShowroomMotion.loop]).
  final double? previewTime;

  @override
  State<GlassDomeShowroom> createState() => _GlassDomeShowroomState();
}

class _GlassDomeShowroomState extends State<GlassDomeShowroom>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _GdsPainter(this, _repaint);
  var touch = GlassDomeShowroomTouch();
  double _clock = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  bool _onButton = false;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
  int _selected = 0;
  EdgeInsets safe = EdgeInsets.zero;

  bool get previewing => widget.previewTime != null;
  bool get autoPlay => previewing || widget.autoPlay;
  double get clock => widget.previewTime ?? _clock;

  double phi(double c) => reducedMotion
      ? 0
      : previewing
      ? _M.loopPhi(c)
      : touch.phi(c, autoPlay);

  /// Carousel speed in cars per second (wrap-aware, so the loop's seam is not a jump).
  double speed(double c) {
    if (reducedMotion) return 0;
    if (touch.touching && !previewing) return touch.dragVelocity;
    const dt = 1 / 240;
    return _M.wrap(phi(c) - phi(c - dt)) / dt;
  }

  bool liked(int i) => previewing
      ? i == _M.heartIndex && _M.loopTime(clock) >= _M.heartAt
      : touch.liked(i, clock, autoPlay);

  double popAge(int i) {
    if (reducedMotion) return 10;
    if (previewing)
      return i == _M.heartIndex ? _M.loopTime(clock) - _M.heartAt : 10;
    return touch.popAge(i, clock, autoPlay);
  }

  double get scale => (context.size?.width ?? 393) / 393;
  double get floorY {
    final size = context.size ?? const Size(393, 852);
    return _M.floorY(size.height / scale, safe.bottom / scale);
  }

  @override
  void initState() {
    super.initState();
    if (!GlassDomeShowroomResources.ready) {
      GlassDomeShowroomResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void didUpdateWidget(GlassDomeShowroom old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) {
      touch = GlassDomeShowroomTouch();
      _clock = 0;
    }
    wake();
    _changed();
  }

  @override
  void onReducedMotion(bool reduced) => _changed();

  @override
  bool get moving =>
      !previewing &&
      !reducedMotion &&
      (widget.autoPlay || touch.touching || _clock < touch.restsAfter);

  @override
  void onTick(double now, double dt) {
    _clock += dt;
    _changed();
  }

  void _changed() {
    _repaint.value++;
    final selected = _M.index(phi(clock));
    if (selected != _selected) setState(() => _selected = selected);
  }

  Rect get _button => Rect.fromLTWH(_M.centreX - 110, floorY + 76, 220, 52);

  void _pointerDown(PointerDownEvent e) {
    if (previewing || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _onButton = _button.contains(e.localPosition / scale);
    if (_onButton) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    touch.begin(_clock, autoPlay && !reducedMotion);
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || _onButton) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (reducedMotion) return;
    final d = (e.localPosition - _down) / scale;
    if (touch.move(d.dx, d.dy, _clock)) {
      HapticFeedback.lightImpact();
    }
    _changed();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition / scale;
    if (_onButton) {
      _onButton = false;
      if (e is PointerUpEvent && _button.contains(p)) {
        HapticFeedback.lightImpact();
      }
      return;
    }
    if (!touch.touching) return;
    final v = reducedMotion || e is! PointerUpEvent
        ? 0.0
        : _velocity.getVelocity().pixelsPerSecond.dx / scale;
    final feedback = touch.end(_clock, v, p.dx, p.dy, floorY);
    switch (feedback) {
      case GlassDomeFeedback.none:
        break;
      case GlassDomeFeedback.like:
        HapticFeedback.mediumImpact();
      case GlassDomeFeedback.unlike:
      case GlassDomeFeedback.snap:
        HapticFeedback.lightImpact();
    }
    wake();
    _changed();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    safe = MediaQuery.paddingOf(context);
    final car = _Art.cars[_selected];
    return ColoredBox(
      color: rgb(_Art.cars[0].mid),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: _pointerUp,
        onPointerCancel: _pointerUp,
        child: Semantics(
          label:
              'The new ${car.model} ${car.trim}${liked(_selected) ? ', liked' : ''}',
          hint: 'Swipe left or right to see another car',
          child: CustomPaint(painter: _painter, size: Size.infinite),
        ),
      ),
    );
  }
}

class _GdsPainter extends CustomPainter {
  _GdsPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _GlassDomeShowroomState s;

  static const _w = _M.jarWidth, _h = _M.jarHeight, _r = _M.jarRadius;
  static const _top = 4 - _h;
  static final _jar = Path()
    ..addRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(-_w / 2, _top, _w, _h),
        topLeft: const Radius.circular(_r),
        topRight: const Radius.circular(_r),
      ),
    );
  static final _inner = Path()
    ..addRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(-_w / 2 + 4, _top + 4, _w - 8, _h + 4),
        topLeft: const Radius.circular(_r - 4),
        topRight: const Radius.circular(_r - 4),
      ),
    );
  static Path _baseArc(bool far) {
    final path = Path();
    for (var i = 0; i <= 40; i++) {
      final a = math.pi * i / 40 + (far ? math.pi : 0);
      final x = _w / 2 * math.cos(a), y = 4 + 12 * math.sin(a);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path;
  }

  static final _farArc = _baseArc(true), _nearArc = _baseArc(false);
  static final _dome = () {
    final path = Path();
    for (var i = 0; i <= 24; i++) {
      final a = (188 + 72 * i / 24) * math.pi / 180;
      final x = -_w / 2 + _r + (_r - 6) * math.cos(a);
      final y = _top + _r + (_r - 6) * math.sin(a);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path;
  }();

  static Color _white(double a) => Color.fromRGBO(255, 255, 255, a);
  static Color _black(double a) => Color.fromRGBO(0, 0, 0, a);
  static ui.Gradient _vertical(
    double y0,
    double y1,
    List<Color> c, [
    List<double>? at,
  ]) => ui.Gradient.linear(Offset(0, y0), Offset(0, y1), c, at);
  static ui.Gradient _horizontal(
    double x0,
    double x1,
    List<Color> c, [
    List<double>? at,
  ]) => ui.Gradient.linear(Offset(x0, 0), Offset(x1, 0), c, at);

  // Fixed shaders, in jar-local space (or a streak's own origin).
  static final _mirrorFade = _vertical(0, -48, [_black(.3), _black(0)]);
  static final _washAlpha = _vertical(_top, 4, [_black(.45), _black(.1)]);
  static final _backTint = _vertical(
    _top,
    4,
    [_white(.13), _white(.05), _white(.09)],
    [0, .55, 1],
  );
  static final _fresnel = _horizontal(
    -_w / 2,
    _w / 2,
    [_white(.22), _white(.05), _white(0), _white(0), _white(.05), _white(.2)],
    [0, .09, .24, .78, .91, 1],
  );
  static final _sheen = ui.Gradient.linear(
    const Offset(-_w / 2, _top),
    const Offset(_w / 2, 4),
    [_white(.07), _white(0)],
    [0, .6],
  );
  static final _broad = _horizontal(
    0,
    34,
    [_white(0), _white(.2), _white(0)],
    [0, .45, 1],
  );
  static final _thin = _vertical(_top + 52, _top + _h - 68, [
    _white(.42),
    _white(.06),
  ]);
  static final _right = _horizontal(
    0,
    10,
    [_white(0), _white(.16), _white(0)],
    [0, .5, 1],
  );
  static final _rimShade = _vertical(
    _top,
    4,
    [_white(.9), _white(.45), _white(.3)],
    [0, .5, 1],
  );
  static ui.Gradient _soft(double alpha, double rx) => ui.Gradient.radial(
    Offset.zero,
    rx,
    [_black(alpha), _black(alpha * .55), _black(0)],
    [0, .5, 1],
  );
  static final _shadowWide = _soft(.32, 130), _shadowTight = _soft(.6, 104);
  static final _spot = ui.Gradient.radial(Offset.zero, 210, [
    _white(.16),
    _white(0),
  ]);
  static final _headMask = _vertical(
    0,
    236,
    [_white(0), _white(1), _white(1), _white(.25), _white(0)],
    [0, 14 / 236, 182 / 236, 212 / 236, 1],
  );

  final _fill = Paint();
  final _layer = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _dstIn = Paint()..blendMode = BlendMode.dstIn;
  final _jars = List.generate(5, (_) => GlassDomeJar());

  // Text, laid out once.
  static final _more = textPainter(
    'MORE',
    typeStyle(
      76,
      _white(1),
      weight: FontWeight.w900,
    ).copyWith(letterSpacing: -1),
  );
  static final _lineStyle = typeStyle(18, _white(1), weight: FontWeight.w600);
  static final _brand = textPainter('Nuvra Electric', _lineStyle);
  static final _slogan = textPainter('more miles for your money', _lineStyle);
  static final _labelShadow = [
    Shadow(color: _black(.22), blurRadius: 5, offset: const Offset(0, 1)),
  ];
  static final _theNew = textPainter(
    'The new',
    typeStyle(
      20,
      _white(1),
      weight: FontWeight.w700,
    ).copyWith(shadows: _labelShadow),
  );
  static final _models = [
    for (final car in _Art.cars)
      textPainter(
        car.model,
        typeStyle(
          20,
          _white(1),
          weight: FontWeight.w700,
        ).copyWith(shadows: _labelShadow),
      ),
  ];
  static final _trims = [
    for (final car in _Art.cars)
      textPainter(
        car.trim,
        typeStyle(20, _white(.92)).copyWith(shadows: _labelShadow),
      ),
  ];
  static final _infos = [
    for (final car in _Art.cars)
      textPainter(
        car.info,
        typeStyle(14, _white(.78), weight: FontWeight.w600, tabular: true),
      ),
  ];
  static final _cta = textPainter(
    'Book a test drive',
    typeStyle(17, _white(1), weight: FontWeight.w600),
  );
  static final _ctaShape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, 220, 52),
    const Radius.circular(26),
  );
  static final _ctaShadow = Paint()
    ..color = _black(.18)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 393;
    final height = size.height / k;
    final safeTop = s.safe.top / k, safeBottom = s.safe.bottom / k;
    final floorY = _M.floorY(height, safeBottom);
    final clock = s.clock;
    final p = s.phi(clock);
    final base = p.floorToDouble(), f = p - base;
    final i0 = ((base.toInt() % 5) + 5) % 5, i1 = (i0 + 1) % 5;
    final a = _Art.cars[i0], b = _Art.cars[i1];
    final washTop = _Art.mix(a.top, b.top, f);
    final washMid = _Art.mix(a.mid, b.mid, f);
    final washBottom = _Art.mix(a.bottom, b.bottom, f);
    final jarSmear = math.min(18.0, .018 * s.speed(clock).abs() * _M.spacing);
    final headPhi = s.phi(clock - .06);
    final headSmear = math.min(
      9.0,
      .03 * s.speed(clock - .06).abs() * _M.headlinePitch,
    );
    final selected = _M.index(p);
    final nearness = 1 - 2 * (p - p.roundToDouble()).abs();

    // The wash: one gradient a frame, the three stops mixed from the two nearest cars.
    _fill.shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, size.height),
      [Color(washTop), Color(washMid), Color(washBottom)],
      const [0, .55, 1],
    );
    canvas.drawRect(Offset.zero & size, _fill);
    _fill.shader = null;

    canvas.save();
    canvas.scale(k);
    // A soft spotlight on the floor under the middle jar.
    canvas.save();
    canvas.translate(_M.centreX, floorY + 6);
    canvas.scale(1, .22);
    canvas.drawCircle(Offset.zero, 210, _fill..shader = _spot);
    _fill.shader = null;
    canvas.restore();

    _headline(canvas, headPhi, headSmear * k, safeTop);

    _brand.paint(canvas, Offset(_M.centreX - _brand.width / 2, safeTop + 238));
    _slogan.paint(
      canvas,
      Offset(_M.centreX - _slogan.width / 2, safeTop + 238 + _brand.height),
    );

    // The jars, smeared horizontally with the carousel's speed (the 13-tap box of the source
    // reads as a blur of sigma ~0.52 reach).
    final reach = jarSmear * k;
    final smeared = reach >= .35;
    if (smeared) {
      canvas.saveLayer(
        Rect.fromLTWH(-20, 0, 393 + 40, height),
        _layer
          ..color = _black(1)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: .52 * reach / k,
            tileMode: TileMode.decal,
          ),
      );
      _layer.imageFilter = null;
    }
    final n = _M.jars(p, _jars);
    final washFilter = ColorFilter.mode(Color(washTop), BlendMode.srcIn);
    for (var j = 0; j < n; j++) {
      _drawJar(canvas, _jars[j], floorY, washFilter);
    }
    if (smeared) canvas.restore();

    if (nearness > 0) {
      final info = _infos[selected];
      canvas.saveLayer(
        Rect.fromLTWH(0, floorY + 40, 393, 30),
        _layer..color = _black(nearness),
      );
      info.paint(canvas, Offset(_M.centreX - info.width / 2, floorY + 56 - 9));
      canvas.restore();
    }

    // Book a test drive.
    canvas.save();
    canvas.translate(_M.centreX - 110, floorY + 76);
    canvas.drawRRect(_ctaShape.shift(const Offset(0, 4)), _ctaShadow);
    canvas.drawRRect(_ctaShape, _fill..color = _white(.96));
    canvas.saveLayer(
      const Rect.fromLTWH(0, 0, 220, 52),
      _layer
        ..color = _black(1)
        ..colorFilter = ColorFilter.mode(Color(washBottom), BlendMode.srcIn),
    );
    _layer.colorFilter = null;
    _cta.paint(canvas, Offset(110 - _cta.width / 2, 26 - _cta.height / 2));
    canvas.restore();
    canvas.restore();

    canvas.restore();
  }

  /// The stacked MORE headline: rows roll up one row per car, with a vertical smear and fading
  /// top and bottom edges.
  void _headline(Canvas canvas, double phi, double smear, double safeTop) {
    final shift = (phi - phi.floorToDouble()) * _M.headlinePitch;
    canvas.save();
    canvas.translate(0, safeTop);
    const bounds = Rect.fromLTWH(0, 0, 393, 236);
    canvas.saveLayer(bounds, _layer..color = _black(1));
    final smeared = smear >= .35;
    if (smeared) {
      canvas.saveLayer(
        bounds,
        _layer
          ..imageFilter = ui.ImageFilter.blur(
            sigmaY: .52 * smear,
            tileMode: TileMode.decal,
          ),
      );
      _layer.imageFilter = null;
    }
    canvas.clipRect(bounds);
    for (var row = -1; row <= 4; row++) {
      final y = 40 + row * _M.headlinePitch - shift;
      _more.paint(
        canvas,
        Offset(_M.centreX - _more.width / 2, y - _more.height / 2),
      );
    }
    if (smeared) canvas.restore();
    canvas.drawRect(bounds, _dstIn..shader = _headMask);
    _dstIn.shader = null;
    canvas.restore();
    canvas.restore();
  }

  void _drawJar(
    Canvas canvas,
    GlassDomeJar jar,
    double floorY,
    ColorFilter wash,
  ) {
    final images = GlassDomeShowroomResources.images;
    final image = GlassDomeShowroomResources.ready ? images[jar.index] : null;
    final aspect = image == null ? 2.55 : image.width / image.height;
    const carW = _M.carWidth;
    final carH = carW / aspect;
    final shift = -22 * jar.d;
    final carRect = Rect.fromLTWH(-carW / 2, -carH + 1, carW, carH);

    canvas.save();
    canvas.translate(jar.x, floorY);
    canvas.scale(jar.scale);

    // Mirror image on the glossy floor.
    if (image != null) {
      canvas.saveLayer(
        Rect.fromLTWH(-carW / 2 - 4, -2, carW + 8, carH + 4),
        _layer..color = _black(1),
      );
      canvas.scale(1, -1);
      _drawImage(canvas, image, carRect);
      canvas.drawRect(
        Rect.fromLTWH(-carW / 2 - 4, -carH, carW + 8, carH + 2),
        _dstIn..shader = _mirrorFade,
      );
      _dstIn.shader = null;
      canvas.restore();
    }

    // Back of the glass: the wash refracted lighter, frosted, brighter at the edges (Fresnel).
    canvas.save();
    canvas.clipPath(_jar);
    _fill
      ..shader = _washAlpha
      ..colorFilter = wash;
    canvas.drawPath(_jar, _fill);
    _fill.colorFilter = null;
    canvas.drawPath(_jar, _fill..shader = _backTint);
    canvas.drawPath(_jar, _fill..shader = _fresnel);
    _fill.shader = null;
    canvas.drawOval(
      const Rect.fromLTWH(-_w / 2, 4 - 12, _w, 24),
      _fill..color = _white(.06),
    );
    canvas.restore();
    canvas.drawPath(
      _farArc,
      _stroke
        ..strokeWidth = 1
        ..color = _white(.22),
    );

    // The label behind the glass.
    const tx = -_w / 2 + 24, ty = _top + 30;
    _theNew.paint(canvas, const Offset(tx, ty));
    _models[jar.index].paint(canvas, const Offset(tx, ty + 24));
    _trims[jar.index].paint(canvas, const Offset(tx, ty + 48));
    _heart(canvas, jar.index);

    // The car on its contact shadow.
    _softEllipse(canvas, 0, 0, 130, 15, _shadowWide);
    _softEllipse(canvas, 0, -1, 104, 5, _shadowTight);
    if (image != null) _drawImage(canvas, image, carRect);

    // Front of the glass: specular streaks that slide as the jar moves, the dome's highlight.
    canvas.save();
    canvas.clipPath(_jar);
    canvas.drawPath(_jar, _fill..shader = _sheen);
    final broadX = -_w / 2 + 30 + shift;
    canvas.save();
    canvas.translate(broadX, 0);
    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        _top + 34,
        34,
        _top + 34 + _h - 70,
        const Radius.circular(17),
      ),
      _fill..shader = _broad,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(
        42,
        _top + 52,
        45.5,
        _top + 52 + _h - 120,
        const Radius.circular(1.75),
      ),
      _fill..shader = _thin,
    );
    canvas.restore();
    canvas.save();
    canvas.translate(_w / 2 - 26 + .6 * shift, 0);
    canvas.drawRRect(
      RRect.fromLTRBR(
        0,
        _top + 46,
        10,
        _top + 46 + _h - 96,
        const Radius.circular(5),
      ),
      _fill..shader = _right,
    );
    canvas.restore();
    _fill.shader = null;
    _stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 10
      ..color = _white(.14);
    canvas.drawPath(_dome, _stroke);
    canvas.drawPath(
      _dome,
      _stroke
        ..strokeWidth = 2.4
        ..color = _white(.6),
    );
    _stroke.strokeCap = StrokeCap.butt;
    canvas.restore();

    // The rim: a faint chromatic fringe, the bright edge, and the glass's inner edge.
    canvas.save();
    canvas.clipRect(
      const Rect.fromLTWH(-_w / 2 - 6, _top - 6, _w + 12, _h + 3),
    );
    canvas.save();
    canvas.translate(-.9, 0);
    canvas.drawPath(
      _jar,
      _stroke
        ..strokeWidth = 1
        ..color = const Color.fromRGBO(140, 242, 255, .28),
    );
    canvas.translate(1.8, 0);
    canvas.drawPath(
      _jar,
      _stroke..color = const Color.fromRGBO(255, 153, 191, .22),
    );
    canvas.restore();
    canvas.drawPath(
      _jar,
      _stroke
        ..strokeWidth = 1.6
        ..shader = _rimShade,
    );
    _stroke.shader = null;
    canvas.drawPath(
      _inner,
      _stroke
        ..strokeWidth = 1
        ..color = _white(.14),
    );
    canvas.restore();
    // The near rim of the base, in front of the car's wheels.
    canvas.drawPath(
      _nearArc,
      _stroke
        ..strokeWidth = 1.4
        ..color = _white(.42),
    );
    canvas.restore();
  }

  void _drawImage(Canvas canvas, ui.Image image, Rect to) =>
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        to,
        _image,
      );

  void _softEllipse(
    Canvas canvas,
    double x,
    double y,
    double rx,
    double ry,
    ui.Gradient shader,
  ) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(1, ry / rx);
    canvas.drawCircle(Offset.zero, rx, _fill..shader = shader);
    _fill.shader = null;
    canvas.restore();
  }

  void _heart(Canvas canvas, int index) {
    final liked = s.liked(index);
    final age = s.popAge(index);
    canvas.save();
    canvas.translate(_M.heartX, _M.heartY);
    canvas.drawCircle(
      Offset.zero,
      19,
      _stroke
        ..strokeWidth = 1.5
        ..color = _white(.42),
    );

    if (age >= 0 && age < .8) {
      // Ring and particles of the pop.
      final p = age / .8;
      final e = 1 - math.pow(1 - math.min(1, age / .45), 3).toDouble();
      if (age < .45) {
        canvas.drawCircle(
          Offset.zero,
          19 + 18 * e,
          _stroke
            ..strokeWidth = 2.2 * (1 - e) + .4
            ..color = Color(_Art.heartRed).withValues(alpha: .7 * (1 - e)),
        );
      }
      final ease = 1 - math.pow(1 - p, 3).toDouble();
      for (var i = 0; i < 10; i++) {
        final fi = i.toDouble();
        final angle =
            -math.pi / 2 +
            (fi - 4.5) / 4.5 * 1.25 +
            (_Art.hash(fi + 1) - .5) * .3;
        final dist = 18 + (34 + 16 * _Art.hash(fi + 7)) * ease;
        final size = (7 + 5 * _Art.hash(fi + 3)) * (1 - .45 * p);
        canvas.save();
        canvas.translate(
          math.cos(angle) * dist,
          math.sin(angle) * dist - 10 * p,
        );
        canvas.scale(size / 20);
        _fill.color = Color(
          i.isEven ? _Art.heartRed : _Art.heartPink,
        ).withValues(alpha: 1 - p);
        canvas.drawPath(_Art.heart, _fill);
        canvas.restore();
      }
    }

    final scale = _M.heartScale(age);
    canvas.scale(scale * 18 / 20);
    if (liked) {
      canvas.drawPath(
        _Art.heart,
        _fill..color = Color(0xFF000000 | _Art.heartRed),
      );
    } else {
      // A 1.6-pt line on the 18-pt glyph.
      canvas.drawPath(
        _Art.heart,
        _stroke
          ..strokeWidth = 1.6 * 20 / 18
          ..color = _white(.9),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GdsPainter old) => false;
}
