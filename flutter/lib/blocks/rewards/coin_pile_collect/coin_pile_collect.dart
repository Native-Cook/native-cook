import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'driver.dart';
import 'motion.dart';

/// The "Today's offers" screen of an invented bank. The teal tile is a live pile of heavy satin coins
/// whose sum is the amount earned: hold Collect to pour them into the button (or tap to collect it
/// all), push them about with a finger. A coin turns in the magenta tile. The pile and the coin are
/// ray-cast per pixel by two fragment shaders; the physics is the reference's fixed 120 Hz step.
class CoinPileCollect extends StatefulWidget {
  const CoinPileCollect({
    super.key,
    this.autoPlay = true,
    this.amountCents = 22034,
    this.previewTime,
  });

  final bool autoPlay;
  final double amountCents;

  /// Freezes the loop at this time (seconds, taken modulo [CoinPileCollectMotion.loop]).
  final double? previewTime;

  @override
  State<CoinPileCollect> createState() => _CoinPileCollectState();
}

/// The 402-wide design fitted to the screen (the reference's stage geometry).
class _Geometry {
  _Geometry(this.width, this.height, double top, double bottom, double dpr) {
    s = math.min(width / 402, math.max(height - top - bottom, 1) / 714);
    ox = (width - 402 * s) / 2;
    oy = top - 62 * s;
    px = 1 / (s * dpr);
  }
  final double width, height;
  late final double s, ox, oy, px;
  double get bottom => (height - oy) / s;
  Rect get tile => Rect.fromLTWH(ox + 204 * s, oy + 250 * s, 174 * s, 340 * s);
  Rect design(double x, double y, double w, double h) =>
      Rect.fromLTWH(ox + x * s, oy + y * s, w * s, h * s);
}

