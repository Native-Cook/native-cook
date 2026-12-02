import 'dart:math' as math;
import 'dart:ui' show Picture, PictureRecorder;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// One class of the invented studio Veyra.
class FourElementsClass {
  const FourElementsClass(
    this.name,
    this.discipline,
    this.color,
    this.className,
    this.time,
    this.line,
    this.price,
  );
  final String name, discipline, className, time, line, price;
  final int color;

  static const all = [
    FourElementsClass(
      'GROUND',
      'PILATES',
      0xC7A186,
      'GROUNDING PILATES',
      'Today · 10:30 · 45 min',
      'A little strength. A softer landing.',
      '18',
    ),
    FourElementsClass(
      'BREATHE',
      'BREATHWORK',
      0x985B40,
      'OPEN AIR BREATHWORK',
      'Today · 12:00 · 20 min',
      'Find a little more room inside.',
      '12',
    ),
    FourElementsClass(
      'KINDLE',
      'MOVEMENT',
      0xC5A15B,
      'EMBER MOVEMENT',
      'Today · 17:30 · 50 min',
      'Move with warmth, leave with light.',
      '22',
    ),
    FourElementsClass(
      'FLOW',
      'SLOW YOGA',
      0x8E9F96,
      'SLOW CURRENT YOGA',
      'Today · 18:15 · 40 min',
      'Let the day loosen its grip.',
      '20',
    ),
  ];
}

/// A warm class picker whose elemental marks are written by a moving ink tip. Tapping a tile (or
/// sliding a finger across the four) traces its mark, lifts it and brings its class into the panel
/// below; sliding the panel sideways steps through the classes; the button holds a space.
///
/// [autoPlay] traces Breathe, Kindle and Flow, then Ground again, in an 8 s loop. A touch takes
/// over; 2 s after the last one everything eases back to Ground over 0.6 s and the loop restarts.
/// Reduce Motion: every mark is drawn in full and a choice changes at once.
class FourElementsClassPicker extends StatefulWidget {
  const FourElementsClassPicker({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = 8;
  static const width = 393.0, height = 852.0;

  @override
  State<FourElementsClassPicker> createState() =>
      FourElementsClassPickerState();
}

enum _Zone { none, grid, detail, button }

class FourElementsClassPickerState extends State<FourElementsClassPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final _pose = FecPose(), _base = FecPose(), _scratch = FecPose();
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);

  static const _never = -1e9;
  double _lastTouch = _never,
      _traceStarted = _never,
      _traceDuration = .65,
      _lastHaptic = _never;
  int _manualIndex = 0,
      _dragIndex = -1,
      _detailStart = 0,
      _semanticSelected = 0;
  bool _manualLive = false,
      _dragging = false,
      _detailDragging = false,
      _spaceHeld = false;

  // The pointer being followed.
  int? _pointer;
  _Zone _zone = _Zone.none;
  Offset _down = Offset.zero;
  bool _moved = false;
  VelocityTracker? _velocity;

