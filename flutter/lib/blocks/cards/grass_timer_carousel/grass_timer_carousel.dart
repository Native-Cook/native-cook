import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/cards/grass_timer_carousel/assets';
const _lime = 0xDFFF8A;
const _names = [
  'card-grass',
  'card-quiet',
  'orb-ocean',
  'orb-waves',
  'orb-airplane',
  'story-mountains',
  'story-clouds',
];
const _mixes = [
  ('orb-ocean', 'Ocean'),
  ('orb-waves', 'Waves'),
  ('orb-airplane', 'Airplane'),
];

/// The seven photos, decoded once.
abstract final class GrassTimerCarouselResources {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == _names.length;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    for (final n in _names) {
      final data = await rootBundle.load('$_dir/$n.jpg');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[n] = (await codec.getNextFrame()).image;
    }
  }
}

double _lh(double size) => size * 1.1934;
TextStyle _sys(
  double size,
  int hex, [
  double alpha = 1,
  FontWeight w = FontWeight.w400,
  double tracking = 0,
]) => typeStyle(size, rgb(hex, alpha), weight: w, kerning: tracking);

final _imagePaint = Paint()..filterQuality = FilterQuality.medium;

/// Draws [image] scaled to fill [dst] (centred, cropped), moved down by [dy].
void _cover(Canvas c, ui.Image? image, Rect dst, [double dy = 0]) {
  if (image == null) return;
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final fill = math.max(dst.width / iw, dst.height / ih);
  final w = iw * fill, h = ih * fill;
  c.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, iw, ih),
    Rect.fromLTWH(dst.center.dx - w / 2, dst.center.dy - h / 2 + dy, w, h),
    _imagePaint,
  );
}

final _iconFill = Paint();
final _iconStroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// SF Symbols stand-ins: play.fill / pause.fill sized like the symbol at [size] pt, centred at [c].
void _play(
  Canvas canvas,
  Offset c,
  double size,
  Color color, {
  bool pause = false,
}) {
  _iconFill.color = color;
  final h = size * .9, w = size * .78;
  if (pause) {
    final bw = size * .28, gap = size * .2;
    for (final x in [c.dx - gap / 2 - bw, c.dx + gap / 2]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, c.dy - h / 2, bw, h),
          Radius.circular(bw * .3),
        ),
        _iconFill,
      );
    }
    return;
  }
  final x0 = c.dx - w * .45, r = size * .06;
  final p = Path()
    ..moveTo(x0, c.dy - h / 2 + r)
    ..lineTo(x0 + w, c.dy)
    ..lineTo(x0, c.dy + h / 2 - r)
    ..close();
  _iconStroke
    ..color = color
    ..strokeWidth = r * 2;
  canvas.drawPath(p, _iconFill);
  canvas.drawPath(p, _iconStroke);
}

