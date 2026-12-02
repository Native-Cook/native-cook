import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DualRangeHistogramMotion;
typedef _D = DualRangeHistogramData;

abstract final class _P {
  static final page = rgb(0xF6F1E8),
      ink = rgb(0x2A2420),
      mute = rgb(0x7C7267),
      muted = rgb(0xDDD6CA);
  static final track = rgb(0xE4DDD1),
      fillTop = rgb(0xE8703F),
      fillMid = rgb(0xD9542F),
      fillLow = rgb(0xB83F2A);
  static final thumb = rgb(0xFFFDF9),
      thumbEdge = rgb(0xE6DFD3),
      tagInk = rgb(0xFBF6EE);
  static const ghost = Color.fromRGBO(42, 36, 32, .2);
  static const label = Color(0xFF000000);
  static const segTrack = Color.fromRGBO(118, 118, 128, .12);
  static const switchOff = Color.fromRGBO(120, 120, 128, .36);
}

/// Shadow radius (SwiftUI points) as a blur sigma.
double _sigma(double r) => r * .57735 + .5;

/// A native control's thumb or knob: a closed-form spring from where it was to the new position.
class _Slide {
  _Slide(double v) : _from = v, _to = v;
  double _from, _to, _at = -100;
  static final _k = springStiffness(.3);

  double value(double t) =>
      spring(_from, _to, t - _at, stiffness: _k, damping: .82);
  bool settled(double t) =>
      t - _at > springSettleTime(stiffness: _k, damping: .82);

  void to(double v, double t) {
    if (v == _to) return;
    _from = value(t);
    _to = v;
    _at = t;
  }

  void jump(double v) {
    _from = _to = v;
    _at = -100;
  }
}

/// The screen laid out once per size: every rect it draws or hits.
class _Layout {
  _Layout(Size size, EdgeInsets pad) {
    final w = size.width, h = size.height;
    compact = h < 740;
    contentW = math.min(w, 520) - 40;
    x0 = (w - contentW) / 2;
    final rows = compact ? 2 : 3;
    final reserved = compact ? 370.0 : 420.0;
    chartH = math
        .max(
          96.0,
          math.min(
            compact ? 150.0 : 196.0,
            h - pad.top - pad.bottom - reserved - rows * 40,
          ),
        )
        .roundToDouble();
    var y = pad.top + (compact ? 4 : 10);
    header = Rect.fromLTWH(x0, y, contentW, 44);
    y += 44 + 12;
    place = Rect.fromLTWH(x0, y, contentW, 32);
    y += 32 + (compact ? 12 : 20);
    title = y;
    y += 22 + 2 + 16 + (compact ? 8 : 16);
    range = Rect.fromLTWH(x0, y, contentW, chartH + _M.trackArea + _M.tagH + 4);
    y = range.bottom + (compact ? 12 : 20);
    bedrooms = Rect.fromLTWH(x0 + contentW - 200, y, 200, 32);
    bedroomsRow = Rect.fromLTWH(x0, y, contentW, 32);
    y += 32 + 12;
    toggles = [
      for (var i = 0; i < rows; i++)
        Rect.fromLTWH(x0, y + i * 40, contentW, 28),
    ];
    final bottom = h - math.max(pad.bottom, 12) - 4;
    button = Rect.fromLTWH(x0, bottom - 52, contentW, 52);
    final clear = textPainter('Clear all', _clearStyle);
    clearAll = Rect.fromLTWH(
      header.right - clear.width,
      header.center.dy - clear.height / 2,
      clear.width,
      clear.height,
    );
  }

  late final bool compact;
  late final double contentW, x0, chartH, title;
  late final Rect header, place, range, bedrooms, bedroomsRow, button, clearAll;
  late final List<Rect> toggles;

  double get inset => _M.thumb / 2;
  double get span => contentW - 2 * inset;
  Rect switchRect(int i) =>
      Rect.fromLTWH(toggles[i].right - 63, toggles[i].top, 63, 28);
}

final _clearStyle = typeStyle(
  15,
  rgb(0x7C7267),
  weight: FontWeight.w500,
  lineHeight: 20,
  kerning: -.23,
);

