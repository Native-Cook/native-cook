import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FannedGuideCardsMetrics;

/// One place on a card.
class FannedGuideCardsPlace {
  const FannedGuideCardsPlace({
    required this.name,
    required this.location,
    required this.photo,
    required this.tint,
  });

  final String name, location;

  /// Index of the bundled photo (the Swift version's Unsplash addresses, 400 x 470).
  final int photo;

  /// Flat colour shown under the photo.
  final Color tint;

  static const samples = [
    FannedGuideCardsPlace(
      name: 'Great Pyramid',
      location: 'Giza, Egypt',
      photo: 0,
      tint: Color(0xFFB5A794),
    ),
    FannedGuideCardsPlace(
      name: 'Cappadocia',
      location: 'Göreme, Turkey',
      photo: 1,
      tint: Color(0xFF7E8681),
    ),
    FannedGuideCardsPlace(
      name: 'Taj Mahal',
      location: 'Agra, India',
      photo: 2,
      tint: Color(0xFF969FAF),
    ),
  ];
}

/// The three bundled photos.
abstract final class FannedGuideCardsResources {
  static final photos = List<ui.Image?>.filled(3, null);
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (var i = 0; i < photos.length; i++) {
      final data = await rootBundle.load(
        'lib/blocks/cards/fanned_guide_cards/assets/photo$i.jpg',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      photos[i] = (await codec.getNextFrame()).image;
    }
  }
}

/// Three white photo cards fanned out, the middle one in front. Tapping a side card brings it to
/// the front on a spring while the front card takes its place and the third leans away; dragging the
/// front card sideways tilts it and, far enough, sends it to that side. The black "Book Now" pill
/// belongs to whichever card is in front. With [autoPlay] the side cards are tapped in turn (8.8 s
/// loop); a touch pauses the loop, which starts again 2 s after the last touch.
class FannedGuideCards extends StatefulWidget {
  const FannedGuideCards({
    super.key,
    this.autoPlay = true,
    this.places = FannedGuideCardsPlace.samples,
    this.tag = 'Top rated',
    this.action = 'Book Now',
    this.grid = true,
    this.onSelect,
    this.onBook,
    this.previewTime,
  });

  static const loop = _M.loop;

  final bool autoPlay;

  /// Three places: the left, the front and the right card.
  final List<FannedGuideCardsPlace> places;
  final String tag, action;

  /// Draws the faint diagonal grid behind the cards.
  final bool grid;

  /// Called with the place's index when a tap or a drag brings its card to the front, and when the
  /// pill of the front card is tapped.
  final ValueChanged<int>? onSelect, onBook;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<FannedGuideCards> createState() => _FannedGuideCardsState();
}

