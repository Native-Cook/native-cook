import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = OracleModel;

/*
 Oracle Glass Grid — the "ask the cards" screen of Sibyl, an invented oracle app.

 A live lava gradient (lava.frag) behind a 3 × 3 grid of frosted glass cards, each with a thin glowing
 line icon that shimmers, under "What answers do you seek?" and above an "ASK FOR ME" pill. The chosen
 card turns white while the other eight gather into a stack behind it; the stack rides to the centre and
 the others vanish; the white card flips about Y until it is edge-on, a glowing line that shrinks into a
 caret, and the caret opens sideways into the question field. The return plays it backwards.

 autoPlay: loop = 10 s; picks Career, types "Should I take the leap?", folds back. The field is drawn, as
 in the Swift build: the typed text is a script, never a keyboard.
 Touch: tap a card to open it into the field; tap the back arrow or swipe down to fold it back. A touch
 during the story takes it over where it is; 2 s after the last touch an open field folds back and, at
 rest, the loop starts again. Reduced motion: no loop, lava and icons still; a tap crossfades.
*/
class OracleGlassGrid extends StatefulWidget {
  const OracleGlassGrid({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the self-playing story at this time (seconds, taken `% loop`).
  final double? previewTime;

  static const loop = _M.loop;

  /// The lava shader, loaded once; tests await it in `runAsync`.
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static Future<void> load() => _loading ??= ui.FragmentProgram.fromAsset(
    'lib/blocks/inputs/oracle_glass_grid/lava.frag',
  ).then((p) => program = p);

  @override
  State<OracleGlassGrid> createState() => OracleGlassGridState();
}

class OracleGlassGridState extends State<OracleGlassGrid>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = OracleDriver();
  final frame = ValueNotifier(0);
  OracleFrame? _frame;
  ui.FragmentShader? _shader;
  Size _size = Size.zero;
  EdgeInsets _insets = EdgeInsets.zero;

  /// The clock keeps running this long after a touch (Swift's 8 s `live`).
  double _liveUntil = -1;

  Offset? _downAt;
  int? _pointer;

  bool get auto => widget.autoPlay && !reducedMotion;

  Offset get grid =>
      _M.gridCenter(_size.width, _size.height, _insets.top, _insets.bottom);

  Offset get fieldCenter => _M.fieldCenter(_size.width, _size.height);

  @override
  void initState() {
    super.initState();
    if (OracleGlassGrid.program == null) {
      OracleGlassGrid.load().then((_) {
        if (mounted) frame.value++;
      });
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    frame.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(OracleGlassGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      driver.reset();
      _frame = null;
      wake();
    }
    frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reset();
    _frame = null;
    frame.value++;
  }

  @override
  bool get moving => widget.previewTime == null && (auto || now < _liveUntil);

  @override
  void onTick(double now, double dt) {
    _frame = driver.frame(now, auto: auto, reduced: reducedMotion);
    frame.value++;
  }

  OracleFrame currentFrame() {
    final t = widget.previewTime;
    if (t != null) {
      final at = t % _M.loop;
      return _M.frame(at, _M.autoChoice, clock: at);
    }
    return _frame ??= driver.frame(now, auto: auto, reduced: reducedMotion);
  }

  ui.FragmentShader? get shader {
    final program = OracleGlassGrid.program;
    if (program == null) return null;
    return _shader ??= program.fragmentShader();
  }

  // MARK: touch

  int? cardAt(Offset p) {
    for (var i = 0; i < 9; i++) {
      final s = _M.slot(i, grid);
      if ((p.dx - s.dx).abs() <= _M.cardW / 2 + _M.gap / 2 &&
          (p.dy - s.dy).abs() <= _M.cardH / 2 + _M.gap / 2) {
        return i;
      }
    }
    return null;
  }

  void _pointerDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _downAt = e.localPosition;
  }

  void _pointerUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final start = _downAt ?? e.localPosition;
    release(start, e.localPosition);
  }

