import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'text.dart';
import 'thread.dart';

typedef _M = StreamFadeAnswerMotion;
typedef _T = StreamFadeAnswerThread;

const _page = Color(0xFFF6F4EF);
const _ink = Color(0xFF1D1C1A);
const _soft = Color(0xFF55524C);
const _mute = Color(0xFF8A867E);
const _line = Color(0x1F1D1C1A);
const _bubble = Color(0xFF2B2A27);
const _accent = Color(0xFF2F6B4F);
const _accentSoft = Color(0x1C2F6B4F);
const _field = Color(0xFFFDFCFA);
const _headerH = 44.0;
const _composerH = 64.0;
const _side = 20.0;
const _maxContent = 560.0;

/// Past either end the answer leans this many points per (rubber-banded) second.
const _lean = 36.0;

/// Stream Fade Answer: one turn of a chat with a travel assistant. The question sits in its bubble; the answer
/// streams in word by word (every word fades up from a blur, 6 pt below, 28 ms after the one before, in a layout
/// that is final before the first word shows): a heading, two paragraphs, three itinerary rows that slide in behind
/// a hairline, a closing tip and a cost chip that counts up. A grey line with a moving light band stands in while
/// the assistant thinks, and the thread scrolls to keep the newest line in view.
///
/// Everything is a function of one stream clock S. The 10 s loop moves it; a tap jumps it to the end; a horizontal
/// drag scrubs it. 2 s after the last touch S eases to the end and the loop restarts there. Under Reduce Motion the
/// finished answer is shown, with no loop and no gestures. SF Symbols (chevron, compose, arrow) are drawn as paths.
class StreamFadeAnswer extends StatefulWidget {
  const StreamFadeAnswer({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [StreamFadeAnswerMotion.loop]).
  final double? previewTime;

  @override
  State<StreamFadeAnswer> createState() => StreamFadeAnswerState();
}

/// Where the screen's parts sit for one size and safe area.
class _Frame {
  _Frame(this.size, EdgeInsets insets) {
    top = insets.top + _headerH;
    bottomPad = math.max(insets.bottom, 10.0);
    viewH = math.max(0, size.height - top - (_composerH + bottomPad));
  }
  final Size size;
  late final double top, bottomPad, viewH;
  Rect get viewport => Rect.fromLTWH(0, top, size.width, viewH);
}

class StreamFadeAnswerState extends State<StreamFadeAnswer>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = StreamFadeAnswerModel();
  final _frame = ValueNotifier(0);
  final shown = StreamFadeAnswerFrame();
  _T? _thread;
  int _fonts = 0, _threadFonts = -1;
  _Frame? layout;

  int? _pointer;
  Offset _downAt = Offset.zero;
  VelocityTracker? _tracker;

  bool get _playing => widget.autoPlay && !reducedMotion;