class _FannedGuideCardsState extends State<FannedGuideCards>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final _sim = FannedGuideCardsSim();
  bool _configured = false;

  // The pointer: which card it went down on, whether it presses the pill, whether it drags.
  int? _pointer;
  int _downCard = -1;
  Offset _down = Offset.zero;
  bool _dragging = false, _onPill = false;

  // The pill's press: from, to, since (sim time).
  double _pressFrom = 1, _pressTo = 1, _pressAt = -10;
  int _pressCard = -1;

  // Per-frame poses, reused.
  final _poses = [
    for (var i = 0; i < 3; i++) FannedGuideCardsPose(0, 0, 0, 1, 0),
  ];
  final _order = [0, 1, 2];

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    if (FannedGuideCardsResources.photos.contains(null)) {
      FannedGuideCardsResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  bool get _pressing => _sim.time - _pressAt < _M.pressTime;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_sim.looping ||
          _sim.hold > 0 ||
          _sim.touching ||
          _pointer != null ||
          _pressing ||
          _sim.deck.animating(_sim.time));

  @override
  void didChangeDependencies() {
    if (!_configured) {
      _configured = true;
      final reduced = MediaQuery.disableAnimationsOf(context);
      _sim.deck = FannedGuideCardsDeck(
        dealtAt: reduced || widget.previewTime != null ? null : 0,
      );
      _sim.looping = widget.autoPlay && !reduced && widget.previewTime == null;
    }
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    _sim
      ..looping = _auto
      ..clock = 0
      ..hold = 0;
  }

  @override
  void didUpdateWidget(FannedGuideCards oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime) {
      _sim
        ..looping = _auto
        ..clock = 0
        ..hold = 0;
    }
    _shownFront = _frontCard;
    _frame.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    _sim.advance(dt, reducedMotion);
    _frame.value++;
    _syncSemantics();
  }

  /// The card in front, as the semantics last showed it.
  late int _shownFront = _frontCard;

  int get _frontCard {
    final preview = widget.previewTime;
    return preview == null
        ? _sim.deck.cardAt(1)
        : FannedGuideCardsDeck.at(preview % _M.loop).cardAt(1);
  }

  /// A new painter (and so new semantics) only when the card in front changes.
  void _syncSemantics() {
    final front = _frontCard;
    if (front != _shownFront && mounted) setState(() => _shownFront = front);
  }

  /// Writes the poses to draw: the frozen loop's or the live deck's.
  void _posesNow() {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      final deck = FannedGuideCardsDeck.at(t);
      for (var i = 0; i < 3; i++) {
        deck.pose(i, t, false, _poses[i]);
      }
      return;
    }
    for (var i = 0; i < 3; i++) {
      _sim.deck.pose(i, _sim.time, reducedMotion, _poses[i]);
    }
  }

  double get _pressScale {
    final p = ease(easeOutStrong, (_sim.time - _pressAt) / _M.pressTime);
    return _pressFrom + (_pressTo - _pressFrom) * p;
  }

  void _press(bool down, int card) {
    final current = _pressScale;
    _pressFrom = current;
    _pressTo = down ? _M.pressScale : 1;
    _pressAt = _sim.time;
    _pressCard = card;
    if (down) HapticFeedback.lightImpact();
    wake();
  }

  // MARK: touch

  Offset _centre(Size size) => size.center(Offset.zero);

  /// The point in card [index]'s own coordinates (0...200, 0...300).
  Offset _local(int index, Offset p, Size size) {
    final pose = _poses[index];
    final d = p - _centre(size) - Offset(pose.x, pose.y);
    final a = -pose.angle * math.pi / 180;
    final c = math.cos(a), s = math.sin(a);
    return Offset(
      _M.cardWidth / 2 + (d.dx * c - d.dy * s) / pose.scale,
      _M.cardHeight / 2 + (d.dx * s + d.dy * c) / pose.scale,
    );
  }

  static final _cardShape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight),
    const Radius.circular(_M.radius),
  );
  static final _pillRect = const Rect.fromLTWH(
    _M.frame,
    _M.frame + _M.photoHeight + _M.nameHeight,
    _M.cardWidth - _M.frame * 2,
    _M.buttonHeight,
  );

  int _hit(Offset p, Size size) {
    _posesNow();
    _sortOrder();
    for (var k = 2; k >= 0; k--) {
      final i = _order[k];
      if (_cardShape.contains(_local(i, p, size))) return i;
    }
    return -1;
  }

  void _sortOrder() {
    // The card that is more in front lies on top, so two cards trade places as they pass.
    _order.sort((a, b) {
      final fa = clamp01(_poses[a].front) + a * .001,
          fb = clamp01(_poses[b].front) + b * .001;
      return fa.compareTo(fb);
    });
  }

  Size _size = Size.zero;

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final card = _hit(e.localPosition, _size);
    if (card < 0) return;
    _pointer = e.pointer;
    _downCard = card;
    _down = e.position;
    _dragging = false;
    _onPill =
        clamp01(_poses[card].front) > .5 &&
        _pillRect.contains(_local(card, e.localPosition, _size));
    if (_onPill) _press(true, card);
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.position - _down;
    if (!_dragging && d.distance >= _M.dragSlop) {
      _dragging = true;
      if (_onPill) {
        _onPill = false;
        _press(false, _downCard);
      }
    }
    if (!_dragging || _sim.deck.slotOf(_downCard) != 1) return;
    _sim
      ..touching = true
      ..deck.dragCard = _downCard
      ..deck.dragX = d.dx
      ..deck.dragY = d.dy;
    _frame.value++;
    _syncSemantics();
    wake();
  }

  void _onUp(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final index = _downCard;
    if (_dragging) {
      if (_sim.deck.dragCard == index) {
        _sim
          ..touching = false
          ..hold = _M.userHold;
        final dx = e.position.dx - _down.dx;
        if (!cancel && dx.abs() > _M.dragThrow) {
          final side = dx > 0 ? 2 : 0;
          var next = _sim.deck.cardAt(side);
          if (next < 0) next = index;
          _sim.deck.swap(side, _sim.time, reducedMotion);
          HapticFeedback.lightImpact();
          widget.onSelect?.call(next);
        } else {
          _sim.deck.settle(_sim.time, reducedMotion);
        }
      }
    } else if (!cancel) {
      if (_onPill) {
        _press(false, index);
        widget.onBook?.call(index);
      } else {
        _tap(index);
      }
    } else if (_onPill) {
      _press(false, index);
    }
    _onPill = false;
    _frame.value++;
    _syncSemantics();
    wake();
  }

  void _tap(int index) {
    final slot = _sim.deck.slotOf(index);
    if (slot == 1) return;
    _sim.hold = _M.userHold;
    _sim.deck.swap(slot, _sim.time, reducedMotion);
    HapticFeedback.lightImpact();
    widget.onSelect?.call(index);
    _frame.value++;
    _syncSemantics();
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _size = constraints.biggest;
      return Semantics(
        label: 'Guide cards',
        hint:
            'Tap a side card to bring it to the front, or drag the front card aside',
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: (e) => _onUp(e, cancel: true),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.grid)
                const RepaintBoundary(
                  child: CustomPaint(painter: _GridPainter()),
                ),
              CustomPaint(painter: _FannedGuideCardsPainter(this)),
            ],
          ),
        ),
      );
    },
  );
}

