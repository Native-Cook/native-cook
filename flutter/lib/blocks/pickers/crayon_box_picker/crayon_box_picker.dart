import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'engine.dart';
import 'motion.dart';

typedef _M = CbpMotion;

/*
 Crayon Box Picker — "Doodlebug · Pick a colour". An open box of twelve wax crayons stands above a
 sheet of drawing paper. Pull a crayon up and it slides out against the box's friction, its name
 showing on the wrapper, and wobbles free while its neighbours lean into the gap; let go and it
 swings down onto the paper, scribbles a swatch in wax (the old swatch fades under it), becomes the
 current colour (its name rolls in), and goes home into its slot.

 Touch: drag a crayon upward (0.85 × the finger, rubber-banding past fully out); let go past 75 %
 to pick it, or earlier and it springs back (0.4 s, damping 0.7). Sideways speed tips it (wobble).
 A tick when it comes free, a light tap as it is picked, a tick when the name changes. With
 autoPlay, 2 s after a pick finishes the scene cross-fades to the loop's first frame (0.8 s).
 Reduced motion: nothing moves by itself; a pick changes the colour and swatch at once.

 Ported from the SwiftUI block: desk, paper, box, the twelve crayons and the paper's tooth are baked
 once at 2x; per frame one painter places the crayon images, draws the swatches and the box front,
 and the screen's text and controls over them.
 */
