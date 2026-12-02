import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'page.dart';
import 'strokes.dart';

typedef _M = ScribbleEmphasisNotesMotion;
typedef _S = ScribbleStrokes;

/// Scribble Emphasis Notes — "Folio": a page of study notes that a marker annotates by itself, on real measured
/// text. A red pen circles the key term, a highlighter swipes a phrase, a blue pen underlines a number with a
/// wave, a brace holds the last sentence in the margin, and "exam!" is handwritten under it with an arrow.
///
/// One clock drives the 9 s loop; a tap highlights the sentence under the finger (or lifts a highlight off) and a
/// drag marks words. The loop carries on 2 s after the last touch. Under Reduce Motion the finished page is
/// shown, with no loop.
class ScribbleEmphasisNotes extends StatefulWidget {
  const ScribbleEmphasisNotes({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ScribbleEmphasisNotesMotion.loop]).
  final double? previewTime;

  @override
  State<ScribbleEmphasisNotes> createState() => ScribbleEmphasisNotesState();
}

// Palette: warm paper, one ink, two pens.
final _desk = rgb(0xECE7DD);
final _paper = rgb(0xFBF8F1);
final _ink = rgb(0x24211C);
final _inkSoft = rgb(0x8A8273);
final _hairlineColor = rgb(0x24211C, .09);
final _penRed = rgb(0xD5432E);
final _penBlue = rgb(0x2D4FCB);

/// Where things sit. The paragraph is laid out and measured once per size.
class ScribbleEmphasisNotesLayout {
  ScribbleEmphasisNotesLayout(
    this.width,
    this.height,
    double top,
    double bottom,
  ) {
    final column = math.min(width, 560.0);
    left = (width - column) / 2 + 16;
    cardWidth = column - 32;
    headTop = top + 8;
    cardTop = headTop + 98;
    final large = column >= 390;
    fontSize = large ? 18 : 17;
    final lineHeight = large ? 29.0 : 27.0;
    final textX = left + 20;
    final textY = cardTop + 46;
    final textWidth = cardWidth - 20 - 34 - 6;
    page = ScribbleEmphasisNotesPage(
      text: _M.text,
      x: textX,
      y: textY,
      width: textWidth,
      fontSize: fontSize,
      lineHeight: lineHeight,
      color: _ink,
    );
    cardHeight = 46 + page.height + 60;
    trayTop = cardTop + cardHeight + 14;
    listTop = trayTop + 58 + 14;
    final fit = ((height - math.max(bottom, 12) - listTop - 32 - 8) / 44)
        .floor();
    rows = fit >= 2 ? math.min(fit, _M.markedRows.length) : 0;

    final right = textX + textWidth;
    final sentence = math.min(
      _M.bracketSentence,
      page.sentenceFirst.length - 1,
    );
    final firstLine = page.wordLine[page.sentenceFirst[sentence]];
    final lastLine = page.wordLine[page.sentenceLast[sentence]];
    final (braceData, nose) = _S.bracketMark(
      right + _M.braceGap,
      page.lineBase[firstLine] - fontSize * 0.86,
      page.lineBase[lastLine] + fontSize * 0.26,
      29,
    );
    final noteX = right - 66;
    final noteBase = textY + page.height + 40;
    final (noteData, noteWidth) = _S.noteMark('exam!', noteX, noteBase, 37);
    final noteEnd = Offset(
      noteX + noteWidth * math.cos(_M.noteTilt),
      noteBase + noteWidth * math.sin(_M.noteTilt),
    );
    final from = Offset(noteEnd.dx + 3, noteEnd.dy - _M.noteXHeight * 2.1);
    final to = Offset(nose.dx + 4.5, nose.dy + 6);
    final circleBands = page.bandsOf(_M.termCircle);
    final circleBand = circleBands.isNotEmpty
        ? circleBands.first
        : ScribbleBand(textX, textX + 80, page.lineBase.first);
    circle = _S.circleMark(circleBand, fontSize, 11);
    highlight = page.bandsOf(_M.termHighlight);
    underline = _S.underlineMark(page.bandsOf(_M.termUnderline), 23);
    bracket = braceData;
    note = noteData;
    arrow = _S.arrowMark([
      from,
      Offset(to.dx + 6, _M.mix(from.dy, to.dy, 0.5)),
      Offset(to.dx + 4, _M.mix(from.dy, to.dy, 0.82)),
      to,
    ], 53);
  }

