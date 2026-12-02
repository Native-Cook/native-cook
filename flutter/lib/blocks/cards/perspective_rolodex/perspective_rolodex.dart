import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart' show PerspectiveRolodexFall, PerspectiveRolodexItem;

const _dir = 'lib/blocks/cards/perspective_rolodex';
typedef _M = PerspectiveRolodexMetrics;
typedef _P = PerspectiveRolodexPath;

/// The card photos (bundled copies of the Unsplash crops Swift loads, 760 × 706), loaded once.
abstract final class PerspectiveRolodexPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready =>
      images.length == PerspectiveRolodexItem.samples.length;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    await Future.wait([
      for (final item in PerspectiveRolodexItem.samples)
        () async {
          final data = await rootBundle.load('$_dir/assets/${item.photo}.jpg');
          final codec = await ui.instantiateImageCodec(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
          images[item.photo] = (await codec.getNextFrame()).image;
          codec.dispose();
        }(),
    ]);
  }
}

/// An editorial rolodex of photo cards on a black screen. The card in front stands a little above
/// the middle; the cards to come wait behind it in a tall stack that climbs away to the top of the
/// screen, a sliver of each showing; and the cards already seen lie back towards the viewer until
/// they leave the bottom edge. Dragging turns the stack and a release snaps a card to the front;
/// the stack never ends. Tapping the card in front stands it up, lifts it out to nearly the full
/// width and shows its title; a drag down or a tap puts it back. With [autoPlay] the next card comes
/// forward every 1.4 s.
class PerspectiveRolodex extends StatefulWidget {
  const PerspectiveRolodex({
    super.key,
    this.items = PerspectiveRolodexItem.samples,
    this.autoPlay = true,
    this.fall = PerspectiveRolodexFall.back,
    this.background = const Color(0xFF000000),
    this.textColor = const Color(0xFFF2F1EC),
    this.onOpen,
    this.previewTime,
  });

  final List<PerspectiveRolodexItem> items;
  final bool autoPlay;
  final PerspectiveRolodexFall fall;
  final Color background;
  final Color textColor;

  /// Called with the index of a card when it opens.
  final ValueChanged<int>? onOpen;

  /// Freezes the self-playing turn at this many seconds (taken modulo one whole turn of the stack).
  final double? previewTime;

  /// One whole turn of the default stack: 22 cards × (1.4 s wait + 0.46 s turn).
  static double loopFor(int count) => count * _M.autoPeriod;

  @override
  State<PerspectiveRolodex> createState() => _PerspectiveRolodexState();
}

/// The stack's state, stepped once a frame, and the gestures that move it (Swift's engine).
class _Engine {
  double scroll = 0, seen = 0, velocity = 0, target = 0;
  bool dragging = false;
  double dragFrom = 0;
  double open = 0;
  int openIndex = -1;
  bool isOpen = false;
  double openFrom = 0;
  PerspectiveRolodexSpring? openSpring;
  (double, double, double)? openTiming; // from, to, start
  bool dragsOpenCard = false;
  bool byUser = false;
  double hold = 0;
  bool looping = false;
  bool reduced = false;
  // The self-playing run: when it started and from which card; whether a turn is under way.
  double autoStart = 0, autoBase = 0, autoTarget = 0;
  bool stepping = false;
  // The snap spring on the scroll, in closed form.
  double? springStart;
  double springFrom = 0, springVelocity = 0;
  double elapsed = 0;
  int? lastFront;
  int shown = 0;
  int count = 0;
  Size size = Size.zero;

  static final _ratio = _M.damping / (2 * math.sqrt(_M.stiffness));
  static final _settle = springSettleTime(
    stiffness: _M.stiffness,
    damping: _ratio,
    epsilon: 1e-4,
  );

  bool get moving =>
      looping ||
      dragging ||
      springStart != null ||
      openSpring != null ||
      openTiming != null ||
      hold > 0;

  double get _frontHeight => size.width * _M.focal / _M.frontZ * _M.aspect;
  double get _step => math.max(1, _frontHeight * _M.dragStep);
  double get _dismiss => math.max(1, size.height * _M.dismissShare);