/// The Touch Grass / Quiet Day card's text and chip, in the card's own 232 x 327 space.
void _cardCopy(Canvas c, int index, {double chipScale = 1, double press = 0}) {
  final title = index == 0 ? 'Touch Grass' : 'Quiet Day';
  final duration = index == 0 ? '8 hrs' : '1 day';
  final timer = textPainter('Timer', _sys(18, 0xFFFFFF, 1, FontWeight.w500));
  timer.paint(c, Offset(183 - timer.width / 2, 87 - timer.height / 2));
  final top = 225 - (_lh(22) + 2 + _lh(17)) / 2;
  final t = textPainter(title, _sys(22, 0xFFFFFF, 1, FontWeight.w600));
  t.paint(c, Offset(25, top + (_lh(22) - t.height) / 2));
  final s = textPainter('No Distracting Apps', _sys(17, 0xFFFFFF, .6));
  s.paint(c, Offset(25, top + _lh(22) + 2 + (_lh(17) - s.height) / 2));
  // The chip, 80 x 40 at (65, 282).
  final chip = RRect.fromRectAndRadius(
    Rect.fromCenter(center: const Offset(65, 282), width: 80, height: 40),
    const Radius.circular(20),
  );
  c.save();
  c.translate(65, 282);
  c.scale(chipScale);
  c.translate(-65, -282);
  _iconFill.color = rgb(0xFFFFFF, .14);
  c.drawRRect(chip, _iconFill);
  _iconStroke
    ..color = rgb(0xFFFFFF, .12)
    ..strokeWidth = 1;
  c.drawRRect(chip.deflate(.5), _iconStroke);
  final label = textPainter(duration, _sys(16, 0xFFFFFF, 1, FontWeight.w500));
  final iconW = 14 * .78, total = iconW + 8 + label.width;
  final x0 = 65 - total / 2;
  _play(c, Offset(x0 + iconW * .45, 282), 14, const Color(0xFFFFFFFF));
  label.paint(c, Offset(x0 + iconW + 8, 282 - label.height / 2));
  c.restore();
  if (press > .001) {
    // Hold progress traced around the chip.
    final path = Path()..addRRect(chip);
    final metric = path.computeMetrics().first;
    _iconStroke
      ..color = rgb(_lime, .9)
      ..strokeWidth = 1.5;
    c.drawPath(metric.extractPath(0, metric.length * press), _iconStroke);
  }
}

/// A calm-timer home screen: the Touch Grass card is held, its photo becomes a round lens with a
/// lime countdown ring, the clock ticks, and the lens folds back into the card. Swipe the cards
/// sideways to Quiet Day; hold or tap a card's chip to start its timer, Stop or Resume it.
class GrassTimerCarousel extends StatefulWidget {
  const GrassTimerCarousel({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Shows the demo loop's frame at this time (seconds).
  final double? previewTime;

  @override
  State<GrassTimerCarousel> createState() => _GrassTimerCarouselState();
}

class _GrassTimerCarouselState extends State<GrassTimerCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  final controller = GrassTimerCarouselController();
  final frame = GrassTimerCarouselFrame();
  final _heroRepaint = ValueNotifier(0);
  final _pageRepaint = ValueNotifier(0);
  late final _hero = _HeroPainter(this, _heroRepaint);
  late final _page = _PagePainter(this, _pageRepaint);
  double scale = 1, originY = 0;
  String? selectedMix;
  bool _calm = false, _started = false;
  int _haptics = 0, _seconds = -1;
  Object? _semanticsKey;
  GrassTimerCarouselCadence _cadence = GrassTimerCarouselCadence.stopped;

  // Gesture state.
  int? _pointer;
  Offset _start = Offset.zero;
  String _target = '';
  bool _chipCancelled = false, _carousel = false;
  VelocityTracker? _tracker;

  bool get _auto => widget.autoPlay && widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    if (!GrassTimerCarouselResources.ready) {
      GrassTimerCarouselResources.load().then((_) {
        if (!mounted) return;
        _heroRepaint.value++;
        _pageRepaint.value++;
      });
    }
  }

