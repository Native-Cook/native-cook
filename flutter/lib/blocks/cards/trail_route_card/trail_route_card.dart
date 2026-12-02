import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show TrailRouteCardMotion, TrailRouteCardState;

const _dir = 'lib/blocks/cards/trail_route_card';
typedef _M = TrailRouteCardMotion;

/// The landscape photo (a bundled copy of the Unsplash crop Swift loads), loaded once.
abstract final class TrailRouteCardPhoto {
  static ui.Image? image;
  static Future<void>? _loading;
  static bool get ready => image != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final data = await rootBundle.load('$_dir/assets/photo.jpg');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    image = (await codec.getNextFrame()).image;
  }
}

/// A trail card: a mountain photo with the trail's name and a frosted "Directions" pill on its dark
/// lower band, then the difficulty, three figures and a small drawing of the route. Tapping the
/// pill walks the trail: the route draws itself with a dot travelling along it, the figures count
/// up in step, an elevation profile rises behind them, the photo slowly zooms and a flag pops at
/// the end, before the route fades back to its faint outline. With [autoPlay] a finger presses the
/// pill every 8 s.
class TrailRouteCard extends StatefulWidget {
  const TrailRouteCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.title = 'Embercrest Ridge',
    this.range = 'Silverpine Mountains',
    this.buttonLabel = 'Directions',
    this.difficulty = 'Hard',
    this.level = 3,
    this.note = 'First climbed in 1886',
    this.distanceKm = 12.4,
    this.distanceLabel = 'Distance',
    this.elevationM = 870,
    this.elevationLabel = 'Elevation',
    this.durationMin = 285,
    this.durationLabel = 'Duration',
    this.accent = const Color(0xFFE0672F),
    this.onDirections,
  });

  static const width = 340.0, height = 368.0;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;
  final String title, range, buttonLabel, difficulty, note;

  /// How many of the three difficulty bars are lit, 0...3.
  final int level;
  final double distanceKm;
  final int elevationM, durationMin;
  final String distanceLabel, elevationLabel, durationLabel;

  /// Colour of the lit bars, the elevation profile and the flag.
  final Color accent;
  final VoidCallback? onDirections;

  @override
  State<TrailRouteCard> createState() => TrailRouteCardBlockState();
}