  /// The frame [t] seconds into the self-playing turn, from card 0 and nothing touched.
  void preview(double t) {
    final (s, _) = _P.autoScroll(t % PerspectiveRolodex.loopFor(count));
    final turns = (s.floor() ~/ count) * count;
    scroll = s - turns;
  }

  double _springAt(double time) => spring(
    springFrom,
    target,
    time,
    velocity: springVelocity,
    stiffness: _M.stiffness,
    damping: _ratio,
  );

  /// Hands the scroll to the snap spring, from where it is and at the speed it has.
  void _retarget(double to) {
    target = to;
    springFrom = scroll;
    springVelocity = velocity;
    springStart = elapsed;
  }

  /// One frame; returns true when a card reached the front under the user's hand.
  bool advance(double dt) {
    if (count == 0) return false;
    if (dt > 0) _advance(math.min(dt, .064));
    final front = _P.wrapIndex(_P.round(scroll).toInt(), count);
    final tick = lastFront != null && lastFront != front && byUser && open < .5;
    lastFront = front;
    return tick;
  }

  void _advance(double dt) {
    elapsed += dt;
    _stepOpen();
    if (dragging) {
      velocity += ((scroll - seen) / dt - velocity) * .5;
      seen = scroll;
      return;
    }
    if (hold > 0) {
      // An open card keeps the loop waiting until it is put back.
      if (!isOpen) hold -= dt;
      if (hold <= 0) {
        autoStart = elapsed;
        autoBase = _P.round(target);
      }
    }
    stepping = false;
    if (hold <= 0 && looping) {
      final c = elapsed - autoStart;
      if (c >= _M.stepEvery) {
        final (s, to) = _P.autoScroll(c);
        final next = autoBase + s;
        velocity = (next - scroll) / dt;
        scroll = next;
        stepping = s != to;
        target = autoBase + to;
        springStart = null;
      }
    }
    if (!stepping) {
      if (reduced) {
        scroll = target;
        velocity = 0;
        springStart = null;
      } else if (springStart != null) {
        final time = elapsed - springStart!;
        if (time >= _settle) {
          scroll = target;
          velocity = 0;
          springStart = null;
        } else {
          final next = _springAt(time);
          velocity = (_springAt(time + 1e-4) - next) / 1e-4;
          scroll = next;
        }
      }
      // Whole turns of the stack change nothing on screen, so the numbers are kept small.
      final turns = (target / count).floorToDouble() * count;
      if (turns != 0) {
        scroll -= turns;
        target -= turns;
        springFrom -= turns;
        autoBase -= turns;
      }
    }
    seen = scroll;
  }

  void _stepOpen() {
    final spring = openSpring;
    if (spring != null) {
      open = spring.step(open, elapsed - _openLast);
      if (spring.done) openSpring = null;
    }
    _openLast = elapsed;
    final timing = openTiming;
    if (timing != null) {
      final p = _clamp((elapsed - timing.$3) / .2);
      open = timing.$1 + (timing.$2 - timing.$1) * ease(easeOutStrong, p);
      if (p >= 1) openTiming = null;
    }
  }

  double _openLast = 0;

  void _settleOpen(double to, double speed) {
    isOpen = to == 1;
    if (reduced) {
      openSpring = null;
      openTiming = (open, to, elapsed);
      return;
    }
    var carried = 0.0;
    final running = openSpring;
    if (running != null) {
      // The same spring asked for again carries on as it was.
      if (running.target == to) return;
      carried = running.velocity;
    }
    openTiming = null;
    _openLast = elapsed;
    openSpring = PerspectiveRolodexSpring(
      from: open,
      target: to,
      velocity: speed,
      carried: carried,
      duration: _M.openDuration,
      dampingRatio: _M.openDampingRatio,
    );
  }

  /// Opens the card at [front]; returns its index.
  int _openFront(double front) {
    target = front;
    springStart = null;
    if (!reduced && scroll != front) _retarget(front);
    final index = _P.wrap(front, count, 0).toInt();
    openIndex = index;
    _settleOpen(1, 0);
    shown = index;
    return index;
  }

  void _touched() {
    hold = _M.userHold;
    byUser = true;
    if (stepping) {
      // A step under way hands its motion to the spring and lands where it was going.
      stepping = false;
      _retarget(target);
    }
  }

