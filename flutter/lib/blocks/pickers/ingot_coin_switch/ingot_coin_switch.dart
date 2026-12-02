import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'driver.dart';
import 'motion.dart';
import 'ring.dart';

typedef _M = IngotCoinSwitchMotion;

/// The Explore screen of an invented investing app ("kesta"): a headline, and in the middle a
/// ring of ten metal ingots (gold, copper, silver, platinum, palladium) standing on edge and
/// leaning outward like a crown, turning slowly, each a 3D body projected with perspective and
/// shaded face by face. Switching to "Stocks" morphs every ingot into a thick frosted coin with an
/// embossed letter, as a wave from the front piece to the sides; switching back undoes it.
/// The 10 s loop rests on ingots, taps "Stocks" at 2.4 s, holds, and taps "Commodities" at 6.4 s.
/// Tap a pill to switch; drag sideways to spin the ring (it keeps the finger's speed and slows
/// down); 2 s after the last touch the ring turns home and the loop restarts. Reduce Motion: the
/// ring stands still and the switch crossfades the shapes and the copy.
class IngotCoinSwitch extends StatefulWidget {
  const IngotCoinSwitch({super.key, this.autoPlay = true, this.previewTime});

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;

  @override
  State<IngotCoinSwitch> createState() => _IngotCoinSwitchState();
}

/// The Swift `IngotCoinSwitchGeo`.
class IngotGeo {
  IngotGeo(this.w, this.h, this.top, this.bottom);
  final double w, h, top, bottom;

  double get cx => w / 2;
  double get ringY => top + 386;
  double get tickerY => top + 562;
  double get toggleY => top + 620;
  double get ctaY => h - math.max(bottom, 16) - 30;
  Rect get stocks => Rect.fromLTWH(cx - 134, toggleY - 22, 108, 44);
  Rect get comm => Rect.fromLTWH(cx - 16, toggleY - 22, 150, 44);

  /// 1 for "Stocks", 0 for "Commodities", null elsewhere.
  int? pill(Offset p) {
    if (stocks.inflateXY(4, 8).contains(p)) return 1;
    if (comm.inflateXY(4, 8).contains(p)) return 0;
    return null;
  }
}

extension on Rect {
  Rect inflateXY(double dx, double dy) =>
      Rect.fromLTRB(left - dx, top - dy, right + dx, bottom + dy);
}

class _IngotCoinSwitchState extends State<IngotCoinSwitch>
    with SingleTickerProviderStateMixin, EngineClock {
  final _driver = IngotCoinSwitchDriver();
  final _frame = IngotFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _IngotPainter(_frame, _repaint);
  IngotGeo? _geo;
  bool _wasAuto = false;
  double _liveUntil = -1;
  int _shownTarget = 0;

  int? _pointer;
  int _grab = 0; // 0 none, 1 pill, 2 spin
  int _pillMode = 0;
  Offset _start = Offset.zero;
  VelocityTracker? _tracker;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (_auto || now < _liveUntil || _driver.dragging);

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void didUpdateWidget(IngotCoinSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void onTick(double now, double dt) => _present();

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.autoFrame(preview % _M.loop, _frame);
    } else {
      if (_auto != _wasAuto) {
        _wasAuto = _auto;
        _driver.reset();
      }
      _driver.frame(now, _frame, auto: _auto, reduced: reducedMotion);
    }
    _repaint.value++;
    if (_driver.target != _shownTarget) {
      _shownTarget = _driver.target;
      if (mounted) setState(() {});
    }
  }

  void _bump() {
    _liveUntil = now + 4;
    wake();
  }

  void _tap(int mode) {
    if (widget.previewTime != null) return;
    if (_driver.tap(mode, now, auto: _auto, reduced: reducedMotion)) {
      HapticFeedback.lightImpact();
    }
    _bump();
    _present();
  }

  void _down(PointerDownEvent e) {
    final g = _geo;
    if (widget.previewTime != null || _pointer != null || g == null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    final mode = g.pill(e.localPosition);
    if (mode != null) {
      _grab = 1;
      _pillMode = mode;
    } else if (!reducedMotion) {
      _grab = 2;
      _tracker = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
      _driver.beginDrag(now, auto: _auto, reduced: reducedMotion);
      _bump();
      _present();
    } else {
      _grab = 0;
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _grab != 2) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    _driver.drag(e.localPosition.dx - _start.dx, now);
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = e.localPosition - _start;
    if (_grab == 1 &&
        e is PointerUpEvent &&
        d.dx.abs() < 12 &&
        d.dy.abs() < 12) {
      _tap(_pillMode);
    } else if (_grab == 2) {
      _tracker?.addPosition(e.timeStamp, e.localPosition);
      final v = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
      _driver.endDrag(v, now);
      _bump();
      _present();
    }
    _grab = 0;
    _tracker = null;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final old = _geo;
        if (old == null ||
            old.w != size.width ||
            old.h != size.height ||
            old.top != insets.top ||
            old.bottom != insets.bottom) {
          _geo = IngotGeo(size.width, size.height, insets.top, insets.bottom);
        }
        _painter.geo = _geo!;
        return Semantics(
          container: true,
          label: 'Explore. Switch between commodities and stocks.',
          value: _shownTarget == 1 ? 'Stocks' : 'Commodities',
          customSemanticsActions: {
            const CustomSemanticsAction(label: 'Show stocks'): () => _tap(1),
            const CustomSemanticsAction(label: 'Show commodities'): () =>
                _tap(0),
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: CustomPaint(painter: _painter, size: Size.infinite),
          ),
        );
      },
    );
  }
}