  _T thread(double width) {
    final cached = _thread;
    if (cached != null && cached.screenW == width && _threadFonts == _fonts)
      return cached;
    _threadFonts = _fonts;
    return _thread = _T(width);
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _fonts++;
    _frame.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(StreamFadeAnswer old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      model.restart(now);
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    model.restart(now);
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || model.touching);

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l != null) model.step(math.min(dt, .05), thread(l.size.width), now);
    _frame.value++;
  }

  /// Fills [shown] for the frame being painted.
  void frameFor(_T th, double viewH) {
    final preview = widget.previewTime;
    if (preview != null) {
      StreamFadeAnswerModel.film(
        shown,
        th,
        math.max(0.0, preview) % _M.loop,
        viewH,
        playing: true,
      );
    } else {
      model.frame(shown, now, th, viewH, playing: _playing);
    }
  }

  bool get _touchable => widget.previewTime == null && !reducedMotion;

  void _down(PointerDownEvent e) {
    final l = layout;
    if (!_touchable ||
        l == null ||
        _pointer != null ||
        !l.viewport.contains(e.localPosition))
      return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    _tracker!.addPosition(e.timeStamp, e.localPosition);
    final d = e.localPosition - _downAt;
    final th = thread(l.size.width);
    if (model.drag(
      d.dx,
      d.dy,
      now,
      th,
      l.size.width,
      l.viewH,
      playing: _playing,
    )) {
      HapticFeedback.selectionClick();
    }
    wake();
    _frame.value++;
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = null;
    final d = e.localPosition - _downAt;
    final v = e is PointerUpEvent
        ? _tracker!.getVelocity().pixelsPerSecond.dx
        : 0.0;
    final th = thread(l.size.width);
    if (model.release(
      d.dx,
      d.dy,
      v,
      now,
      th,
      l.size.width,
      l.viewH,
      playing: _playing,
    )) {
      HapticFeedback.lightImpact();
    }
    wake();
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final l = layout = _Frame(box.biggest, media.padding);
        if (_thread == null)
          WidgetsBinding.instance.addPostFrameCallback((_) => wake());
        thread(l.size.width);
        return Semantics(
          container: true,
          label:
              'Lisbon trip. ${_T.question}. Juniper answers: ${_T.headingText}. ${_T.paragraphTexts.join(' ')} '
              '${_T.rowTexts.map((r) => 'Day ${r.day}, ${r.title}, ${r.detail}, ${r.cost}.').join(' ')} ${_T.tipText} '
              '€${_T.total} of €400, €28 to spare.',
          hint: 'Tap to finish the answer, drag sideways to scrub it.',
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: _ThreadPainter(this, _frame, media.devicePixelRatio),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: _ChromePainter(
                      l.top,
                      l.bottomPad,
                      media.padding.top,
                      media.devicePixelRatio,
                      _fonts,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// MARK: drawing helpers

final _fill = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;
final _shadowBlurs = <double, MaskFilter>{};

MaskFilter _shadowBlur(double radius) =>
    _shadowBlurs[radius] ??= MaskFilter.blur(BlurStyle.normal, radius / 2);

/// SwiftUI `.shadow(color:radius:y:)` under a shape.
void _shadow(
  Canvas canvas,
  RSuperellipse shape,
  Color color,
  double radius,
  double dy,
) {
  _fill
    ..color = color
    ..maskFilter = _shadowBlur(radius);
  canvas.drawRSuperellipse(shape.shift(Offset(0, dy)), _fill);
  _fill.maskFilter = null;
}

TextStyle _sys(
  double size,
  Color color,
  FontWeight weight, {
  bool tabular = false,
}) => typeStyle(size, color, weight: weight, tabular: tabular);

class _ThreadPainter extends CustomPainter {
  _ThreadPainter(this.state, Listenable frame, this.dpr)
    : super(repaint: frame);
  final StreamFadeAnswerState state;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    canvas.drawRect(Offset.zero & size, _fill..color = _page);
    final th = state.thread(size.width);
    state.frameFor(th, l.viewH);
    final f = state.shown;
    canvas.save();
    canvas.clipRect(l.viewport);
    canvas.translate(0, l.top - f.scroll);
    _paintBubble(canvas, th);
    _paintLabel(canvas, th);
    if (f.thinkAlpha > 0.001)
      _paintThinking(canvas, th, f.thinkAlpha, f.thinkBand);
    final bounds = Rect.fromLTWH(-40, 0, size.width + 80, th.height + 40);
    paintGroup(canvas, bounds, f.answerAlpha, () {
      canvas.save();
      canvas.translate(f.over * _lean, 0);
      _paintAnswer(canvas, th, f.stream);
      canvas.restore();
    });
    canvas.restore();
  }

  void _paintBubble(Canvas canvas, _T th) {
    final shape = RSuperellipse.fromRectAndRadius(
      th.bubble,
      const Radius.circular(20),
    );
    _shadow(canvas, shape, const Color(0x381D1C1A), 1, 1);
    _shadow(canvas, shape, const Color(0x1F1D1C1A), 12, 10);
    canvas.drawRSuperellipse(shape, _fill..color = _bubble);
    // A hairline of light along the top edge: the shape minus itself moved down a point.
    canvas.save();
    canvas.clipRSuperellipse(shape);
    final rim = Path.combine(
      PathOperation.difference,
      Path()..addRSuperellipse(shape),
      Path()..addRSuperellipse(shape.shift(const Offset(0, 1))),
    );
    canvas.drawPath(rim, _fill..color = const Color(0x1AFFFFFF));
    canvas.restore();
    paintStreamText(
      canvas,
      th.questionText,
      double.infinity,
      _page,
      th.bubble.topLeft + const Offset(14, 10),
    );
  }

  void _paintLabel(Canvas canvas, _T th) {
    final c = Offset(th.left + 11, th.labelY + 11);
    final r = Rect.fromCircle(center: c, radius: 11);
    canvas.drawCircle(
      c,
      11,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(r.left + .2 * r.width, r.top),
          Offset(r.left + .8 * r.width, r.bottom),
          const [Color(0xFF4F9272), _accent, Color(0xFF214F3A)],
          const [0, .55, 1],
        ),
    );
    canvas.drawCircle(c, 3.5, _fill..color = const Color(0xEBF6F4EF));
    final p = textPainter('Juniper', _sys(14, _soft, FontWeight.w600));
    p.paint(canvas, Offset(th.left + 30, th.labelY + (22 - p.height) / 2));
  }

  void _paintThinking(Canvas canvas, _T th, double alpha, double band) {
    final l = th.thinking;
    final c = -70 + (l.widest + 70) * band;
    final box = Rect.fromLTWH(th.left, th.answerY, th.width, 28);
    // Baseline 20 pt below the top; the stream layout's line box puts it at its first baseline.
    final p = textPainter(
      StreamFadeAnswerThread.thinkingText,
      l.style(const Color(0xFF000000)),
    );
    final base = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    canvas.saveLayer(
      box.inflate(4),
      Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0)),
    );
    p.paint(canvas, Offset(th.left, th.answerY + 20 - base));
    canvas.drawRect(
      box.inflate(4),
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = ui.Gradient.linear(
          Offset(th.left + c - 70, 0),
          Offset(th.left + c + 70, 0),
          const [Color(0xFFA5A199), Color(0xFFE9E6DF), Color(0xFFA5A199)],
          const [0, .5, 1],
        ),
    );
    canvas.restore();
  }

  void _paintAnswer(Canvas canvas, _T th, double s) {
    paintStreamText(
      canvas,
      th.heading,
      s - th.headingAt,
      _ink,
      Offset(th.left, th.headingY),
    );
    for (final (layout, y, at) in th.paragraphs) {
      paintStreamText(canvas, layout, s - at, _ink, Offset(th.left, y));
    }
    for (var i = 0; i < th.rows.length; i++) {
      _paintRow(
        canvas,
        th,
        StreamFadeAnswerThread.rowTexts[i],
        s,
        th.rows[i].$1,
        th.rows[i].$2,
      );
    }
    paintStreamText(
      canvas,
      th.tip,
      s - th.tipAt,
      _soft,
      Offset(th.left, th.tipY),
    );
    _paintChip(canvas, th, s);
  }

  void _paintRow(
    Canvas canvas,
    _T th,
    StreamFadeAnswerRow r,
    double s,
    double y,
    double at,
  ) {
    final lp = _M.easeOutCubic(_M.seg(s, at, at + _M.lineDur));
    final p = _M.easeOutCubic(_M.seg(s, at + 0.06, at + 0.06 + _M.rowDur));
    final x = th.left, w = th.width, h = StreamFadeAnswerThread.rowH;
    if (p > 0) {
      paintGroup(
        canvas,
        Rect.fromLTWH(x - 4, y - 4, w + 8, h + _M.rowRise + 8),
        p,
        () {
          final top = y + _M.rowRise * (1 - p);
          final badge = RSuperellipse.fromRectAndRadius(
            Rect.fromLTWH(x, top + (h - 34) / 2, 34, 34),
            const Radius.circular(10),
          );
          canvas.drawRSuperellipse(badge, _fill..color = _accentSoft);
          final day = textPainter(
            r.day,
            _sys(16, _accent, FontWeight.bold, tabular: true),
          );
          day.paint(
            canvas,
            badge.center - Offset(day.width / 2, day.height / 2),
          );
          final cost = textPainter(
            r.cost,
            _sys(16, _ink, FontWeight.w500, tabular: true),
          );
          cost.paint(
            canvas,
            Offset(x + w - cost.width, top + (h - cost.height) / 2),
          );
          final textW = math.max(0.0, w - 34 - 12 - 12 - cost.width);
          final title = textPainter(
            r.title,
            _sys(16, _ink, FontWeight.w600),
            width: textW,
            maxLines: 1,
          );
          final detail = textPainter(
            r.detail,
            _sys(14, _mute, FontWeight.normal),
            width: textW,
            maxLines: 1,
          );
          final colH = title.height + 1 + detail.height;
          final colTop = top + (h - colH) / 2;
          title.paint(canvas, Offset(x + 46, colTop));
          detail.paint(canvas, Offset(x + 46, colTop + title.height + 1));
        },
      );
    }
    if (lp > 0)
      canvas.drawRect(
        Rect.fromLTWH(x, y, w * lp, 1 / dpr),
        _fill..color = _line,
      );
  }

  void _paintChip(Canvas canvas, _T th, double s) {
    final at = th.chipAt;
    final p = _M.easeOutCubic(_M.seg(s, at, at + _M.chipDur));
    if (p <= 0) return;
    final amount =
        (StreamFadeAnswerThread.total *
                _M.easeOutCubic(_M.seg(s, at + 0.05, at + 0.05 + _M.chipCount)))
            .round();
    final euro = textPainter('€', _sys(15, _ink, FontWeight.bold));
    final number = textPainter(
      '$amount',
      _sys(15, _ink, FontWeight.bold, tabular: true),
    );
    final of = textPainter(
      'of €400',
      _sys(15, _mute, FontWeight.w500, tabular: true),
    );
    final spare = textPainter(
      '€28 to spare',
      _sys(15, _accent, FontWeight.w600, tabular: true),
    );
    final contentW = euro.width + 32 + of.width + 21 + spare.width;
    final rect = Rect.fromLTWH(
      th.left,
      th.chipY,
      contentW + 28,
      StreamFadeAnswerThread.chipH,
    );
    final centre = rect.center + Offset(0, 6 * (1 - p));
    paintGroup(canvas, rect.inflate(24).shift(Offset(0, 6 * (1 - p))), p, () {
      paintAbout(canvas, centre, scale: .94 + .06 * p, () {
        final r = rect.shift(Offset(0, 6 * (1 - p)));
        final shape = RSuperellipse.fromRectAndRadius(
          r,
          Radius.circular(r.height / 2),
        );
        _shadow(canvas, shape, const Color(0x141D1C1A), 1, 1);
        _shadow(canvas, shape, const Color(0x121D1C1A), 10, 8);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
          _fill..color = _field,
        );
        final hair = 1 / dpr;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            r.deflate(hair / 2),
            Radius.circular(r.height / 2 - hair / 2),
          ),
          _stroke
            ..strokeWidth = hair
            ..color = _line,
        );
        var x = r.left + 14;
        double mid(TextPainter t) => r.top + (r.height - t.height) / 2;
        euro.paint(canvas, Offset(x, mid(euro)));
        x += euro.width;
        number.paint(canvas, Offset(x, mid(number)));
        x += 32;
        of.paint(canvas, Offset(x, mid(of)));
        x += of.width;
        canvas.drawCircle(
          Offset(x + 10.5, r.center.dy),
          1.5,
          _fill..color = _mute.withValues(alpha: .7),
        );
        x += 21;
        spare.paint(canvas, Offset(x, mid(spare)));
      });
    });
  }

  @override
  bool shouldRepaint(_ThreadPainter old) =>
      old.dpr != dpr || old.state != state;
}

