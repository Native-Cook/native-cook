import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = SplitFlapBoardMotion;

const _family = 'SplitFlapBoardBarlowSemiBold';
const _columns = 7, _rows = 4;
const _side = 16.0, _panelPadding = 10.0, _columnGap = 6.0, _rowGap = 12.0;
const _aspect = 1.5,
    _letterScale = 0.66,
    _radius = 5.0,
    _seamGap = 1.5,
    _perspective = 260.0;

final _backdropCentre = rgb(0x2B2B2D);
final _backdropEdge = rgb(0x141415);
final _panel = rgb(0x1A1A1B);
final _panelEdge = rgb(0x303032);
final _cellTop = [rgb(0x313133), rgb(0x282829)];
final _cellBottom = [rgb(0x252526), rgb(0x1D1D1E)];
final _seam = rgb(0x0B0B0C);
final _hinge = rgb(0x1F1F20);
final _hingeEdge = rgb(0x3A3A3C);
final _letter = rgb(0xD4146A);
final _label = rgb(0x8A8A8F);
final _heading = rgb(0xEDEDEF);
final _dim = rgb(0x3A3A3D);

/// The board's face, loaded once (it is in the pubspec too; this also gives tests the real glyphs).
abstract final class SplitFlapBoardResources {
  static Future<void>? _loading;
  static Future<void> load() => _loading ??=
      (FontLoader(_family)..addFont(
            rootBundle.load(
              'lib/blocks/text/split_flap_board/assets/Barlow-SemiBold.ttf',
            ),
          ))
          .load();
}

/// A message change in flight: per row and column, the characters the cell goes through.
class _Transition {
  _Transition(this.sequences, this.start, this.duration);
  final List<List<List<String>>> sequences;
  final double start;
  final double duration;
}

/// What the board shows, as Swift's `@State`: the message, the flip in flight and when the message changed.
class SplitFlapBoardModel {
  SplitFlapBoardModel(this.grids);
  final List<List<List<String>>> grids;
  int shown = 0, previous = 0;
  double shownAt = -100;
  _Transition? _transition;

  bool get flipping => _transition != null;

  /// The character a cell shows at [now] (the one being revealed, mid-flip).
  String showing(int r, int c, double now, bool reduced) {
    final t = _transition;
    if (t == null) return grids[shown][r][c];
    final seq = t.sequences[r][c];
    if (reduced) return seq.last;
    final e = now - t.start - _M.delay(r, c);
    if (e <= 0) return seq[0];
    return seq[math.min(seq.length - 1, (e / _M.flip).floor() + 1)];
  }

  void show(int index, double now, bool reduced) {
    final target = grids[index];
    var longest = 0.0;
    final sequences = [
      for (var r = 0; r < _rows; r++)
        [
          for (var c = 0; c < _columns; c++)
            () {
              final seq = _M.sequence(
                showing(r, c, now, reduced),
                target[r][c],
                _M.cap(r, c),
              );
              longest = math.max(
                longest,
                _M.delay(r, c) + (seq.length - 1) * _M.flip,
              );
              return seq;
            }(),
        ],
    ];
    _transition = _Transition(sequences, now, reduced ? _M.fade : longest);
    previous = shown;
    shown = index;
    shownAt = now;
  }

  /// Drops a finished transition (Swift: 0.05 s after its duration).
  void expire(double now) {
    final t = _transition;
    if (t != null && now >= t.start + t.duration + 0.05) _transition = null;
  }

  double? get transitionDuration => _transition?.duration;
}

/// A split-flap departures board: 4 rows of 7 black flap cells with magenta letters. To change message every
/// cell flips through the alphabet towards its new character: the top half of the old character folds down
/// over the seam while the new one's top shows behind it, then the new bottom half falls into place. A cell
/// takes at most 3 to 8 flips (fixed per cell), each 0.13 s, and cells start 60 ms apart left to right and
/// 50 ms apart top to bottom. A tap shows the next message at once; 2 s after the last tap the board flips
/// back to the first message and the loop starts over. Reduce Motion: messages cross-fade, no loop.
class SplitFlapBoard extends StatefulWidget {
  const SplitFlapBoard({
    super.key,
    this.messages = const [
      ['GATE 4', 'OPENS', 'AT', '09:41'],
      ['NEXT', 'TRAIN', 'HARBOR', '09:55'],
      ['HAVE A', 'GOOD', 'TRIP', ''],
    ],
    this.title = 'Departures',
    this.heading = 'Platform 2',
    this.hint = 'Tap the board for the next message',
    this.autoPlay = false,
    this.previewTime,
  });

