import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = QuestMapUnrollMotion;

const _titan = 'QuestMapUnrollTitanOneRegular';
const _black = 'QuestMapUnrollNunitoBlack';
const _extra = 'QuestMapUnrollNunitoExtraBold';
const _icons = 'QuestMapUnrollIonicons';

/// The map page and its rolled paper edge, decoded once.
abstract final class QuestMapUnrollResources {
  static ui.Image? page, edge;
  static Future<void>? _loading;

  static bool get ready => page != null && edge != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    page = await _image('map-page.webp');
    edge = await _image('paper-edge.png');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/maps/quest_map_unroll/assets/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

/// A game's level map rolled up like a scroll under its header. Drag down (or tap) and it unrolls
/// over the board, each level badge popping up as the paper edge passes it; tap a level and a wisp
/// of light flies there along the path, then a card names the level. Drag up to roll it away. With
/// [autoPlay]: unroll, fly to the next level, show its card, roll up, every 9 s.
class QuestMapUnroll extends StatefulWidget {
  const QuestMapUnroll({super.key, this.autoPlay = true, this.previewTime});

  static const loop = _M.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<QuestMapUnroll> createState() => _QuestMapUnrollState();
}

class _QuestMapUnrollState extends State<QuestMapUnroll>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final f = QuestMapUnrollFrame();
  late final _painter = _Painter(this, _frame);
  QuestMapUnrollGeometry? g;

  // The clock of the source: wall time drives autoplay; only the spring integrator clamps at 50 ms.
  bool running = false;
  int pressed = -1;
  double _wall = 0;
  double _u = 0, _v = 0, _target = 0, _u0 = 0;
  bool _dragging = false;
  double _wisp = _M.current, _wispTo = _M.current;
  double _lastTouch = -100;
  bool _scripted = false;
  double _loopT = 0, _cardT = -10;

  // Touch.
  int? _pointer, _shopPointer;
  Offset _downAt = Offset.zero;
  double _downTime = 0, _activation = 0;
  bool _panning = false, _tapCancelled = false;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving => widget.previewTime == null && (_auto || running);