class CrayonBoxPicker extends StatefulWidget {
  const CrayonBoxPicker({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (taken `% loop`).
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<CrayonBoxPicker> createState() => CrayonBoxPickerState();
}

abstract final class CbpStyle {
  static final ink = rgb(0x173A30);
  static final muted = rgb(0x4E6E66);
  static final shade = rgb(0x143228);
  static final background = rgb(0xA9C9C2);
  static const nameH = 28.0;
  static final chip = Color.from(
    alpha: 1,
    red: 250 / 255,
    green: 253 / 255,
    blue: 251 / 255,
  );
}

typedef _S = CbpStyle;

TextStyle _sf(
  double size,
  Color color,
  FontWeight weight, {
  double kerning = 0,
  bool tabular = false,
}) =>
    typeStyle(size, color, weight: weight, kerning: kerning, tabular: tabular);

/// The screen's rects, in stage points.
class CbpLayout {
  CbpLayout(this.size, this.insets) {
    final w = size.width, h = size.height;
    final left = 20.0, right = w - 20;
    final top = insets.top + 6;
    bar = Rect.fromLTRB(left, top, right, top + 44);
    back = Rect.fromLTWH(left, top + 2, 40, 40);
    final pageW = page.width + 24;
    pageChip = Rect.fromLTWH(right - pageW, bar.center.dy - 14, pageW, 28);
    final free = right - pageW - back.right - brand.width;
    brandAt = Offset(back.right + free / 2, bar.center.dy - brand.height / 2);
    titleTop = bar.bottom + 12;
    subtitleTop = titleTop + 36 + 4;
    final heroTop = subtitleTop + subtitle.height;
    final colBottom = h - insets.bottom - 12;
    button = Rect.fromLTRB(left, colBottom - 56, right, colBottom);
    final footBottom = button.top - 16;
    final labelH = label('Colour').height;
    footTop = footBottom - (labelH + 2 + _S.nameH);
    nameRect = Rect.fromLTWH(left, footTop + labelH + 2, 180, _S.nameH);
    boxValue = Rect.fromLTRB(left, nameRect.top, right, nameRect.bottom);
    final heroBottom = footTop - 8;
    hero = Rect.fromLTRB(
      left,
      heroTop,
      right,
      math.max(heroTop + 300, heroBottom),
    );
    geo = CbpGeo(w, h, hero);
  }

  final Size size;
  final EdgeInsets insets;
  late final Rect bar, back, pageChip, button, nameRect, boxValue, hero;
  late final Offset brandAt;
  late final double titleTop, subtitleTop, footTop;
  late final CbpGeo geo;

  TextPainter get brand =>
      textPainter('Doodlebug', _sf(15, _S.ink, FontWeight.w700));
  TextPainter get page =>
      textPainter('Page 3', _sf(12, _S.muted, FontWeight.w600, tabular: true));
  TextPainter get title => textPainter(
    'Pick a colour',
    _sf(30, _S.ink, FontWeight.w800, kerning: -.4),
  );
  TextPainter get subtitle => textPainter(
    'Pull a crayon out of the box',
    _sf(15, _S.muted, FontWeight.w400),
  );
  TextPainter get boxText =>
      textPainter('12 wax crayons', _sf(15, _S.ink, FontWeight.w600));
  TextPainter get cta =>
      textPainter('Start drawing', _sf(17, rgb(0xF3FAF7), FontWeight.w600));
  static TextPainter label(String s) => textPainter(
    s.toUpperCase(),
    _sf(12, _S.muted, FontWeight.w600, kerning: .4),
  );
  static TextPainter name(int i) =>
      textPainter(_M.crayons[i].name, _sf(22, _S.ink, FontWeight.w800));

  bool same(Size s, EdgeInsets i) => s == size && i == insets;
}

class CrayonBoxPickerState extends State<CrayonBoxPicker>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = CbpEngine();
  final _frame = ValueNotifier<int>(0);
  CbpLayout? _layout;
  CbpImages? _art;
  CbpScribble? _scribble;
  String? _artKey;
  Timer? _tick;

  // the finger
  int? _pointer;
  Offset _down = Offset.zero;
  bool _onCrayon = false;
  bool _pressing = false;
  final _samples = <(double, double)>[];

  /// The colour shown now (for tests and semantics): (from, to, roll).
  CbpColour get colour {
    final p = widget.previewTime;
    if (p != null) return _M.loopColour(p % _M.loop);
    return engine.colour;
  }

  int get shownColour {
    final c = colour;
    return c.$3 >= .5 ? c.$2 : c.$1;
  }

  @override
  void initState() {
    super.initState();
    engine.setMode(auto: widget.autoPlay, reduced: false);
  }

  @override
  void onReducedMotion(bool reduced) {
    engine.setMode(auto: widget.autoPlay && !reduced, reduced: reduced);
  }

  @override
  void didUpdateWidget(CrayonBoxPicker old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay)
      engine.setMode(
        auto: widget.autoPlay && !reducedMotion,
        reduced: reducedMotion,
      );
    _frame.value++;
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null && engine.artReady && engine.wantsFrames;

  @override
  void onTick(double now, double dt) {
    final before = shownColour;
    engine.step(dt);
    if (shownColour != before) setState(() {}); // semantics value
    _frame.value++;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _art?.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _ensureArt(CbpLayout l) {
    final key = l.geo.key;
    if (key == _artKey) return;
    _artKey = key;
    _art?.dispose();
    _art = CbpBake.all(l.geo);
    _scribble = CbpScribble(l.geo);
    engine.artReady = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  // MARK: touch

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final l = _layout;
    if (l == null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _samples
      ..clear()
      ..add((_ms(e), e.localPosition.dx));
    if (l.button.contains(e.localPosition)) {
      _pressing = true;
      _frame.value++;
      return;
    }
    _onCrayon =
        l.hero.contains(e.localPosition) &&
        engine.begin(e.localPosition.dx, e.localPosition.dy, l.geo);
    _frame.value++;
    wake();
  }

  double _ms(PointerEvent e) => e.timeStamp.inMicroseconds / 1e6;

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final l = _layout;
    if (l == null) return;
    if (_pressing) {
      final inside = l.button.contains(e.localPosition);
      if (!inside) {
        _pressing = false;
        _frame.value++;
      }
      return;
    }
    if (!_onCrayon) return;
    final t = _ms(e);
    _samples.add((t, e.localPosition.dx));
    while (_samples.length > 2 && t - _samples.first.$1 > .1) {
      _samples.removeAt(0);
    }
    final d = e.localPosition - _down;
    if (d.distance < 2) return;
    final first = _samples.first;
    final span = t - first.$1;
    final vx = span > 0 ? (e.localPosition.dx - first.$2) / span : 0.0;
    if (engine.move(d.dy, vx, l.geo)) HapticFeedback.selectionClick();
    _frame.value++;
    wake();
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_pressing) {
      _pressing = false;
      _frame.value++;
      return;
    }
    if (!_onCrayon) return;
    _onCrayon = false;
    if (engine.end()) {
      HapticFeedback.lightImpact();
      if (!engine.reduced) {
        _tick?.cancel();
        _tick = Timer(
          const Duration(milliseconds: 1470),
          HapticFeedback.selectionClick,
        );
      }
    }
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _S.background,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          var l = _layout;
          if (l == null || !l.same(size, insets))
            l = _layout = CbpLayout(size, insets);
          _ensureArt(l);
          final c = colour;
          return Semantics(
            container: true,
            label: 'Box of twelve crayons. Drag one up to pick its colour.',
            value: 'Colour ${_M.crayons[c.$3 >= .5 ? c.$2 : c.$1].name}',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: CustomPaint(
                size: size,
                painter: _CbpPainter(this, l),
                isComplex: true,
                willChange: true,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CbpPainter extends CustomPainter {
  _CbpPainter(this.s, this.l) : super(repaint: s._frame);

  final CrayonBoxPickerState s;
  final CbpLayout l;

  static final _fill = Paint();
  static final _blur = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = _S.background);
    _scene(canvas);
    _column(canvas);
  }

  void _scene(Canvas canvas) {
    final art = s._art, sc = s._scribble;
    if (art == null || sc == null) return;
    final g = l.geo;
    final e = s.engine;
    final preview = s.widget.previewTime;
    if (preview != null) {
      CbpArt.drawLoopFrame(canvas, g, art, sc, preview % _M.loop);
      return;
    }
    switch (e.mode) {
      case CbpMode.auto:
      case CbpMode.still:
        CbpArt.drawLoopFrame(
          canvas,
          g,
          art,
          sc,
          e.mode == CbpMode.auto ? e.loopT : 0,
        );
      case CbpMode.user:
      case CbpMode.back:
        final f = e.userFrame();
        CbpArt.drawPick(canvas, g, art, sc, f.$1, f.$2, f.$3);
        final k = e.returnK;
        if (k > 0) {
          paintGroup(
            canvas,
            Offset.zero & l.size,
            k,
            () => CbpArt.drawLoopFrame(canvas, g, art, sc, 0),
          );
        }
    }
  }

  void _shadowed(Canvas canvas, RRect r, Color color, double sigma, double dy) {
    canvas.drawRRect(
      r.shift(Offset(0, dy)),
      _blur
        ..color = color
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  void _column(Canvas canvas) {
    // Top bar: back button, the app's name, the page chip.
    final back = RRect.fromRectAndRadius(l.back, const Radius.circular(20));
    _shadowed(canvas, back, _S.shade.withValues(alpha: .18), .5, 1);
    _shadowed(canvas, back, _S.shade.withValues(alpha: .1), 4, 6);
    canvas.drawRRect(back, _fill..color = _S.chip.withValues(alpha: .78));
    final c = l.back.center;
    canvas.drawPath(
      Path()
        ..moveTo(c.dx + 3.4, c.dy - 7.6)
        ..lineTo(c.dx - 4.2, c.dy)
        ..lineTo(c.dx + 3.4, c.dy + 7.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _S.ink,
    );
    l.brand.paint(canvas, l.brandAt);
    canvas.drawRRect(
      RRect.fromRectAndRadius(l.pageChip, const Radius.circular(14)),
      _fill..color = _S.chip.withValues(alpha: .6),
    );
    final page = l.page;
    page.paint(
      canvas,
      l.pageChip.center - Offset(page.width / 2, page.height / 2),
    );

    // Title and subtitle.
    final title = l.title;
    title.paint(canvas, Offset(20, l.titleTop + (36 - title.height) / 2));
    l.subtitle.paint(canvas, Offset(20, l.subtitleTop));

    // Footer: the colour's name rolling, and the box.
    CbpLayout.label('Colour').paint(canvas, Offset(20, l.footTop));
    final boxLabel = CbpLayout.label('Box');
    boxLabel.paint(
      canvas,
      Offset(l.size.width - 20 - boxLabel.width, l.footTop),
    );
    final bt = l.boxText;
    bt.paint(
      canvas,
      Offset(
        l.size.width - 20 - bt.width,
        l.boxValue.center.dy - bt.height / 2,
      ),
    );
    _name(canvas);

    // The button.
    final b = l.button;
    paintAbout(canvas, b.center, () {
      final cap = RRect.fromRectAndRadius(b, Radius.circular(b.height / 2));
      _shadowed(canvas, cap, _S.ink.withValues(alpha: .25), 1, 2);
      _shadowed(canvas, cap, _S.ink.withValues(alpha: .2), 6, 12);
      canvas.drawRRect(cap, _fill..color = _S.ink);
      canvas.drawRRect(
        cap.deflate(.25),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..shader = ui.Gradient.linear(b.topCenter, b.center, [
            rgb(0xFFFFFF, .12),
            rgb(0xFFFFFF, 0),
          ]),
      );
      final cta = l.cta;
      cta.paint(canvas, b.center - Offset(cta.width / 2, cta.height / 2));
    }, scale: s._pressing ? .97 : 1);
  }

  void _name(Canvas canvas) {
    final r = l.nameRect;
    final col = s.colour;
    final roll = col.$3;
    canvas.save();
    canvas.clipRect(r);
    for (var i = 0; i < _M.crayons.length; i++) {
      double opacity, y;
      if (i == col.$2) {
        opacity = roll;
        y = (1 - roll) * _S.nameH;
      } else if (i == col.$1 && roll < 1) {
        opacity = 1 - roll;
        y = -roll * _S.nameH;
      } else {
        continue;
      }
      if (opacity <= 0) continue;
      final row = r.shift(Offset(0, y));
      paintGroup(
        canvas,
        row.inflate(4),
        opacity,
        () => _nameRow(canvas, i, row),
      );
    }
    canvas.restore();
  }

  void _nameRow(Canvas canvas, int i, Rect row) {
    final dot = Rect.fromCircle(
      center: Offset(row.left + 7, row.center.dy),
      radius: 7,
    );
    final circle = Path()..addOval(dot);
    canvas.drawPath(
      circle.shift(const Offset(0, 1)),
      _blur
        ..color = rgb(0x14281E, .3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.drawPath(circle, _fill..color = _M.crayons[i].color);
    // Two inner shadows: dark from below, a light rim from above.
    canvas.save();
    canvas.clipPath(circle);
    final big = Path()..addRect(dot.inflate(10));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        big,
        circle.shift(const Offset(0, -2)),
      ),
      _blur
        ..color = rgb(0, .2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .75),
    );
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        big,
        circle.shift(const Offset(0, 1)),
      ),
      _blur
        ..color = rgb(0xFFFFFF, .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
    );
    canvas.restore();
    final name = CbpLayout.name(i);
    name.paint(canvas, Offset(row.left + 22, row.center.dy - name.height / 2));
  }

  @override
  bool shouldRepaint(_CbpPainter old) => old.l != l || old.s != s;
}
