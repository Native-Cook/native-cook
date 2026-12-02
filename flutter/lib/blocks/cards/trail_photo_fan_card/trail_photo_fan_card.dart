import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show TrailPhotoFanCardMotion;

const _dir = 'lib/blocks/cards/trail_photo_fan_card';
typedef _M = TrailPhotoFanCardMotion;

/// The deck's three photos (bundled copies of the Unsplash crops Swift loads), loaded once.
abstract final class TrailPhotoFanCardPhotos {
  static final images = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => images.length == 3;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < 3; i++) {
      final data = await rootBundle.load('$_dir/assets/photo$i.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images.add((await codec.getNextFrame()).image);
    }
  }
}

/// One fact under the photos: a 12 pt pictogram and its label.
enum TrailPhotoFanCardIcon { clock, map, bolt }

/// A white trail card floating among clouds. While it is pressed the title turns olive, its arrow
/// slides out to the right and back in from the left, and the deck of three photos under the title
/// springs open into a rising fan; letting go folds the deck again. With [autoPlay] it is pressed,
/// held and let go on a 5 s loop; a touch takes over and the loop starts again 2 s after it.
class TrailPhotoFanCard extends StatefulWidget {
  const TrailPhotoFanCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.title = 'Mountain Hike',
    this.facts = const [
      (TrailPhotoFanCardIcon.clock, '~8 Hours'),
      (TrailPhotoFanCardIcon.map, '8 km'),
      (TrailPhotoFanCardIcon.bolt, 'Medium Level'),
    ],
    this.summary =
        'Hiking on a mountain blends physical challenge with natural beauty, offering sweeping views.',
    this.accent = const Color(0xFF5A5A32),
    this.clouds = true,
    this.onPress,
  });

  static const width = 316.0, height = 404.0;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  /// The last word shares its line with the arrow.
  final String title;
  final List<(TrailPhotoFanCardIcon, String)> facts;
  final String summary;

  /// Colour of the title while the card is pressed.
  final Color accent;

  /// Draws the clouds the card floats among.
  final bool clouds;

  /// Called when the card is tapped.
  final VoidCallback? onPress;

  @override
  State<TrailPhotoFanCard> createState() => TrailPhotoFanCardState();
}

class TrailPhotoFanCardState extends State<TrailPhotoFanCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);

  /// The live model (after a touch) and the film replayed for each autoplay frame.
  final live = TpfModel(), _film = TpfModel();

  /// A finger is on the card; a touch stopped the loop until [_resumeAt].
  bool held = false, paused = false;
  double _filmStart = 0;
  double? _resumeAt;
  int? _pointer;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// Loop time of the film while it plays.
  double get filmTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    final t = (now - _filmStart) % _M.loop;
    return t < 0 ? t + _M.loop : t;
  }

  bool get _filming => _previewing || _auto && !paused;

  /// The model on screen and the time to read it at.
  (TpfModel, double) get shown {
    if (_filming) {
      final t = filmTime;
      _film.film(t);
      return (_film, t);
    }
    return (live, now);
  }

  /// The clouds' phase: loop time in a preview, the running clock otherwise.
  double get skyTime => _previewing ? filmTime : (reducedMotion ? 0 : now);

  @override
  bool get moving => !_previewing && !reducedMotion;

  @override
  void initState() {
    super.initState();
    if (!TrailPhotoFanCardPhotos.ready) {
      TrailPhotoFanCardPhotos.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _frame.value++;

  @override
  void didUpdateWidget(TrailPhotoFanCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    paused = false;
    _resumeAt = null;
    _filmStart = now;
    live.reset();
    _frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume && !held) {
      _resumeAt = null;
      paused = false;
      _filmStart = resume;
    }
    _frame.value++;
  }

  bool _inside(Offset p) => RRect.fromRectAndRadius(
    const Rect.fromLTWH(
      0,
      0,
      TrailPhotoFanCard.width,
      TrailPhotoFanCard.height,
    ),
    const Radius.circular(28),
  ).contains(p);

  void _down(PointerDownEvent event) {
    if (_previewing || _pointer != null || !_inside(event.localPosition)) {
      return;
    }
    _pointer = event.pointer;
    if (_filming) {
      // Take the film over as it is, every move in flight kept.
      final t = filmTime;
      _film.film(t);
      live.copy(_film, now - t);
    }
    held = true;
    paused = true;
    _resumeAt = null;
    live.setOpen(true, now, animate: !reducedMotion);
    HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    held = false;
    live.setOpen(false, now, animate: !reducedMotion);
    if (_auto) _resumeAt = now + _M.resumeAfter;
    final inside =
        event is PointerUpEvent &&
        const Rect.fromLTWH(
          0,
          0,
          TrailPhotoFanCard.width,
          TrailPhotoFanCard.height,
        ).contains(event.localPosition);
    if (inside) widget.onPress?.call();
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label:
        '${widget.title}. ${widget.facts.map((f) => f.$2).join(', ')}. ${widget.summary}',
    onTap: widget.onPress,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: CustomPaint(
        size: const Size(TrailPhotoFanCard.width, TrailPhotoFanCard.height),
        painter: _Painter(this),
      ),
    ),
  );

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _frame.dispose();
    super.dispose();
  }
}

