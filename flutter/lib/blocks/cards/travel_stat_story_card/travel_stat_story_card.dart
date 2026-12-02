import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show TravelStatStoryCardMotion, TssMotion;

const _dir = 'lib/blocks/cards/travel_stat_story_card';
typedef _M = TravelStatStoryCardMotion;

enum TravelStatStoryCardIcon { trail, waves, star }

/// A bundled photo (by asset name) and the flat colour shown until it is there.
class TravelStatStoryCardPhoto {
  const TravelStatStoryCardPhoto(this.asset, this.tint);
  final String asset;
  final Color tint;
}

class TravelStatStoryCardStory {
  const TravelStatStoryCardStory({
    required this.icon,
    required this.category,
    required this.tag,
    required this.figure,
    this.unit = '%',
    required this.headline,
    required this.detail,
    required this.glow,
    required this.thumbs,
    required this.cover,
  });

  final TravelStatStoryCardIcon icon;
  final String category;

  /// Label of the outlined pill.
  final String tag;

  /// The number the figure counts up to.
  final int figure;
  final String unit, headline, detail;

  /// Colour of the glow behind the story.
  final Color glow;

  /// The two pill-shaped thumbnails.
  final List<TravelStatStoryCardPhoto> thumbs;

  /// The photo that fills the card for a moment as the story comes in.
  final TravelStatStoryCardPhoto cover;

  static const samples = [
    TravelStatStoryCardStory(
      icon: TravelStatStoryCardIcon.trail,
      category: 'Backpacking',
      tag: 'Budget Travel',
      figure: 35,
      headline: 'backpackers visit Southeast Asia',
      detail:
          'every year to explore its rich culture and beautiful landscapes.',
      glow: Color(0xFFF2600C),
      thumbs: [
        TravelStatStoryCardPhoto('thumb0a', Color(0xFF778691)),
        TravelStatStoryCardPhoto('thumb0b', Color(0xFF6E6F80)),
      ],
      cover: TravelStatStoryCardPhoto('cover0', Color(0xFF849B9B)),
    ),
    TravelStatStoryCardStory(
      icon: TravelStatStoryCardIcon.waves,
      category: 'Island Hopping',
      tag: 'Slow Travel',
      figure: 62,
      headline: 'of island trips include a boat day',
      detail:
          'with snorkelling stops and sandbank picnics the most booked extras.',
      glow: Color(0xFF0B9C8F),
      thumbs: [
        TravelStatStoryCardPhoto('thumb1a', Color(0xFF4EC6C6)),
        TravelStatStoryCardPhoto('thumb1b', Color(0xFF5D8F89)),
      ],
      cover: TravelStatStoryCardPhoto('cover1', Color(0xFF588B90)),
    ),
    TravelStatStoryCardStory(
      icon: TravelStatStoryCardIcon.star,
      category: 'Stargazing',
      tag: 'Winter Travel',
      figure: 48,
      headline: 'of aurora trips are booked for March',
      detail: 'when long clear nights meet the mildest weather of the season.',
      glow: Color(0xFF6D3FF0),
      thumbs: [
        TravelStatStoryCardPhoto('thumb2a', Color(0xFF546187)),
        TravelStatStoryCardPhoto('thumb2b', Color(0xFF8F9EA4)),
      ],
      cover: TravelStatStoryCardPhoto('cover2', Color(0xFF434F6D)),
    ),
  ];
}

/// The bundled photos (copies of the Unsplash crops Swift loads), loaded once, by asset name.
abstract final class TravelStatStoryCardPhotos {
  static const names = [
    'thumb0a', 'thumb0b', 'cover0', 'thumb1a', 'thumb1b', 'cover1', //
    'thumb2a', 'thumb2b', 'cover2',
  ];
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == names.length;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final name in names) {
      final data = await rootBundle.load('$_dir/assets/$name.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[name] = (await codec.getNextFrame()).image;
    }
  }
}

