import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = RotatingWordHeadlineMotion;
typedef _S = RotatingWordHeadlineScene;

/// Cadence's landing hero: "Plan your **week** calmly." with the bold word rolling through week, launch,
/// wedding, sprint letter by letter on little wheels, the line reflowing, a coloured underline stretching to
/// match and the plan card below cross-fading with the word. A tap on the word rolls to the next one, a
/// vertical drag scrubs through them; 2 s after the last touch it eases back and the loop starts over.
class RotatingWordHeadline extends StatefulWidget {
  const RotatingWordHeadline({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  /// Plays the 8 s loop with a ghost finger tapping the word.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<RotatingWordHeadline> createState() => RotatingWordHeadlineState();
}

/// Word, letter and tail widths at the fitted font size (Swift's `RotatingWordHeadlineMetrics`).
class _Metrics {
  _Metrics(double fontSize, double maxWidth) {
    var size = fontSize;
    for (var shrinks = 0; ; shrinks++) {
      final style = _headStyle(size, 1);
      double width(String s) {
        final p = TextPainter(
          text: TextSpan(text: s, style: style),
          textDirection: TextDirection.ltr,
          textScaler: TextScaler.noScaling,
        )..layout();
        final w = (p.width * 2).ceilToDouble() / 2;
        p.dispose();
        return w;
      }

      final xs = <Float64List>[], ws = <Float64List>[];
      final totals = Float64List(_S.words.length);
      for (var k = 0; k < _S.words.length; k++) {
        final word = _S.words[k];
        final x = Float64List(word.length), w = Float64List(word.length);
        var at = 0.0;
        for (var i = 0; i < word.length; i++) {
          w[i] = width(word[i]);
          x[i] = at;
          at += w[i];
        }
        xs.add(x);
        ws.add(w);
        totals[k] = at;
      }
      final tailW = width(_S.tail);
      final line = totals.reduce(math.max) + size * .27 + tailW;
      if (line > maxWidth + .5 && shrinks < 2) {
        size = (size * maxWidth / line).floorToDouble();
        continue;
      }
      fs = size;
      letterX = xs;
      letterW = ws;
      widths = totals;
      break;
    }
  }

  late final double fs;
  late final List<Float64List> letterX, letterW;
  late final Float64List widths;
  double get slotW => widths.reduce(math.max);
  double get slotH => fs * 1.26;
}

TextStyle _headStyle(double fs, double opacity) => typeStyle(
  fs,
  rgb(_S.ink, opacity),
  weight: FontWeight.w800,
  kerning: -fs * .03,
);

/// The screen's rects, from Swift's VStack (paddings for a tall screen, or the compact ones under 720 pt).
class _Layout {
  _Layout(this.size, EdgeInsets safe, this.m) {
    final w = size.width, h = size.height;
    final compact = h < 720;
    left = 24;
    navTop = safe.top + 8;
    chipTop = navTop + 44 + (compact ? 18 : 30);
    leadTop = chipTop + 30 + (compact ? 14 : 22);
    lineTop = leadTop + m.fs * 1.12;
    paraTop = lineTop + m.slotH + 14 + (compact ? 8 : 14);
    paraWidth = math.min(360, w - 48);
    final para = textPainter(_S.paragraph, _paraStyle, width: paraWidth);
    buttonsTop = paraTop + para.height + (compact ? 16 : 24);
    cardTop = buttonsTop + 52 + (compact ? 18 : 28);
    final foot = textPainter(_S.footnote, typeStyle(13, rgb(_S.mute))).height;
    final bottom = h - safe.bottom - 12;
    final cardH = (bottom - cardTop - 12 - foot).clamp(196.0, 268.0);
    card = Rect.fromLTWH(left, cardTop, w - 48, cardH);
    footTop = card.bottom + 12;
    line = Rect.fromLTWH(left, lineTop, w - 48, m.slotH + 14);
  }

  final Size size;
  final _Metrics m;
  late final double left,
      navTop,
      chipTop,
      leadTop,
      lineTop,
      paraTop,
      paraWidth,
      buttonsTop,
      cardTop,
      footTop;
  late final Rect card, line;
}

final _paraStyle = typeStyle(17, rgb(_S.mute), lineHeight: 24, kerning: -.43);

class RotatingWordHeadlineState extends State<RotatingWordHeadline>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final driver = RotatingWordHeadlineDriver(autoPlay: widget.autoPlay);
  _Metrics? _metrics;
  double _metricsWidth = -1;
  int _current = 0;

  // Gesture: idle, undecided, drag, failed (Swift's `GesturePhase`).
  int _phase = 0;
  Offset _downAt = Offset.zero;
  double _downTime = 0;
  VelocityTracker? _velocity;

  @override
  bool get moving => widget.previewTime == null && driver.isMoving(now);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _metrics = null;
    if (mounted) setState(() {});
  }

