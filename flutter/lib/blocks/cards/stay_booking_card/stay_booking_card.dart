import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'stays.dart';

export 'stays.dart';

typedef _M = StayBookingCardMotion;

/// A photo card for a place to stay: its lower part sinks, blurred, into a deep tint that carries the
/// name, the address, three facts, the price and a "Reserve Now" button. A sideways swipe changes the
/// stay: the photo slides with parallax, the texts follow one after another, the tint changes colour
/// and the price rolls like a counter. A tap on the button shrinks it to a circle, draws a check and
/// widens it again as "Reserved".
class StayBookingCard extends StatefulWidget {
  const StayBookingCard({
    super.key,
    this.stays = stayBookingCardStays,
    this.autoPlay = true,
    this.previewTime,
    this.bedsLabel = 'Bed',
    this.bathsLabel = 'Baths',
    this.areaLabel = 'Sqft',
    this.currency = r'$',
    this.reserveLabel = 'Reserve Now',
    this.reservedLabel = 'Reserved',
    this.onChange,
    this.onReserve,
  });

  /// The stays, in a ring. At least three; their photos are the bundled ones.
  final List<StayBookingCardStay> stays;

  /// Swipes through the stays and reserves the last one, as if a finger did it.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;
  final String bedsLabel,
      bathsLabel,
      areaLabel,
      currency,
      reserveLabel,
      reservedLabel;

  /// Called with the index of the stay the card is settling on.
  final ValueChanged<int>? onChange;

  /// Called with the index of the stay when it is reserved.
  final ValueChanged<int>? onReserve;

  @override
  State<StayBookingCard> createState() => StayBookingCardState();
}