/// A cloud in the card's coordinates: round puffs (x, y, r) standing on a flat pill.
Path _cloud(List<(double, double, double)> puffs, Rect base) {
  final path = Path()
    ..addRRect(RRect.fromRectAndRadius(base, Radius.circular(base.height / 2)));
  for (final (x, y, r) in puffs) {
    path.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
  }
  return path;
}

final _nearClouds = [
  _cloud(const [
    (-28, -18, 30),
    (14, -40, 40),
    (66, -52, 46),
    (118, -30, 36),
    (156, -10, 26),
  ], const Rect.fromLTWH(-58, -22, 240, 42)),
  _cloud(const [
    (150, 452, 30),
    (196, 430, 42),
    (252, 412, 52),
    (310, 428, 44),
    (352, 448, 32),
  ], const Rect.fromLTWH(118, 436, 268, 46)),
];

final _farClouds = [
  _cloud(const [
    (300, -62, 18),
    (326, -72, 24),
    (352, -60, 18),
  ], const Rect.fromLTWH(280, -66, 92, 22)),
  _cloud(const [
    (-10, 448, 16),
    (14, 440, 22),
    (40, 450, 16),
  ], const Rect.fromLTWH(-28, 446, 86, 18)),
];

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);
  final TrailPhotoFanCardState state;

  static final _fill = Paint();
  static final _shadow = Paint();
  static final _far = Paint()
    ..color = rgb(0xFFFFFF, .55)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  static final _near = Paint()
    ..color = rgb(0xFFFFFF, .96)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _arrowPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 7
    ..strokeJoin = StrokeJoin.miter;
  static final _cut = Paint()
    ..style = PaintingStyle.stroke
    ..color = const Color(0xFFFFFFFF)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _arrow = Path();
  static final _card = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(
      0,
      0,
      TrailPhotoFanCard.width,
      TrailPhotoFanCard.height,
    ),
    const Radius.circular(28),
  );
  static final _frameShape = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(-41, -55, 82, 110),
    const Radius.circular(15),
  );
  static final _photoShape = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(-37, -51, 74, 102),
    const Radius.circular(11),
  );
  static const _tints = [0x778691, 0x6e756d, 0x647c82];
  static final _clock = Path()..addOval(const Rect.fromLTWH(.5, .5, 11, 11));
  static final _clockHands = Path()
    ..moveTo(6, 3.3)
    ..lineTo(6, 6)
    ..lineTo(8, 7.2);
  static final _map = Path()
    ..addPolygon(const [
      Offset(1, 2.6),
      Offset(4.4, 1.2),
      Offset(7.6, 2.6),
      Offset(11, 1.2),
      Offset(11, 9.4),
      Offset(7.6, 10.8),
      Offset(4.4, 9.4),
      Offset(1, 10.8),
    ], true);
  static final _mapFolds = Path()
    ..moveTo(4.4, 1.2)
    ..lineTo(4.4, 9.4)
    ..moveTo(7.6, 2.6)
    ..lineTo(7.6, 10.8);
  static final _bolt = Path()
    ..addPolygon(const [
      Offset(7.2, .8),
      Offset(2.4, 6.9),
      Offset(5.6, 6.9),
      Offset(4.8, 11.2),
      Offset(9.6, 5.1),
      Offset(6.4, 5.1),
    ], true);

  static final _factStyle = typeStyle(
    10.5,
    rgb(0x1a1a1a),
    weight: FontWeight.w600,
  );
  static final _summaryStyle = typeStyle(14, rgb(0x737373), lineHeight: 20);

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    if (widget.clouds) _sky(canvas, state.skyTime);
    final (model, t) = state.shown;
    final scale = model.scale.at(t);
    paintAbout(canvas, const Offset(158, 202), scale: scale, () {
      _shadow
        ..color = const Color.fromRGBO(6, 58, 88, .34)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
      canvas.drawRSuperellipse(_card.shift(const Offset(0, 20)), _shadow);
      _fill.color = const Color(0xFFFFFFFF);
      canvas.drawRSuperellipse(_card, _fill);
      _heading(canvas, model, t);
      for (var i = 0; i < 3; i++) {
        _photo(canvas, i, model.photos[i].at(t));
      }
      _facts(canvas);
      textPainter(
        widget.summary,
        _summaryStyle,
        width: TrailPhotoFanCard.width - 40,
        maxLines: 3,
      ).paint(canvas, const Offset(20, 324));
    });
  }

  void _sky(Canvas canvas, double time) {
    final turn = time / _M.loop * 2 * math.pi;
    final s = math.sin(turn), c = math.cos(turn);
    canvas
      ..save()
      ..translate(-3 * s, 1.5 * c);
    for (final cloud in _farClouds) {
      canvas.drawPath(cloud, _far);
    }
    canvas
      ..restore()
      ..save()
      ..translate(6 * s, -2 * c);
    for (final cloud in _nearClouds) {
      canvas.drawPath(cloud, _near);
    }
    canvas.restore();
  }

  void _heading(Canvas canvas, TpfModel model, double t) {
    final widget = state.widget;
    final color = Color.lerp(
      rgb(0x0c0c0c),
      widget.accent,
      (model.tint.at(t).clamp(0.0, 1.0) * 50).roundToDouble() / 50,
    )!;
    // One opaque style per 1/50 of the tint keeps the painter cache small.
    final style = typeStyle(58, color, weight: FontWeight.w700, kerning: -2.6);
    final cut = widget.title.lastIndexOf(' ');
    final first = cut < 0 ? null : widget.title.substring(0, cut);
    final last = cut < 0 ? widget.title : widget.title.substring(cut + 1);
    var y = 18.0;
    if (first != null) {
      final p = textPainter(first, style);
      p.paint(canvas, Offset(20, y + (62 - p.height) / 2));
      y += 62;
    }
    final p = textPainter(last, style);
    p.paint(canvas, Offset(20, y + (62 - p.height) / 2));
    // The arrow in its 46 x 34 window after the last word.
    final x = 20 + p.width + 2.6 + 10;
    final top = y + (62 - 34) / 2;
    final shift = model.slides.at(t);
    final travel = (shift - shift.floorToDouble()) * _M.arrowTravel;
    _arrow.reset();
    for (var copy = 0; copy < 2; copy++) {
      final ax = travel + 1 - copy * _M.arrowTravel;
      _arrow
        ..moveTo(ax, 17)
        ..lineTo(ax + 36.5, 17)
        ..moveTo(ax + 22, 2.5)
        ..lineTo(ax + 36.5, 17)
        ..lineTo(ax + 22, 31.5);
    }
    _arrowPaint.color = color;
    canvas
      ..save()
      ..translate(x, top)
      ..clipRect(const Rect.fromLTWH(0, 0, 46, 34))
      ..drawPath(_arrow, _arrowPaint)
      ..restore();
  }

  void _photo(Canvas canvas, int index, double k) {
    final (dx, dy, da, ds) = _M.deck[index];
    final (fx, fy, fa, fs) = _M.fan[index];
    final x = dx + (fx - dx) * k, y = dy + (fy - dy) * k;
    final angle = (da + (fa - da) * k) * math.pi / 180;
    final scale = ds + (fs - ds) * k;
    canvas
      ..save()
      ..translate(x, y)
      ..rotate(angle)
      ..scale(scale);
    // The shadow of a photo that has lifted off the deck, then the frame's own.
    final lift = k.clamp(0.0, 1.0);
    if (lift > 0) {
      _shadow
        ..color = Color.fromRGBO(14, 38, 52, .3 * lift)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawRSuperellipse(_frameShape.shift(const Offset(0, 12)), _shadow);
    }
    _shadow
      ..color = const Color.fromRGBO(14, 38, 52, .22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.drawRSuperellipse(_frameShape.shift(const Offset(0, 3)), _shadow);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRSuperellipse(_frameShape, _fill);
    canvas
      ..save()
      ..clipRSuperellipse(_photoShape);
    _fill.color = rgb(_tints[index]);
    canvas.drawRect(_photoShape.outerRect, _fill);
    final images = TrailPhotoFanCardPhotos.images;
    if (index < images.length) {
      final image = images[index];
      final dst = _photoShape.outerRect;
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final fill = math.max(dst.width / iw, dst.height / ih);
      final sw = dst.width / fill, sh = dst.height / fill;
      final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..filterQuality = FilterQuality.medium;
      canvas.drawImageRect(image, src, dst, _fill);
    }
    canvas
      ..restore()
      ..restore();
  }

  void _facts(Canvas canvas) {
    var x = 20.0;
    _fill.color = rgb(0x8c8c8c);
    for (final (icon, label) in state.widget.facts) {
      canvas
        ..save()
        ..translate(x, 301);
      switch (icon) {
        case TrailPhotoFanCardIcon.clock:
          canvas.drawPath(_clock, _fill);
          _cut.strokeWidth = 1.2;
          canvas.drawPath(_clockHands, _cut);
        case TrailPhotoFanCardIcon.map:
          canvas.drawPath(_map, _fill);
          _cut.strokeWidth = 1;
          canvas.drawPath(_mapFolds, _cut);
        case TrailPhotoFanCardIcon.bolt:
          canvas.drawPath(_bolt, _fill);
      }
      canvas.restore();
      final p = textPainter(label, _factStyle);
      p.paint(canvas, Offset(x + 17, 307 - p.height / 2));
      x += 17 + p.width + 14;
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
