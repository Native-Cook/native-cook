import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GoldEmblemMembershipMotion;

const _dir = 'lib/blocks/cards/gold_emblem_membership';

/// The card's height-field shader, loaded once.
abstract final class GoldEmblemMembershipResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/gold_emblem_membership.frag',
    );
  }
}

class _Tier {
  const _Tier(
    this.name,
    this.range,
    this.next,
    this.ink,
    this.sub,
    this.coupon,
    this.sliver,
  );
  final String name, range, next, coupon;
  final int ink, sub, sliver;
}

const _tiers = [
  _Tier(
    'Gold member',
    '100,000 < assets < 300,000',
    r'Platinum is $80,889.00 away',
    0x5A4426,
    0x6E5634,
    '1',
    0xB8B9BC,
  ),
  _Tier(
    'Platinum member',
    '300,000 < assets < 800,000',
    r'Black is $412,560.00 away',
    0x33414A,
    0x4E5D66,
    '1.5',
    0xC9B08A,
  ),
  _Tier(
    'Black member',
    'assets > 800,000',
    'The highest tier',
    0xF0CC86,
    0xC9AE7C,
    '2',
    0x9FB0B8,
  ),
];

/// The screen's layout in the 402 x 874 design: rows above y 62 follow the status bar, the rest
/// stretches between the safe areas (GoldEmblemMembershipTheme.Layout).
class GoldEmblemMembershipLayout {
  GoldEmblemMembershipLayout(this.w, this.h, double safeTop, double safeBottom)
    : top = math.max(safeTop, 44),
      sx = w / 402,
      k =
          (h - math.max(safeTop, 44) - math.max(safeBottom, 20)) /
          (874 - 62 - 34);
  final double w, h, top, sx, k;
  double y(double v) => v < 62 ? v * top / 62 : top + (v - 62) * k;
  double get cardX => 17 * sx;
  double get cardY => y(103);
  double get cardW => 367 * sx;
  double get cardH => 185 * k;
  bool same(GoldEmblemMembershipLayout o) =>
      o.w == w && o.h == h && o.top == top && o.k == k;
}

TextStyle _outfit(String weight, double size, int hex, [double alpha = 1]) =>
    TextStyle(
      fontFamily: 'GoldEmblemMembershipOutfit$weight',
      fontSize: size,
      color: rgb(hex, alpha),
    );