  /// A finished touch from [start] to [end] (Swift's `DragGesture.onEnded`).
  void release(Offset start, Offset end) {
    final d = end - start;
    final moved = d.distance;
    final swipeDown = d.dy > 60 && d.dy.abs() > d.dx.abs();
    final backHit = end.dx < 72 && (end.dy - (_insets.top + 24)).abs() < 30;
    if (reducedMotion) {
      if (driver.reducedOpen) {
        if (swipeDown || (moved < 10 && backHit)) {
          driver.setReduced(open: false, now: now);
          HapticFeedback.lightImpact();
        }
      } else if (moved < 10) {
        final i = cardAt(end);
        if (i != null) {
          driver.setReduced(open: true, chosen: i, now: now);
          HapticFeedback.lightImpact();
        }
      }
    } else if (driver.isRest(now, auto: auto)) {
      final i = moved < 10 ? cardAt(end) : null;
      if (i != null) {
        driver.pick(i, now);
        HapticFeedback.lightImpact();
      } else {
        driver.takeOver(now, auto: auto);
      }
    } else {
      driver.takeOver(now, auto: auto);
      if (swipeDown || (moved < 10 && backHit)) {
        if (driver.close(now)) HapticFeedback.lightImpact();
      }
    }
    _liveUntil = now + 8;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    _insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x1D3A2B),
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Semantics(
            container: true,
            button: true,
            label: 'Sibyl. What answers do you seek? Nine topic cards.',
            hint: 'Opens a card into the question field.',
            onTap: () {
              final c = _M.slot(driver.chosen, grid);
              release(c, c);
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _pointerDown,
              onPointerUp: _pointerUp,
              onPointerCancel: (e) => _pointer = null,
              child: CustomPaint(
                size: _size,
                painter: _OraclePainter(this, frame),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Placed {
  Offset center = Offset.zero;
  double scale = 1, alpha = 1, rotation = 0, iconDim = 1;
}

class _OraclePainter extends CustomPainter {
  _OraclePainter(this.state, Listenable repaint) : super(repaint: repaint);
  final OracleGlassGridState state;

  final _placed = List.generate(9, (_) => _Placed());
  final _order = List.filled(9, 0);
  final _fill = Paint();
  final _lens = Matrix4.identity()..setEntry(3, 2, -1 / _M.camera);

  static const _white = Color(0xFFFFFFFF);
  static Color _w(double a) => Color.fromRGBO(255, 255, 255, a.clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final f = state.currentFrame();
    final w = size.width, h = size.height;
    final top = state._insets.top, bottom = state._insets.bottom;
    final grid = state.grid;
    final field = state.fieldCenter;

    // Lava.
    final shader = state.shader;
    if (shader != null) {
      shader
        ..setFloat(0, w)
        ..setFloat(1, h)
        ..setFloat(2, 2 * math.pi * f.clock / _M.loop);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    } else {
      canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0xA466C4));
    }

    _layout(f, grid, field);

    // Halo.
    if (f.halo > .01) {
      final p = _placed[f.chosen].center;
      final r = _M.cardH * _placed[f.chosen].scale * 1.05;
      canvas.drawCircle(
        p,
        r,
        Paint()..shader = ui.Gradient.radial(p, r, [_w(.42 * f.halo), _w(0)]),
      );
    }

    for (final i in _order) {
      final card = _placed[i];
      if (card.alpha <= .001) continue;
      canvas
        ..save()
        ..translate(
          card.center.dx - _M.cardW / 2,
          card.center.dy - _M.cardH / 2,
        );
      if (card.rotation > .01) {
        const cx = _M.cardW / 2, cy = _M.cardH / 2;
        final flip = Matrix4.translationValues(cx, cy, 0)
          ..multiply(_lens)
          ..multiply(Matrix4.rotationY(card.rotation * math.pi / 180))
          ..multiply(Matrix4.translationValues(-cx, -cy, 0));
        canvas.transform(flip.storage);
      }
      paintAbout(canvas, const Offset(_M.cardW / 2, _M.cardH / 2), () {
        paintGroup(
          canvas,
          const Rect.fromLTWH(-20, -20, _M.cardW + 40, _M.cardH + 40),
          card.alpha,
          () {
            _card(
              canvas,
              i,
              f,
              white: i == f.chosen ? f.pick : 0,
              iconDim: card.iconDim,
              shade: i == f.chosen ? f.flip : 0,
              sheen: _sheenOffset(f.sheen, _M.slot(i, grid), grid),
            );
          },
        );
      }, scale: card.scale);
      canvas.restore();
    }

    _field(canvas, f, field, w);
    _chrome(canvas, f, w, h, top, bottom);
  }

  void _layout(OracleFrame f, Offset grid, Offset field) {
    final c = f.chosen;
    final chosenSlot = _M.slot(c, grid);
    final group = Offset(
      _M.lerp(chosenSlot.dx, field.dx, f.center),
      _M.lerp(chosenSlot.dy, field.dy, f.center),
    );
    final groupScale = _M.lerp(1, _M.centerScale, f.center);
    for (var i = 0; i < 9; i++) {
      final p = _placed[i];
      final slot = _M.slot(i, grid);
      if (i == c) {
        p
          ..center = group
          ..scale = groupScale * (1 - .05 * f.press)
          ..alpha = f.flip >= .999 ? 0 : f.cardAlpha
          ..rotation = 90 * f.flip
          ..iconDim = 1;
      } else {
        final k = math.min(f.ranks[i], 3).toDouble();
        final g = f.gather[i];
        final spread = groupScale * (1 - f.vanish);
        final tx = group.dx + 9 * k * spread, ty = group.dy - 7 * k * spread;
        p
          ..center = Offset(_M.lerp(slot.dx, tx, g), _M.lerp(slot.dy, ty, g))
          ..scale =
              _M.lerp(1, groupScale * (1 - .03 * k), g) * (1 - .08 * f.vanish)
          ..alpha = (1 - f.vanish) * f.cardAlpha
          ..rotation = 0
          ..iconDim = 1 - .5 * g.clamp(0.0, 1.0);
      }
    }
    // Farthest first, the chosen card on top.
    for (var i = 0; i < 9; i++) {
      _order[i] = i;
    }
    int key(int i) => i == c ? 99 : -f.ranks[i];
    // A stable insertion sort (nine items, no allocation).
    for (var i = 1; i < 9; i++) {
      final v = _order[i];
      var j = i - 1;
      while (j >= 0 && key(_order[j]) > key(v)) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = v;
    }
  }

  /// Where the grid's diagonal light band crosses this card, in the card's own diagonal coordinate.
  static double? _sheenOffset(double s, Offset slot, Offset grid) {
    if (s <= 0 || s >= 1) return null;
    const span = 820.0;
    final band = -span / 2 + span * s;
    final local = (slot.dx - grid.dx) + .5 * (slot.dy - grid.dy);
    return band - local;
  }

  static final _faceGradient = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _M.cardH * .45),
    [_w(1), _w(0)],
  );

