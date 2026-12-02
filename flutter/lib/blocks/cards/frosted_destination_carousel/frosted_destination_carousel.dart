import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FrostedDestinationCarouselMotion;

class FrostedDestinationCarouselPlace {
  const FrostedDestinationCarouselPlace(
    this.name,
    this.caption,
    this.photo,
    this.tint,
    this.dot,
  );
  final String name, caption, photo;
  final int tint, dot;

  static const samples = [
    FrostedDestinationCarouselPlace(
      'Turkey',
      '1,991 Hotels • 42 Packages',
      '1641128324972-af3212f0f6bd',
      0xa8672d,
      0xe30a17,
    ),
    FrostedDestinationCarouselPlace(
      'Indonesia',
      '1,345 Hotels • 24 Packages',
      '1537996194471-e657df975ab4',
      0x3f6b54,
      0xff4d4d,
    ),
    FrostedDestinationCarouselPlace(
      'Dubai',
      '2,345 Hotels • 54 Packages',
      '1518684079-3c830dcef090',
      0x155e75,
      0x22c55e,
    ),
    FrostedDestinationCarouselPlace(
      'Vietnam',
      '2,178 Hotels • 32 Packages',
      '1528127269322-539801943592',
      0x2e7366,
      0xffcd00,
    ),
    FrostedDestinationCarouselPlace(
      'Greece',
      '1,764 Hotels • 38 Packages',
      '1570077188670-e3a8d69ac5ff',
      0x4a5aa8,
      0x60a5fa,
    ),
  ];
}

/// The five Unsplash photos the Swift version loads, bundled (540 x 750 WebP).
abstract final class FrostedDestinationCarouselResources {
  static final photos = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready =>
      photos.length == FrostedDestinationCarouselPlace.samples.length;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final p in FrostedDestinationCarouselPlace.samples) {
      final data = await rootBundle.load(
        'lib/blocks/cards/frosted_destination_carousel/assets/${p.photo}.webp',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      photos[p.photo] = (await codec.getNextFrame()).image;
    }
  }
}

/// A row of tall photo cards on a rounded panel. The lower half of each card melts into a frosted
/// tint of its photo, under the country's name, a small line and an "Explore Now" bar. The row
/// scrolls sideways and snaps: the selected card rises on a spring over a growing shadow of its
/// own colour, its text brightens and its photo zooms a little, while the panel takes on its colour.
class FrostedDestinationCarousel extends StatefulWidget {
  const FrostedDestinationCarousel({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSelect,
    this.onExplore,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [FrostedDestinationCarouselMotion.loop]).
  final double? previewTime;
  final ValueChanged<int>? onSelect, onExplore;

  @override
  State<FrostedDestinationCarousel> createState() =>
      _FrostedDestinationCarouselState();
}

class _FrostedDestinationCarouselState extends State<FrostedDestinationCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  static const _places = FrostedDestinationCarouselPlace.samples;
  final scroll = FdcSpring(_M.first.toDouble(), _M.scrollK, _M.scrollC);
  final lifts = [
    for (var i = 0; i < _M.count; i++)
      FdcSpring(i == _M.first ? 1 : 0, _M.liftK, _M.liftC),
  ];
  final _repaint = ValueNotifier(0);
  late final _painter = _FdcPainter(this, _repaint);

  double clock = 0, _loopT = 0;
  bool scripted = true;
  int selected = _M.first, target = _M.first;
  double? _resumeAt, _scriptAt, _dragFrom;
  int? _pointer;
  Offset _down = Offset.zero;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get previewing => widget.previewTime != null;

  /// The time springs are read at: loop time while the script plays, else the clock.
  double get time => previewing
      ? widget.previewTime! % _M.loop
      : (scripted && _auto ? _loopT : clock);