  final double width;
  final double height;
  late final double left,
      cardWidth,
      headTop,
      cardTop,
      cardHeight,
      trayTop,
      listTop,
      fontSize;
  late final int rows;
  late final ScribbleEmphasisNotesPage page;
  late final List<ScribbleNode> circle, underline, bracket, note, arrow;
  late final List<ScribbleBand> highlight;

  Rect get card => Rect.fromLTWH(left, cardTop, cardWidth, cardHeight);
  Rect get trayRect => Rect.fromLTWH(left, trayTop, cardWidth, 58);

  /// The centre of highlighter swatch [i] (38 pt targets, 4 pt apart, 12 pt from the tray's right edge).
  Offset swatch(int i) =>
      Offset(left + cardWidth - 12 - 122 + 19 + i * 42, trayTop + 29);

  void dispose() => page.dispose();
}

/// A finger-made highlight: first and last word, amount on the page, where it is heading, ink, age.
class ScribbleSlot {
  int first = 0, last = 0, tint = 0, stamp = 0;
  double amount = 0, target = 0;
  bool used = false;
}

enum ScribbleHaptic { none, impact, tick }

/// The clock, what a touch does to it, and the finger's own highlights (Swift's `ScribbleEmphasisNotesModel`).
class ScribbleEmphasisNotesModel {
  double clock = 0;

  /// Freezes the drawing where a finger took over (`loop` = no cap).
  double cap = _M.loop;
  bool auto = true;
  final slots = List.generate(_M.userMarks, (_) => ScribbleSlot());
  int tint = 0;

  double _idle = 0;
  bool _held = false, _pending = false, _touching = false;
  int _stamp = 1, _startWord = -1, _dragSlot = -1, _dragWord = -1;

  /// Reduced motion: the finished page, loop stopped.
  void reset({required bool reduced}) {
    clock = reduced ? _M.hold : 0;
    cap = _M.loop;
    auto = true;
  }

  void touched() => _pending = true;

  bool get marksMoving {
    for (final s in slots) {
      if (s.used && s.amount != s.target) return true;
    }
    return false;
  }

  /// A finger's page still finishing its marks, or lifting off.
  bool get catchingUp => !auto && (clock >= _M.liftStart || clock < cap);

  /// [dt] is the frame's raw time; the finger's motion takes Swift's 48 ms clamp, the loop the raw time.
  void step(double dt, {required bool playing}) {
    if (dt <= 0) return;
    final live = math.min(dt, 0.048);
    stepMarks(live, snap: false);

    // A touch takes the page: the pen finishes the mark it is on and stops.
    if (_pending) {
      _pending = false;
      _idle = 0;
      if (auto) {
        auto = false;
        cap = math.min(cap, _M.parkAt(clock));
      }
    }
    var t = clock;
    if (!auto) {
      final limit = cap;
      if (t >= _M.liftStart) {
        // Caught lifting off: let it finish, then wait on the clean page.
        t += live;
        if (t >= _M.loop) {
          t = 0;
          cap = 0;
        }
        clock = t;
      } else if (t < limit) {
        clock = math.min(limit, t + live * _M.catchUp);
      }
      if (!playing) return;
      if (!_held) _idle += live;
      if (_idle >= _M.resumeAfter && t < _M.liftStart) {
        for (final s in slots) {
          s.target = 0;
        }
        if (limit > _M.drawStart[0] && t > 0) {
          // Something is on the page: lift it off. The jump cannot be seen, since the drawing reads the cap.
          clock = _M.liftStart;
        } else {
          cap = _M.loop;
        }
        auto = true;
      }
      return;
    }
    if (!playing) return;
    t += dt > .25 ? 1 / 60 : dt;
    if (t >= _M.loop - 1e-9) {
      t = math.max(0, t - _M.loop);
      cap = _M.loop;
    }
    clock = t;
  }

  /// Moves every highlight toward its target; one that has lifted off frees its slot.
  void stepMarks(double dt, {required bool snap}) {
    for (final s in slots) {
      if (!s.used) continue;
      final target = s.target;
      var amount = s.amount;
      if (snap) {
        amount = target;
      } else if (amount < target) {
        amount = math.min(target, amount + dt / _M.userDraw);
      } else if (amount > target) {
        amount = math.max(target, amount - dt / _M.userLift);
      }
      s.amount = amount;
      if (target == 0 && amount <= 0) s.used = false;
    }
  }