  void _card(
    Canvas c,
    int index,
    OracleFrame frame, {
    required double white,
    required double iconDim,
    required double shade,
    double? sheen,
  }) {
    const rect = Rect.fromLTWH(0, 0, _M.cardW, _M.cardH);
    final shape = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(_M.cardR),
    );
    final glass = 1 - white;
    c.drawRRect(shape, _fill..color = _w(.10 * glass));
    // The top glare: one cached white gradient faded through the paint's alpha.
    c.drawRRect(
      shape,
      Paint()
        ..shader = _faceGradient
        ..color = _w(.16 * glass),
    );
    if (white > .001)
      c.drawRRect(shape, _fill..color = rgb(_M.cardWhite, white));
    if (sheen != null) {
      const dx = 1 / 1.25, dy = .5 / 1.25;
      const mid = Offset(_M.cardW / 2, _M.cardH / 2);
      final c0 = Offset(mid.dx + dx * (sheen - 70), mid.dy + dy * (sheen - 70));
      final c1 = Offset(mid.dx + dx * (sheen + 70), mid.dy + dy * (sheen + 70));
      c.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
            c0,
            c1,
            [_w(0), _w(.16 * glass), _w(0)],
            const [0, .5, 1],
          ),
      );
    }
    c.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(.6),
        const Radius.circular(_M.cardR - .6),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _w(.80 + .2 * white),
    );
    if (glass > .001) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(2),
          const Radius.circular(_M.cardR - 2),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .6
          ..color = _w(.18 * glass),
      );
    }

    // Icon.
    final ink = Color.lerp(_white, rgb(_M.ink), white)!;
    final marks = _M.icons[index];
    final paths = _M.iconPaths[index];
    c
      ..save()
      ..translate(_M.cardW / 2, _M.cardH / 2 - _M.iconLift)
      ..scale(_M.iconScale)
      ..translate(-28, -28);
    if (glass > .001) {
      final glow = Paint()
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.2);
      for (var j = 0; j < marks.length; j++) {
        final m = marks[j];
        if (!m.glow) continue;
        final a = _M.markAlpha(m, frame.clock) * iconDim * glass * .9;
        glow.color = _w(a);
        if (m.fill) c.drawPath(paths[j], glow..style = PaintingStyle.fill);
        c.drawPath(
          paths[j],
          glow
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4,
        );
      }
    }
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (var j = 0; j < marks.length; j++) {
      final m = marks[j];
      final a =
          (m.k > 0
              ? _M.markAlpha(m, frame.clock) * glass + m.dim * white
              : m.dim) *
          iconDim;
      final color = ink.withValues(alpha: a.clamp(0.0, 1.0));
      if (m.fill) {
        c.drawPath(paths[j], _fill..color = color);
      } else {
        c.drawPath(paths[j], line..color = color);
      }
    }
    c.restore();

    // Label.
    final lines = _M.labels[index];
    final labelAlpha = iconDim > .99 ? 1.0 : .6 + .4 * iconDim;
    final style = typeStyle(
      12,
      ink.withValues(alpha: (labelAlpha * 50).round() / 50),
      weight: FontWeight.w600,
    ).copyWith(fontStyle: FontStyle.italic);
    for (var j = 0; j < lines.length; j++) {
      final p = textPainter(lines[j], style);
      final baseline = _M.cardH - 13 - 13.5 * (lines.length - 1 - j);
      paintBaseline(c, p, _M.cardW / 2, baseline, anchor: .5);
    }

    // Turning away: the face darkens and a specular band slides across it.
    if (shade > .001) {
      c.drawRRect(shape, _fill..color = Color.fromRGBO(0, 0, 0, .25 * shade));
      final x = _M.cardW * (1.2 - 1.6 * shade);
      c.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(x - 30, 0),
            Offset(x + 30, 0),
            [
              _w(0),
              _w(.45 * math.sin(math.pi * math.min(shade * 1.2, 1))),
              _w(0),
            ],
            const [0, .5, 1],
          ),
      );
    }
  }

  /// Text centred on [x], its cap middle on [y].
  static void _putCentered(
    Canvas c,
    TextPainter p,
    double x,
    double y,
    double capHalf,
  ) => paintBaseline(c, p, x, y + capHalf, anchor: .5);

  void _field(Canvas canvas, OracleFrame f, Offset p, double w) {
    if (!(f.flip > .5 || f.reducedField) || f.fieldAlpha <= .001) return;
    paintGroup(canvas, Rect.fromLTWH(0, p.dy - 120, w, 240), f.fieldAlpha, () {
      final c = canvas;
      final o = f.open;
      final fieldW = w - 2 * _M.fieldMargin;
      if (o > .001) {
        final fw = _M.lerp(_M.caretW, fieldW, o);
        final fh = _M.lerp(
          _M.caretH,
          _M.fieldH,
          _M.easeOut((o * 2).clamp(0.0, 1.0)),
        );
        final rect = Rect.fromLTWH(p.dx - fw / 2, p.dy - fh / 2, fw, fh);
        final shape = RRect.fromRectAndRadius(rect, Radius.circular(fh / 2));
        final a = _M.seg(o, 0, .12);
        c.drawRRect(shape, _fill..color = _w(.07 * a));
        c.drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = _w(.45 * a)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        c.drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = _w(.92 * a),
        );
        final inner = rect.deflate(3.5);
        if (inner.width > 8) {
          c.drawRRect(
            RRect.fromRectAndRadius(inner, Radius.circular(inner.height / 2)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = .8
              ..color = _w(.30 * _M.seg(o, .3, .8)),
          );
        }
        if (f.rings > .001) {
          final r = 4.5 * _M.lerp(.4, 1, f.rings);
          for (final x in [rect.left, rect.right]) {
            c.drawCircle(
              Offset(x, p.dy),
              r,
              _fill..color = rgb(0x6E5A78, .9 * f.rings),
            );
            c.drawCircle(
              Offset(x, p.dy),
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2
                ..color = _w(.95 * f.rings),
            );
          }
        }
      }

      // Text, placeholder and the caret.
      var caretX = p.dx;
      if (f.typed > 0) {
        final tp = textPainter(
          _M.sample.substring(0, f.typed),
          typeStyle(17, _white, weight: FontWeight.w600, kerning: -.43),
        );
        if (f.textAlpha > .001) {
          paintGroup(
            c,
            Rect.fromCenter(center: p, width: tp.width + 20, height: 40),
            f.textAlpha,
            () => _putCentered(c, tp, p.dx, p.dy, 6),
          );
        }
        caretX = _M.lerp(p.dx, p.dx + tp.width / 2 + 3, f.textAlpha);
      } else {
        final tp = textPainter(
          _M.placeholder,
          typeStyle(17, _w(.62), weight: FontWeight.w600, kerning: -.43),
        );
        if (f.placeholder > .001) {
          paintGroup(
            c,
            Rect.fromCenter(center: p, width: tp.width + 20, height: 40),
            f.placeholder,
            () => _putCentered(c, tp, p.dx, p.dy, 6),
          );
        }
        caretX = _M.lerp(p.dx, p.dx - tp.width / 2 - 6, f.toPlaceholder);
      }

      final lineA = f.lineAlpha * f.caret;
      if (lineA > .001) {
        final lh = _M.lerp(_M.cardH * _M.centerScale, _M.caretH, f.line);
        final rect = Rect.fromLTWH(
          caretX - _M.caretW / 2,
          p.dy - lh / 2,
          _M.caretW,
          lh,
        );
        final bloom = lineA * (1 - _M.seg(o, 0, .6));
        if (bloom > .001) {
          final centre = Offset(caretX, p.dy);
          c.drawCircle(
            centre,
            34,
            Paint()
              ..shader = ui.Gradient.radial(centre, 34, [
                _w(.30 * bloom),
                _w(0),
              ]),
          );
        }
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              rect.left - 1.5,
              rect.top,
              rect.right + 1.5,
              rect.bottom,
            ),
            const Radius.circular(2),
          ),
          Paint()
            ..color = _w((.95 - .45 * _M.seg(o, .5, 1)) * lineA)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        c.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(_M.caretW / 2)),
          _fill..color = _w(lineA),
        );
      }
    });
  }

  static final _star = Path();

  void _chrome(
    Canvas c,
    OracleFrame f,
    double w,
    double h,
    double top,
    double bottom,
  ) {
    final y = top + 24;
    final white = _w(.95);
    final mark = Rect.fromCircle(center: Offset(w / 2, y), radius: 15);
    c.drawOval(
      mark,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = _w(.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    c.drawOval(
      mark,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = white,
    );
    final x0 = w / 2;
    _star
      ..reset()
      ..moveTo(x0, y - 8)
      ..lineTo(x0 + 1.9, y - 1.9)
      ..lineTo(x0 + 8, y)
      ..lineTo(x0 + 1.9, y + 1.9)
      ..lineTo(x0, y + 8)
      ..lineTo(x0 - 1.9, y + 1.9)
      ..lineTo(x0 - 8, y)
      ..lineTo(x0 - 1.9, y - 1.9)
      ..close();
    c.drawPath(_star, _fill..color = white);
    c.drawCircle(Offset(w / 2 + 8.5, y - 8.5), 1.6, _fill);

    // Info and More.
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..color = _w(.9);
    for (final (i, x) in [(0, w - 66), (1, w - 34)]) {
      c.drawCircle(Offset(x, y), 12, ring);
      _fill.color = white;
      if (i == 0) {
        c.drawCircle(Offset(x, y - 5), 1.1, _fill);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x - .8, y - 2.4, 1.6, 8),
            const Radius.circular(.8),
          ),
          _fill,
        );
      } else {
        for (final dx in const [-5.0, 0.0, 5.0]) {
          c.drawCircle(Offset(x + dx, y), 1.2, _fill);
        }
      }
    }

    // Back arrow (field only).
    if (f.titleField > .001) {
      c.drawPath(
        Path()
          ..moveTo(41, y)
          ..lineTo(23, y)
          ..moveTo(30, y - 7)
          ..lineTo(23, y)
          ..lineTo(30, y + 7),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = _w(.95 * f.titleField),
      );
    }

    // Titles.
    final ty = top + 86;
    final titleStyle = typeStyle(
      20,
      _w(.96),
      weight: FontWeight.w600,
      kerning: -.45,
    );
    if (f.titleGrid > .001) {
      final p = textPainter(_M.titleGrid, titleStyle);
      paintGroup(
        c,
        Rect.fromCenter(center: Offset(w / 2, ty), width: w, height: 60),
        f.titleGrid,
        () => _putCentered(c, p, w / 2, ty + f.titleGridY, 7),
      );
    }
    if (f.titleField > .001) {
      final p = textPainter(_M.titleField, titleStyle);
      paintGroup(
        c,
        Rect.fromCenter(center: Offset(w / 2, ty), width: w, height: 60),
        f.titleField,
        () => _putCentered(c, p, w / 2, ty + f.titleFieldY, 7),
      );
    }

    // ASK FOR ME.
    final askA = f.askAlpha.clamp(0.0, 1.0);
    if (askA > .001) {
      final ay = h - bottom - 44;
      final rect = Rect.fromLTWH(
        w / 2 - _M.askW / 2,
        ay - _M.askH / 2,
        _M.askW,
        _M.askH,
      );
      paintGroup(c, rect.inflate(4), askA, () {
        final shape = RRect.fromRectAndRadius(
          rect,
          const Radius.circular(_M.askH / 2),
        );
        c.drawRRect(shape, _fill..color = _w(.15));
        c.drawRRect(
          shape,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = _w(.20),
        );
        final p = textPainter(
          _M.ask,
          typeStyle(12, _w(.95), weight: FontWeight.w700, kerning: 1.4),
        );
        _putCentered(c, p, w / 2 + .7, ay, 4.3);
        final nudge = 1.6 * math.sin(2 * math.pi * 5 * f.clock / _M.loop);
        final chevron = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = _w(.8);
        for (final s in const [-1.0, 1.0]) {
          final cx = w / 2 + s * (82 - nudge);
          c.drawPath(
            Path()
              ..moveTo(cx + s * 2, ay - 4)
              ..lineTo(cx - s * 2, ay)
              ..lineTo(cx + s * 2, ay + 4),
            chevron,
          );
          c.drawCircle(Offset(w / 2 + s * 64, ay), 1.6, _fill..color = _w(.8));
        }
      });
    }
  }

  @override
  bool shouldRepaint(_OraclePainter old) => old.state != state;
}