  /// Messages of up to 4 lines of up to 7 characters (A–Z, 0–9, colon, space); each line is centred.
  final List<List<String>> messages;
  final String title, heading, hint;

  /// Flips through the messages by itself, every [SplitFlapBoardMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<SplitFlapBoard> createState() => SplitFlapBoardState();
}

/// The widest cell that fits the screen's width with the board's margins and gaps.
double splitFlapCellWidth(double screen) =>
    ((screen - 2 * _side - 2 * _panelPadding - (_columns - 1) * _columnGap) /
            _columns)
        .floorToDouble();

class _Layout {
  _Layout(this.size, EdgeInsets safe, SplitFlapBoard w) {
    cellW = splitFlapCellWidth(size.width);
    cellH = (cellW * _aspect).roundToDouble();
    halfH = (cellH - _seamGap) / 2;
    titleTop = safe.top + 18;
    final title = textPainter(w.title.toUpperCase(), _Painter.titleStyle);
    headingTop = titleTop + title.height + 6;
    final heading = textPainter(w.heading, _Painter.headingStyle);
    final topBottom = headingTop + heading.height;
    final hint = textPainter(w.hint, _Painter.hintStyle);
    hintTop = size.height - safe.bottom - 28 - hint.height;
    boardW = _columns * cellW + (_columns - 1) * _columnGap + 2 * _panelPadding;
    boardH = _rows * cellH + (_rows - 1) * _rowGap + 2 * _panelPadding;
    final middle = boardH + 28 + 6;
    board = Rect.fromLTWH(
      (size.width - boardW) / 2,
      topBottom + (hintTop - topBottom - middle) / 2,
      boardW,
      boardH,
    );
    dotsTop = board.bottom + 28;
    letterSize = (cellH * _letterScale).roundToDouble();
    topFill = ui.Gradient.linear(Offset.zero, Offset(0, halfH), _cellTop);
    bottomFill = ui.Gradient.linear(
      Offset(0, halfH + _seamGap),
      Offset(0, cellH),
      _cellBottom,
    );
    hairline = ui.Gradient.linear(Offset.zero, Offset(0, halfH / 2), [
      const Color(0x12FFFFFF),
      const Color(0x00FFFFFF),
    ]);
    backdrop = ui.Gradient.radial(size.center(Offset.zero), size.height * .62, [
      _backdropCentre,
      _backdropEdge,
    ]);
  }

  final Size size;
  late final double cellW,
      cellH,
      halfH,
      titleTop,
      headingTop,
      hintTop,
      boardW,
      boardH,
      dotsTop,
      letterSize;
  late final Rect board;
  late final ui.Gradient topFill, bottomFill, hairline, backdrop;

  Offset cell(int r, int c) => Offset(
    board.left + _panelPadding + c * (cellW + _columnGap),
    board.top + _panelPadding + r * (cellH + _rowGap),
  );
}

