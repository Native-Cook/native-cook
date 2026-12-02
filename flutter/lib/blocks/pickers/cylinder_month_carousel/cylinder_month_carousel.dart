import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _K = CylinderMonthCarouselMetrics;

/// A month of tall picture cards standing on a drum seen from outside. The card in front faces the viewer;
/// its neighbours are turned away around the vertical axis, pushed back and darkened. A horizontal drag
/// turns the drum, which snaps to the nearest card with a small overshoot. Under it a strip of ticks, one
/// per card and bunched towards its far end, slides to keep the front card's tick in the middle, above the
/// month's name and a glow in the front card's colour.
///
/// [autoPlay] turns, flings, turns and spins home in an 8 s loop. A touch catches the drum; 2 s after the
/// last touch it goes home and the loop starts over. Reduce Motion: no loop, the drum jumps.
class CylinderMonthCarousel extends StatefulWidget {
  const CylinderMonthCarousel({
    super.key,
    this.month = 'Sep 2024',
    this.cards = CylinderMonthCarouselCard.samples,
    this.initial = 0,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
  });

  final String month;
  final List<CylinderMonthCarouselCard> cards;

  /// Index of the card in front at first, and the one the self-playing demo rests on.
  final int initial;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// Called with the index of the card the drum is sent to.
  final ValueChanged<int>? onSelect;

  static const double loop = CylinderMonthCarouselMetrics.loop;

  @override
  State<CylinderMonthCarousel> createState() => CylinderMonthCarouselState();
}