  void panStart() {
    _touched();
    if (isOpen || open > .5) {
      dragsOpenCard = true;
      openFrom = open;
      return;
    }
    dragsOpenCard = false;
    springStart = null;
    dragFrom = scroll;
    seen = scroll;
    dragging = true;
  }

  void panUpdate(double translationY) {
    if (dragsOpenCard) {
      final p = openFrom - translationY / _dismiss;
      openSpring = null;
      openTiming = null;
      open = p > 1 ? 1 + (p - 1) * _M.openRubber : math.max(0, p);
      return;
    }
    scroll = dragFrom + translationY / _step;
  }

  void panEnd(double velocityY) {
    if (dragsOpenCard) {
      final shut = velocityY > _M.dismissSpeed || open < _M.dismissKeep;
      _settleOpen(shut ? 0 : 1, -velocityY / _dismiss);
      return;
    }
    dragging = false;
    _retarget(_P.round(scroll + velocity * _M.throwTime));
  }

  /// A tap at [point]; returns the index of a card it opened, or null.
  int? tap(Offset point, PerspectiveRolodexFall fall) {
    _touched();
    if (isOpen) {
      _settleOpen(0, 0);
      return null;
    }
    if (count == 0 || size.width <= 0) return null;
    final cards = _P.frame(
      count: count,
      scroll: scroll,
      open: 0,
      openIndex: -1,
      size: size,
      fall: fall,
    );
    for (final card in cards.reversed) {
      if (!_P.inside(card.quad, point.dx, point.dy)) continue;
      final d = _P.wrap(card.index - scroll, count, _M.wrapFrom);
      // The card that was tapped, even if the stack was still turning under the finger.
      final front = _P.round(scroll + d);
      if (d.abs() < .5) return _openFront(front);
      _retarget(front);
      return null;
    }
    return null;
  }
}

double _clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

class _PerspectiveRolodexState extends State<PerspectiveRolodex>
    with SingleTickerProviderStateMixin, EngineClock {
  final _engine = _Engine();
  final _frame = ValueNotifier(0);
  late final _painter = _RolodexPainter(this, _frame);
  // When the photos arrived on the engine's clock, for their fade (long ago if they were ready).
  double _photoAt = -1e9;

  // The touch under way.
  int? _pointer;
  Offset _start = Offset.zero;
  Duration _startStamp = Duration.zero;
  bool _panning = false;
  VelocityTracker? _tracker;

  bool get _previewing => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    _engine.count = widget.items.length;
    if (!PerspectiveRolodexPhotos.ready) {
      PerspectiveRolodexPhotos.load().then((_) {
        if (!mounted) return;
        _photoAt = _engine.elapsed;
        _fading = true;
        wake();
        _frame.value++;
      });
    }
    _applyPreview();
  }

  bool _fading = false;

  void _applyPreview() {
    final t = widget.previewTime;
    if (t != null) _engine.preview(t);
  }

  @override
  void didChangeDependencies() {
    _configure(MediaQuery.disableAnimationsOf(context));
    super.didChangeDependencies();
  }

  void _configure(bool reduced) {
    _engine.reduced = reduced;
    _engine.looping = widget.autoPlay && !reduced && !_previewing;
  }

  @override
  void onReducedMotion(bool reduced) => _configure(reduced);

  @override
  void didUpdateWidget(PerspectiveRolodex oldWidget) {
    super.didUpdateWidget(oldWidget);
    _engine.count = widget.items.length;
    _configure(reducedMotion);
    if (oldWidget.previewTime != null && widget.previewTime == null) {
      // Leaving a frozen frame: start again from the first card.
      _engine
        ..scroll = 0
        ..seen = 0
        ..target = 0
        ..velocity = 0
        ..autoBase = 0
        ..autoStart = _engine.elapsed;
    }
    _applyPreview();
    wake();
    _frame.value++;
  }

  @override
  bool get moving =>
      !_previewing && (_engine.moving || _fading || _pointer != null);

  @override
  void onTick(double now, double dt) {
    if (_engine.advance(dt)) HapticFeedback.selectionClick();
    if (_fading && _engine.elapsed - _photoAt >= _M.imageFade) _fading = false;
    _frame.value++;
  }

  double get photoAlpha => _clamp((_engine.elapsed - _photoAt) / _M.imageFade);

  void _down(PointerDownEvent e) {
    if (_previewing || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _startStamp = e.timeStamp;
    _panning = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final delta = e.localPosition - _start;
    if (!_panning) {
      if (delta.distance < _M.dragSlop) return;
      _panning = true;
      _engine.panStart();
    }
    _engine.panUpdate(delta.dy);
    wake();
    _frame.value++;
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      final v = cancelled
          ? 0.0
          : (_tracker?.getVelocity().pixelsPerSecond.dy ?? 0);
      _engine.panEnd(v);
    } else if (!cancelled &&
        (e.timeStamp - _startStamp).inMicroseconds <= _M.tapMaxDuration * 1e6) {
      final opened = _engine.tap(e.localPosition, widget.fall);
      if (opened != null) {
        HapticFeedback.lightImpact();
        widget.onOpen?.call(opened);
      }
    }
    _panning = false;
    _tracker = null;
    wake();
    _frame.value++;
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label:
          'Rolodex of ${widget.items.length} photo cards. Swipe down to bring the next card forward; '
          'tap the front card to open it.',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: (e) => _up(e, cancelled: true),
        child: CustomPaint(painter: _painter, size: Size.infinite),
      ),
    );
  }
}

