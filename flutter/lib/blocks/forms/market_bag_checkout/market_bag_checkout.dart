import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

/// A full-screen pickup checkout whose items fly into a weighted cotton net bag. The ten-second
/// film packs the five items, holds the pay button, cinches the bag with a hop and unpacks again.
/// Tap a row to pack or unpack it; hold the button 1.25 s to pay (missing items fly in first);
/// tap again when paid to start a new basket. Touch takes over the film without a jump, and it
/// returns 2 s after the last touch once the basket is empty. Sounds are left out; haptics stay.
/// Under Reduce Motion it waits for touch.
class MarketBagCheckout extends StatefulWidget {
  const MarketBagCheckout({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = MbcMotion.loop;

  @override
  State<MarketBagCheckout> createState() => MarketBagCheckoutState();
}

/// The bundled counter photo and the five item cut-outs.
abstract final class MarketBagCheckoutResources {
  static ui.Image? counter;
  static final items = List<ui.Image?>.filled(5, null);
  static Future<void>? _loading;
  static bool get ready => counter != null && items.every((i) => i != null);
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    counter = await _image('counter.jpg');
    for (var i = 0; i < 5; i++) {
      items[i] = await _image('${MbcMotion.items[i].key}.webp');
    }
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/forms/market_bag_checkout/assets/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

const _archivoExtraBold = 'MarketBagCheckoutArchivoExtraBold';
const _archivoSemiBold = 'MarketBagCheckoutArchivoSemiBold';
const _archivoMedium = 'MarketBagCheckoutArchivoMedium';
const _mono = 'MarketBagCheckoutJetBrainsMonoMedium';

class MarketBagCheckoutState extends State<MarketBagCheckout>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);

  /// The packing clock; `clock.pose` is what is drawn when no [MarketBagCheckout.previewTime] is set.
  final clock = MbcClock();
  final _preview = MbcPose();
  MbcGeometry geometry = const MbcGeometry(393, 852, 62, 34);
  int? _pointer;
  bool _pressing = false;
  int? _row;

  @override
  void initState() {
    super.initState();
    if (!MarketBagCheckoutResources.ready) {
      MarketBagCheckoutResources.load().then((_) {
        if (mounted) {
          _MbcPage.invalidate();
          _repaint.value++;
        }
      });
    }
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  MbcPose get pose {
    final p = widget.previewTime;
    if (p == null) return clock.pose;
    MbcMotion.script(p % MarketBagCheckout.loop, _preview);
    return _preview;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      clock.needsFrames(widget.autoPlay, reducedMotion);

  @override
  void onReducedMotion(bool reduced) {
    clock.reset();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(MarketBagCheckout old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) clock.reset();
    _repaint.value++;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    clock.advance(dt, widget.autoPlay, reducedMotion);
    for (final cue in clock.cues) {
      switch (cue) {
        case 0:
          HapticFeedback.selectionClick();
        case 1:
          HapticFeedback.lightImpact();
        default:
          HapticFeedback.heavyImpact();
      }
    }
    _repaint.value++;
  }

  Rect get _buttonRect =>
      Rect.fromLTWH(16, geometry.buttonY, geometry.cardWidth, 56);
  Rect _rowRect(int i) => Rect.fromCenter(
    center: Offset(geometry.centerX, geometry.rowY(i)),
    width: geometry.cardWidth,
    height: 46,
  );

  /// Pressability's retention: 20 pt above and at the sides, 30 below.
  bool _retained(Offset p) =>
      p.dx >= -4 &&
      p.dx <= geometry.width + 4 &&
      p.dy >= geometry.buttonY - 20 &&
      p.dy <= geometry.buttonY + 56 + 30;

  void toggle(int i) {
    clock.toggle(i);
    _repaint.value++;
    wake();
  }

  void holdStart() {
    _pressing = true;
    clock.holdStart();
    _repaint.value++;
    wake();
  }

  void holdEnd() {
    _pressing = false;
    clock.holdEnd();
    _repaint.value++;
    wake();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    final p = e.localPosition;
    if (_buttonRect.contains(p)) {
      _pointer = e.pointer;
      holdStart();
      return;
    }
    for (var i = 0; i < 5; i++) {
      if (_rowRect(i).contains(p)) {
        _pointer = e.pointer;
        _row = i;
        return;
      }
    }
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _row != null) return;
    final inside = _retained(e.localPosition);
    if (inside && !_pressing) {
      holdStart();
    } else if (!inside && _pressing) {
      holdEnd();
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final row = _row;
    _row = null;
    if (row != null) {
      if (e is PointerUpEvent && _rowRect(row).contains(e.localPosition))
        toggle(row);
      return;
    }
    holdEnd();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0xEFE9DD),
      child: LayoutBuilder(
        builder: (context, box) {
          geometry = MbcGeometry(
            box.maxWidth,
            box.maxHeight,
            pad.top,
            pad.bottom,
          );
          final g = geometry;
          final pose = this.pose;
          final paid = pose.paid >= 0 && pose.reset < .5;
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(
                    painter: _Painter(this),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              if (widget.previewTime == null) ...[
                Positioned(
                  left: 24,
                  top: g.top + 12,
                  width: g.width - 48,
                  height: 16,
                  child: Semantics(label: 'CORNER GREENGROCER · PICKUP'),
                ),
                Positioned(
                  left: 24,
                  top: g.top + 30,
                  width: 200,
                  height: 40,
                  child: Semantics(header: true, label: 'Your basket'),
                ),
                for (var i = 0; i < 5; i++)
                  Positioned.fromRect(
                    rect: _rowRect(i),
                    child: Semantics(
                      button: true,
                      label:
                          '${MbcMotion.items[i].name}, ${MbcMotion.items[i].meta}, \$${MbcMotion.items[i].price.toStringAsFixed(2)}',
                      hint: 'Puts it in the bag, or takes it out',
                      onTap: () => toggle(i),
                    ),
                  ),
                Positioned(
                  left: 16,
                  top: g.cardY + 12 + 46 * 5,
                  width: g.cardWidth,
                  height: 46,
                  child: Semantics(label: r'Total, $11.40'),
                ),
                Positioned.fromRect(
                  rect: _buttonRect,
                  child: Semantics(
                    button: true,
                    label: paid
                        ? r'Paid $11.40. Tap to start a new basket'
                        : r'Hold to pay $11.40',
                    onTap: () {
                      holdStart();
                      Future.delayed(const Duration(milliseconds: 1250), () {
                        if (mounted) holdEnd();
                      });
                    },
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The static page, rendered once per geometry: the counter photo, the top wash, the frosted
/// card with its rows, total and type, and the brass hook. Baked at 3x like the Swift cache.
abstract final class _MbcPage {
  static MbcGeometry? _geometry;
  static ui.Image? _image;
  static TextPainter? _fonts;

  static void invalidate() {
    _geometry = null;
    _image?.dispose();
    _image = null;
  }

  static ui.Image? of(MbcGeometry g) {
    if (!MarketBagCheckoutResources.ready) return null;
    // A new painter for the title means the fonts changed since the page was baked.
    final fonts = _MbcType.painter('title');
    if (_geometry == g && _image != null && identical(fonts, _fonts))
      return _image;
    _image?.dispose();
    _geometry = g;
    _fonts = fonts;
    const k = 3.0;
    final base = _base(g);
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(k);
    c.drawPicture(base);
    final card = RRect.fromRectAndRadius(
      Rect.fromLTWH(16, g.cardY, g.cardWidth, g.cardHeight),
      const Radius.circular(24),
    );
    c
      ..save()
      ..clipRRect(card)
      ..saveLayer(
        Rect.fromLTWH(0, 0, g.width, g.height),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 16,
            sigmaY: 16,
            tileMode: TileMode.clamp,
          ),
      )
      ..drawPicture(base)
      ..restore()
      ..drawRect(card.outerRect, Paint()..color = rgb(0xFFFDF8, .66))
      ..restore();
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(16.5, g.cardY + .5, g.cardWidth - 1, g.cardHeight - 1),
        const Radius.circular(23.5),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rgb(0xFFFFFF, .75),
    );
    final dot = Paint()..color = rgb(0x1F2A22, .06);
    for (var i = 0; i < 5; i++) {
      c.drawCircle(Offset(49, g.rowY(i)), 20, dot);
    }
    final eyebrow = _MbcType.label('eyebrow');
    _MbcType.draw(c, 'eyebrow', 24, g.top + 12);
    _MbcType.draw(c, 'title', 24, g.top + 12 + eyebrow.height + 8);
    final totalY = g.cardY + 12 + 46 * 5;
    c.drawRect(
      Rect.fromLTWH(16, totalY, g.cardWidth, 1 / 3),
      Paint()..color = rgb(0x1F2A22, .16),
    );
    _MbcType.draw(
      c,
      'totalLabel',
      34,
      totalY + (46 - _MbcType.label('totalLabel').height) / 2,
    );
    _MbcType.draw(
      c,
      'total',
      g.width - 34,
      totalY + (46 - _MbcType.label('total').height) / 2,
      align: 1,
    );
    c.drawCircle(
      Offset(g.centerX + 3, g.hookY + 4),
      9,
      Paint()
        ..color = rgb(0x281E14, .25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    final hook = Rect.fromCircle(center: Offset(g.centerX, g.hookY), radius: 8);
    c
      ..save()
      ..clipPath(Path()..addOval(hook))
      ..drawRect(
        hook,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(g.centerX - 3, g.hookY - 3),
            10,
            [rgb(0xF6DFA2), rgb(0xC79A45), rgb(0x7C5A22)],
            const [0, .5, 1],
          ),
      )
      ..restore();
    final picture = recorder.endRecording();
    _image = picture.toImageSync((g.width * k).ceil(), (g.height * k).ceil());
    picture.dispose();
    base.dispose();
    return _image;
  }

  static ui.Picture _base(MbcGeometry g) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawRect(
      Rect.fromLTWH(0, 0, g.width, g.height),
      Paint()..color = rgb(0xEFE9DD),
    );
    final counter = MarketBagCheckoutResources.counter!;
    final w = counter.width.toDouble(), h = counter.height.toDouble();
    final s = math.max(g.width / w, g.height / h);
    c.drawImageRect(
      counter,
      Rect.fromLTWH(0, 0, w, h),
      Rect.fromLTWH(
        (g.width - w * s) / 2,
        (g.height - h * s) / 2,
        w * s,
        h * s,
      ),
      Paint()..filterQuality = FilterQuality.high,
    );
    c.drawRect(
      Rect.fromLTWH(0, 0, g.width, g.top + 120),
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, g.top + 120), [
          rgb(0xFAF6EE, .85),
          rgb(0xFAF6EE, 0),
        ]),
    );
    return recorder.endRecording();
  }
}

/// The fixed copy, laid out once per font load: (text, family, size, colour, tracking, box height).
abstract final class _MbcType {
  static final _specs =
      <String, (String, String, double, int, double, double?)>{
        'eyebrow': (
          'CORNER GREENGROCER · PICKUP',
          _mono,
          11,
          0x6C7568,
          1.6,
          null,
        ),
        'title': ('Your basket', _archivoExtraBold, 36, 0x1F2A22, -.7, 40),
        'totalLabel': ('Total', _archivoSemiBold, 15, 0x6C7568, 0, null),
        'total': (r'$11.40', _archivoExtraBold, 20, 0x1F2A22, 0, null),
        'pay': (r'Hold to pay $11.40', _archivoSemiBold, 17, 0xF2EAD8, 0, null),
        'paid': (
          'Paid · ready at the counter',
          _archivoSemiBold,
          17,
          0xF2EAD8,
          0,
          null,
        ),
        for (var i = 0; i < 5; i++) ...{
          'name$i': (
            MbcMotion.items[i].name,
            _archivoSemiBold,
            15,
            0x1F2A22,
            0,
            null,
          ),
          'meta$i': (
            MbcMotion.items[i].meta,
            _archivoMedium,
            12,
            0x6C7568,
            0,
            null,
          ),
          'price$i': (
            '\$${MbcMotion.items[i].price.toStringAsFixed(2)}',
            _mono,
            14,
            0x1F2A22,
            0,
            null,
          ),
        },
      };

  static TextPainter painter(String key) {
    final (text, family, size, color, tracking, _) = _specs[key]!;
    return textPainter(
      text,
      typeStyle(size, rgb(color), family: family, kerning: tracking),
    );
  }

  /// The label's box height: its own line, or the spec's fixed height.
  static ({double width, double height}) label(String key) {
    final p = painter(key);
    return (width: p.width, height: _specs[key]!.$6 ?? p.height.ceilToDouble());
  }

  // RCTText's pixel-rounded line boxes at 3x (MarketBagCheckoutResources.labelOffset).
  static double _offset(String key) {
    if (key.startsWith('meta')) return -2 / 3;
    if (key.startsWith('name') || key == 'totalLabel') return 1 / 3;
    if (key.startsWith('price') || key == 'pay' || key == 'paid') return -1 / 6;
    return -1 / 3;
  }

  /// Draws the label with its box's top at [y]; [align] 0 leading, .5 centred, 1 trailing.
  static void draw(
    Canvas c,
    String key,
    double x,
    double y, {
    double align = 0,
  }) {
    final p = painter(key);
    final box = _specs[key]!.$6 ?? p.height.ceilToDouble();
    p.paint(
      c,
      Offset(x - p.width * align, y + _offset(key) + (box - p.height) / 2),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s._repaint);
  final MarketBagCheckoutState s;

  static final _fill = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _page = Paint()..filterQuality = FilterQuality.medium;
  static final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  static final _netPaint = Paint()..strokeCap = StrokeCap.butt;
  static final _knotPaint = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 3;
  static final _outline = Path();
  static final _hem = Path();
  static final _handles = Path();
  static final _check = Path();
  static final _tickCheck = Path()
    ..moveTo(-3.5, .3)
    ..lineTo(-1, 2.6)
    ..lineTo(3.6, -2.4);
  static final _points = Float64List(200);
  static final _net = Float32List(9 * 10 * 2 * 4);
  static final _knots = Float32List(8 * 10 * 2);
  static const _layer = [3, 1, 0, 2, 4];

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.geometry;
    final pose = s.pose;
    final page = _MbcPage.of(g);
    if (page == null) {
      canvas.drawRect(Offset.zero & size, _fill..color = rgb(0xEFE9DD));
      return;
    }
    canvas.drawImageRect(
      page,
      Rect.fromLTWH(0, 0, page.width.toDouble(), page.height.toDouble()),
      Rect.fromLTWH(0, 0, g.width, g.height),
      _page,
    );
    final stretch = MbcMotion.bagStretch(pose);
    final cinch = pose.paid >= 0
        ? MbcMotion.easeInOut(MbcMotion.seg(pose.paid, 0, .35)) *
              (1 - pose.reset)
        : 0.0;
    final hopProgress = pose.paid >= 0
        ? MbcMotion.seg(pose.paid, .3, .85)
        : 0.0;
    final hop = math.sin(math.pi * hopProgress) * 16 * (1 - pose.reset);
    final bagLength = g.bagLength + 34 * stretch;
    final rim = 58.0 - 34 * cinch;
    final belly = 52.0 + 38 * math.min(1.0, stretch * 1.3);
    final top = g.rimY - hop;
    var landed = 0;
    for (final l in pose.land) {
      if (l >= 0) landed++;
    }
    final fill = landed * .2;
    final cx = g.centerX;

    _outline.reset();
    for (var i = 0; i <= 24; i++) {
      final v = i / 24;
      final x = cx - MbcMotion.halfWidth(v, rim, belly),
          y = top + v * bagLength;
      if (i == 0) {
        _outline.moveTo(x, y);
      } else {
        _outline.lineTo(x, y);
      }
    }
    for (var i = 24; i >= 0; i--) {
      final v = i / 24;
      _outline.lineTo(
        cx + MbcMotion.halfWidth(v, rim, belly),
        top + v * bagLength,
      );
    }
    _outline.close();

    for (var row = 0; row <= 9; row++) {
      final v = row / 9;
      final hw = MbcMotion.halfWidth(v, rim, belly);
      final offset = row.isEven ? 0.0 : .5;
      for (var col = 0; col <= 9; col++) {
        final u = math.min(1.0, (col + offset) / 9);
        final a = (u - .5) * math.pi;
        final k = (row * 10 + col) * 2;
        _points[k] = cx + math.sin(a) * hw;
        _points[k + 1] =
            top + v * bagLength + math.cos(a) * 3 * v * (.5 + fill);
      }
    }
    var n = 0, kn = 0;
    void line(int a, int b) {
      _net[n++] = _points[a * 2];
      _net[n++] = _points[a * 2 + 1];
      _net[n++] = _points[b * 2];
      _net[n++] = _points[b * 2 + 1];
    }

    for (var row = 0; row < 9; row++) {
      for (var col = 0; col <= 9; col++) {
        final a = row * 10 + col;
        final even = row.isEven;
        final left = even ? col - 1 : col, right = even ? col : col + 1;
        if (left >= 0) line(a, (row + 1) * 10 + left);
        if (right <= 9) line(a, (row + 1) * 10 + right);
        if (row > 0) {
          _knots[kn++] = _points[a * 2];
          _knots[kn++] = _points[a * 2 + 1];
        }
      }
    }
    final net = Float32List.sublistView(_net, 0, n);
    final knots = Float32List.sublistView(_knots, 0, kn);

    _hem
      ..reset()
      ..moveTo(cx - rim, top)
      ..quadraticBezierTo(cx, top + 6 + 4 * cinch, cx + rim, top);
    _handles
      ..reset()
      ..moveTo(cx - rim + 4, top)
      ..cubicTo(
        cx - rim - 10,
        top - 30,
        cx - 18,
        g.hookY - 8 - hop * .2,
        cx - 2,
        g.hookY,
      )
      ..moveTo(cx + rim - 4, top)
      ..cubicTo(
        cx + rim + 10,
        top - 30,
        cx + 18,
        g.hookY - 8 - hop * .2,
        cx + 2,
        g.hookY,
      );

    canvas
      ..save()
      ..translate(10, 12 + hop * .3)
      ..drawPath(_outline, _shadow..color = rgb(0x3C321E, .16))
      ..restore();
    canvas.drawPath(
      _handles,
      _round
        ..color = rgb(0xB9A988)
        ..strokeWidth = 4,
    );
    canvas.drawPath(
      _handles,
      _round
        ..color = rgb(0xEDE3CC)
        ..strokeWidth = 2.6,
    );

    void drawItem(int i) {
      final img = MarketBagCheckoutResources.items[i];
      if (img == null) return;
      final item = MbcMotion.items[i];
      final f = pose.fly[i];
      final sx = cx + item.slotX * belly * 1.5;
      final sy = top + item.slotY * bagLength + item.size * .22;
      const fx = 49.0;
      final fy = g.rowY(i);
      final apex = math.min(fy, sy) - 70;
      final x = fx + (sx - fx) * f;
      final y = (1 - f) * (1 - f) * fy + 2 * (1 - f) * f * apex + f * f * sy;
      final scale =
          (38 + (item.size - 38) * math.min(1.0, f * 1.4)) / item.size;
      final rotation = item.rotation * f + math.sin(math.pi * f) * .6;
      final w = img.width.toDouble(), h = img.height.toDouble();
      final k = math.min(item.size / w, item.size / h);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(rotation)
        ..scale(scale)
        ..drawImageRect(
          img,
          Rect.fromLTWH(0, 0, w, h),
          Rect.fromLTWH(-w * k / 2, -h * k / 2, w * k, h * k),
          _image,
        )
        ..restore();
    }

    for (final i in _layer) {
      if (pose.fly[i] > .86) drawItem(i);
    }
    canvas.drawPath(_outline, _fill..color = rgb(0xF2EAD8, .10));
    canvas
      ..save()
      ..translate(1.2, 1.6)
      ..drawRawPoints(
        ui.PointMode.lines,
        net,
        _netPaint
          ..color = rgb(0x3C2D19, .35)
          ..strokeWidth = 1.6,
      )
      ..restore();
    canvas.drawRawPoints(
      ui.PointMode.lines,
      net,
      _netPaint
        ..color = rgb(0xF2EAD8)
        ..strokeWidth = 1.5,
    );
    canvas.drawRawPoints(
      ui.PointMode.points,
      knots,
      _knotPaint..color = rgb(0xFBF5E6),
    );
    canvas.drawPath(
      _hem,
      _round
        ..color = rgb(0xB9A988)
        ..strokeWidth = 5,
    );
    canvas.drawPath(
      _hem,
      _round
        ..color = rgb(0xEDE3CC)
        ..strokeWidth = 3.6,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx + 6, top + 10 + 10 * cinch, 9, 14),
        const Radius.circular(4),
      ),
      _fill..color = rgb(0x9C6B3C),
    );
    for (var i = 0; i < 5; i++) {
      if (pose.fly[i] <= .86) drawItem(i);
    }

    for (var i = 0; i < 5; i++) {
      final y = g.rowY(i);
      final name = _MbcType.label('name$i'),
          meta = _MbcType.label('meta$i'),
          price = _MbcType.label('price$i');
      final opacity = 1 - .55 * MbcMotion.smooth(0, .6, pose.fly[i]);
      final textY = y - (name.height + 1 + meta.height) / 2;
      paintGroup(
        canvas,
        Rect.fromLTWH(70, y - 23, g.width - 86, 46),
        opacity,
        () {
          _MbcType.draw(canvas, 'name$i', 82, textY);
          _MbcType.draw(canvas, 'meta$i', 82, textY + name.height + 1);
          _MbcType.draw(
            canvas,
            'price$i',
            g.width - 34,
            y - price.height / 2,
            align: 1,
          );
        },
      );
      final t = MbcMotion.smooth(.7, 1, pose.fly[i]);
      if (t > 0) {
        final c = Offset(69, g.cardY + 12 + i * 46 + 15);
        paintGroup(canvas, Rect.fromCircle(center: c, radius: 11), t, () {
          canvas
            ..save()
            ..translate(c.dx, c.dy)
            ..scale(.6 + .4 * t)
            ..drawCircle(Offset.zero, 9, _fill..color = rgb(0x3F7A57))
            ..drawPath(
              _tickCheck,
              _round
                ..color = const Color(0xFFFFFFFF)
                ..strokeWidth = 1.8,
            )
            ..restore();
        });
      }
    }

    final button = RRect.fromRectAndRadius(
      Rect.fromLTWH(16, g.buttonY, g.cardWidth, 56),
      const Radius.circular(28),
    );
    canvas.save();
    if (s.clock.holding && s.widget.previewTime == null) {
      canvas
        ..translate(g.width / 2, g.buttonY + 28)
        ..scale(.97)
        ..translate(-g.width / 2, -g.buttonY - 28);
    }
    canvas
      ..drawRRect(button, _fill..color = rgb(0x1F3A2C))
      ..clipRRect(button)
      ..drawRect(
        Rect.fromLTWH(
          16,
          g.buttonY,
          g.cardWidth * math.max(.0001, pose.hold),
          56,
        ),
        _fill..color = rgb(0x3F7A57),
      );
    final out = pose.paid >= 0
        ? MbcMotion.smooth(.15, .4, pose.paid) * (1 - pose.reset)
        : 0.0;
    if (out < 1) {
      final pay = _MbcType.label('pay');
      paintGroup(canvas, button.outerRect, 1 - out, () {
        _MbcType.draw(
          canvas,
          'pay',
          cx,
          g.buttonY + (56 - pay.height) / 2 - 8 * out,
          align: .5,
        );
      });
    }
    final inP = pose.paid >= 0
        ? MbcMotion.smooth(.25, .55, pose.paid) * (1 - pose.reset)
        : 0.0;
    if (inP > 0) {
      final paid = _MbcType.label('paid');
      final start = cx - (18 + 8 + paid.width) / 2;
      final y = g.buttonY + 28 + 8 * (1 - inP);
      _check
        ..reset()
        ..moveTo(start + 4, y + .4)
        ..lineTo(start + 7.6, y + 3.8)
        ..lineTo(start + 14.2, y - 3.4);
      paintGroup(canvas, button.outerRect, inP, () {
        canvas.drawPath(
          _check,
          _round
            ..color = rgb(0xF2EAD8)
            ..strokeWidth = 2.4,
        );
        _MbcType.draw(canvas, 'paid', start + 26, y - paid.height / 2);
      });
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
