import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart';

typedef _M = SapphireWatchCrownMotion;
typedef _L = SapphireWatchCrownLayout;

/// The watch shader (a ray-marched case, dial and movement), loaded once.
abstract final class SapphireWatchCrownResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    try {
      program = await ui.FragmentProgram.fromAsset(
        'lib/blocks/details/sapphire_watch_crown/watch.frag',
      );
    } catch (_) {
      program = null; // a flat case and dial stand in
    }
  }
}

/// A watch store page: wind the crown to set the hands, swipe the watch to turn it over and see the
/// movement run behind sapphire, pick a case metal. Full screen; reads the safe-area insets.
class SapphireWatchCrown extends StatefulWidget {
  const SapphireWatchCrown({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.title = 'Store Online',
    this.subtitle = 'Easy Shopping',
    this.maker = 'Maison Aurel',
    this.origin = '(Swiss Made)',
    this.rating = '7.9/10',
    this.price = r'$ 450.23',
    this.buyLabel = 'Buy Online',
    this.onBack,
    this.onCart,
    this.onBuy,
    this.onMetal,
    this.onSize,
  });

  /// Plays the 10 s film: wind, turn over and back, recast in yellow gold and back.
  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [SapphireWatchCrownMotion.loop]).
  final double? previewTime;
  final String title, subtitle, maker, origin, rating, price, buyLabel;
  final VoidCallback? onBack, onCart, onBuy;
  final ValueChanged<int>? onMetal, onSize;

  static const metalNames = ['Black', 'Rose gold', 'Yellow gold', 'White gold'];
  static const metalHex = [0x2E2E31, 0xB9977D, 0xE8B33D, 0xF4F4F2];
  static const sizeNames = ['11.5', '12.3', '13.6', '14.79'];

  @override
  State<SapphireWatchCrown> createState() => SapphireWatchCrownState();
}

enum _Target { none, watch, crown, back, cart, buy, swatch, size }

