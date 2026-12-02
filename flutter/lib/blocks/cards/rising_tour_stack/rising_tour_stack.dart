import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart';

typedef _M = RisingTourStackMotion;

/// A dark panel with a destination in huge condensed serif capitals and a stack of three tour cards.
/// The deck is dealt on appear: the letters arrive one after another, the front card rises from the
/// bottom edge, the two cards behind it pop up and the buttons fade in. Swiping the front card up
/// sends it away and brings the next destination forward; after the last one the deck is dealt again.
class RisingTourStack extends StatefulWidget {
  const RisingTourStack({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.destinations = risingTourDestinations,
    this.heading = 'Your Destination',
    this.availableLabel = 'Available',
    this.mapLabel = 'See on Map',
    this.onChange,
    this.onLike,
    this.onMap,
    this.onBook,
    this.onBack,
    this.onSearch,
  });

  /// Swipes through the destinations by itself and deals the deck again, in a loop (8 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [RisingTourStackMotion.loop]).
  final double? previewTime;
  final List<RisingTourDestination> destinations;
  final String heading, availableLabel, mapLabel;

  /// Called with the index of the destination that comes to the front.
  final ValueChanged<int>? onChange;

  /// Called with the destination's index and whether it is now liked.
  final void Function(int, bool)? onLike;
  final ValueChanged<int>? onMap, onBook;
  final VoidCallback? onBack, onSearch;

  @override
  State<RisingTourStack> createState() => RisingTourStackState();
}