class StayBookingCardState extends State<StayBookingCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final pager = StayBookingCardPager();
  final _preview = StayBookingCardPager();
  double? _previewAt;

  double _awakeUntil = -1;
  bool _synced = false;
  int _current = 0;
  int _reserved = -1;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _dragging = false;
  bool _onButton = false;

  // The button's press scale (ButtonStyle: 0.97 over 0.13 s).
  bool _pressed = false;
  double _pressFrom = 1, _pressAt = -1;

  int get _count => widget.stays.length;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The pager on screen: a replay of the loop for [StayBookingCard.previewTime], else the live one.
  StayBookingCardPager get shown {
    final t = widget.previewTime;
    if (t == null) return pager;
    final at = t % _M.loopFor(_count);
    if (_previewAt != at) {
      _previewAt = at;
      _preview.reset(looping: true);
      final steps = (at * 60).round();
      for (var i = 0; i < steps; i++) {
        _preview.advance(1 / 60, _count);
      }
    }
    return _preview;
  }

  double get pressScale {
    if (_pressAt < 0) return _pressed ? .97 : 1;
    final to = _pressed ? .97 : 1.0;
    return _pressFrom +
        (to - _pressFrom) * ease(easeOutStrong, (now - _pressAt) / .13);
  }

  @override
  void initState() {
    super.initState();
    assert(
      widget.stays.length >= 3,
      'StayBookingCard needs at least three stays',
    );
    if (!StayBookingCardPhotos.ready) {
      StayBookingCardPhotos.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void didChangeDependencies() {
    if (!_synced) {
      // Before the clock's first wake, so `moving` already sees the loop.
      _synced = true;
      pager.sync(
        looping: widget.autoPlay && !MediaQuery.disableAnimationsOf(context),
      );
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(StayBookingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) pager.sync(looping: _auto);
    _previewAt = null;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) =>
      pager.sync(looping: widget.autoPlay && !reduced);

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (pager.looping || pager.touching || now < _awakeUntil);

  @override
  void onTick(double now, double dt) {
    pager.advance(dt, _count);
    _repaint.value++;
    final current = wrapIndex(pager.target.round(), _count);
    if (current != _current || pager.reserved != _reserved) {
      final changed = current != _current;
      _current = current;
      _reserved = pager.reserved;
      scheduleMicrotask(() {
        if (!mounted) return;
        setState(() {});
        if (changed) widget.onChange?.call(current);
      });
    }
  }

  /// A touch takes over from the loop, which starts again from rest a little later.
  void _touch() {
    pager.hold = _M.userHold;
    _awakeUntil = now + _M.userHold + _M.reserve;
    wake();
  }

  double get _scale {
    final size = (context.findRenderObject()! as RenderBox).size;
    return math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
  }

  Offset _toCard(Offset p) {
    final size = (context.findRenderObject()! as RenderBox).size;
    final s = _scale;
    return Offset(
      (p.dx - (size.width - _M.width * s) / 2) / s,
      (p.dy - (size.height - _M.height * s) / 2) / s,
    );
  }

  static const _buttonRect = Rect.fromLTWH(
    _M.width - _M.pad - _M.buttonWidth,
    _M.rowY,
    _M.buttonWidth,
    _M.rowHeight,
  );

  void _press(bool down) {
    if (_pressed == down) return;
    _pressFrom = pressScale;
    _pressed = down;
    _pressAt = now;
    _awakeUntil = math.max(_awakeUntil, now + .2);
    wake();
  }

  void _pointerDown(PointerDownEvent event) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = _toCard(event.localPosition);
    if (!(Offset.zero & const Size(_M.width, _M.height)).contains(p)) return;
    _pointer = event.pointer;
    _down = event.localPosition;
    _dragging = false;
    _onButton = _buttonRect.contains(p);
    if (_onButton) _press(true);
  }

  void _pointerMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final dx = (event.localPosition - _down).dx / _scale;
    if (!_dragging) {
      if ((event.localPosition - _down).distance / _scale < _M.dragSlop) return;
      _dragging = true;
      if (_onButton) _press(false);
    }
    _touch();
    if (!pager.touching) {
      pager.touching = true;
      pager.grabbed = pager.pos;
    }
    // One stay at most per swipe.
    final home = pager.grabbed.roundToDouble();
    pager.pos = math.min(
      home + 1,
      math.max(home - 1, pager.grabbed - dx / _M.dragSpan),
    );
    _repaint.value++;
  }

  void _pointerUp(PointerEvent event, {bool cancelled = false}) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    if (_onButton) _press(false);
    if (_dragging) {
      _dragging = false;
      if (!pager.touching) return;
      pager.touching = false;
      final home = pager.grabbed.roundToDouble();
      final landing = (pager.pos + pager.velocity * _M.throwTime)
          .roundToDouble();
      final next = math.min(home + 1, math.max(home - 1, landing));
      if (next != pager.target.roundToDouble()) HapticFeedback.selectionClick();
      pager.target = next;
      wake();
    } else if (!cancelled &&
        _onButton &&
        _buttonRect.contains(_toCard(event.localPosition))) {
      reserveCurrent();
    }
  }

  /// The button's action: reserves the stay in view, or takes the reservation back.
  void reserveCurrent() {
    _touch();
    HapticFeedback.lightImpact();
    final index = wrapIndex(pager.target.round(), _count);
    if (pager.reserved == index) {
      pager.reserved = -1;
    } else {
      pager.reserved = index;
      widget.onReserve?.call(index);
    }
    _repaint.value++;
    setState(() {});
  }

  void _step(int delta) {
    _touch();
    pager.target = pager.target.roundToDouble() + delta;
    _repaint.value++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final stays = widget.stays;
    final current = wrapIndex(shown.target.round(), _count);
    final stay = stays[current];
    String describe(StayBookingCardStay s) =>
        '${s.name}, ${s.address}, ${widget.currency}${s.price} per night';
    final reserved = shown.reserved == current;
    return LayoutBuilder(
      builder: (context, box) {
        final s = math.min(
          1.0,
          math.min(box.maxWidth / _M.width, box.maxHeight / _M.height),
        );
        final origin = Offset(
          (box.maxWidth - _M.width * s) / 2,
          (box.maxHeight - _M.height * s) / 2,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                label: 'Stays',
                hint: 'Swipe left or right to change the stay',
                value: describe(stay),
                increasedValue: describe(stays[wrapIndex(current + 1, _count)]),
                decreasedValue: describe(stays[wrapIndex(current - 1, _count)]),
                onIncrease: () => _step(1),
                onDecrease: () => _step(-1),
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _pointerDown,
                  onPointerMove: _pointerMove,
                  onPointerUp: _pointerUp,
                  onPointerCancel: (e) => _pointerUp(e, cancelled: true),
                  child: CustomPaint(
                    painter: _StayBookingCardPainter(this, _repaint),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
            Positioned(
              left: origin.dx + _buttonRect.left * s,
              top: origin.dy + _buttonRect.top * s,
              width: _buttonRect.width * s,
              height: _buttonRect.height * s,
              child: Semantics(
                container: true,
                button: true,
                label: reserved ? widget.reservedLabel : widget.reserveLabel,
                onTap: reserveCurrent,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Polylines of an icon in a 16 × 16 box, as x, y pairs (the same strokes in every stack).
const _icons = <List<List<double>>>[
  // map
  [
    [2, 4, 6, 2.5, 10, 4, 14, 2.5, 14, 12, 10, 13.5, 6, 12, 2, 13.5, 2, 4],
    [6, 2.5, 6, 12],
    [10, 4, 10, 13.5],
  ],
  // bed
  [
    [1.8, 13, 1.8, 4.5],
    [1.8, 10.5, 14.2, 10.5],
    [14.2, 13, 14.2, 8.2, 7.2, 8.2, 7.2, 10.5],
    [3.4, 8.4, 5.6, 8.4],
  ],
  // bath
  [
    [1.5, 8.5, 14.5, 8.5],
    [2.5, 8.5, 3.2, 12, 4.6, 13, 11.4, 13, 12.8, 12, 13.5, 8.5],
    [4, 8.5, 4, 3.6, 5.2, 2.6, 6.6, 3.6],
  ],
  // area
  [
    [2.5, 2.5, 13.5, 2.5, 13.5, 13.5, 2.5, 13.5, 2.5, 2.5],
    [5.5, 10.5, 10.5, 5.5],
    [8, 5.5, 10.5, 5.5, 10.5, 8],
    [5.5, 8, 5.5, 10.5, 8, 10.5],
  ],
];

final List<Path> _iconPaths = [
  for (final icon in _icons)
    () {
      const unit = 14.0 / 16;
      final path = Path();
      for (final line in icon) {
        for (var i = 0; i < line.length; i += 2) {
          if (i == 0) {
            path.moveTo(line[i] * unit, line[i + 1] * unit);
          } else {
            path.lineTo(line[i] * unit, line[i + 1] * unit);
          }
        }
      }
      return path;
    }(),
];

class _StayBookingCardPainter extends CustomPainter {
  _StayBookingCardPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final StayBookingCardState state;

  static const _card = Rect.fromLTWH(0, 0, _M.width, _M.height);
  static final _shape = RSuperellipse.fromRectAndRadius(
    _card,
    const Radius.circular(_M.radius),
  );
  static final _shadow = Paint()
    ..color = const Color.fromRGBO(30, 34, 40, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13);
  static final _blurMask = Paint()
    ..blendMode = BlendMode.dstIn
    ..shader = ui.Gradient.linear(
      const Offset(0, _M.blurFrom),
      const Offset(0, _M.blurTo),
      const [Color(0x00000000), Color(0xFF000000)],
    );
  static final _tints = <int, Shader>{};
  final _fill = Paint();
  final _layer = Paint();
  final _icon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _check = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _checkPath = Path();

  static final _white74 = rgb(0xFFFFFF, .74);
  static const _white = Color(0xFFFFFFFF);

  bool get _reduced => state.reducedMotion;

  /// Opens an opacity layer when 0 < [alpha] < 1; returns false when nothing is to be drawn.
  bool _open(Canvas canvas, Rect bounds, double alpha) {
    if (alpha <= .001) return false;
    if (alpha < .999) {
      _layer.color = Color.fromRGBO(255, 255, 255, alpha);
      canvas.saveLayer(bounds, _layer);
    } else {
      canvas.save();
    }
    return true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(
      1.0,
      math.min(size.width / _M.width, size.height / _M.height),
    );
    canvas
      ..save()
      ..translate(
        (size.width - _M.width * s) / 2,
        (size.height - _M.height * s) / 2,
      )
      ..scale(s);
    canvas.drawRSuperellipse(_shape.shift(const Offset(0, 18)), _shadow);
    canvas
      ..save()
      ..clipRSuperellipse(_shape);
    _paintCard(canvas);
    canvas
      ..restore()
      ..restore();
  }

  void _paintCard(Canvas canvas) {
    final pager = state.shown;
    final stays = state.widget.stays;
    final count = stays.length;
    final pos = pager.pos;

    // The photos: nearer ones first, the one further away over them.
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < count; i++) {
        final place = centered(i, pos, count);
        if ((place.abs() > .5) != (pass == 1)) continue;
        _paintPhoto(canvas, stays[i], place);
      }
    }

    // The tint under the texts, in the colour of the stay in view.
    for (var i = 0; i < count; i++) {
      final w = weight(centered(i, pos, count));
      if (w <= .001) continue;
      final tint = stays[i].tint;
      _fill
        ..color = Color.fromRGBO(255, 255, 255, w)
        ..shader = _tints[tint] ??= ui.Gradient.linear(
          const Offset(0, _M.tintY),
          const Offset(0, _M.height),
          [rgb(tint, 0), rgb(tint, .55), rgb(tint, .92), rgb(tint, .97)],
          const [0, .38, .66, 1],
        );
      canvas.drawRect(
        const Rect.fromLTWH(0, _M.tintY, _M.width, _M.height - _M.tintY),
        _fill,
      );
    }
    _fill.shader = null;

    _paintDots(canvas, pos, count);
    for (var i = 0; i < count; i++) {
      _paintTexts(canvas, stays[i], centered(i, pos, count));
    }
    _paintPrice(canvas, pos, stays);
    final current = wrapIndex(pager.target.round(), count);
    _paintButton(canvas, stays[current], pager.confirm);
  }

  void _paintPhoto(Canvas canvas, StayBookingCardStay stay, double place) {
    final reduced = _reduced;
    final alpha = reduced ? crossFade(place) : 1.0;
    if (alpha <= .001 || (!reduced && place.abs() >= 1)) return;
    final slide = reduced ? 0.0 : place * _M.width;
    canvas
      ..save()
      ..translate(slide, 0)
      ..clipRect(_card);
    final layered = alpha < .999;
    if (layered) {
      _layer.color = Color.fromRGBO(255, 255, 255, alpha);
      canvas.saveLayer(_card, _layer);
    }
    final x =
        -(_M.photoWidth - _M.width) / 2 -
        (reduced ? 0 : place * _M.width * _M.parallax);
    final frame = Rect.fromLTWH(x, 0, _M.photoWidth, _M.height);
    _fill.color = rgb(stay.tint);
    canvas.drawRect(_card, _fill);
    final image = StayBookingCardPhotos.images[stay.photo];
    final blurred = StayBookingCardPhotos.blurred[stay.photo];
    if (image != null && blurred != null) {
      canvas.save();
      canvas.clipRect(frame);
      paintCover(canvas, image, frame);
      canvas.restore();
      // The blurred copy, faded in from `blurFrom` down to `blurTo`.
      canvas.saveLayer(_card, Paint());
      canvas.drawImageRect(
        blurred,
        Rect.fromLTWH(
          0,
          0,
          blurred.width.toDouble(),
          blurred.height.toDouble(),
        ),
        frame,
        _fill..color = _white,
      );
      canvas.drawRect(_card, _blurMask);
      canvas.restore();
    }
    if (layered) canvas.restore();
    canvas.restore();
  }

  void _paintDots(Canvas canvas, double pos, int count) {
    var total = 5.0 * (count - 1);
    for (var i = 0; i < count; i++) {
      total += 6 + 10 * weight(centered(i, pos, count));
    }
    var x = (_M.width - total) / 2;
    for (var i = 0; i < count; i++) {
      final on = weight(centered(i, pos, count));
      final w = 6 + 10 * on;
      _fill.color = Color.fromRGBO(255, 255, 255, .45 + .55 * on);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, _M.dotsY, w, 6),
          const Radius.circular(3),
        ),
        _fill,
      );
      x += w + 5;
    }
  }

  void _paintIcon(Canvas canvas, int icon, double x, double y, Color color) {
    _icon.color = color;
    canvas
      ..save()
      ..translate(x, y)
      ..drawPath(_iconPaths[icon], _icon)
      ..restore();
  }

  /// Name, address and facts of one stay: each line travels a little further than the one above.
  void _paintTexts(Canvas canvas, StayBookingCardStay stay, double place) {
    if (place.abs() >= 1) return;
    final shift = _reduced ? 0.0 : place;
    final w = state.widget;

    // Name.
    final name = textPainter(
      stay.name,
      typeStyle(19, _white, weight: FontWeight.w600),
      maxLines: 1,
    );
    var x = _M.pad + shift * _M.travel;
    if (_open(
      canvas,
      Rect.fromLTWH(x - 2, _M.nameY - 4, _M.width, 32),
      lineFade(place, 0),
    )) {
      name.paint(canvas, Offset(x, _M.nameY + (24 - name.height) / 2));
      canvas.restore();
    }

    // Address.
    x = _M.pad + shift * (_M.travel + _M.stagger);
    if (_open(
      canvas,
      Rect.fromLTWH(x - 2, _M.addressY - 4, _M.width, 26),
      lineFade(place, 1),
    )) {
      final address = textPainter(
        stay.address,
        typeStyle(13, _white74),
        maxLines: 1,
      );
      _paintIcon(canvas, 0, x, _M.addressY + 2, _white74);
      address.paint(
        canvas,
        Offset(x + 19, _M.addressY + (18 - address.height) / 2),
      );
      canvas.restore();
    }

    // Facts: three equal columns split by hairlines.
    x = _M.pad + shift * (_M.travel + _M.stagger * 2);
    const rowWidth = _M.width - _M.pad * 2;
    const column = (rowWidth - 2) / 3;
    if (_open(
      canvas,
      Rect.fromLTWH(x - 2, _M.factsY - 4, rowWidth + 4, 28),
      lineFade(place, 2),
    )) {
      _fill.color = rgb(0xFFFFFF, .25);
      canvas
        ..drawRect(Rect.fromLTWH(x + column, _M.factsY, 1, 20), _fill)
        ..drawRect(Rect.fromLTWH(x + column * 2 + 1, _M.factsY, 1, 20), _fill);
      _paintFact(canvas, 1, w.bedsLabel, stay.beds, x, column, 0);
      _paintFact(
        canvas,
        2,
        w.bathsLabel,
        stay.baths,
        x + column + 1,
        column,
        .5,
      );
      _paintFact(
        canvas,
        3,
        w.areaLabel,
        stay.area,
        x + column * 2 + 2,
        column,
        1,
      );
      canvas.restore();
    }
  }

  void _paintFact(
    Canvas canvas,
    int icon,
    String label,
    int value,
    double left,
    double column,
    double align,
  ) {
    final head = textPainter(
      '$label: ',
      typeStyle(12.5, _white74, tabular: true),
    );
    final tail = textPainter(
      '$value',
      typeStyle(12.5, _white, weight: FontWeight.w600, tabular: true),
    );
    final width = 14 + 5 + head.width + tail.width;
    final x = left + (column - width) * align;
    const y = _M.factsY;
    _paintIcon(canvas, icon, x, y + 3, _white74);
    final baseline =
        y +
        (20 - head.height) / 2 +
        head.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    paintBaseline(canvas, head, x + 19, baseline);
    paintBaseline(canvas, tail, x + 19 + head.width, baseline);
  }

  /// The price: each digit rolls in its own column, the last one first.
  void _paintPrice(Canvas canvas, double pos, List<StayBookingCardStay> stays) {
    const box = Rect.fromLTWH(_M.pad, _M.rowY, _M.priceWidth, _M.rowHeight);
    final pill = RRect.fromRectAndRadius(
      box,
      const Radius.circular(_M.rowHeight / 2),
    );
    _fill.color = rgb(0xFFFFFF, .2);
    canvas.drawRRect(pill, _fill);
    _fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = rgb(0xFFFFFF, .12);
    canvas.drawRRect(pill.deflate(.5), _fill);
    _fill.style = PaintingStyle.fill;

    final count = stays.length;
    var digits = 0;
    for (final stay in stays) {
      digits = math.max(digits, '${stay.price}'.length);
    }
    final style = typeStyle(20, _white, weight: FontWeight.w500, tabular: true);
    final currency = textPainter(state.widget.currency, style);
    final width = currency.width + digits * _M.digit;
    var x = box.left + (box.width - width) / 2;
    final cy = box.center.dy;
    currency.paint(canvas, Offset(x, cy - currency.height / 2));
    x += currency.width;
    for (var column = 0; column < digits; column++) {
      final at = columnPosition(pos, column, digits);
      final cell = Rect.fromLTWH(
        x,
        cy - _M.priceLine / 2,
        _M.digit,
        _M.priceLine,
      );
      canvas
        ..save()
        ..clipRect(cell);
      for (var i = 0; i < count; i++) {
        final place = centered(i, at, count);
        final alpha = _reduced
            ? math.max(0.0, 1 - place.abs())
            : rollFade(place);
        if (alpha <= .001) continue;
        final text = digitOf(stays[i].price, column, digits);
        if (text.isEmpty) continue;
        final digit = textPainter(text, style);
        final dy = _reduced ? 0.0 : place * _M.priceLine;
        final rect = cell.shift(Offset(0, dy));
        if (_open(canvas, rect, alpha)) {
          digit.paint(
            canvas,
            Offset(
              rect.center.dx - digit.width / 2,
              rect.center.dy - digit.height / 2,
            ),
          );
          canvas.restore();
        }
      }
      canvas.restore();
      x += _M.digit;
    }
  }

  void _paintButton(Canvas canvas, StayBookingCardStay stay, double t) {
    final w = state.widget;
    final shrink = sbcEaseInOut(sbcSegment(t, 0, .22));
    final widen = sbcEaseOutBack(sbcSegment(t, .6, .92));
    final width =
        _M.buttonWidth - (_M.buttonWidth - _M.rowHeight) * (shrink - widen);
    const box = StayBookingCardState._buttonRect;
    final c = box.center;
    final tint = rgb(stay.tint);
    canvas.save();
    final scale = state.pressScale;
    if (scale != 1) {
      canvas
        ..translate(c.dx, c.dy)
        ..scale(scale)
        ..translate(-c.dx, -c.dy);
    }
    final bw = _reduced ? _M.buttonWidth : width;
    _fill.color = _white;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: bw, height: _M.rowHeight),
        const Radius.circular(_M.rowHeight / 2),
      ),
      _fill,
    );

    final reserve = textPainter(
      w.reserveLabel,
      typeStyle(14.5, rgb(0x111111), weight: FontWeight.w600),
      maxLines: 1,
    );
    if (_open(canvas, box.inflate(4), 1 - sbcSegment(t, 0, .12))) {
      reserve.paint(canvas, c - Offset(reserve.width / 2, reserve.height / 2));
      canvas.restore();
    }

    // The check, drawn along its length.
    final trim = sbcEaseOut(sbcSegment(t, .24, .52));
    if (trim > 0) {
      final o = c + Offset(-8 - _M.checkShift * widen, -8);
      const ax = 2.0, ay = 8.5, bx = 6.0, by = 12.5, cx = 14.5, cy = 3.5;
      final l1 = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
      final l2 = math.sqrt((cx - bx) * (cx - bx) + (cy - by) * (cy - by));
      final d = trim * (l1 + l2);
      _checkPath
        ..reset()
        ..moveTo(o.dx + ax, o.dy + ay);
      if (d <= l1) {
        final k = d / l1;
        _checkPath.lineTo(o.dx + ax + (bx - ax) * k, o.dy + ay + (by - ay) * k);
      } else {
        final k = (d - l1) / l2;
        _checkPath
          ..lineTo(o.dx + bx, o.dy + by)
          ..lineTo(o.dx + bx + (cx - bx) * k, o.dy + by + (cy - by) * k);
      }
      _check.color = tint;
      canvas.drawPath(_checkPath, _check);
    }

    final reserved = textPainter(
      w.reservedLabel,
      typeStyle(14.5, tint, weight: FontWeight.w600),
      maxLines: 1,
    );
    if (_open(canvas, box.inflate(4), sbcSegment(t, .72, .95))) {
      reserved.paint(
        canvas,
        c + Offset(_M.reservedShift - reserved.width / 2, -reserved.height / 2),
      );
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StayBookingCardPainter oldDelegate) =>
      oldDelegate.state != state;
}