  @override
  void didChangeDependencies() {
    driver.reducedMotion = MediaQuery.disableAnimationsOf(context);
    super.didChangeDependencies();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(RotatingWordHeadline oldWidget) {
    super.didUpdateWidget(oldWidget);
    driver.autoPlay = widget.autoPlay;
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reducedMotion = reduced;
    _repaint.value++;
  }

  @override
  void onTick(double now, double dt) {
    _frame();
    _repaint.value++;
  }

  /// Sets the driver's values for this frame, and the plan VoiceOver reads (the nearest word's).
  void _frame({bool silent = false}) {
    final preview = widget.previewTime;
    if (preview != null) {
      if (widget.autoPlay) {
        driver.autoFrame(preview % _M.loop);
      } else {
        driver.frame(now);
      }
    } else {
      driver.frame(now);
    }
    final current = _M.wrapIndex(driver.pos.round(), _M.words);
    if (current != _current) {
      _current = current;
      if (!silent && mounted) setState(() {});
    }
  }

  /// The word position drawn (for tests).
  double get position => driver.pos;

  _Metrics _metricsFor(double width) {
    final m = _metrics;
    if (m != null && width == _metricsWidth) return m;
    _metricsWidth = width;
    return _metrics = _Metrics(
      math.min(46, (width * .112).roundToDouble()),
      width - 48,
    );
  }

  void _down(PointerDownEvent e, _Layout layout) {
    if (widget.previewTime != null || !layout.line.contains(e.localPosition))
      return;
    _phase = 1;
    _downAt = e.localPosition;
    _downTime = now;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _move(PointerMoveEvent e, _Layout layout) {
    if (_phase == 0) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _downAt;
    final fs = layout.m.fs;
    if (_phase == 1) {
      if (d.dx.abs() >= 24) {
        _phase = 3;
      } else if (d.dy.abs() >= 8) {
        _phase = 2;
        driver.dragBegan(now);
        if (driver.dragChanged(now, d.dy, fs)) HapticFeedback.lightImpact();
        _changed();
      }
    } else if (_phase == 2) {
      if (driver.dragChanged(now, d.dy, fs)) HapticFeedback.lightImpact();
      _changed();
    }
  }

  void _up(PointerEvent e, _Layout layout) {
    final phase = _phase;
    _phase = 0;
    if (phase == 2) {
      final v = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
      if (driver.dragEnded(now, v, layout.m.fs)) HapticFeedback.lightImpact();
      _changed();
    } else if (phase == 1 && e is PointerUpEvent && now - _downTime < .4) {
      if (driver.tap(now)) HapticFeedback.lightImpact();
      _changed();
    }
    _velocity = null;
  }

  void _changed() {
    _frame();
    _repaint.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final layout = _Layout(size, insets, _metricsFor(size.width));
        if (widget.previewTime != null) _frame(silent: true);
        final m = layout.m;
        final plan = _S.plans[_current];
        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _StaticPainter(layout)),
              ),
            ),
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) => _down(e, layout),
                onPointerMove: (e) => _move(e, layout),
                onPointerUp: (e) => _up(e, layout),
                onPointerCancel: (e) => _up(e, layout),
                child: CustomPaint(
                  painter: _LivePainter(this, layout, _repaint),
                  size: Size.infinite,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                layout.left,
                layout.leadTop,
                size.width - 48,
                m.fs * 1.12 + m.slotH + 14,
              ),
              child: Semantics(
                header: true,
                label: '${_S.lead} ${_S.words.first} ${_S.tail}',
                hint: 'Tap the word for the next one, or drag it up or down',
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                layout.left,
                layout.buttonsTop,
                size.width - 48,
                52,
              ),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Start free',
                    child: const SizedBox(width: 120, height: 52),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    label: 'Take the tour',
                    child: const SizedBox(width: 140, height: 52),
                  ),
                ],
              ),
            ),
            Positioned.fromRect(
              rect: layout.card,
              child: Semantics(
                label: plan.spoken,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

final _fill = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

/// Paper, nav, chip, lead line, paragraph, buttons and footnote: nothing here moves.
class _StaticPainter extends CustomPainter {
  _StaticPainter(this.layout);
  final _Layout layout;

  static ui.Picture? _paper;
  static Size _paperSize = Size.zero;

  @override
  void paint(Canvas canvas, Size size) {
    if (_paper == null || _paperSize != size) {
      _paper?.dispose();
      _paper = recordPaper(size);
      _paperSize = size;
    }
    canvas.drawPicture(_paper!);
    final l = layout, w = size.width;
    final ink = rgb(_S.ink);

    // Nav: logo, "Cadence", "Sign in".
    final navMid = l.navTop + 22;
    _logo(canvas, Offset(l.left, navMid - 14));
    final brand = textPainter(
      'Cadence',
      typeStyle(18, ink, weight: FontWeight.w700, kerning: -.3),
    );
    brand.paint(canvas, Offset(l.left + 37, navMid - brand.height / 2));
    final sign = textPainter(
      'Sign in',
      typeStyle(16, ink, weight: FontWeight.w600),
    );
    sign.paint(canvas, Offset(w - 24 - sign.width, navMid - sign.height / 2));

    // Chip: "New" pill and the line, on a translucent capsule with a hairline.
    final newP = textPainter(
      'New',
      typeStyle(12, rgb(0xF8F5EF), weight: FontWeight.w700),
    );
    final chipText = textPainter(
      'Shared timelines for small teams',
      typeStyle(13, ink, weight: FontWeight.w500),
    );
    final chipW = 4 + newP.width + 16 + 8 + chipText.width + 12;
    final chip = RRect.fromRectAndRadius(
      Rect.fromLTWH(l.left, l.chipTop, chipW, 30),
      const Radius.circular(15),
    );
    canvas.drawRRect(
      chip,
      _fill..color = const Color.fromRGBO(255, 253, 249, .85),
    );
    canvas.drawRRect(
      chip.deflate(1 / 6),
      _stroke
        ..color = const Color.fromRGBO(60, 45, 30, .16)
        ..strokeWidth = 1 / 3,
    );
    final chipMid = l.chipTop + 15;
    final pill = Rect.fromLTWH(l.left + 4, chipMid - 11, newP.width + 16, 22);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(11)),
      _fill..color = ink,
    );
    newP.paint(canvas, pill.center - Offset(newP.width / 2, newP.height / 2));
    chipText.paint(
      canvas,
      Offset(pill.right + 8, chipMid - chipText.height / 2),
    );

    // Lead line, centred in its fs * 1.12 frame.
    final fs = l.m.fs;
    final lead = textPainter(_S.lead, _headStyle(fs, 1));
    lead.paint(
      canvas,
      Offset(l.left, l.leadTop + (fs * 1.12 - lead.height) / 2),
    );

    textPainter(
      _S.paragraph,
      _paraStyle,
      width: l.paraWidth,
    ).paint(canvas, Offset(l.left, l.paraTop));

    // Buttons: a dark gradient capsule with a top highlight, and an outlined one.
    final startP = textPainter(
      'Start free',
      typeStyle(17, rgb(0xFAF7F1), weight: FontWeight.w600),
    );
    final start = Rect.fromLTWH(l.left, l.buttonsTop, startP.width + 52, 52);
    final startR = RRect.fromRectAndRadius(start, const Radius.circular(26));
    canvas
      ..save()
      ..clipRRect(startR)
      ..drawRect(
        start,
        Paint()
          ..shader = ui.Gradient.linear(
            start.topCenter,
            start.bottomCenter,
            [rgb(0x2E2A24), rgb(0x1F1C18), rgb(0x151310)],
            const [0, .5, 1],
          ),
      )
      ..drawRect(
        Rect.fromLTWH(start.left + 1, start.top, start.width - 2, 1),
        _fill..color = rgb(0xFFFFFF, .18),
      )
      ..restore();
    startP.paint(
      canvas,
      start.center - Offset(startP.width / 2, startP.height / 2),
    );
    final tourP = textPainter(
      'Take the tour',
      typeStyle(17, ink, weight: FontWeight.w600),
    );
    final tour = Rect.fromLTWH(
      start.right + 12,
      l.buttonsTop,
      tourP.width + 40,
      52,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(tour.deflate(.5), const Radius.circular(25.5)),
      _stroke
        ..color = rgb(_S.ink, .16)
        ..strokeWidth = 1,
    );
    tourP.paint(
      canvas,
      tour.center - Offset(tourP.width / 2, tourP.height / 2),
    );

    final foot = textPainter(_S.footnote, typeStyle(13, rgb(_S.mute)));
    foot.paint(canvas, Offset((w - foot.width) / 2, l.footTop));
  }

  /// The 28 pt logo: a dark rounded tile, an open ring turned -30 deg and the first accent's dot.
  void _logo(Canvas canvas, Offset o) {
    final tile = Rect.fromLTWH(o.dx, o.dy, 28, 28);
    canvas
      ..save()
      ..clipRSuperellipse(
        RSuperellipse.fromRectAndRadius(tile, const Radius.circular(8)),
      )
      ..drawRect(
        tile,
        Paint()
          ..shader = ui.Gradient.linear(
            tile.topCenter,
            tile.bottomCenter,
            [rgb(0x2C2822), rgb(0x1A1713), rgb(0x0F0D0B)],
            const [0, .6, 1],
          ),
      );
    final c = o + const Offset(14, 14);
    // trim(0.125 ... 0.875) of a circle that starts at 3 o'clock, turned -30 deg.
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 5.75),
      -math.pi / 6 + math.pi / 4,
      math.pi * 1.5,
      false,
      _stroke
        ..color = rgb(0xF3EEE6)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.butt,
    );
    canvas
      ..drawCircle(
        o + const Offset(20, 9),
        2,
        _fill..color = rgb(_S.accents[0]),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_StaticPainter old) =>
      old.layout.size != layout.size || old.layout.m != layout.m;
}