  /// A free slot, or the oldest one.
  int _takeSlot() {
    var oldest = 0;
    for (var i = 0; i < slots.length; i++) {
      if (!slots[i].used) return i;
      if (slots[i].stamp < slots[oldest].stamp) oldest = i;
    }
    return oldest;
  }

  void _put(int slot, int first, int last, double amount) {
    _stamp++;
    slots[slot]
      ..first = first
      ..last = last
      ..amount = amount
      ..target = 1
      ..tint = tint
      ..used = true
      ..stamp = _stamp;
  }

  /// The finger is down or moving. Points are in screen coordinates.
  ScribbleHaptic drag(
    Offset start,
    Offset now,
    ScribbleEmphasisNotesPage page,
  ) {
    if (!_touching) {
      _touching = true;
      _pending = true;
      _held = true;
      _dragSlot = -1;
      final inside =
          start.dy > page.y - 10 && start.dy < page.y + page.height + 10;
      _startWord = inside ? page.wordAt(start.dx, start.dy) : -1;
      _dragWord = _startWord;
    }
    final from = _startWord;
    if (from < 0) return ScribbleHaptic.none;
    var haptic = ScribbleHaptic.none;
    if (_dragSlot < 0) {
      if ((now - start).distance < _M.tapSlop) return ScribbleHaptic.none;
      // The touch has become a drag: a highlight starts under the first word and follows the finger.
      final slot = _takeSlot();
      _put(slot, from, from, 1);
      _dragSlot = slot;
      haptic = ScribbleHaptic.impact;
    }
    final word = page.wordAt(now.dx, now.dy);
    if (word < 0 || word == _dragWord) return haptic;
    _dragWord = word;
    slots[_dragSlot]
      ..first = math.min(from, word)
      ..last = math.max(from, word);
    return haptic == ScribbleHaptic.none ? ScribbleHaptic.tick : haptic;
  }

  /// The finger lifted. Answers true when it was a tap that marked or cleared a sentence.
  bool release(ScribbleEmphasisNotesPage page) {
    _touching = false;
    _held = false;
    _idle = 0;
    final word = _startWord;
    _startWord = -1;
    if (word < 0 || _dragSlot >= 0) return false;
    // A tap: the sentence's highlight is swiped on, or the highlight under the finger lifts off.
    var over = -1, newest = -1;
    for (var i = 0; i < slots.length; i++) {
      final s = slots[i];
      if (s.used &&
          s.target == 1 &&
          word >= s.first &&
          word <= s.last &&
          s.stamp > newest) {
        newest = s.stamp;
        over = i;
      }
    }
    if (over >= 0) {
      slots[over].target = 0;
    } else {
      final sentence = page.wordSentence[word];
      _put(
        _takeSlot(),
        page.sentenceFirst[sentence],
        page.sentenceLast[sentence],
        0,
      );
    }
    return true;
  }
}