  @override
  void didChangeDependencies() {
    final calm =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (!_started) {
      _started = true;
      _calm = calm;
      controller
        ..appear(now)
        ..autoPlayChanged(_auto, now)
        ..setQuiet(calm, _auto, now);
      _sample();
    } else if (calm != _calm) {
      _calm = calm;
      controller.setQuiet(calm, _auto, now);
      _sample();
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(GrassTimerCarousel old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      controller.autoPlayChanged(_auto, now);
      _changed();
    }
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      _cadence != GrassTimerCarouselCadence.stopped;

  void _sample() {
    final p = widget.previewTime;
    if (p != null) {
      frame.demo(p);
    } else {
      controller.frame(now, _auto, _calm, frame);
      _cadence = controller.cadence(now, _auto, _calm);
      final seq = frame.activationSequence + frame.selectionSequence;
      if (seq > _haptics) HapticFeedback.lightImpact();
      _haptics = seq;
    }
    final key = (
      frame.phase,
      frame.selectedCard,
      frame.timerOpacity > .5,
      frame.copyOpacity > .5,
      frame.timerOpacity > .1,
    );
    if (key != _semanticsKey) {
      _semanticsKey = key;
      if (mounted) setState(() {});
    }
  }

  @override
  void onTick(double now, double dt) {
    _sample();
    if (_cadence == GrassTimerCarouselCadence.seconds) {
      // Only a new second needs a frame.
      if (frame.remainingSeconds == _seconds) return;
    }
    _seconds = frame.remainingSeconds;
    _heroRepaint.value++;
  }

  @override
  void dispose() {
    _heroRepaint.dispose();
    _pageRepaint.dispose();
    super.dispose();
  }

  void _changed() {
    _sample();
    wake();
    _heroRepaint.value++;
  }

  Offset _ref(Offset local) =>
      Offset(local.dx / scale, (local.dy - originY) / scale);

  Rect get _chipRect =>
      Rect.fromLTWH(14 + 25 + frame.carouselOffset, 260, 80, 44);
  Rect get _stopRect {
    final c = Offset(
      frame.apX + frame.carouselOffset + frame.apW / 2,
      frame.apY + frame.apH / 2 + 54,
    );
    return Rect.fromCenter(center: c, width: 76, height: 44);
  }

  bool get _stopShown =>
      frame.timerOpacity > .1 &&
      (frame.phase == GrassTimerCarouselPhase.active ||
          frame.phase == GrassTimerCarouselPhase.morphing ||
          frame.phase == GrassTimerCarouselPhase.returning);

  Rect _mixRect(int i) =>
      Rect.fromLTWH(14 + i * 130.0, 520 - 65.85, 105, 131.7);

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _carousel = _chipCancelled = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    final p = _ref(e.localPosition);
    _target = '';
    if (_stopShown && _stopRect.contains(p)) {
      _target = 'stop';
    } else if (frame.phase != GrassTimerCarouselPhase.active &&
        frame.copyOpacity > .01 &&
        _chipRect.contains(p)) {
      _target = 'chip';
      controller.beginPress(now);
      _changed();
    } else {
      for (var i = 0; i < 3; i++) {
        if (_mixRect(i).contains(p)) _target = 'mix$i';
      }
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.position);
    final d = (e.localPosition - _start) / scale;
    if (_target == 'chip' && !_chipCancelled && d.distance > 18) {
      _chipCancelled = true;
      controller.cancelPress(now);
      _changed();
    }
    if (!_carousel && d.distance * scale >= 8 && d.dx.abs() > d.dy.abs()) {
      if (controller.beginCarousel(now)) _carousel = true;
    }
    if (_carousel) {
      controller.updateCarousel(d.dx);
      _changed();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = (e.localPosition - _start) / scale;
    final cancel = e is PointerCancelEvent;
    if (_carousel) {
      final v = (_tracker?.getVelocity().pixelsPerSecond.dx ?? 0) / scale;
      if (cancel) {
        controller.cancelCarousel(now);
      } else {
        controller.endCarousel(d.dx, d.dx + v * .2, now);
      }
      _carousel = false;
    }
    if (_target == 'chip') {
      if (!_chipCancelled && !cancel) {
        controller.endPress(now, _calm);
      } else {
        controller.cancelPress(now);
      }
    } else if (!cancel && d.distance * scale < 10) {
      if (_target == 'stop') _stopOrResume();
      if (_target.startsWith('mix'))
        _toggleMix(int.parse(_target.substring(3)));
    }
    _target = '';
    _tracker = null;
    _changed();
  }

  void _stopOrResume() {
    if (frame.phase == GrassTimerCarouselPhase.returning) {
      controller.activate(now, _calm);
    } else {
      controller.stop(now, _calm);
    }
    _changed();
  }

  void _activate() {
    if (widget.previewTime != null) return;
    controller.activate(now, _calm);
    _changed();
  }

  void _toggleMix(int i) {
    final label = _mixes[i].$2;
    setState(() => selectedMix = selectedMix == label ? null : label);
    HapticFeedback.lightImpact();
    _pageRepaint.value++;
  }

  static String _time(int s) =>
      '${s ~/ 3600}:${((s % 3600) ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Widget _node(Rect ref, Widget child) => Positioned(
    left: ref.left * scale,
    top: originY + ref.top * scale,
    width: ref.width * scale,
    height: ref.height * scale,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: const Color(0xFF000000),
        child: LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth, h = box.maxHeight;
            scale = w / 402;
            final top = media.padding.top;
            originY = top - 62 * scale;
            final contentH =
                top +
                math.max(
                  h - top - media.padding.bottom + 160,
                  (920 - 62) * scale + 72,
                );
            final f = frame, duration = f.selectedCard == 0 ? '8 hrs' : '1 day';
            final returning = f.phase == GrassTimerCarouselPhase.returning;
            return Stack(
              children: [
                Positioned.fill(
                  child: SingleChildScrollView(
                    clipBehavior: Clip.none,
                    child: SizedBox(
                      width: w,
                      height: contentH,
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: _down,
                        onPointerMove: _move,
                        onPointerUp: _up,
                        onPointerCancel: _up,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: ExcludeSemantics(
                                child: RepaintBoundary(
                                  child: CustomPaint(painter: _page),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: ExcludeSemantics(
                                child: CustomPaint(painter: _hero),
                              ),
                            ),
                            if (f.copyOpacity >= .5)
                              _node(
                                Rect.fromLTWH(
                                  14 + 25 + f.carouselOffset,
                                  260,
                                  80,
                                  44,
                                ),
                                Semantics(
                                  button: true,
                                  label: 'Start $duration focus timer',
                                  hint:
                                      'Double tap to start, or touch and hold for 650 milliseconds',
                                  onTap: _activate,
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            if (f.timerOpacity >= .5)
                              _node(
                                Rect.fromCenter(
                                  center: Offset(
                                    f.apX + f.carouselOffset + f.apW / 2,
                                    f.apY + f.apH / 2,
                                  ),
                                  width: 160,
                                  height: 50,
                                ),
                                Semantics(
                                  label:
                                      'Focus timer, ${_time(f.remainingSeconds)} remaining',
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            if (_stopShown)
                              _node(
                                _stopRect,
                                Semantics(
                                  button: true,
                                  label: returning
                                      ? 'Resume focus timer'
                                      : 'Stop focus timer',
                                  onTap: widget.previewTime == null
                                      ? _stopOrResume
                                      : null,
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            _node(
                              const Rect.fromLTWH(30, 380, 342, 24),
                              Semantics(
                                header: true,
                                label: 'Mixes',
                                child: const SizedBox.expand(),
                              ),
                            ),
                            for (var i = 0; i < 3; i++)
                              _node(
                                _mixRect(i),
                                Semantics(
                                  button: true,
                                  label:
                                      '${_mixes[i].$2}, ${selectedMix == _mixes[i].$2 ? 'playing' : 'paused'}',
                                  onTap: () => _toggleMix(i),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                            _node(
                              const Rect.fromLTWH(30, 631, 342, 44),
                              Semantics(
                                header: true,
                                label: 'Sleep Stories',
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (w - 280 * scale) / 2,
                  top: h - 27 * scale - 62 * scale,
                  width: 280 * scale,
                  height: 62 * scale,
                  child: _Tabs(scale: scale),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The floating tab bar: frosted, three tabs, Timer selected.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.scale});
  final double scale;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(31 * scale),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: CustomPaint(
            painter: _TabsPainter(scale),
            child: Row(
              children: [
                for (final (label, sel) in const [
                  ('Home', false),
                  ('My Apps', false),
                  ('Timer', true),
                ])
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: sel,
                      label: label,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabsPainter extends CustomPainter {
  _TabsPainter(this.scale);
  final double scale;

  @override
  void paint(Canvas c, Size size) {
    final s = scale;
    final full = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    final p = Paint()..color = rgb(0x2A2A2E, .55);
    c.drawRRect(full, p);
    c.drawRRect(full, p..color = rgb(0x5485BD, .18));
    final w = size.width / 3;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2 * w, 0, w, size.height),
        Radius.circular(size.height / 2),
      ),
      p..color = rgb(0x000000, .2),
    );
    c.drawRRect(
      full.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .18),
    );
    const labels = ['Home', 'My Apps', 'Timer'];
    for (var i = 0; i < 3; i++) {
      final color = rgb(0xFFFFFF, i == 2 ? 1 : .72);
      final label = textPainter(
        labels[i],
        _sys(12 * s, 0xFFFFFF, i == 2 ? 1 : .72, FontWeight.w600),
      );
      final total = 21 * s + 4 * s + label.height;
      final top = (size.height - total) / 2;
      final cx = w * i + w / 2;
      final ic = Offset(cx, top + 10.5 * s);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * s
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = color;
      if (i == 0) {
        final u = 9 * s;
        final house = Path()
          ..moveTo(ic.dx - u, ic.dy - u * .05)
          ..lineTo(ic.dx, ic.dy - u * .95)
          ..lineTo(ic.dx + u, ic.dy - u * .05)
          ..moveTo(ic.dx - u * .72, ic.dy - u * .3)
          ..lineTo(ic.dx - u * .72, ic.dy + u * .85)
          ..lineTo(ic.dx + u * .72, ic.dy + u * .85)
          ..lineTo(ic.dx + u * .72, ic.dy - u * .3)
          ..moveTo(ic.dx - u * .22, ic.dy + u * .85)
          ..lineTo(ic.dx - u * .22, ic.dy + u * .3)
          ..lineTo(ic.dx + u * .22, ic.dy + u * .3)
          ..lineTo(ic.dx + u * .22, ic.dy + u * .85);
        c.drawPath(house, stroke);
      } else if (i == 1) {
        final q = 7.4 * s, g = 2.6 * s;
        final fill = Paint()..color = color;
        for (final dx in [-1, 1]) {
          for (final dy in [-1, 1]) {
            final x = ic.dx + (dx < 0 ? -g / 2 - q : g / 2);
            final y = ic.dy + (dy < 0 ? -g / 2 - q : g / 2);
            c.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(x, y, q, q),
                Radius.circular(2 * s),
              ),
              fill,
            );
          }
        }
      } else {
        _play(c, ic, 21 * s, color);
      }
      label.paint(c, Offset(cx - label.width / 2, top + 25 * s));
    }
  }

  @override
  bool shouldRepaint(_TabsPainter old) => old.scale != scale;
}

/// The editorial page under the hero (Mixes and Sleep Stories), in reference points.
class _PagePainter extends CustomPainter {
  _PagePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final _GrassTimerCarouselState state;

  @override
  void paint(Canvas c, Size size) {
    final img = GrassTimerCarouselResources.images;
    c.save();
    c.translate(0, state.originY);
    c.scale(state.scale);
    // Mixes heading, chevron and the two-line description, centred on y 407.
    final head = textPainter('Mixes', _sys(18, 0xFFFFFF, 1, FontWeight.w500));
    final line = _lh(16.7);
    final blockH = _lh(18) + 4 + line * 2 + 5.7;
    var y = 407 - blockH / 2;
    head.paint(c, Offset(30, y + (_lh(18) - head.height) / 2));
    final cx = 30 + head.width + 8 + 3.5, cy = y + _lh(18) / 2;
    _iconStroke
      ..color = rgb(0xFFFFFF, .6)
      ..strokeWidth = 2;
    c.drawPath(
      Path()
        ..moveTo(cx - 3, cy - 6)
        ..lineTo(cx + 3, cy)
        ..lineTo(cx - 3, cy + 6),
      _iconStroke,
    );
    y += _lh(18) + 4;
    final desc = _sys(16.7, 0xFFFFFF, .6);
    for (final s in [
      'Personalized soundscapes to focus, relax',
      'and sleep.',
    ]) {
      final p = textPainter(s, desc);
      p.paint(c, Offset(30, y + (line - p.height) / 2));
      y += line + 5.7;
    }

    // The three mixes.
    for (var i = 0; i < 3; i++) {
      final (art, label) = _mixes[i];
      final r = Rect.fromLTWH(14 + i * 130.0, 520 - 65.85, 105, 105);
      c.save();
      c.clipPath(
        Path()
          ..addOval(Rect.fromCenter(center: r.center, width: 98, height: 98)),
      );
      _cover(
        c,
        img[art],
        Rect.fromCenter(center: r.center, width: 98, height: 98),
      );
      c.restore();
      _iconStroke
        ..color = rgb(0xFFFFFF, .3)
        ..strokeWidth = 1.5;
      c.drawOval(r.deflate(.75), _iconStroke);
      final shadow = Paint()
        ..color = rgb(0x000000, .22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
      final paused = state.selectedMix != label;
      c.save();
      c.translate(0, 2);
      if (paused) {
        c.drawPath(
          Path()
            ..moveTo(r.center.dx - 9, r.center.dy - 12)
            ..lineTo(r.center.dx + 13, r.center.dy)
            ..lineTo(r.center.dx - 9, r.center.dy + 12)
            ..close(),
          shadow,
        );
      }
      c.restore();
      _play(c, r.center, 28, const Color(0xFFFFFFFF), pause: !paused);
      final t = textPainter(label, _sys(14, 0xFFFFFF, 1, FontWeight.w600));
      t.paint(
        c,
        Offset(
          r.center.dx - t.width / 2,
          r.bottom + 10 + (_lh(14) - t.height) / 2,
        ),
      );
    }

    // Sleep Stories.
    final st = textPainter(
      'Sleep Stories',
      _sys(18, 0xFFFFFF, 1, FontWeight.w500),
    );
    st.paint(c, Offset(30, 631 + (_lh(18) - st.height) / 2));
    final sub = textPainter(
      'Relax and drift off to these original stories',
      _sys(16.7, 0xFFFFFF, .6),
    );
    sub.paint(c, Offset(30, 631 + _lh(18) + (_lh(16.7) - sub.height) / 2));
    const storyTop = 780 - 91.0;
    final a = const Rect.fromLTWH(14, storyTop, 272, 182);
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(a, const Radius.circular(36)));
    _cover(c, img['story-mountains'], a);
    c.restore();
    final b = const Rect.fromLTWH(14 + 272 + 17, storyTop, 95, 182);
    c.save();
    c.clipRRect(
      RRect.fromRectAndCorners(
        b,
        topLeft: const Radius.circular(36),
        bottomLeft: const Radius.circular(36),
      ),
    );
    _cover(c, img['story-clouds'], b);
    c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_PagePainter old) => false;
}

/// The hero: the neighbouring card, the aperture (card or lens), its copy, ring and countdown.
class _HeroPainter extends CustomPainter {
  _HeroPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final _GrassTimerCarouselState state;
  final _shadow = Paint()
    ..color = rgb(0x000000, .26)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11);
  final _fill = Paint();
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeCap = StrokeCap.round;
  final _dot = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final _border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;

  static const _card = Rect.fromLTWH(0, 0, 232, 327);
  static final _cardRRect = RRect.fromRectAndRadius(
    _card,
    const Radius.circular(36),
  );

  @override
  void paint(Canvas c, Size size) {
    final f = state.frame, img = GrassTimerCarouselResources.images;
    c.save();
    c.translate(0, state.originY);
    c.scale(state.scale);

    // The other card, sliding away as the lens opens.
    final other = f.selectedCard == 0 ? 1 : 0;
    if (f.secondCardOpacity > .003) {
      paintGroup(
        c,
        Rect.fromLTWH(f.neighborCardX - 2, -2, 236, 331),
        f.secondCardOpacity,
        () {
          c.save();
          c.translate(f.neighborCardX, 0);
          c.clipRRect(_cardRRect);
          _cover(c, img[other == 0 ? 'card-grass' : 'card-quiet'], _card);
          _cardCopy(c, other);
          c.restore();
        },
      );
    }

    // The aperture: one photo clipped from the card into the lens.
    final x = f.apX + f.carouselOffset;
    final ap = Rect.fromLTWH(x, f.apY, f.apW, f.apH);
    final rr = RRect.fromRectAndRadius(ap, Radius.circular(f.apR));
    c.drawRRect(rr.shift(const Offset(0, 15)), _shadow);
    c.save();
    c.clipRRect(rr);
    final photo = img[f.selectedCard == 0 ? 'card-grass' : 'card-quiet'];
    if (photo == null) {
      c.drawRRect(rr, _fill..color = rgb(0x26331C));
    } else {
      _cover(c, photo, ap, f.imageParallax);
    }
    _fill.shader = ui.Gradient.linear(ap.topCenter, ap.bottomCenter, [
      rgb(0x000000, .16 * f.timerOpacity),
      rgb(0x000000, .12 + .16 * f.timerOpacity),
    ]);
    c.drawRect(ap, _fill);
    _fill.shader = null;
    c.restore();

    // The card's copy and chip, fading as the lens forms.
    if (f.copyOpacity > .003) {
      paintGroup(c, Rect.fromLTWH(x - 4, -4, 240, 335), f.copyOpacity, () {
        c.save();
        c.translate(14 + f.carouselOffset, 0);
        _cardCopy(
          c,
          f.selectedCard,
          chipScale: f.chipScale,
          press: f.pressProgress,
        );
        c.restore();
      });
    }

    final center = ap.center;
    final rad = math.max(0.0, f.apW - 10) / 2;
    if (f.ringOpacity > .003) {
      _ring.color = rgb(_lime, .42 * f.ringOpacity);
      c.drawCircle(center, rad, _ring);
      _ring.color = rgb(_lime, f.ringOpacity);
      c.drawArc(
        Rect.fromCircle(center: center, radius: rad),
        -math.pi / 2,
        2 * math.pi * f.ringProgress,
        false,
        _ring,
      );
    }
    if (f.landingHighlightOpacity > .003) {
      _dot.color = rgb(_lime, .74 * f.landingHighlightOpacity);
      c.drawCircle(Offset(center.dx, f.apY + 6), 6, _dot);
    }
    if (f.timerOpacity > .003) {
      final time = textPainter(
        _GrassTimerCarouselState._time(f.remainingSeconds),
        typeStyle(
          31,
          rgb(0xFFFFFF, f.timerOpacity),
          weight: FontWeight.w500,
          tabular: true,
        ),
      );
      final cap = textPainter(
        f.selectedCard == 0 ? 'TOUCH GRASS' : 'QUIET DAY',
        _sys(10, 0xFFFFFF, .75 * f.timerOpacity, FontWeight.w600, 1.4),
      );
      final total = _lh(31) + 5 + _lh(10);
      final top = center.dy - total / 2;
      time.paint(
        c,
        Offset(center.dx - time.width / 2, top + (_lh(31) - time.height) / 2),
      );
      cap.paint(
        c,
        Offset(
          center.dx - (cap.width - 1.4) / 2,
          top + _lh(31) + 5 + (_lh(10) - cap.height) / 2,
        ),
      );
    }
    if (state._stopShown) {
      final label = f.phase == GrassTimerCarouselPhase.returning
          ? 'Resume'
          : 'Stop';
      final t = textPainter(label, _sys(14, 0xFFFFFF, .9, FontWeight.w600));
      final bw = math.max(64.0, t.width + 28);
      final b = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: center + const Offset(0, 54),
          width: bw,
          height: 44,
        ),
        const Radius.circular(22),
      );
      c.drawRRect(b, _fill..color = rgb(0x000000, .25));
      _border.color = rgb(0xFFFFFF, .18);
      c.drawRRect(b.deflate(.5), _border);
      t.paint(c, b.center - Offset(t.width / 2, t.height / 2));
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_HeroPainter old) => false;
}