class SplitFlapBoardState extends State<SplitFlapBoard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late SplitFlapBoardModel model;
  _Layout? _layout;
  Object? _layoutKey;
  EdgeInsets _safe = EdgeInsets.zero;

  double _origin = 0, _lastElapsed = -1e-9;

  /// True from a tap until the loop restarts.
  bool manual = false;
  double? _holdUntil, _resumeAt;

  SplitFlapBoardModel? _preview;
  double? _previewAt;

  bool get previewing => widget.previewTime != null;
  bool get playing => widget.autoPlay && !reducedMotion && !previewing;

  List<List<List<String>>> _grids() => [
    for (final lines in widget.messages)
      [
        for (var r = 0; r < _rows; r++)
          () {
            final raw = (r < lines.length ? lines[r] : '').toUpperCase();
            final line = raw.length > _columns
                ? raw.substring(0, _columns)
                : raw;
            final left = (_columns - line.length) ~/ 2;
            return [
              for (var c = 0; c < _columns; c++)
                () {
                  final i = c - left;
                  final ch = i >= 0 && i < line.length ? line[i] : ' ';
                  return _M.alphabet.contains(ch) ? ch : ' ';
                }(),
            ];
          }(),
      ],
  ];

  /// The model and the time to draw it at: the live one, or a replay of the loop up to `previewTime`.
  (SplitFlapBoardModel, double) get frame {
    final preview = widget.previewTime;
    if (preview == null) return (model, now);
    final t = preview % _M.loop;
    if (_preview == null || _previewAt != t) {
      final m = SplitFlapBoardModel(model.grids);
      if (widget.autoPlay && !reducedMotion) {
        for (var i = 0; i < _M.switchAt.length; i++) {
          if (_M.switchAt[i] <= t && _M.switchTo[i] < m.grids.length)
            m.show(_M.switchTo[i], _M.switchAt[i], false);
        }
      }
      m.expire(t);
      _preview = m;
      _previewAt = t;
    }
    return (_preview!, t);
  }

  @override
  void initState() {
    super.initState();
    model = SplitFlapBoardModel(_grids());
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _layout = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(SplitFlapBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.messages != widget.messages)
      model = SplitFlapBoardModel(_grids());
    _preview = null;
    _layout = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    manual = false;
    _holdUntil = _resumeAt = null;
    _origin = now;
    _lastElapsed = -1e-9;
    _repaint.value++;
  }

  @override
  bool get moving =>
      !previewing &&
      (playing ||
          model.flipping ||
          (manual && _holdUntil != null) ||
          _resumeAt != null);

  void _fire(double from, double to, double origin) {
    for (var i = 0; i < _M.switchAt.length; i++) {
      final at = _M.switchAt[i];
      if (from < at && at <= to && _M.switchTo[i] < model.grids.length)
        model.show(_M.switchTo[i], origin + at, false);
    }
  }

  @override
  void onTick(double now, double dt) {
    if (playing) {
      final hold = _holdUntil;
      if (manual && hold != null && now >= hold) {
        _holdUntil = null;
        if (model.shown != 0) {
          model.show(0, hold, false);
          _resumeAt = hold + model.transitionDuration! + 0.6;
        } else {
          _resumeAt = hold;
        }
      }
      final resume = _resumeAt;
      if (resume != null && now >= resume) {
        _resumeAt = null;
        manual = false;
        _origin = resume;
        _lastElapsed = -1e-9;
      }
      if (!manual) {
        var e = now - _origin;
        _fire(_lastElapsed, e, _origin);
        while (e >= _M.loop) {
          _origin += _M.loop;
          e -= _M.loop;
          _fire(-1e-9, e, _origin);
        }
        _lastElapsed = e;
      }
    }
    model.expire(now);
    _repaint.value++;
  }

  void tapped() {
    if (previewing) return;
    HapticFeedback.lightImpact();
    model.show((model.shown + 1) % model.grids.length, now, reducedMotion);
    if (widget.autoPlay && !reducedMotion) {
      manual = true;
      _holdUntil = now + _M.userHold;
      _resumeAt = null;
    }
    _repaint.value++;
    setState(() {});
    wake();
  }

  _Layout layoutFor(Size size) {
    final key = (size, _safe, widget.title, widget.heading, widget.hint);
    if (_layout == null || _layoutKey != key) {
      _layout = _Layout(size, _safe, widget);
      _layoutKey = key;
    }
    return _layout!;
  }

  @override
  Widget build(BuildContext context) {
    _safe = MediaQuery.paddingOf(context);
    final message = widget.messages[model.shown]
        .where((l) => l.isNotEmpty)
        .join(' ');
    return ColoredBox(
      color: _backdropEdge,
      child: LayoutBuilder(
        builder: (context, box) {
          final l = layoutFor(box.biggest);
          return Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _Painter(this, _repaint)),
              ),
              Positioned.fromRect(
                rect: l.board,
                child: Semantics(
                  container: true,
                  button: true,
                  label: message,
                  hint: 'Shows the next message',
                  onTap: tapped,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: tapped,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable repaint) : super(repaint: repaint);
  final SplitFlapBoardState s;
  final _fill = Paint();
  final _shaded = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _flap = Matrix4.identity();
  final _lens = Matrix4.identity()..setEntry(3, 2, -1 / _perspective);
  static final _panelShadow = Paint()
    ..color = const Color(0x80000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

  static final titleStyle = typeStyle(
    13,
    _label,
    weight: FontWeight.w600,
    kerning: 2.4,
  );
  static const headingStyle = TextStyle(
    fontFamily: _family,
    fontSize: 34,
    color: Color(0xFFEDEDEF),
  );
  static final hintStyle = typeStyle(13, _label, weight: FontWeight.w500);

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layoutFor(size);
    final (m, now) = s.frame;
    final reduced = s.reducedMotion;
    canvas.drawRect(Offset.zero & size, _shaded..shader = l.backdrop);

    final title = textPainter(s.widget.title.toUpperCase(), titleStyle);
    // Tracking trails the last letter: centre the glyphs, not the advance.
    title.paint(
      canvas,
      Offset((size.width - title.width + 2.4) / 2, l.titleTop),
    );
    final heading = textPainter(
      s.widget.heading,
      headingStyle.copyWith(color: _heading),
    );
    heading.paint(
      canvas,
      Offset((size.width - heading.width) / 2, l.headingTop),
    );
    final hint = textPainter(s.widget.hint, hintStyle);
    hint.paint(canvas, Offset((size.width - hint.width) / 2, l.hintTop));

    // The panel.
    final panel = RSuperellipse.fromRectAndRadius(
      l.board,
      const Radius.circular(18),
    );
    canvas.drawRSuperellipse(panel.shift(const Offset(0, 14)), _panelShadow);
    canvas.drawRSuperellipse(panel, _fill..color = _panel);
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(
        l.board.deflate(.5),
        const Radius.circular(17.5),
      ),
      _stroke
        ..color = _panelEdge
        ..strokeWidth = 1
        ..shader = null,
    );

    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _columns; c++) {
        final o = l.cell(r, c);
        canvas.save();
        canvas.translate(o.dx, o.dy);
        _cell(canvas, l, m, r, c, now, reduced);
        canvas.restore();
      }
      _rowSeam(canvas, l, r);
    }
    _dots(canvas, l, m, now, size, reduced);
  }

  void _cell(
    Canvas canvas,
    _Layout l,
    SplitFlapBoardModel m,
    int r,
    int c,
    double now,
    bool reduced,
  ) {
    final t = m._transition;
    if (t == null) {
      final ch = m.grids[m.shown][r][c];
      _still(canvas, l, ch, ch);
      return;
    }
    final seq = t.sequences[r][c];
    if (reduced) {
      final p = math.min(1.0, math.max(0.0, (now - t.start) / _M.fade));
      final bounds = Rect.fromLTWH(0, 0, l.cellW, l.cellH);
      paintGroup(
        canvas,
        bounds,
        1 - p,
        () => _still(canvas, l, seq.first, seq.first),
      );
      paintGroup(
        canvas,
        bounds,
        p,
        () => _still(canvas, l, seq.last, seq.last),
      );
      return;
    }
    final e = now - t.start - _M.delay(r, c);
    if (e <= 0 || seq.length < 2) {
      _still(canvas, l, seq[0], seq[0]);
      return;
    }
    final k = (e / _M.flip).floor();
    if (k >= seq.length - 1) {
      _still(canvas, l, seq.last, seq.last);
      return;
    }
    final f = (e - k * _M.flip) / _M.flip;
    _still(canvas, l, seq[k + 1], seq[k]);
    final top = f < .5;
    final q = top ? f / .5 : (f - .5) / .5;
    final degrees = top ? -90 * q * q : 90 * (1 - q * q);
    final shade = top ? .55 * q : .55 * (1 - q * q);
    // rotation3DEffect about the seam side of the half, perspective 260 pt.
    final ay = top ? l.halfH : l.halfH + _seamGap;
    _flap
      ..setIdentity()
      ..translateByDouble(l.cellW / 2, ay, 0, 1)
      ..multiply(_lens)
      ..rotateX(degrees * math.pi / 180)
      ..translateByDouble(-l.cellW / 2, -ay, 0, 1);
    canvas.save();
    canvas.transform(_flap.storage);
    _half(canvas, l, top ? seq[k] : seq[k + 1], top, shade);
    canvas.restore();
  }

  void _still(Canvas canvas, _Layout l, String top, String bottom) {
    _half(canvas, l, top, true, 0);
    _half(canvas, l, bottom, false, 0);
  }

  /// Half a cell, in cell coordinates: its piece of the card and the matching half of the letter, set so the
  /// middle of its capitals sits on the seam.
  void _half(Canvas canvas, _Layout l, String ch, bool isTop, double shade) {
    final rect = isTop
        ? Rect.fromLTWH(0, 0, l.cellW, l.halfH)
        : Rect.fromLTWH(0, l.halfH + _seamGap, l.cellW, l.halfH);
    const big = Radius.circular(_radius), small = Radius.circular(1);
    final shape = RSuperellipse.fromRectAndCorners(
      rect,
      topLeft: isTop ? big : small,
      topRight: isTop ? big : small,
      bottomLeft: isTop ? small : big,
      bottomRight: isTop ? small : big,
    );
    canvas.save();
    canvas.clipRSuperellipse(shape);
    canvas.drawRect(
      rect,
      _shaded
        ..color = const Color(0xFFFFFFFF)
        ..shader = isTop ? l.topFill : l.bottomFill,
    );
    if (isTop) {
      // A hairline of light along the card's top edge.
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndCorners(
          rect.deflate(.5),
          topLeft: big,
          topRight: big,
          bottomLeft: small,
          bottomRight: small,
        ),
        _stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFFFFFFF)
          ..shader = l.hairline,
      );
      _stroke.shader = null;
    }
    if (ch != ' ') {
      final letter = textPainter(
        ch,
        TextStyle(fontFamily: _family, fontSize: l.letterSize, color: _letter),
      );
      // Barlow's line box is 1.2 em with the baseline 1 em down: lift it 0.05 em so the capitals centre.
      letter.paint(
        canvas,
        Offset(
          (l.cellW - letter.width) / 2,
          l.cellH / 2 - .05 * l.letterSize - letter.height / 2,
        ),
      );
    }
    if (shade > 0)
      canvas.drawRect(rect, _fill..color = Color.fromRGBO(0, 0, 0, shade));
    canvas.restore();
  }

  /// The seam line across a row, with a hinge block at both ends and between cells.
  void _rowSeam(Canvas canvas, _Layout l, int r) {
    final width = _columns * l.cellW + (_columns - 1) * _columnGap;
    final cx = l.board.center.dx;
    final cy = l.cell(r, 0).dy + l.cellH / 2;
    canvas.drawRect(
      Rect.fromCenter(center: Offset(cx, cy), width: width + 8, height: 1),
      _fill..color = _seam,
    );
    for (var i = 0; i <= _columns; i++) {
      final x = i == 0
          ? -width / 2 - 1
          : i == _columns
          ? width / 2 + 1
          : -width / 2 + i * (l.cellW + _columnGap) - _columnGap / 2;
      final rect = Rect.fromCenter(
        center: Offset(cx + x, cy),
        width: 5,
        height: 9,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        _fill..color = _hinge,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(.375),
          const Radius.circular(1.125),
        ),
        _stroke
          ..color = _hingeEdge
          ..strokeWidth = .75
          ..shader = null,
      );
    }
  }

  /// The message dots: the shown one is a wide magenta capsule; the change springs (0.35 s, damping 0.8).
  void _dots(
    Canvas canvas,
    _Layout l,
    SplitFlapBoardModel m,
    double now,
    Size size,
    bool reduced,
  ) {
    final since = now - m.shownAt;
    final p = reduced || since > 1.5
        ? 1.0
        : spring(0, 1, since, stiffness: springStiffness(.35), damping: .8);
    final n = m.grids.length;
    var total = 8.0 * (n - 1);
    double width(int i) => i == m.shown
        ? _M0.mix(6, 18, p)
        : i == m.previous
        ? _M0.mix(18, 6, p)
        : 6;
    for (var i = 0; i < n; i++) {
      total += width(i);
    }
    var x = (size.width - total) / 2;
    for (var i = 0; i < n; i++) {
      final w = width(i);
      final on = i == m.shown
          ? clamp01(p)
          : (i == m.previous ? 1 - clamp01(p) : 0.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, l.dotsTop, math.max(w, 0), 6),
          const Radius.circular(3),
        ),
        _fill..color = Color.lerp(_dim, _letter, on)!,
      );
      x += w + 8;
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}

abstract final class _M0 {
  static double mix(double a, double b, double k) => a + (b - a) * k;
}