/// The rolling word, the tail, the underline, the ghost finger and the plan card.
class _LivePainter extends CustomPainter {
  _LivePainter(this.state, this.layout, Listenable repaint)
    : super(repaint: repaint);
  final RotatingWordHeadlineState state;
  final _Layout layout;

  static final _wheel = Matrix4.identity();
  static final _lens = Matrix4.identity();
  static final _cardShadow = Paint()
    ..color = rgb(0x3A2A1A, .12)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _ghostShadow = Paint()
    ..color = const Color.fromRGBO(0x2A, 0x24, 0x1C, .18 * .55)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  static double _q(double a) => (a.clamp(0.0, 1.0) * 50).round() / 50;

  @override
  void paint(Canvas canvas, Size size) {
    final d = state.driver;
    final reduced = state.reducedMotion;
    final l = layout, m = l.m, fs = m.fs;
    final slotH = m.slotH, gap = fs * .27;
    final p = d.pos;
    final a = _M.wrapIndex(p.floor(), _M.words),
        b = _M.wrapIndex(p.floor() + 1, _M.words);
    final w = _M.mix(m.widths[a], m.widths[b], _M.morphAmount(p, _M.widthLag));
    final u = _M.morphAmount(p, _M.lineLag);
    final lineW = _M.mix(m.widths[a], m.widths[b], u);
    final full = math.max(1.0, m.slotW);

    canvas
      ..save()
      ..translate(l.left, l.lineTop);

    // The slot: all words stacked, clipped to one line; each letter on its own wheel.
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, m.slotW, slotH));
    final boxH = fs * 1.2;
    for (var k = 0; k < _S.words.length; k++) {
      final word = _S.words[k];
      for (var i = 0; i < word.length; i++) {
        final wv = _M.letterWheel(p, k, i);
        final opacity = 1 - _M.easeInOutCubic(math.min(1, wv.abs() * 1.15));
        if (opacity <= .001) continue;
        final lw = m.letterW[k][i];
        final painter = textPainter(word[i], _headStyle(fs, _q(opacity)));
        canvas
          ..save()
          ..translate(m.letterX[k][i], fs * .03);
        if (!reduced && wv != 0) {
          // RN's [perspective, translateY, rotateX] about the letter's centre.
          final cx = lw / 2, cy = boxH / 2;
          _lens
            ..setIdentity()
            ..setEntry(3, 2, -1 / (fs * 9));
          _wheel
            ..setIdentity()
            ..translateByDouble(cx, cy, 0, 1)
            ..multiply(_lens)
            ..translateByDouble(0, wv * fs * _M.rollRise, 0, 1)
            ..rotateX(-wv * _M.rollDeg * math.pi / 180)
            ..translateByDouble(-cx, -cy, 0, 1);
          canvas.transform(_wheel.storage);
        }
        painter.paint(canvas, Offset(0, (boxH - painter.height) / 2));
        canvas.restore();
      }
    }
    canvas.restore();

    // The underline: a capsule as wide as the slot, scaled to the word from the leading edge.
    final lineH = math.max(5.0, fs * .13);
    canvas
      ..save()
      ..translate(0, slotH + 2)
      ..scale(lineW / full, 1)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, m.slotW, lineH),
          Radius.circular(lineH / 2),
        ),
        _fill..color = _S.mixColor(_S.accents[a], _S.accents[b], u),
      )
      ..restore();

    final tail = textPainter(_S.tail, _headStyle(fs, 1));
    tail.paint(
      canvas,
      Offset(w + gap, (slotH - boxH) / 2 + (boxH - tail.height) / 2),
    );

    // The ghost finger over the word while the loop plays.
    if (d.ghostOpacity > .001) {
      final ghostWord = _M.wrapIndex(p.round(), _M.words);
      final c = Offset(m.widths[ghostWord] * .5, slotH / 2);
      paintGroup(
        canvas,
        Rect.fromCircle(center: c, radius: 40),
        d.ghostOpacity * .9,
        () {
          paintAbout(canvas, c, scale: d.ghostScale, () {
            canvas
              ..drawCircle(c + const Offset(0, 4), 22, _ghostShadow)
              ..drawCircle(c, 22, _fill..color = rgb(0xFFFFFF, .55))
              ..drawCircle(
                c,
                21.5,
                _stroke
                  ..color = const Color.fromRGBO(40, 36, 30, .18)
                  ..strokeWidth = 1,
              );
          });
        },
      );
    }
    canvas.restore();

    _card(canvas, p);
  }

  void _card(Canvas canvas, double p) {
    final card = layout.card;
    final shape = RSuperellipse.fromRectAndRadius(
      card,
      const Radius.circular(22),
    );
    canvas
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          card.shift(const Offset(0, 14)),
          const Radius.circular(22),
        ),
        _cardShadow,
      )
      ..drawRSuperellipse(shape, _fill..color = rgb(0xFFFDF9))
      ..save()
      ..clipRSuperellipse(shape);
    for (var k = 0; k < 4; k++) {
      final dist = _M.wordDistance(p, k);
      final o = _M.clamp01(1 - dist.abs() * 1.6);
      if (o <= 0) continue;
      final box = card.shift(Offset(0, dist * -10));
      paintGroup(
        canvas,
        box,
        o,
        () => paintPlan(canvas, box, _S.plans[k], _S.accents[k]),
      );
    }
    canvas
      ..restore()
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          card.deflate(1 / 6),
          const Radius.circular(22 - 1 / 6),
        ),
        _stroke
          ..color = const Color.fromRGBO(60, 45, 30, .14)
          ..strokeWidth = 1 / 3,
      )
      ..drawRect(
        Rect.fromLTWH(card.left + 14, card.top, card.width - 28, 1),
        _fill..color = rgb(0xFFFFFF, .9),
      );
  }

  @override
  bool shouldRepaint(_LivePainter old) =>
      old.layout != layout || old.state != state;
}