  /// The frame on screen.
  FecPose get pose => _pose;
  bool get manualLive => _manualLive;
  bool get held => _spaceHeld && now - _lastTouch < 2.4;

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || _manualLive || _dragging || _detailDragging || held);

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void onTick(double now, double dt) {
    if (_manualLive &&
        !_dragging &&
        !_detailDragging &&
        now - _lastTouch >= 2.65)
      _manualLive = false;
    _present();
  }

  /// Swift's `currentPose(at:)`, written into [into].
  void _current(FecPose into) {
    final preview = widget.previewTime;
    if (reducedMotion) {
      into.reduced(_manualIndex);
      return;
    }
    if (preview != null) {
      into.loop(preview);
      return;
    }
    final touchAge = now - _lastTouch;
    if (touchAge < 2.6 || _dragging || _detailDragging) {
      final traceAge = math.max(0.0, now - _traceStarted);
      final progress = fecEase(traceAge / _traceDuration);
      final tip =
          clamp01(traceAge / .04) *
          (1 - clamp01((traceAge - _traceDuration) / .12));
      into.manual(
        _base,
        _manualIndex,
        progress,
        tip,
        4 * fecLiftSpring(traceAge),
      );
      if (!_dragging && !_detailDragging)
        into.returningToRest(fecEase((touchAge - 2) / .6));
      return;
    }
    if (!widget.autoPlay) {
      into.rest();
      return;
    }
    into.loop(_lastTouch == _never ? now : touchAge - 2.6);
  }

  void _present() {
    _current(_pose);
    if (_pose.selected != _semanticSelected) {
      _semanticSelected = _pose.selected;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(FourElementsClassPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  /// Traces the mark of class [index] (Swift's `select`).
  void select(int index, {double duration = .65}) {
    if (widget.previewTime != null) return;
    _current(_scratch);
    _base.copy(_scratch);
    _manualIndex = index;
    _traceStarted = now;
    _traceDuration = duration;
    _lastTouch = now;
    _manualLive = true;
    _spaceHeld = false;
    if (now - _lastHaptic > .12) {
      _lastHaptic = now;
      HapticFeedback.lightImpact();
    }
    _present();
    wake();
  }

  /// Holds a space in the class on show.
  void reserve() {
    if (widget.previewTime != null) return;
    _current(_scratch);
    select(_scratch.selected);
    _traceStarted = now - _traceDuration;
    _spaceHeld = true;
    _present();
    wake();
  }

  static const gridOrigin = Offset(31, 250);
  static const detailBox = Rect.fromLTWH(31, 610, 331, 101);
  static const buttonBox = Rect.fromLTWH(31, 730, 331, 48);

  static Rect tile(int i) =>
      Rect.fromLTWH(31 + (i % 2) * 172.0, 250 + (i ~/ 2) * 175.0, 159, 157);

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    _zone = (gridOrigin & const Size(331, 332)).contains(p)
        ? _Zone.grid
        : detailBox.contains(p)
        ? _Zone.detail
        : buttonBox.contains(p)
        ? _Zone.button
        : _Zone.none;
    if (_zone == _Zone.none) return;
    _pointer = e.pointer;
    _down = p;
    _moved = false;
    _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
  }

  void _pointerMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    _velocity?.addPosition(e.timeStamp, p);
    final delta = p - _down;
    if (!_moved && delta.distance < (_zone == _Zone.detail ? 4 : 3)) return;
    _moved = true;
    switch (_zone) {
      case _Zone.grid:
        final g = p - gridOrigin;
        final index = (g.dy >= 175 ? 2 : 0) + (g.dx >= 172 ? 1 : 0);
        if (index != _dragIndex) {
          _dragIndex = index;
          final speed = _velocity?.getVelocity().pixelsPerSecond.distance ?? 0;
          select(index, duration: speed > 500 ? .42 : .65);
        }
        _dragging = true;
        _lastTouch = now;
        _manualLive = true;
      case _Zone.detail:
        if (!_detailDragging) {
          _current(_scratch);
          _detailStart = _scratch.selected;
          select(_detailStart);
          _detailDragging = true;
        }
        final index = (_detailStart - delta.dx / 86).round().clamp(0, 3);
        if (index != _manualIndex || !_manualLive) select(index);
        _lastTouch = now;
        _manualLive = true;
      case _Zone.button || _Zone.none:
        break;
    }
    wake();
  }

  void _pointerUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    if (!_moved && e is PointerUpEvent) {
      if (_zone == _Zone.button && buttonBox.contains(p)) {
        reserve();
      } else if (_zone == _Zone.grid) {
        for (var i = 0; i < 4; i++) {
          if (tile(i).contains(p)) select(i);
        }
      }
    } else if (_zone == _Zone.grid) {
      _dragging = false;
      _dragIndex = -1;
      _lastTouch = now;
    } else if (_zone == _Zone.detail && _detailDragging) {
      final vx = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
      final index = (_detailStart - (p.dx - _down.dx) / 86 - vx * .0009)
          .round()
          .clamp(0, 3);
      if (index != _manualIndex) select(index);
      _detailDragging = false;
      _lastTouch = now;
    }
    _zone = _Zone.none;
    _velocity = null;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: rgb(0xF6F2E9),
    child: FittedBox(
      child: SizedBox(
        width: FourElementsClassPicker.width,
        height: FourElementsClassPicker.height,
        child: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: _pointerUp,
                onPointerCancel: _pointerUp,
                child: RepaintBoundary(
                  child: ClipRect(child: CustomPaint(painter: _painter)),
                ),
              ),
            ),
            Positioned.fill(child: _semantics()),
          ],
        ),
      ),
    ),
  );

  Widget _semantics() {
    final c = FourElementsClass.all;
    final s = _semanticSelected;
    return Semantics(
      explicitChildNodes: true,
      child: Stack(
        children: [
          Positioned(
            left: 46,
            top: 60,
            width: 301,
            height: 165,
            child: Semantics(
              label: 'Veyra, whole days. What feels right for you today?',
              child: SizedBox.expand(),
            ),
          ),
          for (var i = 0; i < 4; i++)
            Positioned.fromRect(
              rect: tile(i),
              child: Semantics(
                button: true,
                selected: s == i,
                label: '${c[i].name}, ${c[i].discipline}',
                onTap: () => select(i),
                child: const SizedBox.expand(),
              ),
            ),
          Positioned.fromRect(
            rect: detailBox,
            child: Semantics(
              label: c[s].className,
              hint: 'Swipe left or right to choose a class',
              onIncrease: s < 3 ? () => select(s + 1) : null,
              onDecrease: s > 0 ? () => select(s - 1) : null,
              child: const SizedBox.expand(),
            ),
          ),
          Positioned.fromRect(
            rect: buttonBox,
            child: Semantics(
              button: true,
              label: _spaceHeld ? 'Space held for you' : 'Reserve your space',
              onTap: reserve,
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final FourElementsClassPickerState state;
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  final _trim = Path();
  static final _shadows = <int, MaskFilter>{};
  static final _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

  static final _rust = rgb(0x985B40);
  static final _serif = TextStyle(
    fontFamily: '.AppleSystemUIFontSerif',
    fontFamilyFallback: const ['New York', 'Georgia', 'serif'],
    fontSize: 42,
    fontWeight: FontWeight.w400,
    letterSpacing: -2,
    color: _rust,
  );
  static final _tagline = typeStyle(
    8,
    rgb(0xAE8B71),
    weight: FontWeight.w500,
    kerning: 3,
  );
  static final _question = typeStyle(
    21,
    rgb(0x9D7B64),
    weight: FontWeight.w500,
    lineHeight: 28,
  );
  static final _names = [
    for (final c in FourElementsClass.all)
      typeStyle(9, rgb(c.color), weight: FontWeight.w600, kerning: 2),
  ];
  static final _discipline = typeStyle(
    7,
    rgb(0xA99786),
    weight: FontWeight.w500,
    kerning: 1.3,
  );
  static final _className = typeStyle(
    10,
    rgb(0x8A684F),
    weight: FontWeight.w600,
    kerning: 1.1,
  );
  static final _time = typeStyle(11, rgb(0x9A8571));
  static final _lineStyle = typeStyle(11, rgb(0x9E8772));
  static final _action = typeStyle(12, rgb(0xFCF6ED), weight: FontWeight.w500);
  static final _price = typeStyle(13, rgb(0xFCF6ED), weight: FontWeight.w500);
  static final _hint = typeStyle(10, rgb(0xA89787));

  /// The paper grain and the header, which never change.
  static final Picture _still = () {
    final recorder = PictureRecorder();
    final c = Canvas(recorder);
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55
      ..color = rgb(0x985B40, .025);
    double hash(double v) {
      final n = math.sin(v * 12.9898) * 43758.5453;
      return n - n.floorToDouble();
    }

    for (var i = 0; i < 160; i++) {
      final x = hash(i + .3) * 393,
          y = hash(i + 24.7) * 852,
          length = 2 + hash(i + 92.1) * 5;
      c.drawLine(Offset(x, y), Offset(x + length, y - .8), grain);
    }
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..color = _rust;
    for (var i = 0; i < 3; i++) {
      final y = 92.0 + i * 7;
      c.drawPath(
        Path()
          ..moveTo(28, y)
          ..quadraticBezierTo(35, y - 2, 46.0 - i * 5, y),
        ink,
      );
    }
    _bell(c);
    return recorder.endRecording();
  }();

  /// SF Symbols' `bell`, 15 pt regular, drawn as a stroke about (355, 99).
  static void _bell(Canvas c) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = _rust;
    c.save();
    c.translate(355, 99);
    c.drawPath(
      Path()
        ..moveTo(-6.4, 4.1)
        ..lineTo(6.4, 4.1)
        ..cubicTo(5.6, 3.3, 4.9, 2.4, 4.9, .6)
        ..lineTo(4.9, -1.6)
        ..cubicTo(4.9, -4.6, 2.9, -6.5, 0, -6.5)
        ..cubicTo(-2.9, -6.5, -4.9, -4.6, -4.9, -1.6)
        ..lineTo(-4.9, .6)
        ..cubicTo(-4.9, 2.4, -5.6, 3.3, -6.4, 4.1)
        ..close()
        ..moveTo(0, -6.5)
        ..lineTo(0, -7.6)
        ..moveTo(-1.9, 5.6)
        ..cubicTo(-1.6, 6.9, -.9, 7.5, 0, 7.5)
        ..cubicTo(.9, 7.5, 1.6, 6.9, 1.9, 5.6),
      ink,
    );
    c.restore();
  }

  void _text(
    Canvas c,
    String s,
    TextStyle style,
    double x,
    double y, {
    double anchor = .5,
    double? width,
  }) {
    final p = textPainter(s, style, width: width, align: TextAlign.center);
    p.paint(c, Offset(x - p.width * anchor, y - p.height / 2));
  }

  /// `.opacity()` on a group: a layer only while 0 < opacity < 1. False when nothing is to be drawn.
  bool _fade(Canvas c, Rect bounds, double opacity) {
    if (opacity <= .001) return false;
    if (opacity < .999) {
      c.saveLayer(
        bounds,
        _layer..color = Color.fromRGBO(255, 255, 255, opacity),
      );
    } else {
      c.save();
    }
    return true;
  }

  MaskFilter _blur(double sigma) {
    final k = (sigma * 10).round();
    return _shadows[k] ??= MaskFilter.blur(BlurStyle.normal, k / 10);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final pose = state.pose;
    canvas.drawPicture(_still);
    _text(canvas, 'Veyra', _serif, 196.5, 91);
    _text(canvas, 'WHOLE DAYS', _tagline, 198, 131);
    _text(
      canvas,
      'What feels right\nfor you today?',
      _question,
      196.5,
      194,
      width: 303,
    );

    for (var i = 0; i < 4; i++) {
      _tile(canvas, i, pose.cards[i]);
    }
    _detail(canvas, pose);
    _button(canvas, pose);
    _text(canvas, 'Swipe across the elements', _hint, 196.5, 801);
  }

  void _tile(Canvas canvas, int i, FecCard card) {
    final item = FourElementsClass.all[i];
    final ink = item.color;
    final sel = card.selection;
    final box = FourElementsClassPickerState.tile(
      i,
    ).shift(Offset(0, -card.lift));
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(12));
    canvas.drawRRect(
      shape.shift(const Offset(0, 1)),
      _fill
        ..color = rgb(0, .07)
        ..maskFilter = _blur(1),
    );
    canvas.drawRRect(
      shape.shift(Offset(0, 5 + sel * 4)),
      _fill
        ..color = rgb(0x89725E, .10 + sel * .04)
        ..maskFilter = _blur((8 + sel * 6) / 2),
    );
    _fill.maskFilter = null;
    canvas.drawRRect(shape, _fill..color = rgb(0xFFFDFA));
    if (sel > .001)
      canvas.drawRRect(shape, _fill..color = rgb(ink, .035 * sel));
    canvas.drawRRect(
      shape,
      _line
        ..strokeWidth = 1
        ..color = rgb(0xF4EFE8),
    );
    if (sel > .001) canvas.drawRRect(shape, _line..color = rgb(ink, .4 * sel));

    _mark(canvas, i, card, box.left + 37.5, box.top + 19, 84);
    _text(canvas, item.name, _names[i], box.left + 79.5, box.top + 115);
    _text(canvas, item.discipline, _discipline, box.left + 79.5, box.top + 134);
    final w = 46 * card.progress;
    if (w > 0 && sel > .001) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(box.left + 79.5, box.top + 124),
            width: w,
            height: .8,
          ),
          const Radius.circular(.4),
        ),
        _fill..color = rgb(ink, .38 * sel),
      );
    }
  }

  void _mark(
    Canvas canvas,
    int index,
    FecCard card,
    double x,
    double y,
    double size,
  ) {
    final mark = FecMark.all[index];
    final ink = FourElementsClass.all[index].color;
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(size / 100);
    _line.strokeWidth = 3.1;
    canvas.drawPath(mark.path, _line..color = rgb(ink, card.guide));
    if (card.oldAlpha > .001) {
      mark.trim(_trim, 0, card.oldProgress);
      canvas.drawPath(_trim, _line..color = rgb(ink, card.oldAlpha));
    }
    if (card.alpha > .001 && card.progress > .0001) {
      if (card.progress >= 1) {
        canvas.drawPath(
          mark.path,
          _line
            ..strokeWidth = 3.1 + .5 * card.tip
            ..color = rgb(ink, card.alpha),
        );
      } else {
        mark.trim(_trim, 0, card.progress);
        canvas.drawPath(
          _trim,
          _line
            ..strokeWidth = 3.1 + .5 * card.tip
            ..color = rgb(ink, card.alpha),
        );
      }
    }
    if (card.tip > .001 && card.progress > 0 && card.progress < 1.0001) {
      mark.trim(_trim, math.max(0, card.progress - .12), card.progress);
      canvas.drawPath(
        _trim,
        _line
          ..strokeWidth = 1.5
          ..color = rgb(0xFFFFFF, .35 * card.tip),
      );
      final p = mark.point(card.progress);
      canvas.drawCircle(p, 6, _glow..color = rgb(ink, .22 * card.tip));
      canvas.drawCircle(p, 3.2, _fill..color = rgb(ink, card.tip));
      canvas.drawCircle(p, 1, _fill..color = rgb(0xFFFFFF, .65 * card.tip));
    }
    canvas.restore();
  }

  void _detail(Canvas canvas, FecPose pose) {
    const box = FourElementsClassPickerState.detailBox;
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(15));
    canvas.drawRRect(shape, _fill..color = rgb(0xEBE3D4));
    canvas.drawRRect(
      shape,
      _line
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .4),
    );
    final mix = pose.detailMix;
    _detailContent(canvas, pose.detailFrom, math.max(0, 1 - mix * 2), -4 * mix);
    _detailContent(
      canvas,
      pose.detailTo,
      math.max(0, mix * 2 - 1),
      4 * (1 - mix),
    );
  }

  static final _complete = FecCard()..complete();

  void _detailContent(Canvas canvas, int index, double opacity, double dy) {
    const box = FourElementsClassPickerState.detailBox;
    final bounds = box.shift(Offset(0, dy));
    if (!_fade(canvas, bounds.inflate(4), opacity)) return;
    final item = FourElementsClass.all[index];
    final x = bounds.left, y = bounds.top;
    _mark(canvas, index, _complete, x + 18, y + 21, 26);
    _text(canvas, item.className, _className, x + 57, y + 23.5, anchor: 0);
    _text(canvas, item.time, _time, x + 57, y + 44, anchor: 0);
    _text(canvas, item.line, _lineStyle, x + 18, y + 71.5, anchor: 0);
    canvas.restore();
  }

  void _button(Canvas canvas, FecPose pose) {
    const box = FourElementsClassPickerState.buttonBox;
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(24));
    canvas.drawRRect(shape, _fill..color = rgb(0x9D6045));
    canvas.drawRRect(
      shape,
      _line
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .12),
    );
    final held = state.held;
    final cy = box.center.dy;
    _text(
      canvas,
      held ? 'Space held for you' : 'Reserve your space',
      _action,
      box.left + 24,
      cy,
      anchor: 0,
    );

    // The icon sits on the right padding; the price 12 pt before it.
    final right = box.right - 24;
    const iconW = 12.6;
    _icon(canvas, held, right - iconW / 2, cy);
    final all = FourElementsClass.all;
    final from = textPainter(all[pose.detailFrom].price, _price),
        to = textPainter(all[pose.detailTo].price, _price);
    final priceRight = right - iconW - 12,
        priceW = math.max(from.width, to.width);
    final centre = priceRight - priceW / 2;
    final mix = pose.detailMix;
    final area = Rect.fromCenter(
      center: Offset(centre, cy),
      width: priceW + 8,
      height: 24,
    );
    if (_fade(canvas, area, math.max(0, 1 - mix * 2))) {
      from.paint(canvas, Offset(centre - from.width / 2, cy - from.height / 2));
      canvas.restore();
    }
    if (_fade(canvas, area, math.max(0, mix * 2 - 1))) {
      to.paint(canvas, Offset(centre - to.width / 2, cy - to.height / 2));
      canvas.restore();
    }
  }

  /// SF Symbols' `arrow.right` or `checkmark`, 12 pt medium.
  void _icon(Canvas canvas, bool check, double x, double y) {
    _line
      ..strokeWidth = 1.5
      ..color = rgb(0xFCF6ED);
    canvas.save();
    canvas.translate(x, y);
    if (check) {
      canvas.drawPath(
        _trim
          ..reset()
          ..moveTo(-5.2, .4)
          ..lineTo(-1.8, 4.6)
          ..lineTo(5.4, -4.8),
        _line,
      );
    } else {
      canvas.drawPath(
        _trim
          ..reset()
          ..moveTo(-5.6, 0)
          ..lineTo(5.6, 0)
          ..moveTo(1, -4.6)
          ..lineTo(5.6, 0)
          ..lineTo(1, 4.6),
        _line,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