class _RolodexPainter extends CustomPainter {
  _RolodexPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final _PerspectiveRolodexState state;

  static const _face = Rect.fromLTRB(-50, -50 * _M.aspect, 50, 50 * _M.aspect);
  static final _faceShape = RRect.fromRectAndRadius(
    _face,
    const Radius.circular(100 * _M.radius),
  );
  final _fill = Paint();
  final _photo = Paint()..filterQuality = FilterQuality.medium;
  final _layer = Paint();
  final _fade = Paint();
  (Size, Color)? _fadeKey;

  @override
  void paint(Canvas canvas, Size size) {
    final widget = state.widget;
    final engine = state._engine;
    final items = widget.items;
    final count = items.length;
    final padding = MediaQuery.paddingOf(state.context);
    engine.size = size;
    final width = size.width, height = size.height;
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, _fill..color = widget.background);
    if (count == 0) return;

    final open = engine.open;
    final chrome = 1 - .6 * _clamp(open);
    final topLine = padding.top + 14;
    final bottomLine = height - padding.bottom - 10;
    final ink = widget.textColor;

    // The middle label at the top sits behind the stack, which climbs past it.
    _label(canvas, 'Content', width / 2, topLine, .5, chrome, ink);

    final cards = _P.frame(
      count: count,
      scroll: engine.scroll,
      open: open,
      openIndex: engine.openIndex,
      size: size,
      fall: widget.fall,
    );
    final photoAlpha = state.photoAlpha;
    for (final card in cards) {
      final item = items[card.index];
      final image = PerspectiveRolodexPhotos.images[item.photo];
      canvas.save();
      canvas.transform(card.matrix);
      // The card fades as one piece, so its tint never shows through a half-faded photo.
      final layered = card.alpha < 1;
      if (layered)
        canvas.saveLayer(
          _face,
          _layer..color = Color.fromRGBO(255, 255, 255, card.alpha),
        );
      canvas.clipRRect(_faceShape);
      canvas.drawRect(_face, _fill..color = item.tint);
      if (image != null && photoAlpha > 0) {
        final iw = image.width.toDouble(), ih = image.height.toDouble();
        final ratio = _face.width / _face.height;
        final src = iw / ih > ratio
            ? Rect.fromCenter(
                center: Offset(iw / 2, ih / 2),
                width: ih * ratio,
                height: ih,
              )
            : Rect.fromCenter(
                center: Offset(iw / 2, ih / 2),
                width: iw,
                height: iw / ratio,
              );
        _photo.color = Color.fromRGBO(255, 255, 255, photoAlpha);
        canvas.drawImageRect(image, src, _face, _photo);
      }
      if (card.shade > .004)
        canvas.drawRect(
          _face,
          _fill..color = Color.fromRGBO(0, 0, 0, card.shade),
        );
      if (layered) canvas.restore();
      canvas.restore();
    }