/// A membership screen whose card is a slab of brushed metal: swipe it and the plate melts from
/// the swiped side, pours in the next tier's metal and a new medal is stamped in (Gold, Platinum,
/// Black). The two Receive buttons only press. The two sounds of the Swift build are left out.
class GoldEmblemMembership extends StatefulWidget {
  const GoldEmblemMembership({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [GoldEmblemMembershipMotion.loop]).
  final double? previewTime;

  @override
  State<GoldEmblemMembership> createState() => _GoldEmblemMembershipState();
}

class _GoldEmblemMembershipState extends State<GoldEmblemMembership>
    with SingleTickerProviderStateMixin, EngineClock {
  late GoldEmblemMembershipDriver driver;
  final preview = GoldEmblemMembershipFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _GoldEmblemMembershipPainter(this, _repaint);
  GoldEmblemMembershipLayout? layout;
  double dpr = 1;
  int _shown = 0;
  int? _pointer;
  Offset _start = Offset.zero;
  bool _active = false, _failed = false;
  double _dx = 0, _activationX = 0;
  VelocityTracker? _tracker;

  @override
  void initState() {
    super.initState();
    _newDriver();
    if (!GoldEmblemMembershipResources.ready) {
      GoldEmblemMembershipResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _newDriver() {
    driver = GoldEmblemMembershipDriver(
      auto: widget.autoPlay && widget.previewTime == null,
      reduced: reducedMotion,
      buzz: (stamp) =>
          stamp ? HapticFeedback.heavyImpact() : HapticFeedback.mediumImpact(),
    );
    final p = widget.previewTime;
    if (p != null) _M.frameAt(p % _M.loop, preview);
  }

  GoldEmblemMembershipFrame get frame =>
      widget.previewTime != null ? preview : driver.frame;
  double get time => widget.previewTime != null
      ? widget.previewTime! % _M.loop
      : driver.now % 600;

  @override
  void didUpdateWidget(GoldEmblemMembership old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay) {
      _newDriver();
      _changed();
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _newDriver();
    _changed();
  }

  @override
  bool get moving => widget.previewTime == null && driver.moving;

  @override
  void onTick(double now, double dt) {
    driver.step(math.min(dt, .5));
    _repaint.value++;
    if (frame.shown != _shown) setState(() => _shown = frame.shown);
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _changed() {
    wake();
    _repaint.value++;
    if (frame.shown != _shown) setState(() => _shown = frame.shown);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _active = _failed = false;
    _dx = _activationX = 0;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    driver.begin();
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _failed) return;
    _tracker?.addPosition(e.timeStamp, e.position);
    final d = e.localPosition - _start;
    _dx = d.dx;
    if (!_active && d.dy.abs() > 14) {
      _failed = true;
      return;
    }
    if (!_active && d.dx.abs() > 8) {
      _active = true;
      _activationX = d.dx;
      driver.start();
    }
    if (_active) driver.drag(_dx - _activationX);
    _changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final vx = _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    _tracker = null;
    driver.release(
      _dx - _activationX,
      vx,
      cancelled: !_active || _failed || e is PointerCancelEvent,
    );
    _changed();
  }

  void _adjust(int dir) {
    if (widget.previewTime != null) return;
    driver.adjust(dir);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    dpr = media.devicePixelRatio;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: LayoutBuilder(
          builder: (context, box) {
            final next = GoldEmblemMembershipLayout(
              box.maxWidth,
              box.maxHeight,
              media.padding.top,
              media.padding.bottom,
            );
            final l = layout != null && layout!.same(next)
                ? layout!
                : (layout = next);
            final tier = _tiers[_shown];
            final benefitY = l.y(735), benefitH = 105 * l.k;
            final receive = textPainter(
              'Receive',
              _outfit('Medium', 14, 0xD19A4A),
            );
            final reduced = reducedMotion;
            return Stack(
              children: [
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: ClipRect(child: CustomPaint(painter: _painter)),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: l.cardY - 10,
                  width: l.w,
                  height: l.cardH + 60,
                  child: Semantics(
                    container: true,
                    label: '${tier.name}, ${tier.range}',
                    hint: 'Swipe to see the other tiers',
                    value: 'Tier ${_shown + 1} of 3',
                    increasedValue: _shown < 2
                        ? 'Tier ${_shown + 2} of 3'
                        : null,
                    decreasedValue: _shown > 0 ? 'Tier $_shown of 3' : null,
                    onIncrease: _shown < 2 ? () => _adjust(1) : null,
                    onDecrease: _shown > 0 ? () => _adjust(-1) : null,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                Positioned(
                  left: 282 * l.sx,
                  top: l.y(425),
                  width: 85 * l.sx,
                  height: 33,
                  child: _Receive(
                    label: 'Receive the gift coupon',
                    fill: 0xE9C17F,
                    ink: 0x4A361C,
                    reduced: reduced,
                  ),
                ),
                Positioned(
                  left: l.cardX + l.cardW - 18 - receive.width - 44,
                  top: benefitY + (benefitH - 33) / 2,
                  width: receive.width + 44,
                  height: 33,
                  child: _Receive(
                    label: 'Receive the member package',
                    fill: 0xFFFFFF,
                    ink: 0xD19A4A,
                    reduced: reduced,
                  ),
                ),
                Positioned(
                  left: 18 * l.sx,
                  top: l.y(529) - 12,
                  child: Semantics(
                    header: true,
                    label: 'My privilege',
                    child: const SizedBox(width: 140, height: 25),
                  ),
                ),
                Positioned(
                  left: 17 * l.sx,
                  top: l.y(700) - 12,
                  child: Semantics(
                    header: true,
                    label: 'Member benefits',
                    child: const SizedBox(width: 170, height: 25),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A Receive pill: press feedback only (x0.96, or dimmed under Reduce Motion), as in the source.
class _Receive extends StatefulWidget {
  const _Receive({
    required this.label,
    required this.fill,
    required this.ink,
    required this.reduced,
  });
  final String label;
  final int fill, ink;
  final bool reduced;

  @override
  State<_Receive> createState() => _ReceiveState();
}

class _ReceiveState extends State<_Receive> {
  bool _down = false;
  Size _size = Size.zero;

  void _set(bool v) {
    if (v != _down) setState(() => _down = v);
  }

  bool _inside(Offset p) =>
      Rect.fromLTWH(-16, -16, _size.width + 32, _size.height + 32).contains(p);

  @override
  Widget build(BuildContext context) {
    const curve = Cubic(.23, 1, .32, 1);
    const duration = Duration(milliseconds: 150);
    return Semantics(
      button: true,
      label: widget.label,
      onTap: () {},
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _set(true),
            onPointerMove: (e) => _set(_inside(e.localPosition)),
            onPointerUp: (_) => _set(false),
            onPointerCancel: (_) => _set(false),
            child: AnimatedOpacity(
              opacity: _down && widget.reduced ? .72 : 1,
              duration: duration,
              curve: curve,
              child: AnimatedScale(
                scale: _down && !widget.reduced ? .96 : 1,
                duration: duration,
                curve: curve,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: rgb(widget.fill),
                    shape: const StadiumBorder(),
                  ),
                  child: Center(
                    child: Text(
                      'Receive',
                      textScaler: TextScaler.noScaling,
                      style: _outfit('Medium', 14, widget.ink),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---- static art

final _gold = rgb(0xF1C987);
final _ink = rgb(0x2A2A2C);

Path _poly(List<double> xy) {
  final p = Path()..moveTo(xy[0], xy[1]);
  for (var i = 2; i < xy.length; i += 2) {
    p.lineTo(xy[i], xy[i + 1]);
  }
  return p..close();
}

final _ticket = Path()
  ..moveTo(6, 6)
  ..lineTo(40, 6)
  ..cubicTo(41.1045695, 6, 42, 6.8954305, 42, 8)
  ..lineTo(42, 12)
  ..arcToPoint(
    const Offset(42, 20),
    radius: const Radius.circular(4),
    clockwise: false,
  )
  ..lineTo(42, 24)
  ..cubicTo(42, 25.1045695, 41.1045695, 26, 40, 26)
  ..lineTo(6, 26)
  ..cubicTo(4.8954305, 26, 4, 25.1045695, 4, 24)
  ..lineTo(4, 20)
  ..arcToPoint(
    const Offset(4, 12),
    radius: const Radius.circular(4),
    clockwise: false,
  )
  ..lineTo(4, 8)
  ..cubicTo(4, 6.8954305, 4.8954305, 6, 6, 6)
  ..close();
final _giftLines = Path()
  ..addRect(const Rect.fromLTWH(6, 10, 22, 6))
  ..addRect(const Rect.fromLTWH(8, 16, 18, 13))
  ..moveTo(17, 10)
  ..lineTo(17, 29)
  ..moveTo(17, 10)
  ..cubicTo(13, 4, 9, 6, 12, 10)
  ..moveTo(17, 10)
  ..cubicTo(21, 4, 25, 6, 22, 10);
final _welfareLines = Path()
  ..addRect(const Rect.fromLTWH(12, 3, 10, 6))
  ..addOval(const Rect.fromLTWH(7, 9, 20, 20))
  ..moveTo(13, 18)
  ..lineTo(17, 22)
  ..lineTo(21, 18);
final _redeemLines = Path()
  ..addOval(const Rect.fromLTWH(7.5, 3.5, 19, 19))
  ..moveTo(11, 21)
  ..lineTo(7, 28)
  ..lineTo(11, 27.5)
  ..lineTo(13, 31)
  ..lineTo(15.5, 23)
  ..moveTo(23, 21)
  ..lineTo(27, 28)
  ..lineTo(23, 27.5)
  ..lineTo(21, 31)
  ..lineTo(18.5, 23);
final _starSmall = _poly([
  17,
  8.5,
  18.4,
  11.5,
  21.6,
  11.9,
  19.2,
  14,
  19.9,
  17.2,
  17,
  15.6,
  14.1,
  17.2,
  14.8,
  14,
  12.4,
  11.9,
  15.6,
  11.5,
]);
final _ribbons = _poly([10, 22, 4, 36, 11, 33, 14, 39, 19, 26])
  ..addPath(_poly([26, 22, 32, 36, 25, 33, 22, 39, 17, 26]), Offset.zero);
final _starBadge = _poly([
  18,
  9.5,
  19.9,
  13.6,
  24.3,
  14.1,
  21,
  17.1,
  21.9,
  21.5,
  18,
  19.3,
  14.1,
  21.5,
  15,
  17.1,
  11.7,
  14.1,
  16.1,
  13.6,
]);

void _icon(Canvas c, int kind) {
  final fill = Paint()..color = _gold;
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..color = _ink
    ..strokeWidth = 1.8;
  switch (kind) {
    case 0:
      c.drawRect(const Rect.fromLTWH(10, 13, 20, 17), fill);
      c.drawPath(_giftLines, stroke);
    case 1:
      c.drawOval(const Rect.fromLTWH(10, 12, 18, 18), fill);
      stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      c.drawPath(_welfareLines, stroke);
    case 2:
      c.drawOval(const Rect.fromLTWH(10, 6, 18, 18), fill);
      stroke.strokeJoin = StrokeJoin.round;
      c.drawPath(_redeemLines, stroke);
      stroke.strokeWidth = 1.4;
      c.drawPath(_starSmall, stroke);
    case 3:
      c.drawPath(_ticket, fill..color = rgb(0xE9C27E));
      stroke
        ..color = rgb(0xC99A55)
        ..strokeWidth = 1.2;
      for (var y = 8.0; y < 24; y += 4) {
        c.drawLine(Offset(16, y), Offset(16, y + 2), stroke);
      }
      stroke.strokeWidth = 1.4;
      c.drawOval(const Rect.fromLTWH(24, 11, 10, 10), stroke);
    default:
      c.drawPath(_ribbons, fill..color = rgb(0xF07A34));
      c.drawOval(
        const Rect.fromLTWH(6, 4, 24, 24),
        fill..color = rgb(0xF7A341),
      );
      c.drawPath(_starBadge, fill..color = const Color(0xFFFFFFFF));
  }
}

void _text(
  Canvas c,
  String s,
  double x,
  double y,
  TextStyle style, {
  double anchor = 0,
}) {
  final p = textPainter(s, style);
  p.paint(c, Offset(x - anchor * p.width, y));
}

/// Everything that does not move, for one tier (the coupon and the slivers change with it).
ui.Picture _page(GoldEmblemMembershipLayout l, int shown) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  final sx = l.sx, tier = _tiers[shown], paint = Paint();
  c.drawRect(
    Rect.fromLTWH(0, 0, l.w, l.h),
    paint..color = const Color(0xFFFFFFFF),
  );
  c.drawRect(Rect.fromLTWH(0, 0, l.w, l.y(483)), paint..color = rgb(0x26272B));
  final sliverH = l.cardH - 34;
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(0, l.cardY + 17, 9, sliverH),
      const Radius.circular(4),
    ),
    paint..color = rgb(shown > 0 ? _tiers[shown - 1].sliver : 0x4A4B50),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(l.w - 9, l.cardY + 17, 9, sliverH),
      const Radius.circular(4),
    ),
    paint..color = rgb(shown < 2 ? _tiers[shown + 1].sliver : 0x4A4B50),
  );
  const stats = [
    ('81.57', 'Withdraw', 68.0),
    ('869.23', 'Interest expense', 205.0),
    ('559.33', 'Reward', 333.0),
  ];
  for (final (value, label, x) in stats) {
    final v = textPainter(
      value,
      _outfit(
        'SemiBold',
        15,
        0xFFFFFF,
      ).copyWith(fontFeatures: const [ui.FontFeature.tabularFigures()]),
    );
    final y = l.y(333) - 11;
    v.paint(c, Offset(x * sx - v.width / 2, y));
    _text(
      c,
      label,
      x * sx,
      y + v.height + 6,
      _outfit('Regular', 11.5, 0xFFFFFF, .82),
      anchor: .5,
    );
  }

  // The coupon strip: square bottom corners, ending at the white section.
  final stripTop = l.y(400);
  c.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTWH(17 * sx, stripTop, 367 * sx, l.y(483) - stripTop),
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
    ),
    paint..color = rgb(0x37383D),
  );
  c.save();
  c.translate(70 * sx - 23, l.y(445) - 16);
  _icon(c, 3);
  c.restore();
  final coupon = TextPainter(
    text: TextSpan(
      children: [
        TextSpan(text: tier.coupon, style: _outfit('Bold', 30, 0xFFFFFF)),
        TextSpan(text: '%', style: _outfit('SemiBold', 15, 0xFFFFFF)),
      ],
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();
  coupon.paint(c, Offset(112 * sx, l.y(445) - 22));
  coupon.dispose();
  _text(
    c,
    'Gift coupon',
    162 * sx + (tier.coupon.length - 1) * 12,
    l.y(445) - 3,
    _outfit('Regular', 13, 0xFFFFFF),
  );

  _text(
    c,
    'My privilege',
    18 * sx,
    l.y(529) - 12,
    _outfit('Bold', 17, 0x1D1D1F),
  );
  _text(
    c,
    'View all ›',
    l.w - 26 * sx,
    l.y(529) - 9,
    _outfit('Regular', 13, 0x9A9A9E),
    anchor: 1,
  );
  const privileges = [
    ('Gift package', r'$60', 66.0),
    ('Welfare day', r'$150', 200.0),
    ('Redeem', '7.6%', 333.0),
  ];
  for (var i = 0; i < 3; i++) {
    final (name, value, x) = privileges[i];
    c.save();
    c.translate(x * sx - 17, l.y(580) - 16);
    _icon(c, i);
    c.restore();
    final n = textPainter(name, _outfit('Regular', 13, 0x333336));
    final y = l.y(618) - 8;
    n.paint(c, Offset(x * sx - n.width / 2, y));
    _text(
      c,
      value,
      x * sx,
      y + n.height + 6,
      _outfit('Regular', 11.5, 0xD4A866),
      anchor: .5,
    );
  }

  _text(
    c,
    'Member benefits',
    17 * sx,
    l.y(700) - 12,
    _outfit('Bold', 17, 0x1D1D1F),
  );
  final x = 17 * sx, y = l.y(735), w = l.cardW, h = 105 * l.k;
  final box = Rect.fromLTWH(x, y, w, h);
  c.drawRRect(
    RRect.fromRectAndRadius(box, const Radius.circular(10)),
    Paint()
      ..shader = ui.Gradient.linear(box.topLeft, box.bottomRight, [
        rgb(0xF3D79F),
        rgb(0xDDB373),
      ]),
  );
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(x + 18, y + (h - 61) / 2, 62, 61),
      const Radius.circular(10),
    ),
    paint..color = const Color(0xFFFFFFFF),
  );
  c.save();
  c.translate(x + 18 + 13, y + (h - 40) / 2);
  _icon(c, 4);
  c.restore();
  final amount = TextPainter(
    text: TextSpan(
      children: [
        TextSpan(text: r'$', style: _outfit('Bold', 15, 0x2A1E10)),
        TextSpan(text: '10', style: _outfit('Bold', 26, 0x2A1E10)),
      ],
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();
  final pkg = textPainter('Member package', _outfit('Regular', 13, 0x3A2A14));
  final top = y + (h - amount.height - 2 - pkg.height) / 2;
  amount.paint(c, Offset(x + 96, top));
  pkg.paint(c, Offset(x + 96, top + amount.height + 2));
  amount.dispose();
  return recorder.endRecording();
}

class _GoldEmblemMembershipPainter extends CustomPainter {
  _GoldEmblemMembershipPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _GoldEmblemMembershipState state;
  ui.FragmentShader? _shader;
  final _paint = Paint();
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  List<ui.Picture>? _pages;
  GoldEmblemMembershipLayout? _pagesFor;

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    if (_pagesFor != l) {
      _pages?.forEach((p) => p.dispose());
      _pages = [for (var i = 0; i < 3; i++) _page(l, i)];
      _pagesFor = l;
    }
    final f = state.frame;
    canvas.drawPicture(_pages![f.shown]);

    canvas.save();
    canvas.translate(f.drag, l.cardY - 10);
    final program = GoldEmblemMembershipResources.program;
    if (program != null) {
      final sh = _shader ??= program.fragmentShader();
      var i = 0;
      void set(double v) => sh.setFloat(i++, v);
      set(l.w);
      set(l.cardH + 60);
      set(1);
      set(state.time);
      set(l.cardX);
      set(10);
      set(l.cardW);
      set(l.cardH);
      set(f.from.toDouble());
      set(f.to.toDouble());
      set(state.reducedMotion ? 0 : f.cast);
      set(f.side);
      set(f.drag / 60);
      set(0);
      set(0);
      set(0);
      _paint.shader = sh;
      canvas.drawRect(Rect.fromLTWH(-24, 0, l.w + 48, l.cardH + 60), _paint);
      _paint.shader = null;
    }
    final tier = _tiers[f.shown], words = (f.words * 50).round() / 50;
    if (words > .003) {
      final x = 50 * l.sx, y0 = 10 + f.wordsY;
      _text(
        canvas,
        tier.name,
        x,
        y0 + 37 * l.k - 16,
        _outfit('SemiBold', 23, tier.ink, words),
      );
      _text(
        canvas,
        tier.range,
        x,
        y0 + 66 * l.k - 9,
        _outfit('Regular', 12.5, tier.sub, words),
      );
      _text(
        canvas,
        tier.next,
        x,
        y0 + 151 * l.k - 8,
        _outfit('Regular', 11.5, tier.sub, words),
      );
    }
    canvas.restore();

    if (f.finger > 0) {
      final c = Offset(
        l.cardX + l.cardW / 2 + f.fingerX,
        l.cardY + l.cardH / 2,
      );
      final r = 22 * (1 - .12 * f.press);
      _paint.color = rgb(0xFFFFFF, .1 * f.finger);
      canvas.drawCircle(c, r, _paint);
      _ring.color = rgb(0xFFFFFF, .6 * f.finger);
      canvas.drawCircle(c, r - .75, _ring);
    }
  }

  @override
  bool shouldRepaint(_GoldEmblemMembershipPainter old) => false;
}