/// A dark statistics card that tells one travel fact at a time, like a story: a glow in the
/// story's colour, a category and a tag, a large thin figure, two lines of text, two photo pills
/// and a segmented bar. A tap moves to the next story: the card blurs, a photo washes over it in
/// the new colour, and the new figure counts up while its segment starts to fill. With [autoPlay]
/// it moves on every 2.8 s.
class TravelStatStoryCard extends StatefulWidget {
  const TravelStatStoryCard({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.stories = TravelStatStoryCardStory.samples,
    this.onChange,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;
  final List<TravelStatStoryCardStory> stories;

  /// Called with the story's index when a tap moves on to it.
  final ValueChanged<int>? onChange;

  @override
  State<TravelStatStoryCard> createState() => TravelStatStoryCardState();
}

class TravelStatStoryCardState extends State<TravelStatStoryCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final motion = TssMotion();

  /// The story shown at [_since]. While [running], one more story has passed every 2.8 s after it.
  int _anchor = 0;
  double _since = -100;
  bool running = false, _resuming = false;

  /// The story on screen and the seconds since it came in, set by [_position].
  int index = 0;
  double elapsed = 0;

  bool _pressed = false;
  double _pressAt = -10, _pressFrom = 0;
  int? _pointer;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;
  int get _count => widget.stories.length;
  double get loop => _M.loopFor(_count);

  void _position() {
    final preview = widget.previewTime;
    final double passed;
    final bool turning;
    int anchor;
    if (preview != null) {
      passed = preview % loop + _M.story - _M.firstAt;
      turning = true;
      anchor = 0;
    } else {
      passed = now - _since;
      turning = running;
      anchor = _anchor;
    }
    if (!turning) {
      index = anchor;
      elapsed = passed;
      return;
    }
    final turns = (passed / _M.story + 1e-9).floor();
    index = (anchor + turns) % _count;
    elapsed = math.max(0, passed - turns * _M.story);
  }

  double get press {
    final k = ease(const Cubic(.23, 1, .32, 1), (now - _pressAt) / .13);
    return _pressFrom + ((_pressed ? 1 : 0) - _pressFrom) * k;
  }

  @override
  bool get moving =>
      !_previewing &&
      (running ||
          _resuming ||
          now - _since < _M.story + .1 ||
          now - _pressAt < .13);

  @override
  void initState() {
    super.initState();
    if (!TravelStatStoryCardPhotos.ready) {
      TravelStatStoryCardPhotos.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
    _start();
  }

  void _bump() => _frame.value++;

  /// The loop opens on a story that has long settled and moves on 0.9 s later.
  void _start() {
    _position();
    _anchor = index;
    _since = now - (_auto ? _M.story - _M.firstAt : _M.story + .2);
    running = _auto;
    _resuming = false;
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _start();

  @override
  void didUpdateWidget(TravelStatStoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _start();
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    // A touch takes over: the loop picks up from the tapped story once it has rested.
    if (_resuming && now - _since >= _M.resumeAfter) {
      _resuming = false;
      running = _auto;
    }
    _frame.value++;
  }

  /// Moves to the next story.
  void advance() {
    if (_previewing) return;
    _position();
    _anchor = (index + 1) % _count;
    _since = now;
    running = false;
    _resuming = true;
    widget.onChange?.call(_anchor);
    _frame.value++;
    wake();
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    _pressFrom = press;
    _pressed = value;
    _pressAt = now;
    if (value) HapticFeedback.lightImpact();
    _frame.value++;
    wake();
  }

  static final _shape = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.width, _M.height),
    const Radius.circular(_M.radius),
  );

  void _down(PointerDownEvent e) {
    if (_previewing || _pointer != null) return;
    if (!(Offset.zero & const Size(_M.width, _M.height)).contains(
      e.localPosition,
    ))
      return;
    _pointer = e.pointer;
    _setPressed(true);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _setPressed(
      const Rect.fromLTWH(
        0,
        0,
        _M.width,
        _M.height,
      ).inflate(30).contains(e.localPosition),
    );
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final tap = _pressed && e is PointerUpEvent;
    _setPressed(false);
    if (tap) advance();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: CustomPaint(
      size: const Size(_M.width, _M.height),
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

final _arrow = Path()
  ..moveTo(1.5, 10.5)
  ..lineTo(10.5, 1.5)
  ..moveTo(3.5, 1.5)
  ..lineTo(10.5, 1.5)
  ..lineTo(10.5, 8.5);

Path _poly(List<double> xy, {bool close = false}) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  if (close) p.close();
  return p;
}

final _trail = _poly([1.5, 13, 6, 4.5, 8.6, 9.2, 10.4, 6.4, 14.5, 13]);
final _waves =
    _poly([
      1.5,
      6.4,
      4.1,
      4.6,
      6.7,
      6.4,
      9.3,
      4.6,
      11.9,
      6.4,
      14.5,
      4.6,
    ])..addPath(
      _poly([1.5, 11.4, 4.1, 9.6, 6.7, 11.4, 9.3, 9.6, 11.9, 11.4, 14.5, 9.6]),
      Offset.zero,
    );
final _star = _poly([
  8, 1.5, 9.6, 6.4, 14.5, 8, 9.6, 9.6, 8, 14.5, 6.4, 9.6, 1.5, 8, 6.4, 6.4, //
], close: true);
final _caret = _poly([0, 0, 7, 0, 3.5, 4.5], close: true);

/// The figure's text per unit and value, made once, so the counting figure allocates nothing.
final _figures = <String, List<String?>>{};
String _figureText(int n, String unit) {
  if (n < 0 || n > 999) return '$n$unit';
  final list = _figures.putIfAbsent(
    unit,
    () => List<String?>.filled(1000, null),
  );
  return list[n] ??= '$n$unit';
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);
  final TravelStatStoryCardState state;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shadow = Paint()
    ..color = const Color.fromRGBO(46, 30, 18, .3)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
  static final _glows = <Color, (ui.Gradient, ui.Gradient)>{};
  static const _bounds = Rect.fromLTWH(0, 0, _M.width, _M.height);

  static final _category = typeStyle(
    12,
    rgb(0xFFFFFF, .92),
    weight: FontWeight.w500,
  );
  static final _tag = typeStyle(
    11.5,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w500,
  );
  static final _figure = typeStyle(
    78,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w300,
    kerning: -2.5,
    tabular: true,
  );
  static final _headline = typeStyle(
    13.5,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w600,
  );
  static final _detail = typeStyle(
    13,
    rgb(0xFFFFFF, .56),
    lineHeight: 13 * 1.193 + 2,
  );

  static (ui.Gradient, ui.Gradient) _glow(Color c) => _glows.putIfAbsent(
    c,
    () => (
      ui.Gradient.radial(
        const Offset(.3 * _M.width, 0),
        330,
        [
          c,
          c.withValues(alpha: .55),
          c.withValues(alpha: .12),
          c.withValues(alpha: 0),
        ],
        const [0, .42, .75, 1],
      ),
      ui.Gradient.radial(const Offset(.2 * _M.width, 1.05 * _M.height), 200, [
        c.withValues(alpha: .16),
        c.withValues(alpha: 0),
      ]),
    ),
  );

  void _image(Canvas canvas, TravelStatStoryCardPhoto photo, Rect dst) {
    _fill.color = photo.tint;
    canvas.drawRect(dst, _fill);
    final image = TravelStatStoryCardPhotos.images[photo.asset];
    if (image == null) return;
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final fill = math.max(dst.width / iw, dst.height / ih);
    final sw = dst.width / fill, sh = dst.height / fill;
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..filterQuality = FilterQuality.medium;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
      dst,
      _fill,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final stories = state.widget.stories;
    final count = stories.length;
    state._position();
    final index = state.index;
    final previous = (index + count - 1) % count;
    final m = state.motion..set(state.elapsed, calm: state.reducedMotion);

    paintAbout(canvas, _bounds.center, scale: 1 - .02 * state.press, () {
      canvas.drawRSuperellipse(
        TravelStatStoryCardState._shape.shift(const Offset(0, 20)),
        _shadow,
      );
      canvas
        ..save()
        ..clipRSuperellipse(TravelStatStoryCardState._shape);
      _fill.color = rgb(0x151413);
      canvas.drawRect(_bounds, _fill);
      for (var i = 0; i < count; i++) {
        final o = m.glow(i, index, previous);
        if (o <= 0) continue;
        final (a, b) = _glow(stories[i].glow);
        _fill.color = Color.fromRGBO(255, 255, 255, o);
        _fill.shader = a;
        canvas.drawRect(_bounds, _fill);
        _fill.shader = b;
        canvas.drawRect(_bounds, _fill);
      }
      _fill.shader = null;

      // What a story change blurs: the cover photo and the stories themselves.
      paintGroup(canvas, _bounds, 1, blur: m.blur, () {
        final cover = m.cover;
        if (cover > 0) {
          paintGroup(canvas, _bounds, cover, () {
            paintAbout(canvas, _bounds.center, scale: m.coverScale, () {
              _image(canvas, stories[index].cover, _bounds);
              _fill.color = stories[index].glow.withValues(alpha: .5);
              canvas.drawRect(_bounds, _fill);
            });
          });
        }
        for (var i = 0; i < count; i++) {
          if (i != index && i != previous) continue;
          _story(canvas, stories[i], i == index, m);
        }
      });

      // The round arrow button in the corner.
      const chip = Offset(
        _M.width - _M.edge - _M.chip / 2,
        _M.edge + _M.chip / 2,
      );
      _stroke
        ..color = rgb(0xFFFFFF, .42)
        ..strokeWidth = 1;
      canvas.drawCircle(chip, _M.chip / 2 - .5, _stroke);
      _stroke
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = 1.4;
      canvas
        ..save()
        ..translate(chip.dx - 6, chip.dy - 6)
        ..drawPath(_arrow, _stroke)
        ..restore();

      _segments(canvas, count, index, previous, m);
      canvas.restore();
    });
  }

  void _story(
    Canvas canvas,
    TravelStatStoryCardStory story,
    bool entering,
    TssMotion m,
  ) {
    double opacity(int part) => entering ? m.entering(part) : m.leaving;
    double lift(int part) => entering ? m.lift(part) : 0;
    final figure = entering ? m.count(story.figure) : story.figure;

    // 0: the header row.
    paintGroup(canvas, const Rect.fromLTWH(0, 0, _M.width, 60), opacity(0), () {
      canvas
        ..save()
        ..translate(_M.edge, _M.edge + lift(0));
      _fill.color = rgb(0xFFFFFF, .18);
      canvas.drawCircle(
        const Offset(_M.chip / 2, _M.chip / 2),
        _M.chip / 2,
        _fill,
      );
      canvas
        ..save()
        ..translate(_M.chip / 2 - 8, _M.chip / 2 - 8);
      if (story.icon == TravelStatStoryCardIcon.star) {
        _fill.color = const Color(0xFFFFFFFF);
        canvas.drawPath(_star, _fill);
      } else {
        _stroke
          ..color = const Color(0xFFFFFFFF)
          ..strokeWidth = 1.4;
        canvas.drawPath(
          story.icon == TravelStatStoryCardIcon.trail ? _trail : _waves,
          _stroke,
        );
      }
      canvas.restore();
      final category = textPainter(story.category, _category, maxLines: 1);
      category.paint(
        canvas,
        Offset(_M.chip + 9, (_M.chip - category.height) / 2),
      );
      final tag = textPainter(story.tag, _tag, maxLines: 1);
      const rowWidth = _M.width - _M.edge * 2 - _M.chip - 4;
      final pillWidth = 14 + tag.width + 6 + 7 + 14;
      final left = rowWidth - pillWidth;
      _stroke
        ..color = rgb(0xFFFFFF, .42)
        ..strokeWidth = 1;
      canvas.drawRRect(
        RRect.fromLTRBR(
          left + .5,
          .5,
          rowWidth - .5,
          _M.chip - .5,
          const Radius.circular(_M.chip / 2),
        ),
        _stroke,
      );
      tag.paint(canvas, Offset(left + 14, (_M.chip - tag.height) / 2));
      _fill.color = rgb(0xFFFFFF, .9);
      canvas
        ..save()
        ..translate(left + 14 + tag.width + 6, (_M.chip - 4.5) / 2)
        ..drawPath(_caret, _fill)
        ..restore();
      canvas.restore();
    });

    // 1: the figure and its arrow.
    paintGroup(
      canvas,
      const Rect.fromLTWH(0, 80, _M.width, 130),
      opacity(1),
      () {
        final text = textPainter(
          _figureText(figure, story.unit),
          _figure,
          maxLines: 1,
        );
        final y = _M.figureTop + lift(1);
        text.paint(
          canvas,
          Offset(_M.pad - 3, y + (_M.figureHeight - text.height) / 2),
        );
        _stroke
          ..color = rgb(0xFFFFFF, .9)
          ..strokeWidth = 1.4;
        canvas
          ..save()
          ..translate(_M.pad - 3 + text.width + 7, y + 21)
          ..scale(13 / 12)
          ..drawPath(_arrow, _stroke)
          ..restore();
      },
    );

    // 2: the two lines of text.
    paintGroup(
      canvas,
      const Rect.fromLTWH(0, 200, _M.width, 90),
      opacity(2),
      () {
        const w = _M.width - _M.pad * 2;
        final y = _M.textTop + lift(2);
        final headline = textPainter(
          story.headline,
          _headline,
          width: w,
          maxLines: 1,
        );
        headline.paint(canvas, Offset(_M.pad, y));
        textPainter(
          story.detail,
          _detail,
          width: w,
          maxLines: 2,
        ).paint(canvas, Offset(_M.pad, y + headline.height + 2 - 1));
      },
    );

    // 3: the photo pills.
    paintGroup(
      canvas,
      const Rect.fromLTWH(0, 285, _M.width, 80),
      opacity(3),
      () {
        var x = _M.pad;
        final y = _M.thumbTop + lift(3);
        for (var i = 0; i < math.min(2, story.thumbs.length); i++) {
          final rect = Rect.fromLTWH(x, y, _M.thumbWidth, _M.thumbHeight);
          canvas
            ..save()
            ..clipRRect(
              RRect.fromRectAndRadius(
                rect,
                const Radius.circular(_M.thumbHeight / 2),
              ),
            );
          _image(canvas, story.thumbs[i], rect);
          canvas.restore();
          x += _M.thumbWidth + 8;
        }
      },
    );
  }

  void _segments(
    Canvas canvas,
    int count,
    int index,
    int previous,
    TssMotion m,
  ) {
    final width = (_M.barWidth - _M.barGap * (count - 1)) / count;
    var x = (_M.width - _M.barWidth) / 2;
    const r = Radius.circular(_M.barHeight / 2);
    for (var i = 0; i < count; i++) {
      _fill.color = rgb(0xFFFFFF, .22);
      canvas.drawRRect(
        RRect.fromLTRBR(x, _M.barTop, x + width, _M.barTop + _M.barHeight, r),
        _fill,
      );
      final o = i == index ? 1.0 : (i == previous ? m.fading : 0.0);
      if (o > 0) {
        final lit = math.max(_M.barHeight, width * (i == index ? m.fill : 1));
        _fill.color = rgb(0xFFFFFF, o);
        canvas.drawRRect(
          RRect.fromLTRBR(x, _M.barTop, x + lit, _M.barTop + _M.barHeight, r),
          _fill,
        );
      }
      x += width + _M.barGap;
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final s = state.widget.stories[state.index];
    return [
      CustomPainterSemantics(
        rect: Offset.zero & size,
        properties: SemanticsProperties(
          label:
              '${s.category}. ${s.figure}${s.unit} ${s.headline} ${s.detail}',
          hint: 'Shows the next story',
          button: true,
          textDirection: TextDirection.ltr,
          onTap: state.advance,
        ),
      ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_Painter old) => old.state.index != state.index;
}