class ScribbleEmphasisNotesState extends State<ScribbleEmphasisNotes>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = ScribbleEmphasisNotesModel();
  final _repaint = ValueNotifier(0);
  ScribbleEmphasisNotesLayout? _layout;
  (Size, double, double)? _layoutKey;
  double dpr = 3;
  EdgeInsets insets = EdgeInsets.zero;

  /// The layout of the last frame (null before the first layout).
  ScribbleEmphasisNotesLayout? get layout => _layout;

  /// The swatch a finger went down on, or -1; the card drag is live while [_dragStart] is set.
  int _swatchDown = -1;
  Offset? _dragStart;
  int _pointers = 0;

  bool get previewing => widget.previewTime != null;
  bool get playing => widget.autoPlay && !reducedMotion && !previewing;

  /// Loop time and cap drawn this frame.
  double get time => previewing ? widget.previewTime! % _M.loop : model.clock;
  double get cap => previewing ? _M.loop : model.cap;

  ScribbleEmphasisNotesLayout layoutFor(Size size, EdgeInsets insets) {
    final key = (size, insets.top, insets.bottom);
    final cached = _layout;
    if (cached != null && _layoutKey == key) return cached;
    cached?.dispose();
    _layoutKey = key;
    return _layout = ScribbleEmphasisNotesLayout(
      size.width,
      size.height,
      insets.top,
      insets.bottom,
    );
  }

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _layout?.dispose();
    _layout = null;
    _layoutKey = null;
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reset(reduced: reduced);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(ScribbleEmphasisNotes oldWidget) {
    super.didUpdateWidget(oldWidget);
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _layout?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      !reducedMotion &&
      !previewing &&
      (widget.autoPlay ||
          model.marksMoving ||
          model.catchingUp ||
          _pointers > 0);

  @override
  void onTick(double now, double dt) {
    model.step(dt, playing: playing);
    _repaint.value++;
  }

  /// Reduce Motion: highlights appear and disappear at once, and the still page is redrawn.
  void _settle() {
    if (reducedMotion) model.stepMarks(0, snap: true);
    _repaint.value++;
    wake();
  }

  void selectTint(int i) {
    model.touched();
    model.tint = i;
    HapticFeedback.selectionClick();
    setState(() {});
    _settle();
  }

  void _down(PointerDownEvent e) {
    final l = _layout;
    if (l == null || previewing) return;
    _pointers++;
    final p = e.localPosition;
    for (var i = 0; i < _M.tints.length; i++) {
      if ((p - l.swatch(i)).distance <= 25) {
        _swatchDown = i;
        return;
      }
    }
    if (_dragStart == null && l.card.contains(p)) {
      _dragStart = p;
      _drag(p);
    }
  }

  void _drag(Offset p) {
    final l = _layout, start = _dragStart;
    if (l == null || start == null) return;
    final haptic = model.drag(start, p, l.page);
    if (haptic == ScribbleHaptic.impact) HapticFeedback.lightImpact();
    if (haptic == ScribbleHaptic.tick) HapticFeedback.selectionClick();
    _settle();
  }

  void _up(PointerEvent e) {
    final l = _layout;
    if (l == null || previewing) return;
    _pointers = math.max(0, _pointers - 1);
    if (_swatchDown >= 0) {
      final i = _swatchDown;
      _swatchDown = -1;
      if (e is PointerUpEvent && (e.localPosition - l.swatch(i)).distance <= 25)
        selectTint(i);
      return;
    }
    if (_dragStart == null) return;
    _dragStart = null;
    if (model.release(l.page)) HapticFeedback.lightImpact();
    _settle();
  }

  @override
  Widget build(BuildContext context) {
    dpr = MediaQuery.devicePixelRatioOf(context);
    insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _desk,
      child: LayoutBuilder(
        builder: (context, box) {
          final l = layoutFor(box.biggest, insets);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: (e) {
              if (_dragStart != null) _drag(e.localPosition);
            },
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _Painter(this, _repaint)),
                ),
                Positioned.fromRect(
                  rect: l.card,
                  child: Semantics(
                    container: true,
                    label: _M.text,
                    hint: _M.hint,
                    child: const SizedBox.expand(),
                  ),
                ),
                for (var i = 0; i < _M.tints.length; i++)
                  Positioned.fromRect(
                    rect: Rect.fromCircle(center: l.swatch(i), radius: 19),
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: model.tint == i,
                      label: '${_M.tints[i].name} highlighter',
                      onTap: () => selectTint(i),
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final ScribbleEmphasisNotesState s;
  final _amounts = Float64List(_M.markCount);
  final _fill = Paint();
  final _inkPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _markFill = Paint()..blendMode = BlendMode.multiply;
  final _markStreak = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt
    ..blendMode = BlendMode.multiply;
  final _bandPath = Path();
  static final _farShadow = Paint()
    ..color = rgb(0x40321C, .10)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  static final _nearShadow = Paint()
    ..color = rgb(0x40321C, .12)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75);
  static final _trayShadowNear = Paint()
    ..color = rgb(0x40321C, .10)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5);
  static final _trayShadowFar = Paint()
    ..color = rgb(0x40321C, .07)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.5);
  static final _tintColors = [for (final t in _M.tints) rgb(t.hex)];

  static final _brand = typeStyle(
    15,
    _penRed,
    weight: FontWeight.w700,
    kerning: -0.2,
  );
  static final _course = typeStyle(13, _inkSoft, weight: FontWeight.w500);
  static final _meta = typeStyle(
    14,
    _inkSoft,
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _label = typeStyle(
    13,
    _ink,
    weight: FontWeight.w700,
    kerning: -0.1,
  );
  static final _pageNo = typeStyle(
    13,
    _inkSoft,
    weight: FontWeight.w500,
    tabular: true,
  );
  static final _tray = typeStyle(
    15,
    _ink,
    weight: FontWeight.w700,
    kerning: -0.2,
  );
  static final _hint = typeStyle(12.5, _inkSoft, weight: FontWeight.w500);
  static final _marked = typeStyle(
    13,
    _inkSoft,
    weight: FontWeight.w700,
    kerning: -0.1,
  );
  static final _term = typeStyle(
    16,
    _ink,
    weight: FontWeight.w600,
    kerning: -0.2,
  );
  static final _how = typeStyle(14, _inkSoft, weight: FontWeight.w500);

  static double _ascent(TextPainter p) =>
      p.computeDistanceToActualBaseline(TextBaseline.alphabetic);

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layoutFor(size, s.insets);
    final t = s.time, cap = s.cap;
    for (var i = 0; i < _M.markCount; i++) {
      _amounts[i] = _M.markAt(t, cap, i);
    }
    final hairline = 1 / s.dpr;

    // The card, its two shadows, the printed paragraph.
    final card = RRect.fromRectAndRadius(l.card, const Radius.circular(22));
    canvas.drawRRect(card.shift(const Offset(0, 12)), _farShadow);
    canvas.drawRRect(card.shift(const Offset(0, 1)), _nearShadow);
    canvas.drawRRect(card, _fill..color = _paper);
    l.page.paint(canvas);

    // Highlighter first (multiplied over the printed text), pens on top.
    for (final slot in s.model.slots) {
      if (!slot.used) continue;
      _S.drawHighlight(
        canvas,
        _tintColors[slot.tint],
        l.page.wordBands(slot.first, slot.last),
        l.fontSize,
        100 + slot.stamp * 17.0,
        _M.easeInOutCubic(slot.amount),
        _markFill,
        _markStreak,
        _bandPath,
      );
    }
    _S.drawHighlight(
      canvas,
      _tintColors[0],
      l.highlight,
      l.fontSize,
      7,
      _amounts[_M.highlight],
      _markFill,
      _markStreak,
      _bandPath,
    );
    _S.drawInk(
      canvas,
      _inkPaint..color = _penRed,
      l.circle,
      _amounts[_M.circle],
    );
    _S.drawInk(
      canvas,
      _inkPaint..color = _penBlue,
      l.underline,
      _amounts[_M.underline],
    );
    _S.drawInk(
      canvas,
      _inkPaint..color = _penRed,
      l.bracket,
      _amounts[_M.bracket],
    );
    _S.drawInk(canvas, _inkPaint..color = _penRed, l.note, _amounts[_M.note]);
    _S.drawInk(canvas, _inkPaint..color = _penRed, l.arrow, _amounts[_M.arrow]);

    _header(canvas, l);

    // "Key idea" and the page number, centred in the card's 46 pt head (6 pt top padding).
    final label = textPainter(_M.label, _label);
    final pageNo = textPainter(_M.pageNumber, _pageNo);
    label.paint(
      canvas,
      Offset(l.left + 20, l.cardTop + 6 + (40 - label.height) / 2),
    );
    pageNo.paint(
      canvas,
      Offset(
        l.left + l.cardWidth - 20 - pageNo.width,
        l.cardTop + 6 + (40 - pageNo.height) / 2,
      ),
    );

    _trayPanel(canvas, l, hairline);
    if (l.rows > 0) _list(canvas, l, hairline);
    _ghost(canvas, l, t, cap);
  }

  void _header(Canvas canvas, ScribbleEmphasisNotesLayout l) {
    final x = l.left + 4, w = l.cardWidth - 8;
    var y = l.headTop;
    final brand = textPainter(_M.brand, _brand),
        course = textPainter(_M.course, _course);
    final ascent = math.max(_ascent(brand), _ascent(course));
    final descent = math.max(
      brand.height - _ascent(brand),
      course.height - _ascent(course),
    );
    brand.paint(canvas, Offset(x, y + ascent - _ascent(brand)));
    course.paint(
      canvas,
      Offset(x + w - course.width, y + ascent - _ascent(course)),
    );
    y += ascent + descent + 6;
    // One line, shrunk to fit down to 60 %.
    var size = 31.0;
    var title = textPainter(
      _M.title,
      typeStyle(size, _ink, weight: FontWeight.w800, kerning: -0.18),
    );
    if (title.width > w) {
      size = 31 * math.max(.6, w / title.width);
      title = textPainter(
        _M.title,
        typeStyle(
          size,
          _ink,
          weight: FontWeight.w800,
          kerning: -0.18 * size / 31,
        ),
      );
    }
    title.paint(canvas, Offset(x, y + (36 - title.height) / 2));
    y += 36 + 3;
    textPainter(_M.meta, _meta).paint(canvas, Offset(x, y));
  }

  void _trayPanel(
    Canvas canvas,
    ScribbleEmphasisNotesLayout l,
    double hairline,
  ) {
    final rect = l.trayRect;
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      const Radius.circular(20),
    );
    canvas.drawRSuperellipse(shape.shift(const Offset(0, 8)), _trayShadowFar);
    canvas.drawRSuperellipse(shape.shift(const Offset(0, 1)), _trayShadowNear);
    canvas.drawRSuperellipse(shape, _fill..color = _paper);

    final title = textPainter(_M.tray, _tray);
    final hint = textPainter(
      _M.hint,
      _hint,
      width: l.cardWidth - 20 - 12 - 122 - 8,
      maxLines: 1,
    );
    final top = rect.top + (58 - title.height - 1 - hint.height) / 2;
    title.paint(canvas, Offset(rect.left + 20, top));
    hint.paint(canvas, Offset(rect.left + 20, top + title.height + 1));

    for (var i = 0; i < _M.tints.length; i++) {
      final c = l.swatch(i);
      canvas.drawCircle(c, 13, _fill..color = _tintColors[i]);
      canvas.drawCircle(
        c,
        13 - hairline / 2,
        _stroke
          ..color = rgb(0x24211C, .18)
          ..strokeWidth = hairline,
      );
      if (i == s.model.tint) {
        canvas.drawCircle(
          c,
          18,
          _stroke
            ..color = _ink
            ..strokeWidth = 2,
        );
      }
    }
  }

  void _list(Canvas canvas, ScribbleEmphasisNotesLayout l, double hairline) {
    final x = l.left + 4, w = l.cardWidth - 8;
    textPainter(_M.marked, _marked).paint(canvas, Offset(x, l.listTop));
    for (var i = 0; i < l.rows; i++) {
      final row = _M.markedRows[i];
      final on = _amounts[row.mark];
      final top = l.listTop + 32 + i * 44.0;
      final rect = Rect.fromLTWH(x, top, w, 44);
      paintGroup(canvas, rect, _M.mix(0.42, 1, on), () {
        if (i > 0)
          canvas.drawRect(
            Rect.fromLTWH(x, top, w, hairline),
            _fill..color = _hairlineColor,
          );
        final c = Offset(x + 9, top + 22);
        canvas.drawCircle(
          c,
          9 - .75,
          _stroke
            ..color = rgb(0x24211C, .28)
            ..strokeWidth = 1.5,
        );
        if (on > 0.001)
          canvas.drawCircle(
            c,
            5 * _M.mix(0.5, 1, on),
            _fill..color = _penRed.withValues(alpha: on),
          );
        final how = textPainter(row.how, _how);
        final term = textPainter(
          row.term,
          _term,
          width: w - 30 - how.width,
          maxLines: 1,
        );
        term.paint(canvas, Offset(x + 30, top + (44 - term.height) / 2));
        how.paint(
          canvas,
          Offset(x + w - how.width, top + (44 - how.height) / 2),
        );
      });
    }
  }

  /// The ghost finger rides the highlight's leading edge.
  void _ghost(
    Canvas canvas,
    ScribbleEmphasisNotesLayout l,
    double t,
    double cap,
  ) {
    final shows =
        s.widget.autoPlay && !s.reducedMotion && (s.previewing || s.model.auto);
    final shown = shows && cap >= _M.loop ? _M.ghostAt(t) : 0.0;
    if (shown <= 0.001) return;
    final (hx, base) = _S.bandHead(l.highlight, _amounts[_M.highlight]);
    final pressed =
        _M.seg(t, _M.ghostShown, _M.drawStart[_M.highlight]) *
        (1 - _M.seg(t, _M.ghostLift, _M.ghostGone));
    final c = Offset(hx, base - l.fontSize * 0.3);
    final r = _M.ghostSize / 2 * (1 - 0.14 * pressed);
    paintGroup(canvas, Rect.fromCircle(center: c, radius: r + 2), shown, () {
      canvas.drawCircle(c, r, _fill..color = rgb(0x24211C, .18));
      canvas.drawCircle(
        c,
        r - .75 * (1 - .14 * pressed),
        _stroke
          ..color = rgb(0xFFFFFF, .9)
          ..strokeWidth = 1.5 * (1 - .14 * pressed),
      );
    });
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