class CylinderMonthCarouselState extends State<CylinderMonthCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  late CylinderMonthCarouselFilm _film;
  late CylinderMonthCarouselModel _live;
  final _repaint = ValueNotifier(0);
  late final _painter = _DrumPainter(this, _repaint);

  /// Loop time while the film plays; negative during the way home after a touch.
  double _t = 0;
  bool _owned = false;
  double _lastTouch = -100;
  int? _pointer;
  Offset _down = Offset.zero;
  VelocityTracker? _tracker;
  int _front = -1;

  int get _home =>
      math.min(math.max(widget.initial, 0), widget.cards.length - 1);
  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.cards.length > 1;

  /// The film is on screen (also while previewing); before its first turn the live drum stays.
  bool get _filmShown =>
      widget.previewTime != null ||
      _auto && !_owned && _t >= _K.script.first.$1;

  CylinderMonthCarouselModel get shown => _filmShown ? _film.model : _live;
  double get clock => _filmShown ? (widget.previewTime ?? _t) % _K.loop : now;
  bool get owned => _owned;

  @override
  void initState() {
    super.initState();
    _build();
  }

  void _build() {
    _film = CylinderMonthCarouselFilm(widget.cards.length, _home);
    _live = CylinderMonthCarouselModel(widget.cards.length, _home);
    _present();
  }

  @override
  void didUpdateWidget(CylinderMonthCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cards.length != widget.cards.length ||
        oldWidget.initial != widget.initial) {
      _owned = false;
      _t = 0;
      _build();
    }
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || _pointer != null || _live.animating(now));

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _owned = false;
      _live.reset();
    }
    _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_auto) {
      if (!_owned) {
        _t += dt;
        if (_t >= _K.loop) _t %= _K.loop;
        if (_K.loop - _t < 1e-9) _t = 0;
      } else if (_pointer == null && now - _lastTouch >= _K.resumeAfter) {
        // A touch took over: go back to the resting card, and start over from there.
        _owned = false;
        _live.felt = false;
        _t = -_K.homeTime;
        _select(_home, notify: true);
      }
    }
    if (!_filmShown && _live.step(now)) HapticFeedback.selectionClick();
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _film.at(preview % _K.loop);
    } else if (_filmShown) {
      _film.at(_t);
    }
    final front = shown.target;
    if (front != _front) {
      _front = front;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  void _select(int index, {double velocity = 0, bool notify = true}) {
    if (_live.select(index, now, velocity: velocity, reduced: reducedMotion) &&
        notify) {
      widget.onSelect?.call(_live.target);
    }
  }

  /// A touch: the film hands its state over at this moment, and the wait before it resumes starts again.
  void _touch() {
    if (_filmShown) _live.copyFrom(_film.model, now - _t);
    _owned = true;
    _lastTouch = now;
  }

  // MARK: touch

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _touch();
    // The finger catches the drum wherever it is.
    _live
      ..dragging = true
      ..dragged = false
      ..felt = true
      ..dragFrom = _live.pos.value(now);
    _live.pos.set(_live.dragFrom);
    _present();
    wake();
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final dx = e.localPosition.dx - _down.dx;
    _lastTouch = now;
    if (!_live.dragged && dx.abs() <= _K.tapSlop) return;
    if (!_live.dragged) {
      _live
        ..dragged = true
        ..moving = true;
      _live.caption.tween(0, _K.captionOut, Curves.linear, now);
    }
    _live.pos.set(_live.banded(_live.dragFrom - dx / _K.dragStep));
    if (_live.step(now)) HapticFeedback.selectionClick();
    _present();
    wake();
  }

  void _pointerUp(PointerEvent e, double width) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _lastTouch = now;
    _live.dragging = false;
    final p = _live.pos.value(now);
    if (_live.dragged) {
      // The drum keeps the finger's speed and settles on the card it would coast to.
      final speed =
          -(_tracker?.getVelocity().pixelsPerSecond.dx ?? 0) / _K.dragStep;
      _select((p + speed * _K.coast).round(), velocity: speed);
    } else if (e is PointerUpEvent &&
        e.localPosition.dy < _K.cardH &&
        (e.localPosition.dx - width / 2).abs() > _K.cardW / 2) {
      // A tap on a card at the side brings it to the front.
      _select(p.round() + (e.localPosition.dx > width / 2 ? 1 : -1));
    } else {
      _select(p.round());
    }
    _tracker = null;
    _present();
    wake();
  }

  void _step(int by) {
    _touch();
    _select(_live.target + by);
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.cards.length;
    final front = shown.target;
    String label(int i) => widget.cards[math.min(math.max(i, 0), n - 1)].title;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, _K.maxWidth);
        return Semantics(
          label: widget.month,
          value: label(front),
          increasedValue: front < n - 1 ? label(front + 1) : null,
          decreasedValue: front > 0 ? label(front - 1) : null,
          onIncrease: front < n - 1 ? () => _step(1) : null,
          onDecrease: front > 0 ? () => _step(-1) : null,
          child: Center(
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerMove: _pointerMove,
              onPointerUp: (e) => _pointerUp(e, width),
              onPointerCancel: (e) => _pointerUp(e, width),
              child: ClipRect(
                child: SizedBox(
                  width: width,
                  height: _K.height,
                  child: CustomPaint(painter: _painter),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DrumPainter extends CustomPainter {
  _DrumPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final CylinderMonthCarouselState state;
  final _art = <ui.Picture>[];
  List<CylinderMonthCarouselCard>? _artFor;
  final _glows = <int, Shader>{};
  final _order = Int32List(64);
  final _away = Float64List(64);
  final _matrix = Matrix4.identity();
  final _rot = Matrix4.identity();
  final _fill = Paint();
  final _shade = Paint();
  final _badge = Paint()..color = rgb(0, .45);
  final _white = Paint()..color = const Color(0xFFFFFFFF);
  final _line = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.7
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _glowPaint = Paint();

  static final _titleStyle =
      typeStyle(
        20,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w500,
        kerning: 1.5,
      ).copyWith(
        shadows: [
          Shadow(color: rgb(0, .35), offset: const Offset(0, 2), blurRadius: 5),
        ],
      );
  static final _artistStyle = typeStyle(11, const Color(0xFFFFFFFF));
  static final _monthStyle = typeStyle(
    21,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w600,
  );
  static const _card = Rect.fromLTWH(0, 0, _K.cardW, _K.cardH);
  static final _cardShape = RSuperellipse.fromRectAndRadius(
    _card,
    const Radius.circular(_K.cardRadius),
  );

  void dispose() {
    for (final p in _art) {
      p.dispose();
    }
    _art.clear();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cards = state.widget.cards;
    final model = state.shown;
    if (model.count != cards.length || cards.isEmpty) return;
    if (!identical(_artFor, cards)) {
      dispose();
      for (final c in cards) {
        _art.add(cylinderMonthCarouselArt(c.scene));
      }
      _artFor = cards;
    }
    final now = state.clock;
    final p = model.pos.value(now);
    final middle = size.width / 2;
    _floor(canvas, cards, middle, p);

    // Back to front: the card furthest round first.
    var n = 0;
    for (var i = 0; i < cards.length && n < _order.length; i++) {
      final d = i - p;
      if (d.abs() * _K.turn >= 89) continue;
      var j = n++;
      while (j > 0 && _away[j - 1] < d.abs()) {
        _away[j] = _away[j - 1];
        _order[j] = _order[j - 1];
        j--;
      }
      _away[j] = d.abs();
      _order[j] = i;
    }
    final caption = model.caption.value(now);
    for (var k = 0; k < n; k++) {
      final i = _order[k];
      final d = i - p;
      _cardAt(
        canvas,
        cards[i],
        i,
        d,
        middle,
        i == model.captioned ? caption : 0,
      );
    }

    final month = textPainter(state.widget.month, _monthStyle, maxLines: 1);
    month.paint(
      canvas,
      Offset(middle - month.width / 2, _K.monthY - month.height / 2),
    );
  }

  /// The glow the front card casts, and the ticks over it.
  void _floor(
    Canvas canvas,
    List<CylinderMonthCarouselCard> cards,
    double middle,
    double p,
  ) {
    final glow = _tone(cards, p);
    final shader = _glows[glow] ??= ui.Gradient.radial(
      Offset.zero,
      1,
      [
        Color(glow).withValues(alpha: .55),
        Color(glow).withValues(alpha: .2),
        Color(glow).withValues(alpha: 0),
      ],
      const [0, .5, 1],
    );
    if (_glows.length > 512) _glows.clear();
    canvas
      ..save()
      ..translate(middle, _K.glowY)
      ..scale(_K.glowW, _K.glowH)
      ..drawCircle(Offset.zero, 1, _glowPaint..shader = shader)
      ..restore();
    for (var i = 0; i < cards.length; i++) {
      final d = i - p;
      // The tick under the front card is white, thicker and taller; it hands over half-way.
      final lit = clamp01((.5 - d.abs()) / _K.handOver + .5);
      final w = 2 + lit, h = 20 + 6 * lit;
      final x = middle + _K.tickGap * _K.tickBunch * _tanh(d / _K.tickBunch);
      _fill.color = Color.fromRGBO(255, 255, 255, .35 + .65 * lit);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - w / 2,
          _K.ticksY - h / 2,
          x + w / 2,
          _K.ticksY + h / 2,
          const Radius.circular(1),
        ),
        _fill,
      );
    }
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }

  /// The glow colour of the card at [p], cross-faded with its neighbour's in between (quantised to
  /// 1/64 so the cached gradients stay few).
  static int _tone(List<CylinderMonthCarouselCard> cards, double p) {
    if (cards.length < 2) return 0xFF000000 | cards.first.glow;
    final i = math.min(math.max(p.floor(), 0), cards.length - 2);
    final t = (clamp01(p - i) * 64).round() / 64;
    final a = cards[i].glow, b = cards[i + 1].glow;
    int ch(int s) =>
        ((((a >> s) & 255) + (((b >> s) & 255) - ((a >> s) & 255)) * t)
                .round() &
            255) <<
        s;
    return 0xFF000000 | ch(16) | ch(8) | ch(0);
  }

  void _cardAt(
    Canvas canvas,
    CylinderMonthCarouselCard card,
    int i,
    double d,
    double middle,
    double caption,
  ) {
    final angle = d * _K.turn * math.pi / 180;
    final scale = _K.eye / (_K.eye + _K.radius * (1 - math.cos(angle)));
    final x = _K.radius * math.sin(angle) * scale;
    const c = Offset(_K.cardW / 2, _K.cardH / 2);
    // rotation3DEffect(perspective: cardH / eye) then scaleEffect then position.
    _rot
      ..setIdentity()
      ..setEntry(3, 2, -(_K.cardH / _K.eye) / _K.cardH)
      ..rotateY(angle);
    _matrix
      ..setIdentity()
      ..translateByDouble(middle + x, c.dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1)
      ..multiply(_rot)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    canvas
      ..save()
      ..transform(_matrix.storage)
      ..clipRSuperellipse(_cardShape)
      ..drawPicture(_art[i]);
    final shade = _K.shade * math.min(1.0, d.abs());
    if (shade > 0) {
      canvas.drawRect(_card, _shade..color = Color.fromRGBO(0, 0, 0, shade));
    }
    const badge = Offset(_K.cardW - 29, 29);
    canvas.drawCircle(badge, 17, _badge);
    if (card.locked) {
      cylinderMonthCarouselLock(canvas, badge, _white, _line);
    } else {
      cylinderMonthCarouselHeart(canvas, badge, _line);
    }
    if (caption > .001) {
      paintGroup(canvas, _card, caption, () {
        final rise = (1 - caption) * _K.captionRise;
        final title = textPainter(card.title, _titleStyle, maxLines: 1);
        // SwiftUI's tracking pads after the last glyph too: centre the ink without it.
        title.paint(
          canvas,
          Offset(
            (_K.cardW - title.width + 1.5) / 2,
            _K.cardH / 3 + rise - title.height / 2,
          ),
        );
        final artist = textPainter(card.artist, _artistStyle, maxLines: 1);
        final pill = Rect.fromCenter(
          center: Offset(_K.cardW / 2, _K.cardH - 40 + rise),
          width: artist.width + 24,
          height: 28,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(pill, const Radius.circular(14)),
          _badge,
        );
        artist.paint(
          canvas,
          pill.center - Offset(artist.width / 2, artist.height / 2),
        );
      });
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrumPainter oldDelegate) => false;
}