  @override
  void initState() {
    super.initState();
    if (!QuestMapUnrollResources.ready) {
      QuestMapUnrollResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _present(0);
  }

  void _fontsChanged() {
    _painter.dropChrome();
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    running = true;
    _present(0);
  }

  @override
  void didUpdateWidget(QuestMapUnroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    running = true;
    _present(0);
    wake();
  }

  @override
  void onTick(double now, double dt) => _present(dt);

  void _present(double dt) {
    final pinned = widget.previewTime;
    if (pinned != null) {
      _M.at(pinned, f);
      _frame.value++;
      return;
    }
    final wall = math.min(.5, math.max(0.0, dt));
    _wall += wall;
    final step = math.min(wall, .05);
    if (_auto &&
        !_dragging &&
        _wall - _lastTouch > 3.5 &&
        (_scripted || (_u < .001 && _target == 0 && _wisp == _M.current))) {
      if (!_scripted) {
        _scripted = true;
        _loopT = 0;
      }
      _loopT = (_loopT + wall) % _M.loop;
      _M.at(_loopT, f);
      _u = f.u;
      _target = f.u > .5 ? 1 : 0;
      _wisp = _wispTo = f.wisp;
      f.t = _wall;
      _frame.value++;
      return;
    }
    _scripted = false;
    if (!_dragging) {
      final k = reducedMotion ? 400.0 : 70.0;
      final c = 2 * .95 * math.sqrt(k);
      _v += (k * (_target - _u) - c * _v) * step;
      _u = _M.clamp(_u + _v * step);
    }
    if (_wisp != _wispTo) {
      final dir = _wispTo > _wisp ? 1.0 : -1.0;
      _wisp += dir * step * (reducedMotion ? 20 : 1.1);
      if ((dir > 0 && _wisp >= _wispTo) || (dir < 0 && _wisp <= _wispTo)) {
        _wisp = _wispTo;
        _cardT = _wall;
        HapticFeedback.lightImpact();
      }
    }
    final cu = _wall - _cardT;
    final card = cu >= 0 && cu < 2.2
        ? _M.smoother(cu / .35) * (1 - _M.smoother((cu - 1.8) / .4))
        : 0.0;
    f
      ..u = _u
      ..wisp = _wisp
      ..t = _wall
      ..card = card
      ..level = _wispTo.round();
    final still =
        !_dragging &&
        _v.abs() < 1e-6 &&
        (_u - _target).abs() < 1e-6 &&
        _wisp == _wispTo &&
        card == 0 &&
        (reducedMotion || _u < .001);
    if (still) running = false;
    _frame.value++;
  }

  Rect get _touchRect {
    final r = g!.rect;
    return Rect.fromLTWH(r.left, r.top - 20, r.width, r.height + 40);
  }

  void _down(PointerDownEvent e) {
    final geometry = g;
    if (widget.previewTime != null || geometry == null) return;
    final p = e.localPosition;
    for (var i = 0; i < 4; i++) {
      if (_painter.shopRect(geometry, i).contains(p) && _shopPointer == null) {
        _shopPointer = e.pointer;
        pressed = i;
        _frame.value++;
        return;
      }
    }
    if (_pointer != null || !_touchRect.contains(p)) return;
    _pointer = e.pointer;
    _downAt = p;
    _downTime = _wall;
    _panning = false;
    _tapCancelled = false;
    _velocity.addPosition(e.timeStamp, p);
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    _velocity.addPosition(e.timeStamp, p);
    if (!_touchRect.contains(p)) _tapCancelled = true;
    final dy = p.dy - _downAt.dy;
    if (!_panning) {
      if (dy.abs() <= 10) return;
      // The recogniser resets its translation where it activates.
      _panning = true;
      _tapCancelled = true;
      _activation = dy;
      _dragging = true;
      _scripted = false;
      _u0 = _u;
    }
    _u = _M.clamp(_u0 + (dy - _activation) / g!.rect.height);
    _lastTouch = _wall;
    running = true;
    wake();
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer == _shopPointer) {
      _shopPointer = null;
      pressed = -1;
      _frame.value++;
      return;
    }
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_panning) {
      _panning = false;
      _dragging = false;
      final velocity = _velocity.getVelocity().pixelsPerSecond.dy;
      _target = velocity > 500
          ? 1
          : velocity < -500
          ? 0
          : _u > .5
          ? 1
          : 0;
      _v = velocity / g!.rect.height;
      _lastTouch = _wall;
      HapticFeedback.selectionClick();
      running = true;
      wake();
      return;
    }
    if (e is PointerUpEvent &&
        !_tapCancelled &&
        _wall - _downTime <= .5 &&
        _touchRect.contains(e.localPosition)) {
      _tap(e.localPosition);
    }
  }

  void _tap(Offset p) {
    _lastTouch = _wall;
    _scripted = false;
    if (_u < .9) {
      _target = 1;
    } else {
      final nodes = g!.nodes;
      for (var i = 0; i < nodes.length; i++) {
        if ((p - nodes[i]).distance < 34) {
          _wispTo = i.toDouble();
          HapticFeedback.selectionClick();
        }
      }
    }
    running = true;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.dropChrome();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x7A2E4A),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final old = g;
          if (old == null || !old.sameAs(size, insets.top, insets.bottom)) {
            g = QuestMapUnrollGeometry(size, insets.top, insets.bottom);
          }
          final geometry = g!;
          final level = math.max(0, math.min(5, f.level));
          final stars = _M.stars[level];
          final cardTop = size.height - geometry.bottom - 172;
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned.fromRect(
                rect: _touchRect,
                child: Semantics(
                  container: true,
                  label: 'Quest map',
                  hint: 'Double tap to unroll the map; drag up to roll it away',
                  onTap: widget.previewTime == null
                      ? () => _tap(geometry.rect.topLeft)
                      : null,
                ),
              ),
              Positioned(
                left: 20,
                top: cardTop,
                width: size.width - 40,
                height: 76,
                child: Semantics(
                  container: true,
                  label: f.card > .001
                      ? '${level + 1}. ${_M.names[level]}. ${stars > 0 ? '$stars of 3 stars' : 'New level · 4 spells to learn'}'
                      : null,
                ),
              ),
              Positioned(
                left: 16,
                top: geometry.top + 18,
                width: 44,
                height: 44,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Back',
                  onTap: () {},
                ),
              ),
              Positioned(
                left: size.width - 60,
                top: geometry.top + 18,
                width: 44,
                height: 44,
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Settings',
                  onTap: () {},
                ),
              ),
              Positioned(
                left: (size.width - 210) / 2,
                top: geometry.top + 18,
                width: 210,
                height: 44,
                child: Semantics(container: true, label: 'Magic power 334'),
              ),
              for (var i = 0; i < 4; i++)
                Positioned.fromRect(
                  rect: _painter.shopRect(geometry, i),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: const [
                      'Daily puzzle',
                      'Gift bag',
                      'Free hints',
                      'Hint shop',
                    ][i],
                    onTap: () {},
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

TextStyle _style(
  String family,
  double size,
  int color, [
  double tracking = 0,
]) => TextStyle(
  fontFamily: family,
  fontSize: size,
  color: rgb(color),
  letterSpacing: tracking,
);

TextPainter _label(
  String text,
  String family,
  double size,
  int color, [
  double tracking = 0,
]) => textPainter(text, _style(family, size, color, tracking));

/// Text whose top-left is at (x, y) (UIKit `draw(at:)`), or centred on x.
void _drawLabel(
  Canvas c,
  TextPainter p,
  double x,
  double y, {
  bool centered = false,
}) => p.paint(c, Offset(x - (centered ? p.width / 2 : 0), y));

/// Text centred on (x, centreY).
void _drawIcon(Canvas c, TextPainter p, double x, double cy) =>
    _drawLabel(c, p, x, cy - p.height / 2, centered: true);

TextPainter _icon(int code, double size, int color) =>
    _label(String.fromCharCode(code), _icons, size, color);

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final _QuestMapUnrollState s;

  double? _chromeWidth;
  ui.Picture? _header;
  final _shop = <ui.Picture>[];
  final _cards = <ui.Picture>[];
  double shopHeight = 0;

  static final _fill = Paint();
  static final _glow = Paint()
    ..color = rgb(0xFFE38A, .5)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
  static final _star = () {
    final path = Path();
    for (var q = 0; q < 10; q++) {
      final a = -math.pi / 2 + q * math.pi / 5;
      final r = q.isOdd ? 3.0 : 7.0;
      q == 0
          ? path.moveTo(math.cos(a) * r, math.sin(a) * r)
          : path.lineTo(math.cos(a) * r, math.sin(a) * r);
    }
    return path..close();
  }();

  void dropChrome() {
    _header?.dispose();
    _header = null;
    for (final p in [..._shop, ..._cards]) {
      p.dispose();
    }
    _shop.clear();
    _cards.clear();
    _chromeWidth = null;
  }

  double _shopHeight() =>
      56 + _label('Daily puzzle', _black, 11, 0xFFE3EC).height;

  Rect shopRect(QuestMapUnrollGeometry g, int i) {
    final h = _shopHeight();
    return Rect.fromLTWH(
      16 + i * (g.size.width - 114) / 3,
      g.size.height - g.bottom - 14 - h,
      82,
      h,
    );
  }

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  static void _bottomBorder(Canvas c, Rect box, double radius, Color color) {
    final shape = RRect.fromRectAndRadius(box, Radius.circular(radius));
    c
      ..save()
      ..clipRRect(shape)
      ..drawRect(
        Rect.fromLTWH(box.left, box.bottom - 3, box.width, 3),
        _fill..color = color,
      )
      ..restore();
  }

  static void _round(
    Canvas c,
    Rect box,
    double radius,
    int color, [
    int? border,
  ]) {
    c.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(radius)),
      _fill..color = rgb(color),
    );
    if (border != null) _bottomBorder(c, box, radius, rgb(border));
  }

  /// UI chrome recorded once per width, rather than rebuilt every frame.
  void _makeChrome(double width) {
    dropChrome();
    _chromeWidth = width;
    _header = _record((c) {
      _round(c, const Rect.fromLTWH(16, 0, 44, 44), 14, 0xFFD45A, 0xD99A1F);
      _drawIcon(c, _icon(61735, 22, 0x5A2E18), 38, 20.5);
      _round(c, Rect.fromLTWH(width - 60, 0, 44, 44), 14, 0xFFD45A, 0xD99A1F);
      _drawIcon(c, _icon(62827, 20, 0x5A2E18), width - 38, 20.5);
      final number = _label('334', _titan, 20, 0xFFFFFF);
      final text = _label('MAGIC POWER', _black, 11, 0xE8FFD8, .8);
      final w = 32 + 16 + 6 + number.width + 6 + text.width,
          x = (width - w) / 2;
      _round(c, Rect.fromLTWH(x, 0, w, 44), 14, 0x4FB548, 0x2F8A2C);
      _drawIcon(c, _icon(62230, 16, 0xFFFFFF), x + 24, 20.5);
      _drawLabel(c, number, x + 38, 20.5 - number.height / 2);
      _drawLabel(
        c,
        text,
        x + 38 + number.width + 6,
        ((20.5 - text.height / 2) * 3).floorToDouble() / 3,
      );
    });
    final h = shopHeight = _shopHeight();
    const colors = [0xFF8A5B, 0xB26BFF, 0xFFC23D, 0x4FB548];
    const icons = [62179, 62263, 61888, 62887];
    const names = ['Daily puzzle', 'Gift bag', 'Free hints', 'Hint shop'];
    for (var i = 0; i < 4; i++) {
      _shop.add(
        _record((c) {
          _round(c, const Rect.fromLTWH(15, 0, 52, 52), 16, colors[i]);
          _bottomBorder(
            c,
            const Rect.fromLTWH(15, 0, 52, 52),
            16,
            const Color.fromRGBO(0, 0, 0, .18),
          );
          _drawIcon(c, _icon(icons[i], 22, 0xFFFFFF), 41, 24.5);
          _drawLabel(
            c,
            _label(names[i], _black, 11, 0xFFE3EC),
            41,
            56,
            centered: true,
          );
        }),
      );
    }
    assert(h > 0);
    for (var i = 0; i < 6; i++) {
      _cards.add(
        _record((c) {
          _round(c, Rect.fromLTWH(0, 0, width - 40, 76), 24, 0xFFF4DD);
          c
            ..drawOval(
              const Rect.fromLTWH(14, 15, 46, 46),
              _fill..color = rgb(0xF4E3C8),
            )
            ..drawOval(
              const Rect.fromLTWH(17, 18, 40, 40),
              _fill..color = rgb(0xFFFFFF),
            );
          _drawIcon(c, _label('${i + 1}', _titan, 18, 0xB4532B), 37, 38);
          final n = _M.stars[i];
          final title = _label(_M.names[i], _black, 17, 0x5A2E18);
          final sub = _label(
            n > 0 ? '$n of 3 stars' : 'New level · 4 spells to learn',
            _extra,
            13,
            0x9A7050,
          );
          final ty = 38 - (title.height + 2 + sub.height) / 2;
          _drawLabel(c, title, 72, ty);
          _drawLabel(c, sub, 72, ty + title.height + 2);
          c.drawOval(
            Rect.fromLTWH(width - 104, 13, 50, 50),
            _fill..color = rgb(0x4FB548),
          );
          _drawIcon(c, _icon(62662, 20, 0xFFFFFF), width - 79, 38);
        }),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.g;
    if (g == null) return;
    if (_chromeWidth != g.size.width) _makeChrome(g.size.width);
    final f = s.f, reduced = s.reducedMotion;
    _map(canvas, g, f, reduced);
    canvas
      ..save()
      ..translate(0, g.top + 18)
      ..drawPicture(_header!)
      ..restore();
    final y = g.size.height - g.bottom - 14 - shopHeight;
    for (var i = 0; i < 4; i++) {
      final x = 16 + i * (g.size.width - 114) / 3;
      canvas
        ..save()
        ..translate(x, y);
      if (s.pressed == i) {
        canvas
          ..translate(41, shopHeight / 2)
          ..scale(.96)
          ..translate(-41, -shopHeight / 2);
      }
      canvas
        ..drawPicture(_shop[i])
        ..restore();
    }
    if (f.card > .0001) {
      final top = g.size.height - g.bottom - 172 + (1 - f.card) * 30;
      paintGroup(
        canvas,
        Rect.fromLTWH(20, top, g.size.width - 40, 76),
        f.card,
        () {
          canvas
            ..save()
            ..translate(20, top)
            ..drawPicture(_cards[math.max(0, math.min(5, f.level))])
            ..restore();
        },
      );
    }
  }

  void _circle(
    Canvas c,
    double x,
    double y,
    double r,
    int color, [
    double a = 1,
  ]) => c.drawCircle(Offset(x, y), r, _fill..color = rgb(color, a));

  void _map(
    Canvas c,
    QuestMapUnrollGeometry g,
    QuestMapUnrollFrame f,
    bool reduced,
  ) {
    final page = QuestMapUnrollResources.page,
        edge = QuestMapUnrollResources.edge;
    final u = reduced ? (f.u > .5 ? 1.0 : 0.0) : f.u;
    final r = g.rect;
    final edgeY = r.top + r.height * u;
    if (u > .001 && page != null) {
      c
        ..save()
        ..clipRect(Rect.fromLTRB(r.left, r.top, r.right, edgeY))
        ..drawImageRect(
          page,
          Rect.fromLTWH(0, 0, page.width.toDouble(), page.height.toDouble()),
          r,
          Paint()
            ..filterQuality = FilterQuality.none
            ..color = Color.fromRGBO(0, 0, 0, reduced ? _M.clamp(f.u) : 1),
        )
        ..restore();
    }
    for (var i = 0; i < g.nodes.length; i++) {
      final n = g.nodes[i];
      final pass = (edgeY - n.dy) / 60;
      if (pass <= 0) continue;
      final k = reduced ? 1.0 : _M.backOut(pass);
      c
        ..save()
        ..translate(n.dx, n.dy)
        ..scale(k);
      final current = (f.wisp - i).abs() < .02 || (i == 2 && f.wisp < 2.02);
      if (current) {
        final pulse = reduced
            ? .5
            : .5 + .5 * math.sin(f.t * 2 * math.pi * 3 / 9);
        _circle(c, 0, 0, 30 + 6 * pulse, 0xFFE38A, .35 + .25 * pulse);
      }
      _circle(c, 0, 3, 22, 0x8B4A2B, .35);
      _circle(c, 0, 0, 22, i <= 2 ? 0xF4E3C8 : 0xE7D2B1);
      _circle(c, 0, 0, 18, i <= 2 ? 0xFFFFFF : 0xF1E2C8);
      final number = _label(
        '${i + 1}',
        _black,
        18,
        i <= 2 ? 0xB4532B : 0xA58F70,
      );
      paintBaseline(c, number, -number.width.roundToDouble() / 2, 7);
      for (var st = 0; st < 3; st++) {
        final a = -math.pi / 2 + (st - 1) * .55;
        c
          ..save()
          ..translate(math.cos(a) * 32, math.sin(a) * 32)
          ..drawPath(
            _star,
            _fill..color = rgb(st < _M.stars[i] ? 0xFFC23D : 0xD9C3A0),
          )
          ..restore();
      }
      c.restore();
    }
    if (u > .95) {
      final w = g.along(f.wisp);
      c.drawCircle(Offset(w.dx, w.dy - 30), 14, _glow);
      _circle(c, w.dx, w.dy - 30, 6, 0xFFFBE6);
      for (var t = 1; t < 6; t++) {
        final tail = g.along(math.max(0, f.wisp - t * .04));
        _circle(c, tail.dx, tail.dy - 30, 4 - t * .6, 0xFFE38A, .6 - t * .1);
      }
    }
    final h = 34 + 26 * (1 - u);
    c.drawRect(
      Rect.fromLTWH(r.left - 6, edgeY - 8, r.width + 12, 18),
      _fill..color = rgb(0x5A2E18, .18),
    );
    if (edge != null) {
      c.drawImageRect(
        edge,
        Rect.fromLTWH(0, 0, edge.width.toDouble(), edge.height.toDouble()),
        Rect.fromLTWH(r.left - 8, edgeY - h * .55, r.width + 16, h),
        Paint()..filterQuality = FilterQuality.none,
      );
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