const _paper = 0xF5F4F1, _ink = 0x16181B, _muted = 0x6F6B65;

/// iOS tracks its system font by size; Flutter does not, so the tracking is added here.
double _sf(double size) => switch (size) {
  >= 28 => .39,
  >= 22 => -.26,
  >= 17 => -.43,
  >= 16 => -.31,
  >= 15 => -.23,
  >= 14 => -.15,
  >= 13 => -.08,
  _ => 0,
};

TextStyle _t(
  double size,
  FontWeight weight,
  int color, [
  double tracking = 0,
]) => TextStyle(
  fontFamily: systemFamily(size),
  fontSize: size,
  fontWeight: weight,
  color: rgb(color),
  letterSpacing: tracking + _sf(size),
);

final _brand = _t(22, FontWeight.w800, _ink, -.6);
final _avatar = _t(13, FontWeight.w600, _ink);
final _explore = _t(12, FontWeight.w600, 0x8B8780, 1.6);
final _headline = _t(31, FontWeight.w700, _ink, -.6);
final _sub = _t(15, FontWeight.w400, _muted);
final _tickName = _t(14, FontWeight.w600, _ink);
final _tickPrice = _t(14, FontWeight.w400, _muted);
final _tickMove = _t(14, FontWeight.w600, 0x2F9E6A);
final _pillDark = _t(16, FontWeight.w600, _ink);
final _pillWhite = _t(16, FontWeight.w600, 0xFFFFFF);
final _ctaLabel = _t(17, FontWeight.w600, 0xFFFFFF);

const _headlines = [
  ['Own real metal,', r'from $1.'],
  ['A slice of 2,000+', 'companies.'],
];
const _sublines = [
  [
    'Gold, silver, copper and more, held in',
    'insured vaults. Capital at risk.',
  ],
  [
    r'Fractional shares from $1 and no fees on',
    'your first 50 trades. Capital at risk.',
  ],
];
const _ctas = ['Explore commodities', 'Explore stocks'];

class _IngotPainter extends CustomPainter {
  _IngotPainter(this.f, Listenable repaint) : super(repaint: repaint);
  final IngotFrame f;
  late IngotGeo geo;
  final _ring = IngotRing();