  @override
  void initState() {
    super.initState();
    _sync();
    if (!FrostedDestinationCarouselResources.ready) {
      FrostedDestinationCarouselResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _sync() {
    if (previewing) {
      _M.scriptAt(widget.previewTime!, scroll, lifts);
      selected = target = scroll.value(time).round().clamp(0, _M.count - 1);
    }
  }

  @override
  void didUpdateWidget(FrostedDestinationCarousel old) {
    super.didUpdateWidget(old);
    _sync();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      scripted = false;
      scroll.hold(selected.toDouble(), clock);
      for (var i = 0; i < _M.count; i++) {
        lifts[i].hold(i == selected ? 1 : 0, clock);
      }
    }
    _repaint.value++;
  }

  @override
  bool get moving {
    if (previewing) return false;
    if (_auto && scripted) return true;
    if (_resumeAt != null || _scriptAt != null || _pointer != null) return true;
    if (!scroll.settled(clock)) return true;
    for (final l in lifts) {
      if (!l.settled(clock)) return true;
    }
    return false;
  }

  @override
  void onTick(double now, double dt) {
    clock += dt;
    if (_auto && scripted) {
      _loopT = (_loopT + dt) % _M.loop;
      _M.scriptAt(_loopT, scroll, lifts);
      final s = scroll.value(_loopT).round().clamp(0, _M.count - 1);
      if (s != target) {
        target = s;
        widget.onSelect?.call(s);
      }
      selected = _nearest(scroll.value(_loopT));
    } else {
      if (_resumeAt != null && clock >= _resumeAt!) {
        _resumeAt = null;
        _scrollTo(_M.first);
        _scriptAt = clock + _M.stepTime;
      }
      if (_scriptAt != null && clock >= _scriptAt!) {
        _scriptAt = null;
        if (_auto) {
          scripted = true;
          _loopT = 0;
          _M.scriptAt(0, scroll, lifts);
        }
      }
      if (!(scripted && _auto)) _follow(scroll.value(clock), clock);
    }
    _repaint.value++;
  }

  int _nearest(double position) =>
      position.round().clamp(0, _M.count - 1).toInt();

  /// Raises the card nearest the middle and lowers the one that was.
  void _follow(double position, double now) {
    final nearest = _nearest(position);
    if (nearest == selected) return;
    if (reducedMotion) {
      lifts[selected].hold(0, now);
      lifts[nearest].hold(1, now);
    } else {
      lifts[selected].head(0, now);
      lifts[nearest].head(1, now);
    }
    selected = nearest;
  }

  /// Hands the scripted springs to the clock: the finger starts from the frame on screen.
  void _takeOver() {
    _resumeAt = _scriptAt = null;
    if (!scripted) return;
    scripted = false;
    final offset = clock - _loopT;
    if (_auto) {
      scroll.start += offset;
      for (final l in lifts) {
        l.start += offset;
      }
    }
  }

  void _touched() {
    if (_auto) _resumeAt = clock + _M.resumeAfter;
    wake();
  }

  void _scrollTo(int i, {double? speed}) {
    final index = i.clamp(0, _M.count - 1);
    if (index != target) widget.onSelect?.call(index);
    target = index;
    if (reducedMotion) {
      scroll.hold(index.toDouble(), clock);
      _follow(index.toDouble(), clock);
    } else {
      scroll.head(index.toDouble(), clock, velocity: speed);
    }
    wake();
  }

  void _select(int i) {
    if (i == target) return;
    HapticFeedback.selectionClick();
    _scrollTo(i);
  }

  void _pointerDown(PointerDownEvent e) {
    if (previewing || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _velocity.addPosition(e.timeStamp, e.localPosition);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    if (_dragFrom == null) {
      if (d.distance < 8) return;
      _takeOver();
      _dragFrom = scroll.value(clock);
    }
    final free = _dragFrom! - d.dx / _M.step;
    const last = _M.count - 1.0;
    final position = free < 0
        ? free * _M.rubber
        : free > last
        ? last + (free - last) * _M.rubber
        : free;
    if (position.round() != scroll.value(clock).round()) {
      HapticFeedback.selectionClick();
    }
    scroll.hold(position, clock);
    wake();
  }

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final from = _dragFrom;
    if (from != null) {
      _dragFrom = null;
      final speed = -_velocity.getVelocity().pixelsPerSecond.dx / _M.step;
      final landing = (scroll.value(clock) + speed * _M.coast).roundToDouble();
      final nearest = from.roundToDouble();
      _scrollTo(
        landing.clamp(nearest - 1, nearest + 1).toInt(),
        speed: reducedMotion ? null : speed,
      );
      _touched();
      return;
    }
    _tap(e.localPosition);
  }

  void _pointerCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_dragFrom != null) {
      _dragFrom = null;
      _scrollTo(scroll.value(clock).round());
      _touched();
    }
  }

  Rect cardRect(int i, double position, double lift) => Rect.fromCenter(
    center: Offset(
      _M.width / 2 + (i - position) * _M.step,
      _M.cardY - _M.lift * lift + _M.cardH / 2,
    ),
    width: _M.cardW,
    height: _M.cardH,
  );

  void _tap(Offset p) {
    final t = time;
    final position = scroll.value(t);
    for (var i = 0; i < _M.count; i++) {
      if ((i - position).abs() >= 2.2) continue;
      final r = cardRect(i, position, lifts[i].value(t));
      if (!r.contains(p) ||
          !(Offset.zero & const Size(_M.width, _M.height)).contains(p)) {
        continue;
      }
      _takeOver();
      final bar = Rect.fromLTWH(r.left + 12, r.top + 196, _M.cardW - 24, 36);
      if (bar.contains(p) && i == target) {
        widget.onExplore?.call(i);
      } else {
        _select(i);
      }
      _touched();
      return;
    }
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: _M.width,
      height: _M.height,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: _pointerUp,
        onPointerCancel: _pointerCancel,
        child: Semantics(
          label: 'Destinations',
          value: _places[target].name,
          increasedValue: _places[(target + 1).clamp(0, _M.count - 1)].name,
          decreasedValue: _places[(target - 1).clamp(0, _M.count - 1)].name,
          hint: 'Swipe to choose a destination',
          onIncrease: () {
            if (previewing) return;
            _takeOver();
            _select(target + 1);
            _touched();
          },
          onDecrease: () {
            if (previewing) return;
            _takeOver();
            _select(target - 1);
            _touched();
          },
          child: CustomPaint(
            painter: _painter,
            child: Semantics(
              button: true,
              label: 'Explore Now, ${_places[target].name}',
              onTap: () => widget.onExplore?.call(target),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FdcPainter extends CustomPainter {
  _FdcPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _FrostedDestinationCarouselState s;

  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _chevron = Path()
    ..moveTo(0, 0)
    ..lineTo(4, 4)
    ..lineTo(0, 8);
  static final _bg = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _M.height),
    [rgb(0xf1f4f9), rgb(0xdfe5ee)],
  );
  static final _panelTints = [
    for (final p in FrostedDestinationCarouselPlace.samples)
      ui.Gradient.linear(Offset.zero, const Offset(_M.width, _M.height), [
        rgb(p.tint, .34),
        rgb(p.tint, .1),
      ]),
  ];
  static final _melts = [
    for (final p in FrostedDestinationCarouselPlace.samples)
      ui.Gradient.linear(
        Offset.zero,
        const Offset(0, _M.cardH),
        [rgb(p.tint, 0), rgb(p.tint, .94), rgb(p.tint)],
        [.36, .6, 1],
      ),
  ];
  static final _darken = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _M.cardH),
    [rgb(0, 0), rgb(0, .28)],
    [.55, 1],
  );
  static final _name = typeStyle(17, rgb(0xffffff), weight: FontWeight.w700);
  static final _caption = typeStyle(9.5, rgb(0xffffff, .85), tabular: true);
  static final _explore = typeStyle(
    12.5,
    rgb(0xffffff, .92),
    weight: FontWeight.w500,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.time;
    final position = s.scroll.value(t);
    const panel = Rect.fromLTWH(0, 0, _M.width, _M.height);
    final shape = RRect.fromRectAndRadius(
      panel,
      const Radius.circular(_M.radius),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(panel, _fill..shader = _bg);
    for (var i = 0; i < _M.count; i++) {
      final lift = s.lifts[i].value(t);
      if (lift <= 0) continue;
      _fill
        ..shader = _panelTints[i]
        ..color = rgb(0xffffff, math.min(1, lift));
      canvas.drawRect(panel, _fill);
    }
    _fill
      ..shader = null
      ..color = rgb(0xffffff);
    // Each card's shadow, in its colour: it stays on the panel while the card rises, and spreads.
    for (var i = 0; i < _M.count; i++) {
      if ((i - position).abs() >= 2.2) continue;
      final lift = s.lifts[i].value(t);
      canvas.save();
      canvas.translate(
        _M.width / 2 + (i - position) * _M.step,
        _M.cardY + _M.cardH / 2 + _M.shadowDrop,
      );
      canvas.scale(1 + _M.shadowGrow * lift);
      _shadow.color = rgb(
        FrostedDestinationCarouselPlace.samples[i].tint,
        _M.shadowDim + (_M.shadowFull - _M.shadowDim) * lift,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(
            -_M.cardW / 2 + _M.shadowInset,
            -_M.cardH / 2 + _M.shadowInset,
            _M.cardW - _M.shadowInset * 2,
            _M.cardH - _M.shadowInset,
          ),
          const Radius.circular(_M.cardRadius),
        ),
        _shadow,
      );
      canvas.restore();
    }
    for (var i = 0; i < _M.count; i++) {
      if ((i - position).abs() >= 2.2) continue;
      final lift = s.lifts[i].value(t);
      final r = s.cardRect(i, position, lift);
      canvas.save();
      canvas.translate(r.left, r.top);
      _card(canvas, i, lift);
      canvas.restore();
    }
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.75),
      _stroke
        ..color = rgb(0xffffff, .7)
        ..strokeWidth = 1.5,
    );
  }

  void _card(Canvas canvas, int i, double lift) {
    final place = FrostedDestinationCarouselPlace.samples[i];
    const bounds = Rect.fromLTWH(0, 0, _M.cardW, _M.cardH);
    final shape = RRect.fromRectAndRadius(
      bounds,
      const Radius.circular(_M.cardRadius),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(bounds, _fill..color = rgb(place.tint));
    final photo = FrostedDestinationCarouselResources.photos[place.photo];
    if (photo != null) {
      // scaledToFill in the card, grown about its centre.
      final iw = photo.width.toDouble(), ih = photo.height.toDouble();
      final fill =
          math.max(_M.cardW / iw, _M.cardH / ih) * (1 + _M.zoom * lift);
      canvas.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, iw, ih),
        Rect.fromCenter(
          center: bounds.center,
          width: iw * fill,
          height: ih * fill,
        ),
        _image,
      );
    }
    canvas.drawRect(bounds, _fill..shader = _melts[i]);
    canvas.drawRect(bounds, _fill..shader = _darken);
    _fill.shader = null;

    final text = _M.dim + (1 - _M.dim) * clamp01(lift);
    paintGroup(canvas, const Rect.fromLTWH(0, 140, _M.cardW, 50), text, () {
      final name = textPainter(place.name, _name);
      name.paint(canvas, Offset(14, 161 - name.height / 2));
      final dot = Offset(14 + name.width + 7 + 5, 161);
      canvas.drawCircle(dot, 5, _fill..color = rgb(place.dot));
      canvas.drawCircle(
        dot,
        4.25,
        _stroke
          ..color = rgb(0xffffff, .9)
          ..strokeWidth = 1.5,
      );
      final caption = textPainter(place.caption, _caption);
      caption.paint(canvas, Offset(14, 181 - caption.height / 2));
    });

    final bar = RRect.fromRectAndRadius(
      const Rect.fromLTWH(12, 196, _M.cardW - 24, 36),
      const Radius.circular(10),
    );
    canvas.drawRRect(bar, _fill..color = rgb(0, .22));
    canvas.drawRRect(
      bar.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .12)
        ..strokeWidth = 1,
    );
    final explore = textPainter('Explore Now', _explore);
    explore.paint(canvas, Offset(24, 214 - explore.height / 2));
    canvas.save();
    canvas.translate(_M.cardW - 24 - 4, 210);
    canvas.drawPath(
      _chevron,
      _stroke
        ..color = rgb(0xffffff, .92)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    canvas.restore();
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.5),
      _stroke
        ..color = rgb(0xffffff, .16)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_FdcPainter old) => false;
}