class RisingTourStackState extends State<RisingTourStack>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The live deck after a touch (or without autoplay); the untouched loop replays its film into [_film].
  final live = RisingTourModel();
  final _film = RisingTourModel();
  final liked = <int>{};
  bool _touched = false;
  double _filmStart = 0;
  double? _resumeAt;
  int _shownIndex = 0;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _dragging = false;
  VelocityTracker? _velocity;

  int get count => widget.destinations.length;
  bool get _auto => widget.autoPlay && !reducedMotion && count > 0;

  @override
  void initState() {
    super.initState();
    // A self-playing deck starts dealt, so its loop begins and ends on the same frame; otherwise it is dealt on appear.
    live.deal(0, instant: widget.autoPlay);
    if (!RisingTourPhotos.ready) {
      RisingTourPhotos.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RisingTourStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _touched = false;
    _resumeAt = null;
    _filmStart = now;
    // Under Reduce Motion the deck is simply there.
    if (reduced) live.deal(now, instant: true);
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    // Autoplay never sleeps: after a touch it waits for the film's restart.
    if (_auto) return true;
    return _resumeAt != null || _dragging || !live.settled(now);
  }

  @override
  void onTick(double now, double dt) {
    live.update(now);
    final resume = _resumeAt;
    if (resume != null && now >= resume && _pointer == null) {
      _resumeAt = null;
      if (_auto) {
        // After a touch the loop waits, throws what is left of the deck and starts over.
        if (live.at != 0) {
          while (live.advance(resume, count, false)) {}
          _filmStart = resume + _M.tail;
        } else {
          _filmStart = resume;
        }
      }
    }
    if (_touched && _resumeAt == null && _auto && now >= _filmStart)
      _touched = false;
    _repaint.value++;
    _syncShown();
  }

  /// Loop time while the film is on screen, else null.
  double? get filmTime {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    if (_auto && !_touched) {
      final t = (now - _filmStart) % _M.loop;
      return t < 0 ? t + _M.loop : t;
    }
    return null;
  }

  /// The deck on screen and the clock it is read at.
  (RisingTourModel, double) get shown {
    final t = filmTime;
    if (t != null) {
      _film.replay(t, count);
      return (_film, t);
    }
    return (live, now);
  }

  void _syncShown() {
    final i = math.min(math.max(0, shown.$1.at), count - 1);
    if (i != _shownIndex && mounted) setState(() => _shownIndex = i);
  }

  /// Takes the deck over from the film where it is; the loop restarts 2.5 s after the last touch.
  void _touch() {
    if (!_touched) {
      final (model, t) = shown;
      live.copyFrom(model, now - t);
      _touched = true;
    }
    _resumeAt = _auto ? now + _M.idle : null;
    wake();
  }

  /// Throws the front card, as a swipe up does.
  void advance({double velocity = 0}) {
    if (widget.previewTime != null) return;
    _touch();
    if (live.advance(now, count, reducedMotion, velocity)) {
      HapticFeedback.lightImpact();
      widget.onChange?.call(live.at % count);
    }
    _repaint.value++;
    _syncShown();
  }

  void toggleLike() {
    if (widget.previewTime != null || count == 0) return;
    _touch();
    final i = math.min(math.max(0, live.at), count - 1);
    final now = this.now;
    HapticFeedback.lightImpact();
    final isLiked = liked.contains(i);
    if (isLiked) {
      liked.remove(i);
    } else {
      liked.add(i);
    }
    live.heartStart = now;
    widget.onLike?.call(i, !isLiked);
    _repaint.value++;
    setState(() {});
  }

  double _scaleFor(Size size) =>
      math.min(1.0, math.min(size.width / _M.width, size.height / _M.height));

  Offset _toPanel(Offset p) {
    final size = (context.findRenderObject() as RenderBox).size;
    final s = _scaleFor(size);
    return Offset(
      (p.dx - (size.width - _M.width * s) / 2) / s,
      (p.dy - (size.height - _M.height * s) / 2) / s,
    );
  }

  void _pointerDown(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _dragging = false;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final p = _toPanel(_down);
    if (!_dragging) {
      if ((e.localPosition - _down).distance < 6 ||
          p.dy < _M.stackTop ||
          p.dy > _M.buttonsTop)
        return;
      if (live.at >= count && _touched) return;
      _touch();
      if (live.at >= count) return;
      _dragging = true;
    }
    // Only upwards: the card follows the finger point for point.
    final s = _scaleFor((context.findRenderObject() as RenderBox).size);
    final dy = (e.localPosition.dy - _down.dy) / s;
    live.front.set(live.at + (-dy / _M.away).clamp(0.0, 1.0));
    _resumeAt = _auto ? now + _M.idle : null;
    wake();
    _repaint.value++;
  }

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final s = _scaleFor((context.findRenderObject() as RenderBox).size);
    if (_dragging) {
      _dragging = false;
      final vy = (_velocity?.getVelocity().pixelsPerSecond.dy ?? 0) / s;
      final dy = (e.localPosition.dy - _down.dy) / s;
      // Faster than this and even this spring would overshoot.
      final limit =
          math.sqrt(_M.frontStiffness) * (live.at + 1 - live.front.value(now));
      final velocity = math.min(limit, -vy / _M.away);
      if (-dy > _M.throwDistance || -vy > _M.throwSpeed) {
        advance(velocity: velocity);
      } else {
        live.front.retarget(live.at.toDouble(), now, 0);
        _touch();
      }
      _repaint.value++;
      return;
    }
    if ((e.localPosition - _down).distance > 10) return;
    final p = _toPanel(e.localPosition);
    final buttonsShown = _buttonsOpacity > .5;
    if (RisingTourLayout.back.contains(p)) {
      widget.onBack?.call();
    } else if (RisingTourLayout.search.contains(p)) {
      widget.onSearch?.call();
    } else if (buttonsShown && RisingTourLayout.book.contains(p)) {
      widget.onBook?.call(_shownIndex);
    } else if (buttonsShown && RisingTourLayout.map.contains(p)) {
      widget.onMap?.call(_shownIndex);
    } else if (buttonsShown && RisingTourLayout.like.contains(p)) {
      toggleLike();
    }
  }

  double get _buttonsOpacity {
    final (model, at) = shown;
    return _M.buttons(model.front.value(at), at - model.dealStart, count);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.destinations;
    final item = count == 0 ? null : d[_shownIndex];
    final next = count == 0 ? null : d[(_shownIndex + 1) % count];
    final isLiked = liked.contains(_shownIndex);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final s = _scaleFor(size);
        final origin = Offset(
          (size.width - _M.width * s) / 2,
          (size.height - _M.height * s) / 2,
        );
        Rect place(Rect r) => Rect.fromLTWH(
          origin.dx + r.left * s,
          origin.dy + r.top * s,
          r.width * s,
          r.height * s,
        );
        Widget button(Rect r, String label, VoidCallback? onTap) =>
            Positioned.fromRect(
              rect: place(r),
              child: Semantics(
                button: true,
                label: label,
                onTap: onTap,
                child: const SizedBox.expand(),
              ),
            );
        return Semantics(
          label: 'Tours: ${widget.heading}',
          hint: 'Swipe the front card up for the next destination',
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _pointerDown,
                  onPointerMove: _pointerMove,
                  onPointerUp: _pointerUp,
                  onPointerCancel: (_) {
                    _pointer = null;
                    _dragging = false;
                  },
                  child: CustomPaint(
                    painter: _RisingTourPainter(this, _repaint),
                  ),
                ),
              ),
              button(RisingTourLayout.back, 'Back', widget.onBack),
              button(RisingTourLayout.search, 'Search', widget.onSearch),
              if (item != null && next != null)
                Positioned.fromRect(
                  rect: place(
                    const Rect.fromLTWH(
                      0,
                      _M.stackTop,
                      _M.width,
                      _M.buttonsTop - _M.stackTop,
                    ),
                  ),
                  child: Semantics(
                    label: '${item.city}: ${item.title}, ${item.price}',
                    value: item.city,
                    increasedValue: next.city,
                    decreasedValue: item.city,
                    onIncrease: advance,
                    child: const SizedBox.expand(),
                  ),
                ),
              button(
                RisingTourLayout.book,
                widget.availableLabel,
                () => widget.onBook?.call(_shownIndex),
              ),
              button(
                RisingTourLayout.map,
                widget.mapLabel,
                () => widget.onMap?.call(_shownIndex),
              ),
              button(
                RisingTourLayout.like,
                isLiked ? 'Unlike' : 'Like',
                toggleLike,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Rects in panel points (340 x 600) shared by the painter, touch and semantics.
abstract final class RisingTourLayout {
  static const back = Rect.fromLTWH(16, _M.barY - 18, 36, 36);
  static const search = Rect.fromLTWH(_M.width - 52, _M.barY - 18, 36, 36);
  // Available 88, See on Map 140 and the heart 44, 8 apart, centred.
  static const _x0 = (_M.width - 288) / 2;
  static const book = Rect.fromLTWH(_x0, _M.buttonsTop, 88, _M.buttonHeight);
  static const map = Rect.fromLTWH(
    _x0 + 96,
    _M.buttonsTop,
    140,
    _M.buttonHeight,
  );
  static const like = Rect.fromLTWH(
    _x0 + 244,
    _M.buttonsTop,
    _M.buttonHeight,
    _M.buttonHeight,
  );
}

final _paths = <String, Path>{};

/// The Swift block's tiny SVG reader (M, L, C, Z), cached.
Path _svg(String d) => _paths[d] ??= () {
  final path = Path();
  final tokens = [
    for (final m in RegExp(r'[MLCZ]|-?[0-9.]+').allMatches(d)) m.group(0)!,
  ];
  var i = 0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    switch (tokens[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}();

const _serif = TextStyle(
  fontFamily: '.AppleSystemUIFontSerif',
  fontFamilyFallback: ['New York', 'Georgia', 'serif'],
  fontSize: _M.nameSize,
  color: Color(0xFFFFFFFF),
);

class _RisingTourPainter extends CustomPainter {
  _RisingTourPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final RisingTourStackState state;

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _cardShadow = Paint()
    ..color = rgb(0, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  final _panelShadow = Paint()
    ..color = rgb(0, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  final _pose = List<double>.filled(6, 0);

  static final _panel = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.width, _M.height),
    const Radius.circular(_M.radius),
  );
  static final _card = RRect.fromRectAndRadius(
    const Rect.fromLTWH(
      -_M.cardWidth / 2,
      -_M.cardHeight / 2,
      _M.cardWidth,
      _M.cardHeight,
    ),
    const Radius.circular(_M.cardRadius),
  );
  static final _background = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(0, 0),
      const Offset(0, _M.height),
      [rgb(0x2b3238), rgb(0x1c2126)],
    );

  RisingTourStack get widget => state.widget;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
    canvas.save();
    canvas.translate(
      (size.width - _M.width * s) / 2,
      (size.height - _M.height * s) / 2,
    );
    canvas.scale(s);

    final (model, at) = state.shown;
    final reduced = state.reducedMotion;
    final count = state.count;
    final f = model.front.value(at);
    final deal = math.min(_M.dealSeconds, at - model.dealStart);
    final type = math.min(_M.typeSeconds, at - model.typeStart);
    final shownIndex = count == 0
        ? 0
        : math.min(math.max(0, model.at), count - 1);

    canvas.drawRRect(_panel.shift(const Offset(0, 16)), _panelShadow);
    canvas.save();
    canvas.clipRRect(_panel);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _M.width, _M.height),
      _background,
    );

    _topBar(canvas);

    // The name: the previous one fades while the letters of the next arrive one by one.
    canvas.save();
    canvas.translate(_M.width / 2, _M.nameY);
    canvas.scale(_M.nameSqueeze, 1);
    final prev = model.prevIndex, name = model.nameIndex;
    if (prev >= 0 && prev < count) {
      _name(
        canvas,
        widget.destinations[prev].city,
        null,
        1 - math.min(1.0, type / _M.nameFade),
        reduced,
      );
    }
    if (name >= 0 && name < count)
      _name(canvas, widget.destinations[name].city, type, 1, reduced);
    canvas.restore();

    for (var i = count - 1; i >= 0; i--) {
      risingTourPose(_pose, i, f, deal, reduced);
      final opacity = _pose[3];
      if (opacity <= 0) continue;
      final center = Offset(
        _M.width / 2,
        _M.cardTop + _M.cardHeight / 2 + _pose[0],
      );
      final scale = _pose[1], rotation = _pose[2] * math.pi / 180;
      final cover = _pose[4], coverFar = _pose[5];
      final destination = widget.destinations[i];
      paintGroup(
        canvas,
        Rect.fromCircle(center: center, radius: 260),
        opacity,
        () {
          canvas.save();
          canvas.translate(center.dx, center.dy);
          canvas.rotate(rotation);
          canvas.scale(scale);
          canvas.drawRRect(_card.shift(const Offset(0, 10)), _cardShadow);
          canvas.translate(-_M.cardWidth / 2, -_M.cardHeight / 2);
          _cardFace(canvas, destination);
          if (cover > 0) {
            final shape = _card.shift(
              const Offset(_M.cardWidth / 2, _M.cardHeight / 2),
            );
            paintGroup(canvas, shape.outerRect, cover, () {
              canvas.drawRRect(shape, _fill..color = rgb(_M.coverNear));
              if (coverFar > 0)
                canvas.drawRRect(
                  shape,
                  _fill..color = rgb(_M.coverFar, coverFar),
                );
            });
          }
          canvas.restore();
        },
      );
    }

    final b = _M.buttons(f, at - model.dealStart, count);
    if (b > 0 && count > 0) {
      final lift = reduced ? 0.0 : (1 - b) * _M.buttonsRise;
      paintGroup(
        canvas,
        const Rect.fromLTWH(0, _M.buttonsTop - 4, _M.width, 60),
        b,
        () {
          canvas.save();
          canvas.translate(0, lift);
          _buttons(canvas, shownIndex, at - model.heartStart, reduced);
          canvas.restore();
        },
      );
    }
    canvas.restore();
    canvas.restore();
  }

  void _icon(Canvas canvas, String d, Offset at, double width) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.drawPath(_svg(d), _stroke..strokeWidth = width);
    canvas.restore();
  }

  void _topBar(Canvas canvas) {
    _stroke.color = rgb(0xffffff);
    _icon(
      canvas,
      _M.backIcon,
      RisingTourLayout.back.center - const Offset(10, 10),
      1.6,
    );
    _icon(
      canvas,
      _M.searchIcon,
      RisingTourLayout.search.center - const Offset(10, 10),
      1.6,
    );
    final heading = textPainter(
      widget.heading,
      typeStyle(13, rgb(0xffffff, .9)),
    );
    heading.paint(
      canvas,
      Offset(_M.width / 2 - heading.width / 2, _M.barY - heading.height / 2),
    );
  }

  /// The city in capitals, one painter per letter, centred on the origin. With [type] each letter fades in
  /// while it slides into place, one after another.
  void _name(
    Canvas canvas,
    String city,
    double? type,
    double opacity,
    bool reduced,
  ) {
    if (opacity <= 0) return;
    var width = 0.0;
    for (var i = 0; i < city.length; i++) {
      width += textPainter(city[i], _serif).width;
    }
    var x = -width / 2;
    for (var i = 0; i < city.length; i++) {
      final letter = textPainter(city[i], _serif);
      final e = type == null ? 1.0 : _M.letter(type, i);
      final a = e * opacity;
      if (a > 0) {
        final o = Offset(
          x + (reduced ? 0 : (1 - e) * _M.letterFromX),
          -letter.height / 2 + (reduced ? 0 : (1 - e) * _M.letterFromY),
        );
        if (a >= 1) {
          letter.paint(canvas, o);
        } else {
          paintGroup(
            canvas,
            o & letter.size,
            a,
            () => textPainter(city[i], _serif).paint(canvas, o),
          );
        }
      }
      x += letter.width;
    }
  }

  void _cardFace(Canvas canvas, RisingTourDestination item) {
    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight),
      const Radius.circular(_M.cardRadius),
    );
    canvas.drawRRect(card, _fill..color = rgb(0xffffff));

    const photo = Rect.fromLTWH(
      _M.photoInset,
      _M.photoInset,
      _M.cardWidth - _M.photoInset * 2,
      _M.photoHeight,
    );
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(photo, const Radius.circular(_M.photoRadius)),
    );
    canvas.drawRect(photo, _fill..color = rgb(item.tint));
    final image = RisingTourPhotos.images[item.photo];
    if (image != null) {
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final k = math.max(photo.width / iw, photo.height / ih);
      final sw = photo.width / k, sh = photo.height / k;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
        photo,
        _image,
      );
    }
    canvas.restore();

    // The rating pill.
    const pill = Rect.fromLTWH(14, 14, 60, 28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(14)),
      _fill..color = const Color.fromRGBO(38, 42, 46, .6),
    );
    final rating = textPainter(
      item.rating,
      typeStyle(12, rgb(0xffffff), weight: FontWeight.w600, tabular: true),
    );
    final rx = pill.center.dx - (16 + 5 + rating.width) / 2;
    canvas.save();
    canvas.translate(rx, pill.center.dy - 8);
    canvas.drawPath(_svg(_M.starIcon), _fill..color = rgb(_M.star));
    canvas.restore();
    rating.paint(canvas, Offset(rx + 21, pill.center.dy - rating.height / 2));

    final title = textPainter(
      item.title,
      typeStyle(15, rgb(0x14171a), weight: FontWeight.w600, kerning: -.2),
      width: 200,
      maxLines: 2,
    );
    title.paint(canvas, const Offset(20, 196));

    const price = Rect.fromLTWH(_M.cardWidth - 20 - 62, 199, 62, 30);
    canvas.drawRRect(
      RRect.fromRectAndRadius(price, const Radius.circular(15)),
      _fill..color = rgb(0xeeeff0),
    );
    final priceText = textPainter(
      item.price,
      typeStyle(14, rgb(0x14171a), weight: FontWeight.w700, tabular: true),
    );
    priceText.paint(
      canvas,
      price.center - Offset(priceText.width / 2, priceText.height / 2),
    );

    final text = textPainter(
      item.text,
      typeStyle(10, rgb(0x6a7076), lineHeight: 14),
      width: _M.cardWidth - 40,
      maxLines: 2,
    );
    text.paint(canvas, const Offset(20, 243 - 1));
  }

  void _buttons(Canvas canvas, int shown, double heartTime, bool reduced) {
    // Available.
    const book = RisingTourLayout.book;
    canvas.drawRRect(
      RRect.fromRectAndRadius(book, const Radius.circular(22)),
      _fill..color = rgb(0x1d3b2b),
    );
    final available = textPainter(
      widget.availableLabel,
      typeStyle(13, rgb(0x86e3a6), weight: FontWeight.w500),
    );
    available.paint(
      canvas,
      book.center - Offset(available.width / 2, available.height / 2),
    );

    // See on Map.
    const map = RisingTourLayout.map;
    canvas.drawRRect(
      RRect.fromRectAndRadius(map, const Radius.circular(22)),
      _fill..color = rgb(0x30363c),
    );
    final circle = Offset(map.left + 6 + 16, map.center.dy);
    canvas.drawCircle(circle, 16, _fill..color = rgb(0x474e55));
    _stroke.color = rgb(0xffffff);
    _icon(canvas, _M.mapIcon, circle - const Offset(9, 9), 1.4);
    final label = textPainter(
      widget.mapLabel,
      typeStyle(13, rgb(0xffffff), weight: FontWeight.w500),
    );
    label.paint(
      canvas,
      Offset(map.left + 6 + 32 + 9, map.center.dy - label.height / 2),
    );

    // The heart.
    const like = RisingTourLayout.like;
    canvas.drawCircle(
      like.center,
      _M.buttonHeight / 2,
      _fill..color = rgb(0x30363c),
    );
    final isLiked = state.liked.contains(shown);
    final pop = reduced
        ? 1.0
        : .7 + .3 * _M.springAt(heartTime, _M.heartStiffness, _M.heartDamping);
    paintAbout(canvas, like.center, () {
      canvas.save();
      canvas.translate(like.center.dx - 10, like.center.dy - 10);
      if (isLiked)
        canvas.drawPath(_svg(_M.heartIcon), _fill..color = rgb(_M.heart));
      _stroke
        ..color = rgb(isLiked ? _M.heart : 0xffffff)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.butt;
      canvas.drawPath(_svg(_M.heartIcon), _stroke);
      _stroke.strokeCap = StrokeCap.round;
      canvas.restore();
    }, scale: pop);
  }

  @override
  bool shouldRepaint(_RisingTourPainter old) => old.state != state;
}