class TrailRouteCardBlockState extends State<TrailRouteCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final drawn = TrailRouteCardState();

  /// The loop's clock, a walk started by hand and the wait after it.
  double clock = 0, _hold = 0;
  double? _run;
  bool touched = false;

  /// The pill's own press (the button style), eased over 0.13 s.
  bool _pressed = false;
  double _pressAt = -10, _pressFrom = 0;
  int? _pointer;

  static const _pill = Rect.fromLTWH(168, 193, 138, 36);

  bool get _previewing => widget.previewTime != null;
  bool get _looping => widget.autoPlay && !reducedMotion;

  /// Seconds into the walk on screen, or null at rest.
  double? get run {
    final preview = widget.previewTime;
    if (preview != null) return _M.filmRun(preview % _M.loop);
    if (_looping && !touched) return _M.filmRun(clock);
    return _run;
  }

  /// How far the loop's finger presses the pill.
  double get filmPress {
    final preview = widget.previewTime;
    if (preview != null) return _M.filmPress(preview % _M.loop);
    return _looping && !touched ? _M.filmPress(clock) : 0;
  }

  double get stylePress {
    final k = ease(const Cubic(.23, 1, .32, 1), (now - _pressAt) / .13);
    return _pressFrom + ((_pressed ? 1 : 0) - _pressFrom) * k;
  }

  @override
  bool get moving =>
      !_previewing &&
      (_looping || touched || _run != null || now - _pressAt < .13);

  @override
  void initState() {
    super.initState();
    if (!TrailRouteCardPhoto.ready) {
      TrailRouteCardPhoto.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _frame.value++;

  @override
  void didUpdateWidget(TrailRouteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _sync();
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  void _sync() {
    clock = 0;
    touched = false;
    if (_looping) _run = null;
    _frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    final step = math.min(dt, .064);
    final run = _run;
    if (run != null) {
      final next = run + step;
      if (touched && run < _M.flagAt && next >= _M.flagAt) {
        HapticFeedback.selectionClick(); // the flag of a walk started by hand
      }
      _run = next < _M.runTime ? next : null;
    }
    if (touched) {
      if (run == null) {
        _hold -= step;
        if (_hold <= 0) {
          touched = false;
          clock = 0;
        }
      }
    } else if (_looping) {
      clock = (clock + dt) % _M.loop;
      if (_M.loop - clock < 1e-9) clock = 0;
    }
    _frame.value++;
  }

  /// A tap on the pill: the walk starts unless one is under way, and the loop waits for it.
  void directions() {
    if (_previewing) return;
    widget.onDirections?.call();
    if (run != null) return;
    _run = 0;
    touched = true;
    _hold = _M.userHold;
    if (reducedMotion) HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    _pressFrom = stylePress;
    _pressed = value;
    _pressAt = now;
    if (value) HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  void _down(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    if (!_pill.contains(event.localPosition)) return;
    _pointer = event.pointer;
    _setPressed(true);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    _setPressed(_pill.inflate(30).contains(event.localPosition));
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final tap = _pressed && event is PointerUpEvent;
    _setPressed(false);
    if (tap) directions();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: CustomPaint(
      size: const Size(TrailRouteCard.width, TrailRouteCard.height),
      painter: _Painter(this),
    ),
  );

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _frame.dispose();
    super.dispose();
  }
}

/// The route as a polyline (each curve cut into 16 straight pieces) and its length at each point.
final Float64List _routeXY = () {
  const c = _M.route;
  final xy = <double>[c[0], c[1]];
  for (var i = 2; i + 5 < c.length; i += 6) {
    final fx = xy[xy.length - 2], fy = xy[xy.length - 1];
    for (var step = 1; step <= _M.routeSteps; step++) {
      final t = step / _M.routeSteps, u = 1 - t;
      xy
        ..add(
          u * u * u * fx +
              3 * u * u * t * c[i] +
              3 * u * t * t * c[i + 2] +
              t * t * t * c[i + 4],
        )
        ..add(
          u * u * u * fy +
              3 * u * u * t * c[i + 1] +
              3 * u * t * t * c[i + 3] +
              t * t * t * c[i + 5],
        );
    }
  }
  return Float64List.fromList(xy);
}();

final Float64List _routeLengths = () {
  final n = _routeXY.length ~/ 2;
  final lengths = Float64List(n);
  for (var i = 1; i < n; i++) {
    final dx = _routeXY[i * 2] - _routeXY[i * 2 - 2];
    final dy = _routeXY[i * 2 + 1] - _routeXY[i * 2 - 1];
    lengths[i] = lengths[i - 1] + math.sqrt(dx * dx + dy * dy);
  }
  return lengths;
}();

const _ink = 0x151515, _mute = 0x9a9a9a;

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);
  final TrailRouteCardBlockState state;

  static final _fill = Paint();
  static final _shadow = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _routePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _polePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round;
  static final _line = Path(), _walked = Path(), _cloth = Path();
  static final _full = Path();
  static final _card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, TrailRouteCard.width, TrailRouteCard.height),
    const Radius.circular(34),
  );
  static final _photoBox = RRect.fromRectAndRadius(
    const Rect.fromLTWH(11, 11, 318, 240),
    const Radius.circular(26),
  );
  static final _band = ui.Gradient.linear(
    const Offset(0, 11),
    const Offset(0, 251),
    const [
      Color.fromRGBO(18, 15, 12, 0),
      Color.fromRGBO(18, 15, 12, .6),
      Color.fromRGBO(18, 15, 12, .94),
    ],
    const [.42, .68, 1],
  );
  static const _barHeights = [6.0, 9.0, 12.0];

  /// The figures' text, rebuilt only when the share walked changes.
  static final _values = ['', '', ''], _labels = ['', '', ''];
  static double _share = -1;
  static TrailRouteCard? _for;
  static const _statLefts = [25.0, 88.0, 146.0];

  static final _titleStyle = typeStyle(
    13.5,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w500,
  );
  static final _rangeStyle = typeStyle(10.5, rgb(0xFFFFFF, .6));
  static final _pillStyle = typeStyle(
    14,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w500,
    kerning: .4,
  );
  static final _difficultyStyle = typeStyle(
    14,
    rgb(_ink),
    weight: FontWeight.w600,
  );
  static final _noteStyle = typeStyle(10.5, rgb(_mute));
  static final _valueStyle = typeStyle(
    14,
    rgb(_ink),
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _labelStyle = typeStyle(9.5, rgb(_mute));

  void _centred(Canvas canvas, TextPainter p, double x, double y, double h) =>
      p.paint(canvas, Offset(x, y + (h - p.height) / 2));

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    final reduced = state.reducedMotion;
    final drawn = state.drawn..set(state.run, reduced: reduced);

    _shadow
      ..color = rgb(0, .1)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);
    canvas.drawRRect(_card.shift(const Offset(0, 22)), _shadow);
    _shadow
      ..color = rgb(0, .04)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    canvas.drawRRect(_card.shift(const Offset(0, 2)), _shadow);
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawRRect(_card, _fill);

    _photo(canvas, drawn.zoom);

    // Title and range on the band.
    _centred(
      canvas,
      textPainter(widget.title, _titleStyle, maxLines: 1),
      30,
      194,
      18,
    );
    _centred(
      canvas,
      textPainter(widget.range, _rangeStyle, maxLines: 1),
      30,
      213,
      14,
    );

    // The pill, pressed by the loop's finger or by hand.
    final scale =
        (1 - (1 - _M.pressScale) * state.filmPress) *
        (1 - (1 - _M.pressScale) * (reduced ? 0 : state.stylePress));
    paintAbout(canvas, TrailRouteCardBlockState._pill.center, scale: scale, () {
      final pill = RRect.fromRectAndRadius(
        TrailRouteCardBlockState._pill,
        const Radius.circular(12),
      );
      _fill.color = rgb(0xFFFFFF, .22);
      canvas.drawRRect(pill, _fill);
      _stroke
        ..color = rgb(0xFFFFFF, .12)
        ..strokeWidth = 1;
      canvas.drawRRect(pill.deflate(.5), _stroke);
      final label = textPainter(widget.buttonLabel, _pillStyle, maxLines: 1);
      label.paint(
        canvas,
        TrailRouteCardBlockState._pill.center -
            Offset((label.width - .4) / 2, label.height / 2),
      );
    });

    // Difficulty and its three bars.
    final hard = textPainter(widget.difficulty, _difficultyStyle, maxLines: 1);
    _centred(canvas, hard, 25, 270, 18);
    var bx = 25 + hard.width + 7;
    for (var bar = 0; bar < 3; bar++) {
      final lit = bar < widget.level ? drawn.barLight(bar) : 0.0;
      final h = _barHeights[bar] * (1 + _M.barBump * math.sin(math.pi * lit));
      final rect = RRect.fromLTRBR(
        bx,
        284 - h,
        bx + 3.5,
        284,
        const Radius.circular(1),
      );
      _fill.color = rgb(0, .12);
      canvas.drawRRect(rect, _fill);
      if (lit > 0) {
        _fill.color = widget.accent.withValues(alpha: lit);
        canvas.drawRRect(rect, _fill);
      }
      bx += 6;
    }
    _centred(
      canvas,
      textPainter(widget.note, _noteStyle, maxLines: 1),
      25,
      290,
      14,
    );
    _fill.color = rgb(0xe6e6e6);
    canvas.drawRect(const Rect.fromLTWH(25, 311, 171, 1), _fill);

    _profile(canvas, drawn);

    // The three figures, counting up with the walk.
    if (drawn.share != _share || widget != _for) {
      _share = drawn.share;
      _for = widget;
      final climbed = (widget.elevationM * _M.climbShare(_share)).round();
      _values[0] = _M.distanceText(widget.distanceKm * _share);
      _values[1] = '${climbed}m';
      _values[2] = _M.durationText((widget.durationMin * _share).round());
      _labels[0] = widget.distanceLabel;
      _labels[1] = widget.elevationLabel;
      _labels[2] = widget.durationLabel;
    }
    final values = _values, labels = _labels;
    paintGroup(
      canvas,
      const Rect.fromLTWH(20, 315, 220, 40),
      drawn.statsOpacity,
      () {
        for (var i = 0; i < 3; i++) {
          _centred(
            canvas,
            textPainter(values[i], _valueStyle),
            _statLefts[i],
            319,
            18,
          );
          _centred(
            canvas,
            textPainter(labels[i], _labelStyle),
            _statLefts[i],
            338,
            12,
          );
        }
      },
    );

    _map(canvas, drawn);
  }

  void _photo(Canvas canvas, double zoom) {
    canvas
      ..save()
      ..clipRRect(_photoBox);
    _fill.color = rgb(0x656778);
    canvas.drawRect(_photoBox.outerRect, _fill);
    final image = TrailRouteCardPhoto.image;
    if (image != null) {
      final dst = _photoBox.outerRect;
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final fill = math.max(dst.width / iw, dst.height / ih);
      final sw = dst.width / fill, sh = dst.height / fill;
      final src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..filterQuality = FilterQuality.medium;
      paintAbout(canvas, dst.center, scale: zoom, () {
        canvas.drawImageRect(image, src, dst, _fill);
      });
    }
    _fill.shader = _band;
    canvas.drawRect(_photoBox.outerRect, _fill);
    _fill.shader = null;
    canvas.restore();
  }

  void _profile(Canvas canvas, TrailRouteCardState drawn) {
    if (drawn.ink <= 0) return;
    const width = 171.0, height = 38.0, base = height + 2;
    const profile = _M.profile;
    final n = profile.length;
    double px(int i) => width * i / (n - 1);
    double py(int i) => base - height * profile[i] * drawn.rise;
    _line
      ..reset()
      ..moveTo(px(0), py(0));
    for (var i = 1; i < n - 1; i++) {
      _line.quadraticBezierTo(
        px(i),
        py(i),
        (px(i) + px(i + 1)) / 2,
        (py(i) + py(i + 1)) / 2,
      );
    }
    _line
      ..lineTo(px(n - 1), py(n - 1))
      ..lineTo(width, base)
      ..lineTo(0, base)
      ..close();
    canvas
      ..save()
      ..translate(25, 352 - height - 2)
      ..clipRect(Rect.fromLTWH(0, 0, width * drawn.progress, base));
    final accent = state.widget.accent;
    _fill.shader = ui.Gradient.linear(
      const Offset(0, base - height),
      const Offset(0, base),
      [
        accent.withValues(alpha: .3 * drawn.ink),
        accent.withValues(alpha: .05 * drawn.ink),
      ],
    );
    _fill.color = const Color(0xFFFFFFFF);
    canvas.drawPath(_line, _fill);
    _fill.shader = null;
    canvas.restore();
  }

  /// Builds the route up to [progress] of its length into [path]; returns the point it reaches.
  static Offset _routeTo(Path path, double progress) {
    final reach =
        _M.clamp01(progress) * _routeLengths[_routeLengths.length - 1];
    var ex = _routeXY[0], ey = _routeXY[1];
    path
      ..reset()
      ..moveTo(ex, ey);
    for (var i = 1; i < _routeLengths.length; i++) {
      final x = _routeXY[i * 2], y = _routeXY[i * 2 + 1];
      if (_routeLengths[i] <= reach) {
        ex = x;
        ey = y;
      } else {
        final px = _routeXY[i * 2 - 2], py = _routeXY[i * 2 - 1];
        final t =
            (reach - _routeLengths[i - 1]) /
            (_routeLengths[i] - _routeLengths[i - 1]);
        ex = px + (x - px) * t;
        ey = py + (y - py) * t;
      }
      path.lineTo(ex, ey);
      if (_routeLengths[i] > reach) break;
    }
    return Offset(ex, ey);
  }

  void _map(Canvas canvas, TrailRouteCardState drawn) {
    canvas
      ..save()
      ..translate(220, 269);
    _fill.color = rgb(0xf3f3f3);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 104, 81),
        const Radius.circular(26),
      ),
      _fill,
    );
    if (_full.getBounds().isEmpty) _routeTo(_full, 1);
    _routePaint.color = rgb(0, .14);
    canvas.drawPath(_full, _routePaint);
    final end = _routeTo(_walked, drawn.progress);
    if (drawn.ink > 0) {
      _routePaint.color = rgb(_ink, drawn.ink);
      canvas.drawPath(_walked, _routePaint);
    }

    if (drawn.flag > 0) {
      final last = _routeXY.length - 2;
      final fx = _routeXY[last], fy = _routeXY[last + 1];
      final alpha = math.min(1.0, drawn.flag);
      paintAbout(canvas, Offset(fx, fy), scale: drawn.flag, () {
        _polePaint.color = rgb(_ink, alpha);
        canvas.drawLine(Offset(fx, fy), Offset(fx, fy - 13), _polePaint);
        _cloth
          ..reset()
          ..moveTo(fx, fy - 13)
          ..lineTo(fx + 8, fy - 13 + 3)
          ..lineTo(fx, fy - 13 + 6)
          ..close();
        _fill.color = state.widget.accent.withValues(alpha: alpha);
        canvas.drawPath(_cloth, _fill);
      });
    }

    final dot = drawn.dotAtStart ? Offset(_routeXY[0], _routeXY[1]) : end;
    _fill.color = rgb(0xf3f3f3, drawn.dot);
    canvas.drawCircle(dot, 4.8, _fill);
    _fill.color = rgb(_ink, drawn.dot);
    canvas.drawCircle(dot, 3.2, _fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final w = state.widget;
    return [
      CustomPainterSemantics(
        rect: const Rect.fromLTWH(11, 11, 318, 240),
        properties: SemanticsProperties(
          label: '${w.title}, ${w.range}',
          textDirection: TextDirection.ltr,
        ),
      ),
      CustomPainterSemantics(
        rect: TrailRouteCardBlockState._pill,
        properties: SemanticsProperties(
          label: w.buttonLabel,
          hint: 'Walks the trail on the map',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: state.directions,
        ),
      ),
      CustomPainterSemantics(
        rect: const Rect.fromLTWH(25, 270, 171, 82),
        properties: SemanticsProperties(
          label:
              '${w.difficulty}. ${w.note}. ${_M.distanceText(w.distanceKm)}, ${w.elevationM}m, ${_M.durationText(w.durationMin)}',
          textDirection: TextDirection.ltr,
        ),
      ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_Painter old) => false;
}