class _FannedGuideCardsPainter extends CustomPainter {
  _FannedGuideCardsPainter(this.state)
    : front = state._shownFront,
      super(repaint: state._frame);
  final _FannedGuideCardsState state;
  final int front;

  static final _sheet = RSuperellipse.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, _M.cardWidth, _M.cardHeight),
    const Radius.circular(_M.radius),
  );
  static final _deepShadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  static final _softShadow = Paint()
    ..color = const Color.fromRGBO(28, 40, 34, .14)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
  static final _white = Paint()..color = const Color(0xFFFFFFFF);
  static final _fill = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _arrow = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _photoShape = _buildPhotoShape();
  static final Path _arrowPath = Path()
    ..moveTo(2, 10)
    ..lineTo(10, 2)
    ..moveTo(3.5, 2)
    ..lineTo(10, 2)
    ..lineTo(10, 8.5);

  /// The photo's outline: a rounded rectangle whose top right corner curves in around the badge.
  static Path _buildPhotoShape() {
    const w = _M.photoWidth, h = _M.photoHeight, r = _M.photoRadius;
    const cx = w + _M.frame - _M.badgeInset - _M.badge;
    const cy = _M.badgeInset + _M.badge - _M.frame;
    const cut = _M.badge + _M.badgeGap;
    const f = _M.shoulder;
    final reach = math.sqrt((cut + f) * (cut + f) - (cy - f) * (cy - f));
    final lean = math.atan2(cy - f, reach) * 180 / math.pi;
    final path = Path()..moveTo(r, 0);
    void arc(
      Offset c,
      double radius,
      double start,
      double end,
      bool clockwise,
    ) {
      var sweep = clockwise ? -((start - end) % 360) : (end - start) % 360;
      if (sweep == 0) sweep = clockwise ? -360 : 360;
      path.arcTo(
        Rect.fromCircle(center: c, radius: radius),
        start * math.pi / 180,
        sweep * math.pi / 180,
        false,
      );
    }

    arc(Offset(cx - reach, f), f, -90, lean, false);
    arc(const Offset(cx, cy), cut, 180 + lean, 90 - lean, true);
    arc(Offset(w - f, cy + reach), f, 270 - lean, 360, false);
    arc(const Offset(w - r, h - r), r, 0, 90, false);
    arc(const Offset(r, h - r), r, 90, 180, false);
    arc(const Offset(r, r), r, 180, 270, false);
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    s
      .._posesNow()
      .._sortOrder();
    final centre = size.center(Offset.zero);
    for (final i in s._order) {
      if (i >= s.widget.places.length) continue;
      final pose = s._poses[i];
      canvas
        ..save()
        ..translate(centre.dx + pose.x, centre.dy + pose.y)
        ..rotate(pose.angle * math.pi / 180)
        ..scale(pose.scale)
        ..translate(-_M.cardWidth / 2, -_M.cardHeight / 2);
      final press = s._pressCard == i && s.widget.previewTime == null
          ? s._pressScale
          : 1.0;
      _card(canvas, s.widget.places[i], clamp01(pose.front), press);
      canvas.restore();
    }
  }

  void _card(
    Canvas canvas,
    FannedGuideCardsPlace place,
    double front,
    double press,
  ) {
    final w = state.widget;
    // The front card casts a second, deeper shadow.
    if (front > .001) {
      _deepShadow.color = Color.fromRGBO(28, 40, 34, .24 * front);
      canvas.drawRSuperellipse(_sheet.shift(const Offset(0, 22)), _deepShadow);
    }
    canvas
      ..drawRSuperellipse(_sheet.shift(const Offset(0, 6)), _softShadow)
      ..drawRSuperellipse(_sheet, _white);

    // The photo.
    canvas
      ..save()
      ..translate(_M.frame, _M.frame)
      ..clipPath(_photoShape);
    const box = Rect.fromLTWH(0, 0, _M.photoWidth, _M.photoHeight);
    canvas.drawRect(box, _fill..color = place.tint);
    final image = FannedGuideCardsResources.photos[place.photo];
    if (image != null) {
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final k = math.max(box.width / iw, box.height / ih);
      final sw = box.width / k, sh = box.height / k;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
        box,
        _image,
      );
    }
    canvas.restore();

    // The tag.
    final tag = textPainter(
      w.tag,
      typeStyle(9.5, const Color(0xFFFFFFFF), weight: FontWeight.w500),
    );
    final tagRect = Rect.fromLTWH(
      _M.frame + 8,
      _M.frame + 8,
      tag.width + 18,
      20,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tagRect, const Radius.circular(10)),
      _fill..color = const Color.fromRGBO(20, 20, 20, .55),
    );
    tag.paint(
      canvas,
      Offset(tagRect.left + 9, tagRect.center.dy - tag.height / 2),
    );

    // The badge with its arrow.
    const badgeCentre = Offset(
      _M.cardWidth - _M.badgeInset - _M.badge,
      _M.badgeInset + _M.badge,
    );
    canvas
      ..drawCircle(
        badgeCentre,
        _M.badge,
        _fill..color = const Color(0xFF161616),
      )
      ..save()
      ..translate(badgeCentre.dx - 6, badgeCentre.dy - 6)
      ..drawPath(_arrowPath, _arrow)
      ..restore();

    // Name and location.
    const rowTop = _M.frame + _M.photoHeight;
    final name = textPainter(
      place.name,
      typeStyle(15, const Color(0xFF1C1C1C), kerning: -.3),
      maxLines: 1,
    );
    final location = textPainter(
      place.location,
      typeStyle(10.5, const Color(0xFF8A8A8A)),
      maxLines: 1,
    );
    location.paint(
      canvas,
      Offset(
        _M.cardWidth - 14 - location.width,
        rowTop + (_M.nameHeight - location.height) / 2,
      ),
    );
    name.paint(canvas, Offset(14, rowTop + (_M.nameHeight - name.height) / 2));

    // The pill: grey, with the black one fading onto the card that comes to the front.
    final pill = _FannedGuideCardsState._pillRect;
    canvas.save();
    if (press != 1) {
      canvas
        ..translate(pill.center.dx, pill.center.dy)
        ..scale(press)
        ..translate(-pill.center.dx, -pill.center.dy);
    }
    final capsule = RRect.fromRectAndRadius(
      pill,
      Radius.circular(pill.height / 2),
    );
    canvas.drawRRect(capsule, _fill..color = const Color(0xFFEFEFEE));
    final grey = textPainter(
      w.action,
      typeStyle(12.5, const Color(0xFFA3A3A3), weight: FontWeight.w600),
      maxLines: 1,
    );
    grey.paint(canvas, pill.center - Offset(grey.width / 2, grey.height / 2));
    paintGroup(canvas, pill, front, () {
      canvas.drawRRect(capsule, _fill..color = const Color(0xFF1B1B1B));
      final white = textPainter(
        w.action,
        typeStyle(12.5, const Color(0xFFFFFFFF), weight: FontWeight.w600),
        maxLines: 1,
      );
      white.paint(
        canvas,
        pill.center - Offset(white.width / 2, white.height / 2),
      );
    });
    canvas.restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final s = state;
    final centre = size.center(Offset.zero);
    final places = s.widget.places;
    return [
      for (var i = 0; i < 3 && i < places.length; i++)
        CustomPainterSemantics(
          rect: Rect.fromCenter(
            center: centre + Offset(s._poses[i].x, s._poses[i].y),
            width: _M.cardWidth * s._poses[i].scale,
            height: _M.cardHeight * s._poses[i].scale,
          ),
          properties: SemanticsProperties(
            label: '${places[i].name}, ${places[i].location}. ${s.widget.tag}',
            hint: i == s._shownFront
                ? 'In front'
                : 'Double tap to bring to the front',
            button: true,
            textDirection: TextDirection.ltr,
            onTap: s.widget.previewTime == null ? () => s._tap(i) : null,
          ),
        ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_FannedGuideCardsPainter old) =>
      old.front != front;

  @override
  bool shouldRepaint(_FannedGuideCardsPainter old) => old.state != state;
}

/// A diagonal grid that fades out towards its edges, so it needs no frame.
class _GridPainter extends CustomPainter {
  const _GridPainter();

  static const _size = 500.0, _pitch = 24.0;
  static final Path _lines = () {
    final p = Path();
    for (var offset = -_size; offset <= _size; offset += _pitch) {
      p
        ..moveTo(offset, 0)
        ..lineTo(offset + _size, _size)
        ..moveTo(offset + _size, 0)
        ..lineTo(offset, _size);
    }
    return p;
  }();
  static final Paint _paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..shader = ui.Gradient.radial(
      const Offset(_size / 2, _size / 2),
      _size / 2,
      [rgb(0x7D8A82, .34), rgb(0x7D8A82, 0)],
    );

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    canvas
      ..save()
      ..translate(c.dx - _size / 2, c.dy - _size / 2)
      ..clipRect(const Rect.fromLTWH(0, 0, _size, _size))
      ..drawPath(_lines, _paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_GridPainter old) => false;
}