/// The filter sheet of Nook, an invented rental search app, around a price histogram on a two-thumb
/// range: bars inside take the colour, bars outside drain and sink, the labels ride the thumbs and
/// roll their digits, and the thumbs squash when held and refuse to cross with a rubber band. Drag a
/// thumb or tap a bar to take over; the 8 s film returns 2 s after the last touch.
class DualRangeHistogram extends StatefulWidget {
  const DualRangeHistogram({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [DualRangeHistogramMotion.loop]).
  final double? previewTime;

  @override
  State<DualRangeHistogram> createState() => DualRangeHistogramState();
}

class DualRangeHistogramState extends State<DualRangeHistogram>
    with SingleTickerProviderStateMixin, EngineClock {
  late final HistogramEngine engine;
  final _frame = ValueNotifier(0);

  int placeType = 0, bedrooms = 0;
  final amenities = [false, false, false];
  final placeSlide = _Slide(0), bedSlide = _Slide(0);
  final switches = [_Slide(0), _Slide(0), _Slide(0)];
  final _buttonPress = _Slide(1);

  _Layout? layout;
  HistogramFrame? shown;

  int _rangePointer = -1;
  VelocityTracker? _velocity;
  bool _buttonDown = false;

  bool get previewing => widget.previewTime != null;

  /// The track's centre line and a toggle's centre, in the block's space (for tests).
  double get trackCenterY =>
      layout!.range.top + layout!.chartH + _M.trackArea / 2;
  Offset switchCenter(int i) => layout!.switchRect(i).center;
  double get time => previewing ? widget.previewTime! % _M.loop : now;

  List<double> get bins {
    var share = 1.0;
    for (var i = 0; i < amenities.length; i++) {
      if (amenities[i]) share *= _D.amenities[i].$2;
    }
    return _D.makeBins(type: placeType, bedrooms: bedrooms, share: share);
  }

  @override
  void initState() {
    super.initState();
    engine = HistogramEngine(bins: bins)
      ..onTick = HapticFeedback.selectionClick
      ..onPress = HapticFeedback.lightImpact;
    _sync();
  }

  void _sync() {
    engine.playing = widget.autoPlay && !reducedMotion && !previewing;
    shown = previewing && widget.autoPlay && !reducedMotion
        ? engine.still(time)
        : null;
  }

  @override
  void didUpdateWidget(DualRangeHistogram oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _sync();
    _frame.value++;
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  /// The frame to draw.
  HistogramFrame get view => shown ?? engine.frame;

  @override
  bool get moving {
    if (previewing) return false;
    final t = now;
    return !engine.asleep(t) ||
        !placeSlide.settled(t) ||
        !bedSlide.settled(t) ||
        switches.any((s) => !s.settled(t)) ||
        !_buttonPress.settled(t);
  }

  @override
  void onTick(double t, double dt) {
    final l = layout;
    if (l != null) {
      engine
        ..span = l.span
        ..inset = l.inset;
    }
    engine.step(t);
    _frame.value++;
  }

  void _setBins() {
    engine.setBins(bins, now);
    wake();
  }

  void _select(int control, int i) {
    if (control == 0) {
      if (placeType == i) return;
      placeType = i;
      placeSlide.to(i.toDouble(), now);
    } else {
      if (bedrooms == i) return;
      bedrooms = i;
      bedSlide.to(i.toDouble(), now);
    }
    HapticFeedback.selectionClick();
    _setBins();
  }

  void _toggle(int i) {
    HapticFeedback.selectionClick();
    amenities[i] = !amenities[i];
    switches[i].to(amenities[i] ? 1 : 0, now);
    _setBins();
  }

  void clear() {
    HapticFeedback.selectionClick();
    placeType = bedrooms = 0;
    placeSlide.to(0, now);
    bedSlide.to(0, now);
    for (var i = 0; i < 3; i++) {
      amenities[i] = false;
      switches[i].to(0, now);
    }
    engine.reset();
    _setBins();
  }

  // MARK: touches

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || previewing) return;
    final p = e.localPosition;
    if (_rangePointer < 0 && l.range.contains(p)) {
      _rangePointer = e.pointer;
      _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
      wake();
      engine.touchBegan(p.dx - l.range.left, now);
      wake();
      return;
    }
    if (l.button.contains(p)) {
      _buttonDown = true;
      _buttonPress.to(.98, now);
      wake();
    }
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _rangePointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    engine.touchMoved(e.localPosition.dx - l.range.left, now);
    _frame.value++;
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (l == null) return;
    if (_buttonDown) {
      _buttonDown = false;
      _buttonPress.to(1, now);
      wake();
    }
    if (e.pointer == _rangePointer) {
      _rangePointer = -1;
      final v = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
      _velocity = null;
      engine.touchEnded(e.localPosition.dx - l.range.left, v, _D.binCount, now);
      wake();
      return;
    }
    if (e is! PointerUpEvent || previewing) return;
    final p = e.localPosition;
    if (l.clearAll.inflate(12).contains(p)) return clear();
    for (final (control, rect, n) in [(0, l.place, 2), (1, l.bedrooms, 4)]) {
      if (rect.contains(p))
        return _select(
          control,
          ((p.dx - rect.left) / rect.width * n).floor().clamp(0, n - 1),
        );
    }
    for (var i = 0; i < l.toggles.length; i++) {
      if (l.switchRect(i).inflate(6).contains(p)) return _toggle(i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return ColoredBox(
      color: _P.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final l = _Layout(box.biggest, mq.padding);
          layout = l;
          engine
            ..span = l.span
            ..inset = l.inset;
          if (shown == null && engine.frame.bins.isEmpty) engine.step(now);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Semantics(
              label: 'Filters. Price per month.',
              child: CustomPaint(
                size: box.biggest,
                painter: _Painter(this, _frame),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final DualRangeHistogramState s;

  static final _fill = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final t = s.time;
    final f = s.view;

    // Header.
    final title = textPainter(
      'Filters',
      typeStyle(
        28,
        _P.ink,
        weight: FontWeight.w700,
        lineHeight: 34,
        kerning: -.02,
      ),
    );
    title.paint(canvas, Offset(l.x0, l.header.center.dy - title.height / 2));
    textPainter('Clear all', _clearStyle).paint(canvas, l.clearAll.topLeft);

    _segmented(canvas, l.place, _D.placeTypes, s.placeSlide.value(t));

    final price = textPainter(
      'Price per month',
      typeStyle(
        17,
        _P.ink,
        weight: FontWeight.w600,
        lineHeight: 22,
        kerning: -.43,
      ),
    );
    price.paint(canvas, Offset(l.x0, l.title));
    textPainter(
      'Most homes in Harbour District are \$1,900 to \$2,800',
      typeStyle(13, _P.mute, lineHeight: 16, kerning: -.08),
    ).paint(canvas, Offset(l.x0, l.title + 24));

    canvas
      ..save()
      ..translate(l.range.left, l.range.top);
    _range(canvas, l, f);
    canvas.restore();

    final bed = textPainter(
      'Bedrooms',
      typeStyle(
        15,
        _P.label,
        weight: FontWeight.w500,
        lineHeight: 20,
        kerning: -.23,
      ),
    );
    bed.paint(canvas, Offset(l.x0, l.bedroomsRow.center.dy - bed.height / 2));
    _segmented(canvas, l.bedrooms, _D.bedrooms, s.bedSlide.value(t));
    for (var i = 0; i < l.toggles.length; i++) {
      final row = l.toggles[i];
      final label = textPainter(
        _D.amenities[i].$1,
        typeStyle(15, _P.ink, lineHeight: 20, kerning: -.23),
      );
      label.paint(canvas, Offset(row.left, row.center.dy - label.height / 2));
      _switch(canvas, l.switchRect(i), s.switches[i].value(t));
    }

    _button(canvas, l.button, s.engine.count.value(t), s._buttonPress.value(t));
  }

  void _segmented(Canvas canvas, Rect r, List<String> labels, double pos) {
    final n = labels.length;
    final cap = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas.drawRRect(cap, _fill..color = _P.segTrack);
    final w = (r.width - 4) / n;
    final thumb = RRect.fromRectAndRadius(
      Rect.fromLTWH(r.left + 2 + pos * w, r.top + 2, w, r.height - 4),
      Radius.circular((r.height - 4) / 2),
    );
    canvas
      ..drawRRect(
        thumb.shift(const Offset(0, 3)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .1)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(4)),
      )
      ..drawRRect(thumb, _fill..color = const Color(0xFFFFFFFF));
    for (var i = 0; i < n; i++) {
      final text = textPainter(
        labels[i],
        typeStyle(
          13,
          _P.label,
          weight: FontWeight.w500,
          lineHeight: 16,
          kerning: -.08,
        ),
      );
      final cx = r.left + 2 + (i + .5) * w;
      text.paint(
        canvas,
        Offset(cx - text.width / 2, r.center.dy - text.height / 2),
      );
    }
  }

  void _switch(Canvas canvas, Rect r, double k) {
    final cap = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
    canvas.drawRRect(
      cap,
      _fill..color = Color.lerp(_P.switchOff, _P.fillMid, clamp01(k))!,
    );
    final knob = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        r.left + 2 + k * (r.width - 4 - 37),
        r.top + 2,
        37,
        r.height - 4,
      ),
      Radius.circular((r.height - 4) / 2),
    );
    canvas
      ..drawRRect(
        knob.shift(const Offset(0, 2)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .12)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(3)),
      )
      ..drawRRect(knob, _fill..color = const Color(0xFFFFFFFF));
  }

  void _range(Canvas canvas, _Layout l, HistogramFrame f) {
    final inset = l.inset, span = l.span, chartH = l.chartH, width = l.contentW;
    final lowX = inset + f.low * span, highX = inset + f.high * span;

    // Bars.
    final values = f.bins;
    final n = values.length;
    if (n > 0) {
      final slot = span / n;
      final barW = math.max(1.0, slot - _M.barGap);
      var peak = 1.0;
      for (final v in values) {
        peak = math.max(peak, v);
      }
      final room = chartH - _M.liftPt - 2;
      final r = math.min(_M.barRadius, barW / 2);
      final bars = Path();
      for (var i = 0; i < n; i++) {
        final cx = inset + (i + .5) * slot;
        final inside =
            _M.smooth(_M.seg(cx, lowX - slot, lowX + slot)) *
            (1 - _M.smooth(_M.seg(cx, highX - slot, highX + slot)));
        final dl = (cx - lowX) / _M.liftSigma, dh = (cx - highX) / _M.liftSigma;
        final lift =
            _M.liftPt *
            (f.pressLow * math.exp(-dl * dl) +
                f.pressHigh * math.exp(-dh * dh));
        final h = math.max(
          3.0,
          room * (values[i] / peak) * _M.mix(_M.sink, 1, inside) + lift,
        );
        bars.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - barW / 2, chartH - h, barW, h),
            Radius.circular(r),
          ),
        );
      }
      canvas.drawPath(bars, _fill..color = _P.muted);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(lowX, 0, math.max(0, highX - lowX), chartH))
        ..drawPath(
          bars,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset.zero,
              Offset(0, chartH),
              [_P.fillTop, _P.fillMid, _P.fillLow],
              [0, .55, 1],
            ),
        )
        ..restore();
    }

    // Track.
    final trackY = chartH + _M.trackArea / 2 - _M.trackH / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(inset, trackY, span, _M.trackH),
        const Radius.circular(_M.trackH / 2),
      ),
      _fill..color = _P.track,
    );
    final fillW = math.max(0.0, (f.high - f.low) * span);
    if (fillW > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(lowX, trackY, fillW, _M.trackH),
          Radius.circular(math.min(_M.trackH / 2, fillW / 2)),
        ),
        _fill..color = _P.fillMid,
      );
    }

    // Thumbs, then the ghost finger over the one it holds.
    final cy = chartH + _M.trackArea / 2;
    _thumb(canvas, Offset(lowX, cy), f.pressLow);
    _thumb(canvas, Offset(highX, cy), f.pressHigh);
    if (f.ghost > .001) {
      final side = f.ghostSide == 0;
      final c = Offset(side ? lowX : highX, cy);
      final press = _M.clamp(side ? f.pressLow : f.pressHigh, 0, 1);
      canvas.drawCircle(
        c,
        23 * _M.mix(1.12, .94, press),
        _fill..color = _P.ghost.withValues(alpha: _P.ghost.a * f.ghost * .9),
      );
    }

    // The price tags ride their thumbs and move apart instead of overlapping.
    final tl = lowX - _M.tagW / 2, tr = highX - _M.tagW / 2;
    final close = tr - tl < _M.tagW + _M.tagGap;
    final left = _M.clamp(
      close ? (tl + tr) / 2 - (_M.tagW + _M.tagGap) / 2 : tl,
      0,
      width - _M.tagW * 2 - _M.tagGap,
    );
    final right = _M.clamp(
      close ? (tl + tr) / 2 + (_M.tagW + _M.tagGap) / 2 : tr,
      left + _M.tagW + _M.tagGap,
      width - _M.tagW,
    );
    const range = _D.priceMax - _D.priceMin;
    final tagY = chartH + _M.trackArea + 2;
    _tag(
      canvas,
      Offset(left, tagY),
      _D.priceMin + _M.clamp(f.low, 0, 1) * range,
    );
    _tag(
      canvas,
      Offset(right, tagY),
      _D.priceMin + _M.clamp(f.high, 0, 1) * range,
    );
  }

  void _thumb(Canvas canvas, Offset c, double press) {
    final p = _M.clamp(press, 0, 1);
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(_M.mix(1, _M.squashX, p), _M.mix(1, _M.squashY, p));
    const r = _M.thumb / 2;
    canvas
      ..drawCircle(
        const Offset(0, 6),
        r,
        Paint()
          ..color = const Color.fromRGBO(60, 40, 25, .16)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(8)),
      )
      ..drawCircle(
        const Offset(0, 1),
        r,
        Paint()
          ..color = const Color.fromRGBO(60, 40, 25, .28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(1.5)),
      )
      ..drawCircle(Offset.zero, r, _fill..color = _P.thumb)
      ..drawCircle(
        Offset.zero,
        r - 1 / 6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / 3
          ..color = _P.thumbEdge,
      )
      ..drawCircle(Offset.zero, 4, _fill..color = _P.fillMid)
      ..restore();
  }

  static final _tagStyle = typeStyle(
    13.5,
    _P.tagInk,
    weight: FontWeight.w600,
    lineHeight: 18,
    tabular: true,
  );
  static final _countStyle = typeStyle(
    17,
    _P.tagInk,
    weight: FontWeight.w600,
    lineHeight: 22,
    kerning: -.43,
    tabular: true,
  );

  void _tag(Canvas canvas, Offset at, double price) {
    final box = at & const Size(_M.tagW, _M.tagH);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, const Radius.circular(_M.tagH / 2)),
      _fill..color = _P.ink,
    );
    const w = 8.6, h = 18.0;
    final dollar = textPainter(r'$', _tagStyle),
        comma = textPainter(',', _tagStyle),
        zero = textPainter('0', _tagStyle);
    final total = dollar.width + comma.width + zero.width + 3 * w;
    var x = box.center.dx - total / 2;
    final top = box.center.dy - h / 2;
    void text(TextPainter p) {
      p.paint(canvas, Offset(x, top + (h - p.height) / 2));
      x += p.width;
    }

    text(dollar);
    _digit(
      canvas,
      Rect.fromLTWH(x, top, w, h),
      price,
      1000,
      false,
      false,
      _tagStyle,
    );
    x += w;
    text(comma);
    _digit(
      canvas,
      Rect.fromLTWH(x, top, w, h),
      price,
      100,
      false,
      false,
      _tagStyle,
    );
    x += w;
    _digit(
      canvas,
      Rect.fromLTWH(x, top, w, h),
      price,
      10,
      true,
      false,
      _tagStyle,
    );
    x += w;
    text(zero);
  }

  /// One odometer column: eleven rows, 0 ... 9 and 0 again.
  void _digit(
    Canvas canvas,
    Rect r,
    double v,
    double place,
    bool lowest,
    bool hideLeading,
    TextStyle style,
  ) {
    final opacity = hideLeading && v < place
        ? math.max(0.0, (v - place * .9) / (place * .1))
        : 1.0;
    if (opacity <= .001) return;
    final pos = _M.digitAt(v, place, lowest);
    canvas
      ..save()
      ..clipRect(r);
    paintGroup(canvas, r, opacity, () {
      final first = pos.floor();
      for (var i = first; i <= first + 1 && i <= 10; i++) {
        final d = textPainter('${i % 10}', style);
        final top = r.top + (i - pos) * r.height;
        d.paint(
          canvas,
          Offset(r.center.dx - d.width / 2, top + (r.height - d.height) / 2),
        );
      }
    });
    canvas.restore();
  }

  /// "Show 724 homes": the count rolls on odometer columns.
  void _button(Canvas canvas, Rect r, double v, double scale) {
    paintAbout(canvas, r.center, scale: scale, () {
      final cap = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2));
      canvas
        ..drawRRect(
          cap.shift(const Offset(0, 10)),
          Paint()
            ..color = const Color.fromRGBO(42, 36, 32, .18)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(12)),
        )
        ..drawRRect(
          cap.shift(const Offset(0, 1)),
          Paint()
            ..color = const Color.fromRGBO(42, 36, 32, .3)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, _sigma(1)),
        )
        ..drawRRect(cap, _fill..color = _P.ink);
      const w = 10.5, h = 22.0;
      final show = textPainter('Show ', _countStyle),
          homes = textPainter(' homes', _countStyle);
      var x = r.center.dx - (show.width + homes.width + 3 * w) / 2;
      final top = r.center.dy - h / 2;
      show.paint(canvas, Offset(x, top + (h - show.height) / 2));
      x += show.width;
      for (final (place, lowest) in const [
        (100.0, false),
        (10.0, false),
        (1.0, true),
      ]) {
        _digit(
          canvas,
          Rect.fromLTWH(x, top, w, h),
          v,
          place,
          lowest,
          !lowest,
          _countStyle,
        );
        x += w;
      }
      homes.paint(canvas, Offset(x, top + (h - homes.height) / 2));
    });
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