/// The header and the composer: they never move.
class _ChromePainter extends CustomPainter {
  _ChromePainter(this.top, this.bottomPad, this.insetTop, this.dpr, this.fonts);
  final double top, bottomPad, insetTop, dpr;
  final int fonts;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final hair = 1 / dpr;
    // Header.
    canvas.drawRect(Rect.fromLTWH(0, 0, w, top), _fill..color = _page);
    canvas.drawRect(
      Rect.fromLTWH(0, top - hair, w, hair),
      _fill..color = _line,
    );
    final rowMid = insetTop + _headerH / 2;
    _chevronLeft(canvas, Rect.fromLTWH(14, rowMid - 8, 16, 16));
    _compose(canvas, Rect.fromLTWH(w - 14 - 16.5, rowMid - 8.25, 16.5, 16.5));
    final title = textPainter('Lisbon trip', _sys(17, _ink, FontWeight.w600));
    title.paint(
      canvas,
      Offset((w - title.width) / 2, rowMid - title.height / 2),
    );

    // Composer: a fade, the page, and the field.
    final bottom = size.height - bottomPad;
    final fadeTop = bottom - (_composerH + 8);
    canvas.drawRect(
      Rect.fromLTWH(0, fadeTop, w, 26),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, fadeTop),
          Offset(0, fadeTop + 26),
          const [Color(0x00F6F4EF), Color(0xDBF6F4EF), _page],
          const [0, .5, 1],
        ),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, fadeTop + 26, w, size.height - fadeTop - 26),
      _fill..color = _page,
    );
    final fw = math.min(w - _side * 2, _maxContent);
    final field = Rect.fromLTWH((w - fw) / 2, fadeTop + 26 - 8, fw, 46);
    final shape = RSuperellipse.fromRectAndRadius(
      field,
      const Radius.circular(23),
    );
    _shadow(canvas, shape, const Color(0x121D1C1A), 1, 1);
    _shadow(canvas, shape, const Color(0x171D1C1A), 13, 10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(field, const Radius.circular(23)),
      _fill..color = _field,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        field.deflate(hair / 2),
        Radius.circular(23 - hair / 2),
      ),
      _stroke
        ..strokeWidth = hair
        ..color = _line,
    );
    final ask = textPainter(
      'Ask a follow-up',
      _sys(16, _mute, FontWeight.normal),
    );
    ask.paint(
      canvas,
      Offset(field.left + 18, field.center.dy - ask.height / 2),
    );
    final send = Offset(field.right - 7 - 16, field.center.dy);
    canvas.drawCircle(send, 16, _fill..color = _accent);
    _arrowUp(canvas, Rect.fromCenter(center: send, width: 12.5, height: 12.5));
  }

  void _chevronLeft(Canvas canvas, Rect r) {
    final path = Path()
      ..moveTo(r.left + r.width * .66, r.top + r.height * .06)
      ..lineTo(r.left + r.width * .24, r.center.dy)
      ..lineTo(r.left + r.width * .66, r.top + r.height * .94);
    canvas.drawPath(
      path,
      _stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _ink,
    );
  }

  void _compose(Canvas canvas, Rect r) {
    final s = r.width / 16.5;
    canvas.save();
    canvas.translate(r.left, r.top);
    canvas.scale(s);
    final paint = _stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _ink;
    // The square, open at its top right corner where the pencil sits.
    final square = Path()
      ..moveTo(8.5, 2.2)
      ..lineTo(3.6, 2.2)
      ..arcToPoint(
        const Offset(1.2, 4.6),
        radius: const Radius.circular(2.4),
        clockwise: false,
      )
      ..lineTo(1.2, 13.6)
      ..arcToPoint(
        const Offset(3.6, 16),
        radius: const Radius.circular(2.4),
        clockwise: false,
      )
      ..lineTo(12.6, 16)
      ..arcToPoint(
        const Offset(15, 13.6),
        radius: const Radius.circular(2.4),
        clockwise: false,
      )
      ..lineTo(15, 8.6);
    canvas.drawPath(square, paint);
    // The pencil, corner to corner.
    canvas.drawLine(
      const Offset(7.4, 10),
      const Offset(15.4, 2),
      paint..strokeWidth = 2.2,
    );
    canvas.drawLine(
      const Offset(7.4, 10),
      const Offset(6.6, 10.8),
      paint..strokeWidth = 1.2,
    );
    canvas.restore();
    _stroke.strokeCap = StrokeCap.butt;
  }

  void _arrowUp(Canvas canvas, Rect r) {
    final paint = _stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _page;
    canvas.drawLine(
      Offset(r.center.dx, r.top + .5),
      Offset(r.center.dx, r.bottom - .3),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(r.left + .6, r.top + r.height * .47)
        ..lineTo(r.center.dx, r.top + .5)
        ..lineTo(r.right - .6, r.top + r.height * .47),
      paint,
    );
    _stroke.strokeCap = StrokeCap.butt;
  }

  @override
  bool shouldRepaint(_ChromePainter old) =>
      old.top != top ||
      old.bottomPad != bottomPad ||
      old.dpr != dpr ||
      old.fonts != fonts ||
      old.insetTop != insetTop;
}