class _CoinPileCollectState extends State<CoinPileCollect>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = CoinPileCollectDriver();
  final _frame = ValueNotifier(0);
  late final _painter = _CoinPileCollectPainter(this, _frame);
  _Geometry? geometry;
  int? _pointer;
  double _reducedUntil = -1;
  bool _empty = false;

  @override
  void initState() {
    super.initState();
    driver.onEmpty = () => setState(() => _empty = true);
    driver.onRefill = () => setState(() => _empty = false);
    _configure();
    if (!CoinPileCollectResources.ready) {
      CoinPileCollectResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  void _configure() {
    driver.reset(
      widget.amountCents,
      autoPlay: widget.autoPlay,
      reduce: reducedMotion,
    );
    _empty = false;
    final t = widget.previewTime;
    if (t != null)
      driver.pin(math.max(0.0, t).remainder(CoinPileCollectMotion.LOOP));
  }

  @override
  void didUpdateWidget(CoinPileCollect old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.amountCents != widget.amountCents ||
        old.previewTime != widget.previewTime) {
      _configure();
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _configure();
    _reducedUntil = -1;
    _frame.value++;
  }

  @override
  bool get moving =>
      widget.previewTime == null && (!reducedMotion || now < _reducedUntil);

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    driver.step(dt);
    _frame.value++;
  }

  @override
  void dispose() {
    _painter.drop();
    _frame.dispose();
    super.dispose();
  }

  /// A finger in the teal tile, in its own design points.
  Offset? _local(Offset p) {
    final g = geometry;
    if (g == null) return null;
    return Offset((p.dx - g.ox) / g.s - 204, (p.dy - g.oy) / g.s - 250);
  }

  void _extendReduced() {
    // 3 × 120 ms fade out, 1.2 s empty, 3 × 120 ms fade in, including two 20 ms end holds.
    if (reducedMotion) _reducedUntil = now + 2.25;
  }

  void _down(PointerDownEvent e) {
    final g = geometry;
    if (g == null ||
        widget.previewTime != null ||
        _pointer != null ||
        !g.tile.contains(e.localPosition))
      return;
    final p = _local(e.localPosition)!;
    _pointer = e.pointer;
    driver.begin(p.dx, p.dy);
    _extendReduced();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = _local(e.localPosition)!;
    driver.move(p.dx, p.dy);
    _extendReduced();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    driver.end();
    wake();
  }

  void _pour() {
    if (_empty || widget.previewTime != null) return;
    driver.pour();
    _extendReduced();
    wake();
  }

  String get _money =>
      '\$${(math.max(widget.amountCents, 0) / 100).toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final g = geometry = _Geometry(
          box.maxWidth,
          box.maxHeight,
          media.padding.top,
          media.padding.bottom,
          media.devicePixelRatio,
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: ClipRect(child: CustomPaint(painter: _painter)),
              ),
              Positioned.fromRect(
                rect: g.design(24, 150, 240, 120),
                child: Semantics(
                  header: true,
                  label: 'Today’s offers',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: g.design(204, 250, 174, 100),
                child: Semantics(
                  label: _empty
                      ? 'Nothing left to collect'
                      : 'You earned $_money in September',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: g.design(228, 518, 150, 60),
                child: Semantics(
                  button: true,
                  enabled: !_empty,
                  label: _empty ? 'Nothing left to collect' : 'Collect $_money',
                  hint:
                      'Hold to pour the coins into the button, or tap to collect everything.',
                  onTap: _empty ? null : _pour,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CoinPileCollectPainter extends CustomPainter {
  _CoinPileCollectPainter(this.state, Listenable frame) : super(repaint: frame);
  final _CoinPileCollectState state;
  final _art = CoinPileCollectArt();
  ui.FragmentShader? _pile, _exchange, _page;
  final _paint = Paint();
  final _layer = Paint();
  final _mask = Paint()..blendMode = BlendMode.dstIn;
  final _pileClip = coinPileCollectSquircle(0, 0, 174, 340, 40);
  final _exchangeClip = coinPileCollectSquircle(0, 0, 172, 162, 36);
  Shader? _fade;
  Rect? _fadeRect;

  void drop() => _art.dispose();

  void _drawPage(Canvas c, Size size) {
    final shader = _page ??= CoinPileCollectResources.page!.fragmentShader();
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height);
    c.drawRect(Offset.zero & size, _paint..shader = shader);
  }

  @override
  void paint(Canvas c, Size size) {
    final g = state.geometry;
    if (g == null) return;
    if (!CoinPileCollectResources.ready) {
      c.drawRect(Offset.zero & size, _paint..color = const Color(0xFF07040C));
      return;
    }
    final d = state.driver;
    _drawPage(c, size);
    c.save();
    c.translate(g.ox, g.oy);
    c.scale(g.s);
    _art.background(c, g.bottom, d.theta);

    // The coin turning in the magenta tile.
    c.save();
    c.translate(24, 478);
    c.clipPath(_exchangeClip);
    final ex = _exchange ??= CoinPileCollectResources.exchange!
        .fragmentShader();
    final sn = math.sin(d.theta), cs = math.cos(d.theta);
    var ax = sn, ay = -cs * math.sin(.16), face = 0.0;
    if (cs * math.cos(.16) < 0) {
      ax = -ax;
      ay = -ay;
      face = 1;
    }
    ex
      ..setFloat(0, g.px)
      ..setFloat(1, ax)
      ..setFloat(2, ay)
      ..setFloat(3, 0)
      ..setFloat(4, face)
      ..setImageSampler(
        0,
        CoinPileCollectResources.atlas!,
        filterQuality: FilterQuality.low,
      );
    c.drawRect(const Rect.fromLTWH(0, 0, 172, 162), _paint..shader = ex);
    _art.exchangeCopy(c);
    c.restore();

    // The pile in the teal tile, then the hopper's glow, copy and pill.
    c.save();
    c.translate(204, 250);
    c.clipPath(_pileClip);
    final pile = _pile ??= CoinPileCollectResources.pile!.fragmentShader();
    pile.setFloat(0, g.px);
    coinPileCollectPack(d.a, (i, v) => pile.setFloat(1 + i, v));
    pile.setImageSampler(
      0,
      CoinPileCollectResources.atlas!,
      filterQuality: FilterQuality.low,
    );
    c.drawRect(const Rect.fromLTWH(0, 0, 174, 340), _paint..shader = pile);
    _art.hopper(c, d.a.values);
    c.restore();
    c.restore();

    // The page again over the bottom edge, fading in, so the tall navy tile sinks into it.
    final copyBottom = g.oy + (664 + 6 + 34 * .708 + 2 * 36 + 8) * g.s;
    final fadeH = math.max(16 * g.s, math.min(96 * g.s, g.height - copyBottom));
    final rect = Rect.fromLTWH(0, g.height - fadeH, g.width, fadeH);
    if (_fadeRect != rect) {
      _fadeRect = rect;
      _fade = ui.Gradient.linear(
        rect.topLeft,
        rect.bottomLeft,
        const [
          Color.fromRGBO(255, 255, 255, 0),
          Color.fromRGBO(255, 255, 255, .72),
          Color(0xFFFFFFFF),
        ],
        const [0, .55, 1],
      );
    }
    c.saveLayer(rect, _layer);
    c.save();
    c.clipRect(rect);
    _drawPage(c, size);
    c.restore();
    c.drawRect(rect, _mask..shader = _fade);
    c.restore();
  }

  @override
  bool shouldRepaint(_CoinPileCollectPainter old) => false;
}
