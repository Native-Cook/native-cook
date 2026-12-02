import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = KiteWindCardMotion;

const _dir = 'lib/blocks/cards/kite_wind_card/assets';

/// The kite and the clouds, decoded once.
abstract final class KiteWindCardResources {
  static ui.Image? kite, clouds;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    kite = await _image('kite.webp');
    clouds = await _image('clouds.webp');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/$name');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }
}

/// A kite-flying forecast: a big wind speed over a blue sky, a yellow kite that tugs and sways
/// harder as the wind rises, its tail of bows waving, clouds along the bottom and a card of hourly
/// bars with a slider. Drag the card to scrub the hours (a tick per hour) or pull the kite: it
/// springs back. The 8 s loop glides from 12 pm to 3 pm and back; 2 s after a touch the slider
/// eases back to 12 pm and the loop takes over again. Reduce Motion holds 12 pm, kite still.
class KiteWindCard extends StatefulWidget {
  const KiteWindCard({super.key, this.autoPlay = true, this.previewTime});

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;

  @override
  State<KiteWindCard> createState() => _KiteWindCardState();
}

class _KiteWindCardState extends State<KiteWindCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _touch = KiteWindTouch();
  final _frame = KiteWindFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _KiteWindPainter(_frame, _repaint);
  Size _size = Size.zero;
  Offset _origin = Offset.zero;
  int _zone = 0, _lastHour = 3, _shownHour = 3;
  int? _pointer;

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || _touch.manual && _touch.animating(now));

  @override
  void initState() {
    super.initState();
    if (KiteWindCardResources.kite == null) {
      KiteWindCardResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _present();
  }

  @override
  void didUpdateWidget(KiteWindCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void onTick(double now, double dt) {
    _touch.step(now, widget.autoPlay, reducedMotion);
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _touch.reset();
      _touch.frame(preview % _M.loop, false, _frame);
    } else if (!widget.autoPlay && !_touch.manual) {
      _touch.frame(0, reducedMotion, _frame);
    } else {
      _touch.frame(now, reducedMotion, _frame);
    }
    _repaint.value++;
    final h = _frame.p.round();
    if (h != _lastHour) {
      if (_touch.dragging) HapticFeedback.selectionClick();
      _lastHour = h;
    }
    if (h != _shownHour) {
      _shownHour = h;
      if (mounted) setState(() {});
    }
  }

  bool get _touchable => widget.previewTime == null;

  void _down(PointerDownEvent e) {
    if (!_touchable || _pointer != null) return;
    _pointer = e.pointer;
    final pt = _origin = e.localPosition;
    _touch.takeOver(now, reducedMotion);
    final ox = (_size.width - 393) / 2, top = 694 * _size.height / 852;
    _present();
    final card = Rect.fromLTWH(ox + 20, top, 353, 128);
    final kite = Offset(_frame.kx(_size), _frame.ky(_size));
    _zone = card.contains(pt)
        ? 1
        : (!reducedMotion && (pt - kite).distance <= 80 ? 2 : 0);
    if (_zone == 1) {
      _touch.p0 = _touch.p(now);
      _touch.dx = 0;
      _touch.dragging = true;
    }
    if (_zone == 2) {
      final kx = _touch.pullX(now), ky = _touch.pullY(now);
      _touch.pulling = true;
      _touch.kx = kx;
      _touch.ky = ky;
    }
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _origin;
    _touch.last = now;
    if (_zone == 1) {
      _touch.dx = d.dx;
    } else if (_zone == 2) {
      final r = d.distance, k = r > 0 ? 30 * (1 - math.exp(-r / 30)) / r : 0.0;
      _touch.kx = d.dx * k;
      _touch.ky = d.dy * k;
    }
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_zone == 1)
      _touch.go(_touch.p(now).roundToDouble(), now, reducedMotion);
    if (_zone == 2) {
      _touch.pulling = false;
      _touch.kFromX = _touch.kx;
      _touch.kFromY = _touch.ky;
      _touch.kAt = now;
      _touch.last = now;
    }
    _zone = 0;
    _present();
    wake();
  }

  void _adjust(double delta) {
    if (!_touchable) return;
    _touch.takeOver(now, reducedMotion);
    final from = _touch.p(now).roundToDouble();
    final to = math.min(9.0, math.max(0.0, from + delta));
    _touch.go(to, now, reducedMotion);
    if (from != to) HapticFeedback.selectionClick();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _shownHour.toDouble(), w = _M.wind(p).round();
    String value(double q) {
      final v = _M.wind(q).round();
      return '${_M.hour(q)}, $v kilometres per hour, gusts ${(_M.wind(q) * 1.4).round()}';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final ox = (_size.width - 393) / 2, fy = _size.height / 852;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _painter)),
              Positioned(
                left: ox + 26,
                top: 70 * fy,
                width: 300,
                height: 220 * fy,
                child: Semantics(
                  header: true,
                  label:
                      'Harbour Park, north-east wind, $w kilometres per hour',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: ox + 20,
                top: 694 * fy,
                width: 353,
                height: 128,
                child: Semantics(
                  label: 'Wind',
                  hint: 'Swipe up or down to change the hour',
                  value: value(p),
                  increasedValue: value(math.min(9, p + 1)),
                  decreasedValue: value(math.max(0, p - 1)),
                  onIncrease: () => _adjust(1),
                  onDecrease: () => _adjust(-1),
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

extension on KiteWindFrame {
  double get _wn => (_M.wind(p) - 10) / 16;
  double get _ph => 2 * math.pi * t / 8;
  double get _s => .25 + .75 * _wn;

  double kx(Size size) =>
      (size.width - 393) / 2 +
      300 +
      10 * _s * math.sin(3 * _ph) +
      4 * math.sin(7 * _ph) +
      x;
  double ky(Size size) =>
      (196 -
              18 * _wn +
              8 * _s * math.sin(5 * _ph + 1) +
              3 * math.cos(4 * _ph)) *
          size.height /
          852 +
      y;
  double get rot =>
      (14 + 6 * _s * math.sin(3 * _ph + .6) + 2 * math.sin(8 * _ph)) *
      math.pi /
      180;
}

const _plain = [
  ui.FontFeature.disable('kern'),
  ui.FontFeature.disable('liga'),
  ui.FontFeature.disable('calt'),
];

TextStyle _style(String face, double size, int color, [double tracking = 0]) =>
    TextStyle(
      fontFamily: 'KiteWindCard$face',
      fontSize: size,
      color: rgb(color),
      letterSpacing: tracking,
      fontFeatures: _plain,
    );

final _place = _style('InterSemiBold', 13, 0xDFF1FF, 4);
final _speed = _style('InterDisplayBold', 132, 0xFFFFFF, -7);
final _gusts = _style('InterDisplayBold', 24, 0xFFFFFF);
final _note = _style('InterMedium', 16, 0xE6F4FF);
final _today = _style('InterSemiBold', 15, 0x0E3A66);
final _reading = _style('InterMedium', 13, 0x5D86AE);
final _tick = _style('InterMedium', 11, 0x5D86AE);

const _hours = ['9 am', '12 pm', '3 pm', '6 pm'];

class _KiteWindPainter extends CustomPainter {
  _KiteWindPainter(this.f, Listenable repaint) : super(repaint: repaint);
  final KiteWindFrame f;

  final _path = Path();
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.butt
    ..strokeJoin = StrokeJoin.miter;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _kiteShadow = Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = ColorFilter.mode(rgb(0x003C8C, .25), BlendMode.srcIn)
    ..imageFilter = ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2);
  final _cardShadow = Paint()
    ..color = rgb(0x003C8C, .18)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13 / 3);
  final _tail = Float64List(22);
  Paint? _sky;
  double _skyHeight = -1;

  /// Glyph runs as the Swift build sets them: advances plus [style]'s tracking, no kerning.
  void _text(
    Canvas canvas,
    String copy,
    TextStyle style,
    double x,
    double y, [
    double align = 0,
  ]) {
    final painter = textPainter(copy, style);
    final track = style.letterSpacing ?? 0;
    final width = painter.width - track;
    paintBaseline(canvas, painter, x - track / 2 - width * align, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ox = (size.width - 393) / 2, fy = size.height / 852;
    final w = _M.wind(f.p), wn = (w - 10) / 16, ph = 2 * math.pi * f.t / 8;
    if (_skyHeight != size.height) {
      _skyHeight = size.height;
      _sky = Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [rgb(0x1E8EF0), rgb(0x3FB0FF), rgb(0x8FD3FF)],
          const [0, .6, 1],
        );
    }
    canvas.drawRect(Offset.zero & size, _sky!);

    final kx = f.kx(size), ky = f.ky(size), rot = f.rot;
    final sr = math.sin(rot), cr = math.cos(rot);
    final bx = kx - 8 * sr, by = ky + 8 * cr;
    const tip = 161.2 / 2 - 2;
    final ex = kx - tip * sr, ey = ky + tip * cr;
    final ax = ox - 30, ay = 820 * fy, sag = 60 * (1 - wn) + 18;
    _path
      ..reset()
      ..moveTo(bx, by)
      ..quadraticBezierTo(
        (bx + ax) / 2 + sag * .6,
        (by + ay) / 2 + sag,
        ax,
        ay,
      );
    _stroke
      ..color = rgb(0xFFFFFF, .85)
      ..strokeWidth = 1;
    canvas.drawPath(_path, _stroke);

    final ang = rot + math.pi / 2 - .15 + .25 * (1 - wn);
    final ca = math.cos(ang), sa = math.sin(ang);
    final cn = math.cos(ang + math.pi / 2), sn = math.sin(ang + math.pi / 2);
    _tail[0] = ex;
    _tail[1] = ey;
    _path
      ..reset()
      ..moveTo(ex, ey);
    for (var i = 1; i <= 10; i++) {
      final d = i * 21.0;
      final wave = (7 + 12 * wn) * math.sin(ph * 5 - i * .75) * (i / 10 + .3);
      final px = ex + ca * d + cn * wave, py = ey + sa * d + sn * wave;
      _tail[i * 2] = px;
      _tail[i * 2 + 1] = py;
      _path.lineTo(px, py);
    }
    _stroke
      ..color = rgb(0xFFFFFF, .9)
      ..strokeWidth = 1.4;
    canvas.drawPath(_path, _stroke);
    _path
      ..reset()
      ..moveTo(0, 0)
      ..lineTo(-9, -5.5)
      ..lineTo(-9, 5.5)
      ..close()
      ..moveTo(0, 0)
      ..lineTo(9, -5.5)
      ..lineTo(9, 5.5)
      ..close();
    for (var i = 1; i <= 10; i++) {
      final px = _tail[i * 2], py = _tail[i * 2 + 1];
      final a =
          math.atan2(py - _tail[i * 2 - 1], px - _tail[i * 2 - 2]) +
          math.pi / 2 +
          .4 * math.sin(ph * 5 - i);
      canvas
        ..save()
        ..translate(px, py)
        ..rotate(a);
      _fill.color = rgb(i.isOdd ? 0xFFD21E : 0xFFB800);
      canvas
        ..drawPath(_path, _fill)
        ..restore();
    }

    final kite = KiteWindCardResources.kite;
    if (kite != null) {
      final src = Rect.fromLTWH(
        0,
        0,
        kite.width.toDouble(),
        kite.height.toDouble(),
      );
      const dst = Rect.fromLTWH(-59, -80.6, 118, 161.2);
      // Translated in screen space before turning, so the shadow falls straight down.
      canvas
        ..save()
        ..translate(kx, ky + 8 / 3)
        ..rotate(rot)
        ..drawImageRect(kite, src, dst, _kiteShadow)
        ..restore()
        ..save()
        ..translate(kx, ky)
        ..rotate(rot)
        ..drawImageRect(kite, src, dst, _image)
        ..restore();
    }
    final clouds = KiteWindCardResources.clouds;
    if (clouds != null) {
      canvas.drawImageRect(
        clouds,
        Rect.fromLTWH(0, 0, clouds.width.toDouble(), clouds.height.toDouble()),
        Rect.fromLTWH(ox - 50 + 8 * math.sin(ph), 590 * fy, 491, 221.8),
        _image,
      );
    }

    final speed = w.round();
    _text(canvas, 'HARBOUR PARK · NE WIND', _place, ox + 30, 92 * fy);
    _text(canvas, '$speed', _speed, ox + 26, 214 * fy);
    _text(
      canvas,
      'km/h · gusts ${(w * 1.4).round()}',
      _gusts,
      ox + 30,
      250 * fy,
    );
    _text(
      canvas,
      w < 24 ? 'Good kite weather until 6 pm.' : 'Strong gusts: hold on tight.',
      _note,
      ox + 30,
      280 * fy,
    );

    final top = 694 * fy;
    double y(double v) => top + v - 694;
    canvas.drawRRect(
      RRect.fromLTRBR(
        ox + 20,
        top + 8 / 3,
        ox + 373,
        top + 8 / 3 + 128,
        const Radius.circular(26),
      ),
      _cardShadow,
    );
    _fill.color = rgb(0xF6FBFF);
    canvas.drawRRect(
      RRect.fromLTRBR(
        ox + 20,
        top,
        ox + 373,
        top + 128,
        const Radius.circular(26),
      ),
      _fill,
    );
    _text(canvas, 'Today', _today, ox + 40, y(724));
    _text(
      canvas,
      '${_M.hour(f.p)} · $speed km/h',
      _reading,
      ox + 353,
      y(724),
      1,
    );
    for (var i = 0; i < 10; i++) {
      final h = 8 + _M.winds[i] * 1.5, bx = ox + 46 + i * 31.4;
      _fill.color = rgb((i - f.p).abs() < .5 ? 0x1E8EF0 : 0xCFE6FA);
      canvas.drawRRect(
        RRect.fromLTRBR(
          bx,
          y(792) - h,
          bx + 12,
          y(792),
          const Radius.circular(4),
        ),
        _fill,
      );
    }
    final sx = ox + 52 + f.p * 31.4;
    _stroke
      ..color = rgb(0x1E8EF0)
      ..strokeWidth = 2;
    canvas.drawLine(Offset(sx, y(742)), Offset(sx, y(796)), _stroke);
    _fill.color = rgb(0x1E8EF0);
    canvas.drawCircle(Offset(sx, y(742)), 5, _fill);
    for (var i = 0; i < 4; i++) {
      _text(canvas, _hours[i], _tick, ox + 52 + i * 3 * 31.4, y(812), .5);
    }
    if (f.finger > 0) {
      _fill.color = rgb(0x0E3A66, .2 * f.finger);
      canvas.drawCircle(Offset(sx, y(768)), 22, _fill);
    }
  }

  @override
  bool shouldRepaint(_KiteWindPainter old) => false;
}
