import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FruitSmoothieCarouselMotion;

/// The five drink artworks (600 x 900, bundled as WebP).
abstract final class FruitSmoothieCarouselResources {
  static final art = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => art.length == 5;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final name in _M.art) {
      final data = await rootBundle.load(
        'lib/blocks/cards/fruit_smoothie_carousel/assets/$name.webp',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      art.add((await codec.getNextFrame()).image);
    }
  }
}

/// Unequal-size drink cards in a row: the selected card is tall in front, the next ones shrink to
/// its right, and their artwork (fruit spilling past the card's edges) shrinks with them. The loop
/// steps through the five flavours; swipe, tap a tab or open the menu to choose one.
class FruitSmoothieCarousel extends StatefulWidget {
  const FruitSmoothieCarousel({
    super.key,
    this.autoPlay = false,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [FruitSmoothieCarouselMotion.loop]).
  final double? previewTime;

  @override
  State<FruitSmoothieCarousel> createState() => _FruitSmoothieCarouselState();
}

class _FruitSmoothieCarouselState extends State<FruitSmoothieCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _FscPainter(this, _repaint);

  double _clock = 0, _epoch = 0;
  double? manualFrom;
  double manualTarget = 0, _eventAt = 0, _eventDuration = 0, _lastTouch = 0;
  bool _eventSpring = false, eventMoving = false, held = false, chooser = false;
  double _panOrigin = 0;
  double? _timerAt;
  int reducedSelection = 0;
  int? _pointer;
  Offset _down = Offset.zero;
  bool _panning = false;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);
  int _label = 0;

  bool get previewing => widget.previewTime != null;

  double selection() {
    final preview = widget.previewTime;
    if (preview != null) return _M.automatic(preview);
    if (reducedMotion) return reducedSelection.toDouble();
    final from = manualFrom;
    if (from != null) {
      if (held) return manualTarget;
      final raw = _eventDuration == 0
          ? 1.0
          : (_clock - _eventAt) / _eventDuration;
      final progress = _eventSpring ? _M.spring(raw) : _M.smooth(raw);
      final current = from + (manualTarget - from) * progress;
      final recovery = widget.autoPlay
          ? _M.smooth((_clock - _lastTouch - 2) / .6)
          : 0.0;
      // A nearby complete cycle is visually the same Strawberry rest, without a long rewind.
      final rest = (manualTarget / 5).roundToDouble() * 5;
      return current + (rest - current) * recovery;
    }
    return _M.automatic(widget.autoPlay ? _clock - _epoch : 0);
  }

  double get scale => (context.size?.width ?? 393) / 393;
  double get offsetY {
    final size = context.size ?? const Size(393, 852);
    return math.max(0, (size.height - 852 * scale) / 2);
  }

  @override
  void initState() {
    super.initState();
    if (!FruitSmoothieCarouselResources.ready) {
      FruitSmoothieCarouselResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  @override
  void didUpdateWidget(FruitSmoothieCarousel old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) _reset();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _repaint.value++;
  }

  @override
  bool get moving =>
      !previewing &&
      !reducedMotion &&
      (_timerAt != null || (!held && (widget.autoPlay || eventMoving)));

  @override
  void onTick(double now, double dt) {
    _clock += dt;
    final at = _timerAt;
    if (at != null && _clock >= at) {
      _timerAt = null;
      if (!held && manualFrom != null) {
        if (widget.autoPlay) {
          _reset();
        } else {
          eventMoving = false;
        }
      }
    }
    _changed();
  }

  void _changed() {
    _repaint.value++;
    final label = _M.wrap(selection().round());
    if (label != _label) setState(() => _label = label);
  }

  void _reset() {
    held = false;
    manualFrom = null;
    eventMoving = false;
    reducedSelection = 0;
    chooser = false;
    _epoch = _clock;
    _timerAt = null;
  }

  void _schedule() {
    _timerAt = manualFrom != null && !held && !reducedMotion
        ? _clock + (widget.autoPlay ? 2.6 : math.max(.02, _eventDuration + .02))
        : null;
    wake();
  }

  void _interact(double target, {double duration = .6, bool spring = false}) {
    final current = selection();
    final wrapped = current >= 5 - 1e-8;
    final from = wrapped ? current - 5 : current;
    final destination = wrapped && target >= 5 ? target - 5 : target;
    if (reducedMotion) reducedSelection = _M.wrap(destination.round());
    held = false;
    manualFrom = from;
    manualTarget = destination;
    _eventAt = _clock;
    _eventDuration = duration;
    _eventSpring = spring;
    eventMoving = duration > 0;
    _lastTouch = _clock;
    _schedule();
    _changed();
  }

  void _choose(int index) {
    final q = selection(), item = _M.wrap(index);
    final target = item == 0 && q > 2.5 ? 5.0 : item.toDouble();
    final changed = _M.wrap(q.round()) != item;
    setState(() => chooser = false);
    _interact(target);
    if (changed && !reducedMotion) HapticFeedback.lightImpact();
  }

  void _chooseAdjacent(int direction) =>
      _choose(_M.wrap(selection().round() + direction));

  void _presentChooser() {
    final q = selection();
    manualFrom = q;
    manualTarget = q;
    held = true;
    eventMoving = false;
    _timerAt = null;
    setState(() => chooser = true);
  }

  void _dismissChooser() {
    setState(() => chooser = false);
    if (held) _interact(selection(), duration: 0);
  }

  Offset _design(Offset p) => Offset(p.dx / scale, (p.dy - offsetY) / scale);

  void _pointerDown(PointerDownEvent e) {
    if (previewing || chooser || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _panning = false;
    _velocity.addPosition(e.timeStamp, e.localPosition);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer || reducedMotion) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _down;
    if (!_panning) {
      if (d.distance < 6) return;
      _panning = true;
      if (!held) {
        final current = selection();
        final q = current >= 5 - 1e-8 ? current - 5 : current;
        _panOrigin = q;
        manualFrom = q;
        manualTarget = q;
        held = true;
        eventMoving = false;
        _timerAt = null;
      }
    }
    final proposed = _panOrigin - d.dx / scale / 304;
    final edge = _M.clamp(proposed, 0, 5);
    final over = (proposed - edge) * 304;
    manualTarget = edge + over / (1 + over.abs() / 120) / 304;
    _eventDuration = 0;
    _lastTouch = _clock;
    _changed();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      _panning = false;
      final v = e is PointerUpEvent
          ? _velocity.getVelocity().pixelsPerSecond.dx / scale
          : 0.0;
      _finishPan(v, haptic: e is PointerUpEvent);
      return;
    }
    if (e is! PointerUpEvent) return;
    final p = _design(e.localPosition);
    if ((p - const Offset(76, 84.5)).distance < 26 ||
        Rect.fromCenter(
          center: const Offset(312, 86.5),
          width: 44,
          height: 44,
        ).contains(p)) {
      _presentChooser();
      return;
    }
    if ((p.dy - 754).abs() <= 22) {
      final shift = _M.tabShift(selection());
      for (var copy = -1; copy <= 7; copy++) {
        final left = _M.tabX(copy) - shift;
        if (p.dx >= left && p.dx <= left + _M.tabWidth(copy)) {
          _choose(_M.wrap(copy));
          return;
        }
      }
    }
  }

  void _finishPan(double velocity, {required bool haptic}) {
    if (!held) return;
    final projected =
        manualTarget - _M.clamp(velocity, -1200, 1200) * .12 / 304;
    final target = _M.clamp(projected.roundToDouble(), 0, 5);
    final changed = _M.wrap(target.toInt()) != _M.wrap(_panOrigin.round());
    _interact(target, duration: .42, spring: true);
    if (haptic && changed && !reducedMotion) HapticFeedback.lightImpact();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _M.flavors[_M.wrap(selection().round())];
    return ColoredBox(
      color: rgb(0xFCFAFC),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: Semantics(
              label: '$label smoothie',
              hint: 'Swipe horizontally to choose a flavor',
              value: label,
              increasedValue: _M.flavors[_M.wrap(selection().round() + 1)],
              decreasedValue: _M.flavors[_M.wrap(selection().round() - 1)],
              onIncrease: previewing ? null : () => _chooseAdjacent(1),
              onDecrease: previewing ? null : () => _chooseAdjacent(-1),
              child: CustomPaint(painter: _painter),
            ),
          ),
          LayoutBuilder(
            builder: (context, box) {
              final s = box.maxWidth / 393;
              final oy = math.max(0.0, (box.maxHeight - 852 * s) / 2);
              Widget button(String text, Offset c) => Positioned(
                left: c.dx * s - 22 * s,
                top: oy + c.dy * s - 22 * s,
                width: 44 * s,
                height: 44 * s,
                child: Semantics(
                  container: true,
                  button: true,
                  label: text,
                  onTap: previewing ? null : _presentChooser,
                  child: const SizedBox.expand(),
                ),
              );
              return Stack(
                children: [
                  button('Choose a flavor', const Offset(76, 84.5)),
                  button('Find a flavor', const Offset(312, 86.5)),
                ],
              );
            },
          ),
          if (chooser) _sheet(),
        ],
      ),
    );
  }

  /// The system's "Choose a flavor" confirmation dialog, drawn by look (an iOS action sheet).
  Widget _sheet() {
    const blue = Color(0xFF007AFF);
    final divider = rgb(0x3C3C43, .29);
    Widget row(String text, VoidCallback onTap, {bool bold = false}) =>
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: SizedBox(
            height: 57,
            child: Center(
              child: Text(
                text,
                style: typeStyle(
                  20,
                  blue,
                  weight: bold ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        );
    BoxDecoration group() => BoxDecoration(
      color: rgb(0xF2F2F2, .96),
      borderRadius: BorderRadius.circular(14),
    );
    return GestureDetector(
      onTap: _dismissChooser,
      child: ColoredBox(
        color: const Color(0x33000000),
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: group(),
                    child: Column(
                      children: [
                        SizedBox(
                          height: 44,
                          child: Center(
                            child: Text(
                              'Choose a flavor',
                              style: typeStyle(
                                13,
                                rgb(0x8A8A8E),
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        for (var i = 0; i < 5; i++) ...[
                          SizedBox(
                            height: .5,
                            width: double.infinity,
                            child: ColoredBox(color: divider),
                          ),
                          row(_M.flavors[i], () => _choose(i)),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  DecoratedBox(
                    decoration: group().copyWith(color: rgb(0xFFFFFF)),
                    child: row('Cancel', _dismissChooser, bold: true),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FscPainter extends CustomPainter {
  _FscPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final _FruitSmoothieCarouselState s;

  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = .7
    ..color = rgb(0xffffff, .1);
  final _art = Paint()..filterQuality = FilterQuality.medium;
  final _order = List<int>.generate(8, (i) => i - 1);
  final _a = List<double>.filled(8, 0);
  static final _gradients = [
    for (var i = 0; i < 5; i++)
      ui.Gradient.linear(Offset.zero, const Offset(0, 1), [
        rgb(_M.tops[i]),
        rgb(_M.bottoms[i]),
      ]),
  ];
  final _layer = Paint();
  final _glassPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.9
    ..strokeCap = StrokeCap.round
    ..color = rgb(0xAEAAAF);
  static final _seasonal = typeStyle(
    22,
    rgb(0x242426),
    weight: FontWeight.w600,
  );
  static final _smoothie = typeStyle(
    22,
    rgb(0x242426),
    weight: FontWeight.w700,
  );
  final _tabStyles = <int, TextStyle>{};
  final _glass = Path()
    ..addOval(Rect.fromCircle(center: const Offset(-2, -2), radius: 6.6))
    ..moveTo(2.8, 2.8)
    ..lineTo(8, 8);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 393;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xFCFAFC));
    canvas.save();
    canvas.translate(0, math.max(0, (size.height - 852 * scale) / 2));
    canvas.scale(scale);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 393, 852));
    final q = s.selection();

    final seasonal = textPainter('Seasonal', _seasonal);
    seasonal.paint(canvas, const Offset(63, 161));
    textPainter(
      'Smoothie',
      _smoothie,
    ).paint(canvas, Offset(63, 161 + seasonal.height));

    _cards(canvas, q);
    _tabs(canvas, q);
    _navigation(canvas);
    canvas.restore();
  }

  void _cards(Canvas canvas, double q) {
    for (var k = 0; k < 8; k++) {
      _a[k] = math.min(1, (k - 1 - q).abs());
      _order[k] = k;
    }
    // zIndex 1 - a: the farther cards first; equal ones keep their order.
    _order.sort((x, y) {
      final c = _a[y].compareTo(_a[x]);
      return c != 0 ? c : x.compareTo(y);
    });
    for (final k in _order) {
      final copy = k - 1;
      final opacity = copy == -1
          ? 0.0
          : copy == 4
          ? 1 - _M.smooth((q - 4.82) / .18)
          : 1.0;
      if (opacity <= 0) continue;
      final index = _M.wrap(copy);
      final distance = copy - q;
      final a = _a[k];
      final x = 51 + (distance >= 0 ? 304 : 120) * distance;
      final width = 287 - 197 * a, height = 405 - 63 * a;
      final y = 294 + 32 * a, radius = 40 - 6 * a, artScale = 1 - .69 * a;
      if (x > 393 + 200 || x + width < -200) continue;
      final faded = opacity < 1;
      if (faded) {
        canvas.saveLayer(
          Rect.fromLTWH(x - 120, y - 140, width + 240, height + 260),
          _layer..color = rgb(0xffffff, opacity),
        );
      }
      final card = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, width, height),
        Radius.circular(radius),
      );
      // The top-to-bottom gradient spans the card: a unit gradient stretched to its height.
      canvas.save();
      canvas.clipRRect(card);
      canvas.translate(x, y);
      canvas.scale(1, height);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, width, 1),
        _fill..shader = _gradients[index],
      );
      _fill.shader = null;
      canvas.restore();
      canvas.drawRRect(card, _stroke);
      if (FruitSmoothieCarouselResources.ready) {
        final img = FruitSmoothieCarouselResources.art[index];
        final w = 336 * artScale, h = 504 * artScale;
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromCenter(
            center: Offset(x + width / 2, 438 + 50 * a),
            width: w,
            height: h,
          ),
          _art,
        );
      }
      if (faded) canvas.restore();
    }
  }

  void _tabs(Canvas canvas, double q) {
    final shift = _M.tabShift(q);
    final current = q.floor();
    final fraction = q - current;
    final underline =
        _M.tabWidth(current) * (1 - fraction) +
        _M.tabWidth(current + 1) * fraction;
    for (var copy = -1; copy <= 7; copy++) {
      final left = _M.tabX(copy) - shift;
      if (left > 393 || left + _M.tabWidth(copy) < 0) continue;
      final selected = math.max(0.0, 1 - (copy - q).abs());
      final ink = _M.mixedColor(0xB5B2B5, 0x2D2D30, selected);
      final style = _tabStyles[ink] ??= typeStyle(18, rgb(ink));
      final painter = textPainter(_M.flavors[_M.wrap(copy)], style);
      painter.paint(canvas, Offset(left, 754 - painter.height / 2));
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(63 + underline / 2 - 25, 776, 50, 3),
        const Radius.circular(1.5),
      ),
      _fill..color = rgb(0xC66A8F),
    );
  }

  void _navigation(Canvas canvas) {
    _fill.color = rgb(0xD5A6B4);
    for (var i = -1; i <= 1; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(76, 84.5 + i * 11.5),
            width: 26,
            height: 2,
          ),
          const Radius.circular(1),
        ),
        _fill,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(312, 86.5), width: 44, height: 43),
        const Radius.circular(11),
      ),
      _fill..color = rgb(0xF0EDF0),
    );
    canvas.save();
    canvas.translate(312, 86.5);
    canvas.drawPath(_glass, _glassPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FscPainter old) => false;
}