  final _path = Path();
  final _fill = Paint();
  final _layer = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _floorBig = Paint()
    ..color = const Color(0x21000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  final _floorSmall = Paint()
    ..color = const Color(0x1A000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  final _ctaShadow = Paint()
    ..color = const Color(0x2E000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
  final _matrix = Float64List(16);
  final _capColors = List<Color>.filled(9, const Color(0xFF000000));
  static const _sheenColors = [
    Color(0x24FFFFFF),
    Color(0x00FFFFFF),
    Color(0x12000000),
  ];
  static const _sheenStops = [0.0, .45, 1.0];

  static Color _c(double r, double g, double b) => Color.from(
    alpha: 1,
    red: r.clamp(0.0, 1.0),
    green: g.clamp(0.0, 1.0),
    blue: b.clamp(0.0, 1.0),
  );

  /// Text anchored like SwiftUI's `draw(_:at:anchor:)`: [ax] 0 leading, .5 centre; centred vertically.
  static void _draw(
    Canvas canvas,
    String s,
    TextStyle style,
    double x,
    double y, [
    double ax = .5,
  ]) {
    final p = textPainter(s, style);
    p.paint(canvas, Offset(x - p.width * ax, y - p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = geo;
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_paper));
    _header(canvas, g);
    _copy(canvas, g);
    _floor(canvas, g);
    _ring.build(f, g.cx, g.ringY);
    for (final i in _ring.order) {
      _piece(canvas, _ring.pieces[i]);
    }
    _ticker(canvas, g);
    _toggle(canvas, g);
    _cta(canvas, g);
  }

  void _header(Canvas canvas, IngotGeo g) {
    final y = g.top + 26;
    _draw(canvas, 'kesta', _brand, 24, y, 0);
    final ax = g.w - 41;
    _fill.color = rgb(0xE7E4DE);
    canvas.drawCircle(Offset(ax, y), 17, _fill);
    _draw(canvas, 'AL', _avatar, ax, y);
    _draw(canvas, 'EXPLORE', _explore, g.cx, g.top + 74);
  }

  /// Calls [draw] for each copy layer: (mode, opacity, rise).
  void _layers(void Function(int mode, double alpha, double rise) draw) {
    if (f.copyFrom == f.copyTo) return draw(f.copyTo, 1, 0);
    final out = _M.copyOut(f.copyU), inn = _M.copyIn(f.copyU);
    if (out > .001) draw(f.copyFrom, out, 0);
    if (inn > .001) draw(f.copyTo, inn, 6 * (1 - inn));
  }

  void _copy(Canvas canvas, IngotGeo g) {
    _layers((mode, alpha, rise) {
      paintGroup(canvas, Rect.fromLTWH(0, g.top + 80, g.w, 150), alpha, () {
        final h = _headlines[mode], s = _sublines[mode];
        _draw(canvas, h[0], _headline, g.cx, g.top + 106 + rise);
        _draw(canvas, h[1], _headline, g.cx, g.top + 142 + rise);
        _draw(canvas, s[0], _sub, g.cx, g.top + 184 + rise);
        _draw(canvas, s[1], _sub, g.cx, g.top + 204 + rise);
      });
    });
  }

  void _floor(Canvas canvas, IngotGeo g) {
    final m = _M.meanMorph(f);
    final y = g.ringY + _M.lerp(124, 100, m);
    final w = _M.lerp(310, 340, m);
    canvas
      ..drawOval(Rect.fromLTWH(g.cx - w / 2, y - 16, w, 32), _floorBig)
      ..drawOval(
        Rect.fromLTWH(g.cx - w * .36, y - 5, w * .72, 10),
        _floorSmall,
      );
  }

  void _polygon(Float64List p2, int ring) {
    _path.reset();
    final o = ring * IngotCoinSwitchMotion.k;
    for (var j = 0; j < IngotCoinSwitchMotion.k; j++) {
      final q = (o + j) * 2;
      if (j == 0) {
        _path.moveTo(p2[q], p2[q + 1]);
      } else {
        _path.lineTo(p2[q], p2[q + 1]);
      }
    }
    _path.close();
  }

  void _piece(Canvas canvas, IngotPiece p) {
    final p2 = p.p2;
    _path.reset();
    var l = double.infinity,
        t = double.infinity,
        r = -double.infinity,
        b = -double.infinity;
    for (var i = 0; i < p.hullN; i++) {
      final q = p.hull[i] * 2;
      final x = p2[q], y = p2[q + 1];
      if (i == 0) {
        _path.moveTo(x, y);
      } else {
        _path.lineTo(x, y);
      }
      l = math.min(l, x);
      r = math.max(r, x);
      t = math.min(t, y);
      b = math.max(b, y);
    }
    _path.close();
    final layered = p.opacity < .999;
    if (layered) {
      _layer.color = Color.fromRGBO(0, 0, 0, p.opacity);
      canvas.saveLayer(Rect.fromLTRB(l - 2, t - 2, r + 2, b + 2), _layer);
    }
    _fill
      ..shader = null
      ..color = _c(p.silR, p.silG, p.silB);
    canvas.drawPath(_path, _fill);

    const k = IngotCoinSwitchMotion.k;
    for (var n = 0; n < p.runs; n++) {
      final ring = p.runR[n], j0 = p.runJ0[n], j1 = p.runJ1[n];
      _path.reset();
      for (var j = j0; j <= j1 + 1; j++) {
        final q = (ring * k + j % k) * 2;
        if (j == j0) {
          _path.moveTo(p2[q], p2[q + 1]);
        } else {
          _path.lineTo(p2[q], p2[q + 1]);
        }
      }
      for (var j = j1 + 1; j >= j0; j--) {
        final q = ((ring + 1) * k + j % k) * 2;
        _path.lineTo(p2[q], p2[q + 1]);
      }
      _path.close();
      _fill.color = _c(
        p.runCol[n * 3],
        p.runCol[n * 3 + 1],
        p.runCol[n * 3 + 2],
      );
      canvas.drawPath(_path, _fill);
    }

    final style = p.index % _M.styles;
    for (var c = 0; c < p.capN; c++) {
      final cap = p.caps[c];
      _polygon(p2, cap.ring);
      for (var s = 0; s < 9; s++) {
        _capColors[s] = _c(
          cap.colors[s * 3],
          cap.colors[s * 3 + 1],
          cap.colors[s * 3 + 2],
        );
      }
      _fill
        ..color = const Color(0xFFFFFFFF)
        ..shader = ui.Gradient.linear(
          Offset(cap.fromX, cap.fromY),
          Offset(cap.toX, cap.toY),
          _capColors,
          _M.capStops,
        );
      canvas.drawPath(_path, _fill);
      _fill.shader = ui.Gradient.linear(
        Offset(cap.topX, cap.topY),
        Offset(cap.bottomX, cap.bottomY),
        _sheenColors,
        _sheenStops,
      );
      canvas.drawPath(_path, _fill);
      _fill.shader = null;
      if (cap.ingotAlpha > .01 || cap.coinAlpha > .01) {
        final m = cap.transform;
        _matrix
          ..fillRange(0, 16, 0)
          ..[0] = m[0]
          ..[1] = m[1]
          ..[4] = m[2]
          ..[5] = m[3]
          ..[12] = m[4]
          ..[13] = m[5]
          ..[10] = 1
          ..[15] = 1;
        canvas
          ..save()
          ..transform(_matrix);
        if (cap.ingotAlpha > .01) {
          _mark(
            canvas,
            IngotCoinSwitchArt.ingots[style],
            IngotCoinSwitchArt.ingotSize,
            cap.ingotAlpha,
          );
        }
        if (cap.coinAlpha > .01) {
          _mark(
            canvas,
            IngotCoinSwitchArt.coins[style],
            IngotCoinSwitchArt.coinSize,
            cap.coinAlpha,
          );
        }
        canvas.restore();
      }
    }
    if (layered) canvas.restore();
  }

  void _mark(Canvas canvas, ui.Image image, Size s, double alpha) {
    _image.color = Color.fromRGBO(0, 0, 0, alpha.clamp(0.0, 1.0));
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(-s.width / 2, -s.height / 2, s.width, s.height),
      _image,
    );
  }

  void _ticker(Canvas canvas, IngotGeo g) {
    final y = g.tickerY;
    const w = 214.0;
    final chip = RRect.fromLTRBR(
      g.cx - w / 2,
      y - 16,
      g.cx + w / 2,
      y + 16,
      const Radius.circular(16),
    );
    _fill.color = const Color(0xD9FFFFFF);
    canvas.drawRRect(chip, _fill);
    _stroke
      ..color = rgb(0xE3DFD8)
      ..strokeWidth = 1;
    canvas.drawRRect(chip, _stroke);
    final front = _M.frontIndex(f), alpha = _M.frontAlpha(f);
    if (alpha <= 0) return;
    final style = front % _M.styles;
    final stock = f.m[front] >= .5;
    final hex = stock ? _M.coinHex[style] : _M.ingotHex[style];
    final name = textPainter(
      stock ? _M.tickers[style] : _M.metals[style],
      _tickName,
    );
    final price = textPainter(
      stock ? _M.stockPrices[style] : _M.metalPrices[style],
      _tickPrice,
    );
    final move = textPainter(
      stock ? _M.stockMoves[style] : _M.metalMoves[style],
      _tickMove,
    );
    final total = 8 + 7 + name.width + 9 + price.width + 9 + move.width;
    paintGroup(canvas, chip.outerRect.inflate(4), alpha, () {
      var x = g.cx - total / 2;
      _fill.color = Color.fromARGB(
        255,
        (((hex >> 16) & 255) * .92).round(),
        (((hex >> 8) & 255) * .92).round(),
        ((hex & 255) * .92).round(),
      );
      canvas.drawCircle(Offset(x + 4, y), 4, _fill);
      x += 15;
      name.paint(canvas, Offset(x, y - name.height / 2));
      x += name.width + 9;
      price.paint(canvas, Offset(x, y - price.height / 2));
      x += price.width + 9;
      move.paint(canvas, Offset(x, y - move.height / 2));
    });
  }

  void _toggle(Canvas canvas, IngotGeo g) {
    final stocks = g.stocks, comm = g.comm;
    _stroke
      ..color = rgb(_ink)
      ..strokeWidth = 1.5;
    for (final r in [stocks, comm]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.deflate(.75), const Radius.circular(22)),
        _stroke,
      );
    }
    final x = _M.lerp(comm.left, stocks.left, f.sel);
    final w = _M.lerp(comm.width, stocks.width, f.sel);
    final capsule = RRect.fromLTRBR(
      x,
      stocks.top,
      x + math.max(44, w),
      stocks.top + 44,
      const Radius.circular(22),
    );
    _draw(canvas, 'Stocks', _pillDark, stocks.center.dx, stocks.center.dy);
    _draw(canvas, 'Commodities', _pillDark, comm.center.dx, comm.center.dy);
    _fill.color = rgb(_ink);
    canvas
      ..drawRRect(capsule, _fill)
      ..save()
      ..clipRRect(capsule);
    _draw(canvas, 'Stocks', _pillWhite, stocks.center.dx, stocks.center.dy);
    _draw(canvas, 'Commodities', _pillWhite, comm.center.dx, comm.center.dy);
    canvas.restore();
  }

  void _cta(Canvas canvas, IngotGeo g) {
    final r = Rect.fromLTWH(24, g.ctaY - 28, g.w - 48, 56);
    final pill = RRect.fromRectAndRadius(r, const Radius.circular(28));
    canvas.drawRRect(pill.shift(const Offset(0, 8)), _ctaShadow);
    _fill.color = rgb(_ink);
    canvas.drawRRect(pill, _fill);
    _stroke
      ..color = const Color(0x1FFFFFFF)
      ..strokeWidth = 1;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        r.deflate(.5).shift(const Offset(0, .5)),
        const Radius.circular(28),
      ),
      _stroke,
    );
    _layers((mode, alpha, rise) {
      paintGroup(canvas, r, alpha, () {
        _draw(canvas, _ctas[mode], _ctaLabel, g.cx, g.ctaY + rise);
      });
    });
  }

  @override
  bool shouldRepaint(_IngotPainter old) => false;
}