class SapphireWatchCrownState extends State<SapphireWatchCrown>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late SapphireWatchCrownDriver driver = _driver();
  final _preview = SapphireWatchCrownFrame();
  int sizeAt = 1;

  // Presses on Back, Cart and Buy (0, 1, 2): .15 s on (0.23, 1, 0.32, 1), as SwiftUI animates them.
  final _pressFrom = [0.0, 0.0, 0.0];
  final _pressTo = [0.0, 0.0, 0.0];
  final _pressStart = [0.0, 0.0, 0.0];

  _L? layout;
  int? _pointer;
  _Target _target = _Target.none;
  int _index = 0;
  Offset _down = Offset.zero;
  bool _winding = false;
  VelocityTracker? _velocity;

  SapphireWatchCrownDriver _driver() => SapphireWatchCrownDriver(
    auto: widget.autoPlay,
    reduced: reducedMotion,
    buzz: (kind) => switch (kind) {
      0 => HapticFeedback.lightImpact(),
      1 => HapticFeedback.mediumImpact(),
      _ => HapticFeedback.selectionClick(),
    },
  );

  /// The frame on screen and the movement's clock.
  (SapphireWatchCrownFrame, double) get shown {
    final t = widget.previewTime;
    if (t == null) return (driver.frame, driver.time);
    final lt = _M.modulo(t, _M.loop);
    return (_M.frameAt(lt, _preview), lt);
  }

  double press(int i) {
    final p = clamp01((now - _pressStart[i]) / .15);
    return _pressFrom[i] +
        (_pressTo[i] - _pressFrom[i]) * easeOutStrong.transform(p);
  }

  @override
  void initState() {
    super.initState();
    if (!SapphireWatchCrownResources.ready) {
      SapphireWatchCrownResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _page = null;
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _page?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SapphireWatchCrown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) driver = _driver();
    _page = null;
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    driver = _driver();
    _repaint.value++;
  }

  bool get _pressing {
    for (var i = 0; i < 3; i++) {
      if (now - _pressStart[i] < .15) return true;
    }
    return false;
  }

  @override
  bool get moving => widget.previewTime == null && (driver.moving || _pressing);

  @override
  void onTick(double now, double dt) {
    driver.step(dt);
    _repaint.value++;
  }

  // The static page, recorded once per layout.
  ui.Picture? _page;
  _L? _pageLayout;
  double _pageDpr = 0;

  ui.Picture page(_L l, double dpr) {
    if (_page != null && _pageLayout == l && _pageDpr == dpr) return _page!;
    _page?.dispose();
    _pageLayout = l;
    _pageDpr = dpr;
    final recorder = ui.PictureRecorder();
    _paintPage(Canvas(recorder), l, dpr);
    return _page = recorder.endRecording();
  }

  void _paintPage(Canvas c, _L l, double dpr) {
    final w = widget;
    c.drawRect(Offset.zero & Size(l.w, l.h), Paint()..color = rgb(0x050505));
    final center = Offset(l.cx, l.y(355));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    c.drawCircle(center, 175 * l.sx, ring..color = rgb(0x1A1A1C));
    c.drawCircle(center, 146 * l.sx, ring..color = rgb(0x111113));
    final r = 128 * l.sx;
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          center + const Offset(-30, -40),
          r * 1.3,
          [rgb(0x2A2A2E), rgb(0x141416)],
        ),
    );
    text(c, w.title, 118 * l.sx, l.y(77) - 13, 'SemiBold', 17);
    text(c, w.subtitle, 118 * l.sx, l.y(112) - 9, 'Regular', 12, .45);
    final name = text(c, w.maker, 26 * l.sx, l.y(580) - 15, 'SemiBold', 19);
    final nameWidth = (name.width * dpr).ceil() / dpr;
    // Swift lines the small type up on the name's ascender: Poppins' ascender is 1.05 em.
    text(
      c,
      w.origin,
      26 * l.sx + nameWidth + 8,
      l.y(580) - 15 + 1.05 * (19 - 11),
      'Regular',
      11,
      .32,
    );
    text(c, w.rating, 376 * l.sx, l.y(580) - 14, 'Medium', 17, 1, true);
    final hair = Paint()..color = rgb(0xFFFFFF, .1);
    c.drawRect(Rect.fromLTWH(26, l.y(612), l.w - 52, 1 / dpr), hair);
    c.drawRect(
      Rect.fromLTWH(213 * l.sx, l.y(612) + 8, 1 / dpr, l.y(720) - l.y(612) - 8),
      hair,
    );
    text(c, 'Color', 26 * l.sx, l.y(640) - 10, 'Regular', 13, .45);
    text(c, 'Sizing', 228 * l.sx, l.y(640) - 10, 'Regular', 13, .45);
  }

  static TextStyle style(String weight, double size, Color color) =>
      typeStyle(size, color, family: 'SapphireWatchCrownPoppins$weight');

  static TextPainter text(
    Canvas c,
    String s,
    double x,
    double y,
    String weight,
    double size, [
    double alpha = 1,
    bool right = false,
  ]) {
    final p = textPainter(s, style(weight, size, rgb(0xFFFFFF, alpha)));
    p.paint(c, Offset(right ? x - p.width : x, y));
    return p;
  }

  // ---------------------------------------------------------------- touches

  Rect _backRect(_L l) => Rect.fromLTWH(26 * l.sx, l.y(62), 68, 68 * l.k);
  Rect _cartRect(_L l) => Rect.fromLTWH(307 * l.sx, l.y(62), 68, 68 * l.k);
  Rect _buyRect(_L l) =>
      Rect.fromLTWH(175 * l.sx, l.y(768), 201 * l.sx, 72 * l.k);
  Rect swatchRect(_L l, int i) => Rect.fromCenter(
    center: Offset(_L.swatches[i] * l.sx, l.y(683)),
    width: 40,
    height: 40,
  );
  Rect sizeRect(_L l, int i) => Rect.fromCenter(
    center: Offset(_L.sizes[i] * l.sx, l.y(683)),
    width: 44,
    height: 40,
  );

  (_Target, int) _hit(_L l, Offset p) {
    if (_backRect(l).contains(p)) return (_Target.back, 0);
    if (_cartRect(l).contains(p)) return (_Target.cart, 1);
    if (_buyRect(l).contains(p)) return (_Target.buy, 2);
    for (var i = 0; i < 4; i++) {
      if (swatchRect(l, i).contains(p)) return (_Target.swatch, i);
      if (sizeRect(l, i).contains(p)) return (_Target.size, i);
    }
    if ((p - Offset(l.crownX, l.crownY)).distance <= 30)
      return (_Target.crown, 0);
    if ((p - Offset(l.cx, l.cy)).distance <= l.r * 1.2)
      return (_Target.watch, 0);
    return (_Target.none, 0);
  }

  void _setPress(int i, bool on) {
    final to = on ? 1.0 : 0.0;
    if (_pressTo[i] == to) return;
    _pressFrom[i] = press(i);
    _pressTo[i] = to;
    _pressStart[i] = now;
    wake();
    _repaint.value++;
  }

  void _onDown(PointerDownEvent e) {
    final l = layout;
    if (_pointer != null || l == null || widget.previewTime != null) return;
    final (target, index) = _hit(l, e.localPosition);
    if (target == _Target.none) return;
    _pointer = e.pointer;
    _target = target;
    _index = index;
    _down = e.localPosition;
    _winding = false;
    switch (target) {
      case _Target.watch:
        driver.takeOver();
        _velocity = VelocityTracker.withKind(e.kind)
          ..addPosition(e.timeStamp, e.localPosition);
      case _Target.crown:
        driver.takeOver();
      case _Target.back || _Target.cart || _Target.buy:
        _setPress(index, true);
      default:
    }
    wake();
    _repaint.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _down;
    switch (_target) {
      case _Target.watch:
        _velocity?.addPosition(e.timeStamp, e.localPosition);
      case _Target.crown:
        if (!_winding && d.distance >= 2) {
          _winding = true;
          driver.windStart();
        }
        if (_winding) driver.wind(d.dx, d.dy);
        _repaint.value++;
      case _Target.back || _Target.cart || _Target.buy:
        final l = layout!;
        final rect = _index == 0
            ? _backRect(l)
            : (_index == 1 ? _cartRect(l) : _buyRect(l));
        _setPress(_index, rect.inflate(16).contains(e.localPosition));
      default:
    }
  }

  void _onUp(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final l = layout!;
    final p = e.localPosition;
    switch (_target) {
      case _Target.watch:
        final d = p - _down;
        final vx = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
        if (!cancel && (d.dx.abs() > 40 || vx.abs() > 500)) {
          driver.turnOver(driver.frame.flip > .5 ? 0 : 1);
        }
        driver.end();
        _velocity = null;
      case _Target.crown:
        driver.end();
      case _Target.back || _Target.cart || _Target.buy:
        final inside = !cancel && _pressTo[_index] == 1;
        _setPress(_index, false);
        if (inside)
          [widget.onBack, widget.onCart, widget.onBuy][_index]?.call();
      case _Target.swatch:
        if (!cancel && swatchRect(l, _index).inflate(16).contains(p))
          selectMetal(_index);
      case _Target.size:
        if (!cancel && sizeRect(l, _index).inflate(16).contains(p))
          selectSize(_index);
      case _Target.none:
    }
    _target = _Target.none;
    wake();
    _repaint.value++;
  }

  void selectMetal(int i) {
    driver.pick(i);
    widget.onMetal?.call(i);
    wake();
    _repaint.value++;
  }

  void selectSize(int i) {
    setState(() => sizeAt = i);
    widget.onSize?.call(i);
    _repaint.value++;
  }

  void turnWatch() {
    driver.flip();
    wake();
    _repaint.value++;
  }

  void adjustCrown(bool increment) {
    driver.adjust(increment);
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: rgb(0x050505),
      child: LayoutBuilder(
        builder: (context, box) {
          final l = layout = _L(
            box.maxWidth,
            box.maxHeight,
            insets.top,
            insets.bottom,
          );
          final pinned = widget.previewTime != null;
          final f = shown.$1;
          Widget node(Rect r, Widget child) =>
              Positioned.fromRect(rect: r, child: child);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: (e) => _onUp(e, cancel: true),
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Painter(this, l, dpr)),
                  ),
                ),
                if (!pinned) ...[
                  node(
                    Rect.fromCircle(
                      center: Offset(l.cx, l.cy),
                      radius: l.r * 1.2,
                    ),
                    Semantics(
                      button: true,
                      label: f.flip > .5
                          ? 'The watch from behind, its movement running'
                          : 'The watch. Swipe to turn it over',
                      onTap: turnWatch,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  node(
                    Rect.fromCircle(
                      center: Offset(l.crownX, l.crownY),
                      radius: 30,
                    ),
                    Semantics(
                      label: 'Crown. Slide along it to set the time',
                      onIncrease: () => adjustCrown(true),
                      onDecrease: () => adjustCrown(false),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  node(
                    _backRect(l),
                    Semantics(
                      button: true,
                      label: 'Back',
                      onTap: widget.onBack,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  node(
                    _cartRect(l),
                    Semantics(
                      button: true,
                      label: 'Cart, 1 item',
                      onTap: widget.onCart,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  for (var i = 0; i < 4; i++) ...[
                    node(
                      swatchRect(l, i),
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        selected: f.selectedMetal == i,
                        label: SapphireWatchCrown.metalNames[i],
                        onTap: () => selectMetal(i),
                        child: const SizedBox.expand(),
                      ),
                    ),
                    node(
                      sizeRect(l, i),
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        selected: sizeAt == i,
                        label: '${SapphireWatchCrown.sizeNames[i]} millimetres',
                        onTap: () => selectSize(i),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                  node(
                    _buyRect(l),
                    Semantics(
                      button: true,
                      label: widget.buyLabel,
                      onTap: widget.onBuy,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

final _back = Path()
  ..moveTo(8.5, 1.5)
  ..lineTo(1.5, 9)
  ..lineTo(8.5, 16.5);
final _cart = Path()
  ..moveTo(1.5, 3)
  ..lineTo(5, 3)
  ..lineTo(7.5, 15)
  ..lineTo(19, 15)
  ..lineTo(21.5, 7)
  ..lineTo(6.2, 7);
final Path _arrows = () {
  Path chevron(List<double> p, double cx, double cy, double degrees) {
    final path = Path()
      ..moveTo(p[0], p[1])
      ..lineTo(p[2], p[3])
      ..lineTo(p[4], p[5]);
    final m = Matrix4.identity()
      ..translateByDouble(cx, cy, 0, 1)
      ..rotateZ(degrees * math.pi / 180)
      ..translateByDouble(-cx, -cy, 0, 1);
    return path.transform(m.storage);
  }

  return Path()
    ..addPath(chevron([109, 10, 101, 14, 109, 18], 109, 10, -20), Offset.zero)
    ..addPath(
      chevron([347, 109, 351, 102, 355, 109], 351, 109, -15),
      Offset.zero,
    );
}();

class _Painter extends CustomPainter {
  _Painter(this.s, this.l, this.dpr) : super(repaint: s._repaint);
  final SapphireWatchCrownState s;
  final SapphireWatchCrownLayout l;
  final double dpr;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static ui.FragmentShader? _shader;

  @override
  void paint(Canvas canvas, Size size) {
    final (f, time) = s.shown;
    canvas.drawPicture(s.page(l, dpr));

    // The two turn arrows on the disc, turning with the watch.
    canvas.save();
    canvas.translate(l.cx, l.y(355));
    canvas.rotate(f.flip * math.pi);
    canvas.scale(l.sx);
    canvas.translate(-175, -175);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 350, 350));
    canvas.drawPath(
      _arrows,
      _stroke
        ..color = rgb(0xFFFFFF, .7)
        ..strokeWidth = 1.4,
    );
    canvas.restore();

    final program = SapphireWatchCrownResources.program;
    if (program != null) {
      final sh = _shader ??= program.fragmentShader();
      sh
        ..setFloat(0, l.cx)
        ..setFloat(1, l.cy)
        ..setFloat(2, l.r)
        ..setFloat(3, f.flip)
        ..setFloat(4, _M.modulo(f.hours, 12))
        ..setFloat(5, f.crown)
        ..setFloat(6, f.metalFrom.toDouble())
        ..setFloat(7, f.metalTo.toDouble())
        ..setFloat(8, f.metalK)
        ..setFloat(9, time)
        ..setFloat(10, 0)
        ..setFloat(11, 0);
      final reach = 230 * l.r / 84;
      canvas.drawRect(
        Rect.fromCircle(center: Offset(l.cx, l.cy), radius: reach),
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = sh,
      );
      _fill.shader = null;
    } else {
      canvas.drawCircle(
        Offset(l.cx, l.cy),
        l.r,
        _fill..color = rgb(SapphireWatchCrown.metalHex[f.selectedMetal]),
      );
      canvas.drawCircle(
        Offset(l.cx, l.cy),
        l.r - 8,
        _fill..color = rgb(0xEEEDEA),
      );
    }

    // Back and Cart.
    for (var i = 0; i < 2; i++) {
      final r = i == 0 ? s._backRect(l) : s._cartRect(l);
      _pressed(canvas, r, s.press(i), .96, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(16)),
          _fill..color = rgb(0x1C1C1E),
        );
        canvas.save();
        canvas.translate(
          r.left + (68 - (i == 0 ? 10 : 26)) / 2,
          r.top + (r.height - (i == 0 ? 18 : 24)) / 2,
        );
        canvas.drawPath(
          i == 0 ? _back : _cart,
          _stroke
            ..color = const Color(0xFFFFFFFF)
            ..strokeWidth = i == 0 ? 1.8 : 1.7,
        );
        if (i == 1) {
          _fill.color = const Color(0xFFFFFFFF);
          canvas.drawCircle(const Offset(9, 19.5), 1.6, _fill);
          canvas.drawCircle(const Offset(17.5, 19.5), 1.6, _fill);
          canvas.drawCircle(
            const Offset(21, 4),
            3.8,
            _fill..color = rgb(0xE6B76B),
          );
        }
        canvas.restore();
      });
    }

    // Swatches and sizes.
    for (var i = 0; i < 4; i++) {
      final c = s.swatchRect(l, i).center;
      final on = f.selectedMetal == i;
      if (on) {
        canvas.drawCircle(
          c,
          17.4,
          _stroke
            ..color = rgb(0xFFFFFF, .75)
            ..strokeWidth = 1.2,
        );
      }
      canvas.drawCircle(
        c,
        on ? 13 : 9,
        _fill..color = rgb(SapphireWatchCrown.metalHex[i]),
      );
      final picked = s.sizeAt == i;
      final p = textPainter(
        SapphireWatchCrown.sizeNames[i],
        SapphireWatchCrownState.style(
          picked ? 'SemiBold' : 'Regular',
          picked ? 13 : 11.5,
          rgb(0xFFFFFF, picked ? 1 : .32),
        ),
      );
      final sc = s.sizeRect(l, i).center;
      p.paint(
        canvas,
        Offset(
          sc.dx - p.width / 2 - 1 / dpr,
          sc.dy - p.height / 2 - (picked ? 1 / dpr : 0),
        ),
      );
    }

    // The price pill and Buy Online over its right end (no shine on it).
    final pill = Rect.fromLTWH(26 * l.sx, l.y(768), 350 * l.sx, 72 * l.k);
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(30)),
      _fill..color = rgb(0x1C1C1E),
    );
    _centered(
      canvas,
      s.widget.price,
      Rect.fromLTWH(pill.left, pill.top, 149 * l.sx, pill.height),
      'Regular',
      15,
      rgb(0xFFFFFF),
    );
    final buy = s._buyRect(l);
    _pressed(canvas, buy, s.press(2), .97, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(buy, const Radius.circular(30)),
        _fill..color = rgb(0xFFC56E),
      );
      _centered(canvas, s.widget.buyLabel, buy, 'SemiBold', 16, rgb(0x111111));
    });

    // The demo's finger.
    if (f.finger > 0) {
      final (x, y) = l.finger(f);
      final scale = 1 - .12 * f.press;
      final line = (1.5 * dpr).round() / dpr;
      _fill.color = rgb(0xFFFFFF, .1 * f.finger);
      canvas.drawCircle(Offset(x, y), 22 * scale, _fill);
      canvas.drawCircle(
        Offset(x, y),
        (22 - line / 2) * scale,
        _stroke
          ..color = rgb(0xFFFFFF, .6 * f.finger)
          ..strokeWidth = line * scale,
      );
    }
  }

  void _pressed(
    Canvas canvas,
    Rect r,
    double amount,
    double scale,
    void Function() draw,
  ) {
    if (amount <= 0) return draw();
    if (s.reducedMotion) {
      paintGroup(canvas, r, 1 - .28 * amount, draw);
    } else {
      paintAbout(canvas, r.center, draw, scale: 1 - (1 - scale) * amount);
    }
  }

  void _centered(
    Canvas canvas,
    String text,
    Rect r,
    String weight,
    double size,
    Color color,
  ) {
    final p = textPainter(
      text,
      SapphireWatchCrownState.style(weight, size, color),
    );
    p.paint(canvas, r.center - Offset(p.width / 2, p.height / 2));
  }

  @override
  bool shouldRepaint(_Painter old) =>
      old.s != s || old.l != l || old.dpr != dpr;
}