    // The near cards sink into the background towards the bottom edge.
    final fadeRect = Rect.fromLTWH(
      0,
      height - _M.bottomFade,
      width,
      _M.bottomFade,
    );
    final bg = widget.background;
    if (_fadeKey != (size, bg)) {
      _fadeKey = (size, bg);
      _fade.shader = ui.Gradient.linear(
        fadeRect.topCenter,
        fadeRect.bottomCenter,
        [bg.withValues(alpha: 0), bg.withValues(alpha: 0xF2 / 255)],
      );
    }
    canvas.drawRect(fadeRect, _fade);

    _label(canvas, 'Selected', _M.openMargin, topLine, 0, chrome, ink);
    _label(canvas, 'For You', width - _M.openMargin, topLine, 1, chrome, ink);
    _label(canvas, 'Because', _M.openMargin, bottomLine, 0, chrome, ink);
    _label(
      canvas,
      'Matters',
      width - _M.openMargin,
      bottomLine,
      1,
      chrome,
      ink,
    );

    // The middle word rolls up a line per card: the front card's category.
    final at = engine.scroll;
    final front = (at.abs() + .5).floor() * at.sign.toInt();
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, bottomLine - _M.line, width, _M.line + 5));
    for (var k = front - 1; k <= front + 1; k++) {
      final d = k - at;
      final fade = _clamp(1 - d.abs() / .7);
      if (fade <= 0) continue;
      final category = items[_P.wrapIndex(k, count)].category;
      _label(
        canvas,
        category,
        width / 2,
        bottomLine + d * _M.line,
        .5,
        fade * chrome,
        ink,
      );
    }
    canvas.restore();

    _caption(canvas, size, engine, ink);
  }

  static TextStyle _labelStyle(Color color) => TextStyle(
    fontFamily: 'HelveticaNeue-Light',
    fontFamilyFallback: const ['Helvetica Neue', 'CupertinoSystemText'],
    fontWeight: FontWeight.w300,
    fontSize: _M.labelSize,
    color: color,
  );

  static Color _alpha(Color c, double a) =>
      c.withValues(alpha: (a * 50).round() / 50);

  void _label(
    Canvas canvas,
    String text,
    double x,
    double baseline,
    double anchor,
    double alpha,
    Color ink,
  ) {
    if (alpha <= .01) return;
    paintBaseline(
      canvas,
      textPainter(text, _labelStyle(_alpha(ink, alpha))),
      x,
      baseline,
      anchor: anchor,
    );
  }

  void _caption(Canvas canvas, Size size, _Engine engine, Color ink) {
    final o = engine.open;
    final alpha = _clamp((o - .55) / .45);
    if (alpha <= 0) return;
    final items = state.widget.items;
    final item = items[engine.shown.clamp(0, items.length - 1)];
    final width = size.width, height = size.height;
    final openHeight = (width - _M.openMargin * 2) * _M.aspect;
    final number = (engine.shown + 1).toString().padLeft(2, '0');
    final textWidth = width - 48;
    var y =
        height * _M.openAt +
        openHeight / 2 +
        22 +
        (1 - math.min(o, 1.0)) * _M.captionRise;
    paintGroup(canvas, Rect.fromLTWH(0, y - 10, width, 140), alpha, () {
      final head = textPainter(
        '$number — ${item.category}'.toUpperCase(),
        typeStyle(12, ink.withValues(alpha: .6), kerning: .4),
        width: textWidth,
      );
      head.paint(canvas, Offset(24, y));
      y += head.height + 6;
      final title = textPainter(
        item.title,
        typeStyle(34, ink, weight: FontWeight.w300, kerning: -.6),
        width: textWidth,
      );
      title.paint(canvas, Offset(24, y));
      y += title.height + 6;
      final body = textPainter(
        item.caption,
        typeStyle(15, ink.withValues(alpha: .7)),
        width: textWidth,
      );
      // SwiftUI pads the 15 pt line to 21 pt.
      body.paint(
        canvas,
        Offset(24, y + math.max(0, (21 - body.preferredLineHeight) / 2)),
      );
    });
  }

  @override
  bool shouldRepaint(_RolodexPainter old) => false;
}
