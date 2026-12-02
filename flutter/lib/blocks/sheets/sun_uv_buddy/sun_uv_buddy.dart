import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = SunUvBuddyMotion;
typedef _T = SunUvBuddyTheme;

const _regular = 'SunUvBuddyInterRegular';
const _medium = 'SunUvBuddyInterMedium';
const _semibold = 'SunUvBuddyInterSemiBold';
const _nunito = 'SunUvBuddyNunitoExtraBold';

/// A UV-index sheet with a sun that has a face: it shrinks and dozes when the UV is low, grows rays
/// and puts on sunglasses when it is high, and looks at the hour picked on the bar chart below. Drag
/// along the bars to scrub the hours (the stem bends with the speed), tap a day chip for another
/// forecast, tap the sun to squish it.
class SunUvBuddy extends StatefulWidget {
  const SunUvBuddy({super.key, this.autoPlay = true, this.previewTime});

  /// Scrubs to the evening and back, then visits today and returns to Thursday (9 s).
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [SunUvBuddyMotion.loop]).
  final double? previewTime;

  @override
  State<SunUvBuddy> createState() => SunUvBuddyState();
}

class SunUvBuddyState extends State<SunUvBuddy>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _SunUvBuddyPainter(this, _repaint);
  SunUvBuddyDriver driver = SunUvBuddyDriver();
  final _preview = SunUvBuddyDriver();
  final live = SunUvBuddyLive();

  double _clock = 0, _chipAt = -10, _lastT = 0, _startX = 0, _touchedAt = -10;
  int _zone = 0, _lastHour = 3;
  int? _pointer;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _sample(0);
  }

  void _fontsChanged() => _repaint.value++;

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    driver = SunUvBuddyDriver();
    _clock = 0;
    _lastHour = 3;
  }

  @override
  void didUpdateWidget(SunUvBuddy oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _sample(0);
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _sample(0);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion || _pointer != null || _clock - _touchedAt < 1);

  @override
  void onTick(double now, double dt) => _sample(math.min(dt, .05));

  void _sample(double dt) {
    final reduced = reducedMotion;
    final pinned = widget.previewTime;
    final SunUvBuddyDriver d;
    double base;
    _clock += dt;
    if (pinned != null) {
      final p = pinned % _M.loop;
      d = _preview
        ..mode = 0
        ..t = p
        ..amb = p
        ..dragging = false
        ..squishAt = -1;
      base = d.step(0, _clock, false);
    } else {
      d = driver;
      base = d.step(dt, _clock, _auto);
    }
    final tau = base - d.at;
    if (pinned != null || reduced) {
      d
        ..size = _M.sizeFor(_M.uvAt(d.hour, d.from, d.to, reduced ? 10 : tau))
        ..sizeV = 0;
    }
    live
      ..amb = reduced ? 0 : d.amb
      ..hour = d.hour
      ..hourV = reduced ? 0 : d.hourV
      ..from = d.from
      ..to = d.to
      ..tau = reduced ? 10 : tau
      ..size = d.size
      ..squish = d.squishAt < 0 || reduced ? -1 : _clock - d.squishAt
      ..dayPress = math.max(0, 1 - (_clock - _chipAt) / .25);
    _repaint.value++;
  }

  double get _scale =>
      (context.findRenderObject()! as RenderBox).size.width / _T.refW;

  double _hourAt(double x) => math.max(
    0,
    math.min(10, (x - _T.barsX0 - _T.barsW / 2) / (_T.barsW + _T.barsGap)),
  );

  void _touch(Offset local, int phase) {
    final s = _scale;
    final x = local.dx / s, y = local.dy / s;
    final reduced = reducedMotion;
    _touchedAt = _clock;
    switch (phase) {
      case 0:
        driver.takeOver(_clock);
        _startX = x;
        _lastT = _clock;
        if (y > _T.sheetBottom - 8 && y < _T.barsLabelY + 20) {
          _zone = 1;
          driver
            ..dragging = true
            ..hourV = 0
            ..hour = _hourAt(x);
          _lastHour = driver.hour.round();
          HapticFeedback.selectionClick();
        } else if ((y - _T.chipsY).abs() < 24) {
          _zone = 2;
        } else if (math.sqrt(
              (x - _T.sunX) * (x - _T.sunX) + (y - _T.sunY) * (y - _T.sunY),
            ) <
            _T.sunR * 1.15) {
          _zone = 3;
        } else {
          _zone = 0;
        }
      case 1:
        if (_zone != 1) return;
        driver.last = _clock;
        final dt = math.max(1 / 240, _clock - _lastT);
        final next = _hourAt(x);
        driver
          ..hourV = driver.hourV * .6 + ((next - driver.hour) / dt) * .4
          ..hour = next;
        _lastT = _clock;
        final step = next.round();
        if (step != _lastHour) {
          _lastHour = step;
          HapticFeedback.selectionClick();
        }
      default:
        driver.last = _clock;
        if (_zone == 1) {
          driver
            ..dragging = false
            ..hourAim = math.max(
              0,
              math.min(10, (driver.hour + driver.hourV * .08).roundToDouble()),
            );
          if (reduced) {
            driver
              ..hour = driver.hourAim
              ..hourV = 0;
          }
          break;
        }
        if ((x - _startX).abs() >= 10) break;
        if (_zone == 2) {
          for (var i = 0; i < 5; i++) {
            if (x > _T.chipsX[i] - 4 && x < _T.chipsX[i] + _T.chipsW[i] + 4) {
              if (driver.pickDay(i, _clock)) {
                _chipAt = _clock;
                HapticFeedback.lightImpact();
              }
              break;
            }
          }
        } else if (_zone == 3 && !reduced) {
          driver
            ..squishAt = _clock
            ..sizeV -= 1.6;
          HapticFeedback.mediumImpact();
        }
    }
    _sample(0);
    wake();
  }

  void nextDay() {
    driver.takeOver(_clock);
    driver.pickDay((driver.to + 1) % _T.forecast.length, _clock);
    _touchedAt = _clock;
    _sample(0);
    wake();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label:
        "UV index, Thursday. From 12:00 it will be moderate, 3. Sunscreen and a cap won't hurt.",
    hint: 'Double tap for the next day.',
    onTap: nextDay,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null || widget.previewTime != null) return;
        _pointer = e.pointer;
        _touch(e.localPosition, 0);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _touch(e.localPosition, 1);
      },
      onPointerUp: (e) {
        if (e.pointer != _pointer) return;
        _pointer = null;
        _touch(e.localPosition, 2);
      },
      onPointerCancel: (e) {
        if (e.pointer != _pointer) return;
        _pointer = null;
        _touch(e.localPosition, 2);
      },
      child: CustomPaint(painter: _painter, size: Size.infinite),
    ),
  );
}

class _SunUvBuddyPainter extends CustomPainter {
  _SunUvBuddyPainter(this.state, Listenable repaint) : super(repaint: repaint);
  final SunUvBuddyState state;

  final _fill = Paint();
  final _line = Paint()..style = PaintingStyle.stroke;
  final _layer = Paint();
  final _body = Path();
  final _path = Path();

  static const _tau = math.pi * 2;

  static Color _mixColor(int a, int b, double k) {
    int ch(int s) => _M
        .mix(((a >> s) & 255).toDouble(), ((b >> s) & 255).toDouble(), k)
        .round();
    return Color.fromARGB(255, ch(16), ch(8), ch(0));
  }

  static Color _skyColor(int cold, int warm, int hot, double uv) {
    int ch(int s) => _M
        .mix(
          _M.mix(
            ((cold >> s) & 255).toDouble(),
            ((warm >> s) & 255).toDouble(),
            _M.smooth(uv / 3),
          ),
          ((hot >> s) & 255).toDouble(),
          _M.smooth(uv - 4),
        )
        .round();
    return Color.fromARGB(255, ch(16), ch(8), ch(0));
  }

  void _rect(
    Canvas c,
    double x,
    double y,
    double w,
    double h,
    double r,
    Color color,
  ) {
    _fill.color = color;
    if (r <= 0) {
      c.drawRect(Rect.fromLTWH(x, y, w, h), _fill);
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(math.min(r, math.min(w, h) / 2)),
        ),
        _fill,
      );
    }
  }

  void _circle(Canvas c, double x, double y, double r, Color color) {
    _fill.color = color;
    c.drawCircle(Offset(x, y), r, _fill);
  }

  void _stroke(
    Canvas c,
    double x,
    double y,
    double x1,
    double y1,
    Color color,
    double width, [
    bool round = false,
  ]) {
    _line
      ..color = color
      ..strokeWidth = width
      ..strokeCap = round ? StrokeCap.round : StrokeCap.butt;
    c.drawLine(Offset(x, y), Offset(x1, y1), _line);
  }

  /// Swift's `text(...)`: the baseline at [cy] + 0.36 size (or at [cy]), [anchor] 0 left, .5 centre.
  void _text(
    Canvas c,
    String value,
    double x,
    double cy,
    double size,
    String face,
    Color ink, {
    double anchor = .5,
    bool baseline = false,
  }) {
    final p = textPainter(value, typeStyle(size, ink, family: face));
    paintBaseline(c, p, x, cy + (baseline ? 0 : size * .36), anchor: anchor);
  }

  double _width(String value, double size, String face) => textPainter(
    value,
    typeStyle(size, const Color(0xFF000000), family: face),
  ).width;

  double _barX(int i) => _T.barsX0 + i * (_T.barsW + _T.barsGap);

  double _heightFor(double v) {
    const h = _T.barsH;
    final i = math.max(0, math.min(h.length - 2, v.floor()));
    return _M.mix(h[i], h[i + 1], math.max(0, math.min(1, v - i)));
  }

  Color _barColor(double v) {
    if (v < 2.5) return rgb(_T.barLow);
    if (v < 3) return _mixColor(_T.barLow, _T.barMid, (v - 2.5) * 2);
    if (v < 5.5) return rgb(_T.barMid);
    return _mixColor(_T.barMid, _T.barHigh, math.min(1, (v - 5.5) * 2));
  }

  bool _open(Canvas c, Rect bounds, double alpha, [double blur = 0]) {
    if (alpha <= .001) return false;
    if (alpha < .999 || blur > .01) {
      _layer
        ..color = Color.fromRGBO(255, 255, 255, alpha)
        ..imageFilter = blur > .01
            ? ui.ImageFilter.blur(
                sigmaX: blur,
                sigmaY: blur,
                tileMode: TileMode.decal,
              )
            : null;
      c.saveLayer(bounds, _layer);
    } else {
      c.save();
    }
    return true;
  }

  void _paintSun(Canvas c, SunUvBuddyLive live, double uv) {
    final radius = _T.sunR * live.size;
    final squash = live.squish >= 0
        ? .06 *
              math.sin(math.pi * math.min(1, live.squish / .5)) *
              math.exp(-live.squish * 3)
        : 0.0;
    final breathe = .012 * math.sin(_tau * 2 * live.amb / _M.loop);
    final rays = _M.smooth(uv - 3.4);
    if (rays > .01) {
      final spin = 360 * live.amb / _M.loop / 3;
      for (var k = 0; k < 12; k++) {
        final angle = (k * 30 + spin) * math.pi / 180;
        final inner = radius * 1.12;
        final outer =
            radius * (1.3 + .06 * math.sin(_tau * 2 * live.amb / _M.loop + k));
        _stroke(
          c,
          _T.sunX + math.cos(angle) * inner,
          _T.sunY + math.sin(angle) * inner,
          _T.sunX + math.cos(angle) * outer,
          _T.sunY + math.sin(angle) * outer,
          rgb(_T.sun, .55 * rays),
          7,
          true,
        );
      }
    }
    final glow = .22 * _M.smooth(uv / 3) + .4 * _M.smooth(uv - 4);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.radial(
        const Offset(_T.sunX, _T.sunY),
        radius * 1.6,
        [rgb(0xFFE97A, glow), rgb(0xFFE97A, 0)],
      );
    c.drawCircle(const Offset(_T.sunX, _T.sunY), radius * 1.6, _fill);
    _fill.shader = null;

    c
      ..save()
      ..translate(_T.sunX, _T.sunY + radius * .9)
      ..scale(1 + squash + breathe, 1 - squash - breathe * .6)
      ..translate(0, -radius * .9);
    final phase = _tau * live.amb / _M.loop;
    _body.reset();
    for (var k = 0; k <= 120; k++) {
      final a = k / 120 * _tau;
      final rr =
          radius *
          (1 +
              .05 * math.cos(14 * a + phase) +
              .01 * math.sin(3 * a - phase * 2));
      if (k == 0) {
        _body.moveTo(math.cos(a) * rr, math.sin(a) * rr);
      } else {
        _body.lineTo(math.cos(a) * rr, math.sin(a) * rr);
      }
    }
    _body.close();
    _fill.color = rgb(_T.sun);
    c.drawPath(_body, _fill);
    _rect(
      c,
      radius * .42,
      radius * .62,
      radius * .78,
      radius * .19,
      3,
      rgb(_T.sun),
    );
    _rect(
      c,
      radius * 1.06,
      radius * .24,
      radius * .15,
      radius * .55,
      3,
      rgb(_T.sun),
    );
    final fx = radius * .38, fy = -radius * .16;
    final sleepy = 1 - _M.smooth(uv / .8);
    final shades = _M.smooth(uv - 4.2);
    final eyeHeight = _M.mix(7.5, 1.6, sleepy);
    final look = math.max(
      -1.0,
      math.min(
        1.0,
        (_barX(0) +
                _T.barsW / 2 +
                live.hour * (_T.barsW + _T.barsGap) -
                _T.sunX) /
            160,
      ),
    );
    for (var eye = 0; eye < 2; eye++) {
      final ex = fx + (eye == 0 ? -6.5 : 6.5) + 2.6 * look;
      _rect(c, ex - 2.4, fy - eyeHeight / 2, 4.8, eyeHeight, 1.6, rgb(_T.ink));
    }
    final open = _M.smooth((uv - 1) / 2);
    _path
      ..reset()
      ..moveTo(fx - 4, fy + 9)
      ..quadraticBezierTo(fx, fy + 13 + 3 * open, fx + 4, fy + 9)
      ..close();
    _fill.color = rgb(_T.ink);
    c.drawPath(_path, _fill);
    if (shades > .01) {
      c
        ..save()
        ..translate(0, (1 - shades) * -26);
      final ink = rgb(0x17181C, shades);
      _rect(c, fx - 15, fy - 6, 13, 10, 4, ink);
      _rect(c, fx + 2, fy - 6, 13, 10, 4, ink);
      _stroke(c, fx - 2, fy - 3, fx + 2, fy - 3, ink, 2);
      _stroke(c, fx - 15, fy - 3, fx - 24, fy - 6, ink, 2);
      _rect(c, fx - 12, fy - 4.5, 4, 2.2, 1, rgb(0xFFFFFF, .35 * shades));
      c.restore();
    }
    if (sleepy > .3) {
      final zy = fy - 14 - 4 * math.sin(_tau * 3 * live.amb / _M.loop);
      if (_open(
        c,
        Rect.fromLTWH(fx + 14, zy - 20, 20, 28),
        (sleepy - .3) * .8,
      )) {
        _text(
          c,
          'z',
          fx + 18,
          zy,
          13,
          _nunito,
          rgb(_T.ink),
          anchor: 0,
          baseline: true,
        );
        c.restore();
      }
    }
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = canvas;
    final live = state.live;
    _fill.color = rgb(_T.page);
    c.drawRect(Offset.zero & size, _fill);
    final scale = size.width / _T.refW;
    c
      ..save()
      ..clipRect(Offset.zero & size)
      ..scale(scale);
    final uv = _M.uvAt(live.hour, live.from, live.to, live.tau);
    _rect(c, 0, -20, 402, _T.sheetY + 40, 0, rgb(_T.map));
    final white60 = rgb(0xFFFFFF, .6);
    _stroke(c, 40, -10, 120, 70, white60, 1.2);
    _stroke(c, 230, -10, 210, 70, white60, 1.2);
    _stroke(c, 300, 20, 402, 0, white60, 1.2);
    final top = _skyColor(0xEEF2FA, _T.cardTop, 0xFFF1C2, uv);
    final bottom = _skyColor(0xDCE5F4, _T.cardBottom, 0xFFD27A, uv);
    _fill
      ..color = const Color(0xFFFFFFFF)
      ..shader = ui.Gradient.linear(
        const Offset(0, _T.sheetY),
        const Offset(0, _T.sheetBottom),
        [top, bottom],
      );
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, _T.sheetY, 402, _T.sheetBottom - _T.sheetY),
        const Radius.circular(_T.sheetR),
      ),
      _fill,
    );
    _fill.shader = null;
    _text(c, _T.title, 201, _T.titleY, _T.titleSize, _semibold, rgb(_T.ink));
    _text(c, _T.place, 201, _T.placeY, _T.placeSize, _regular, rgb(_T.grey));
    _circle(c, _T.closeX, _T.closeY, _T.closeR, rgb(_T.ink, .06));
    _stroke(
      c,
      _T.closeX - 6,
      _T.closeY - 6,
      _T.closeX + 6,
      _T.closeY + 6,
      rgb(_T.ink),
      1.9,
      true,
    );
    _stroke(
      c,
      _T.closeX + 6,
      _T.closeY - 6,
      _T.closeX - 6,
      _T.closeY + 6,
      rgb(_T.ink),
      1.9,
      true,
    );
    for (var i = 0; i < 5; i++) {
      final on = i == live.to;
      final press = on ? 1 - .04 * live.dayPress : 1.0;
      final w = _T.chipsW[i];
      c
        ..save()
        ..translate(_T.chipsX[i] + w / 2, _T.chipsY)
        ..scale(press);
      _rect(
        c,
        -w / 2,
        -_T.chipsH / 2,
        w,
        _T.chipsH,
        _T.chipsH / 2,
        rgb(on ? _T.chipOn : _T.chip),
      );
      final tw = _width(_T.days[i], 15, _medium);
      final x0 = -(tw + 12) / 2;
      _circle(c, x0 + 3.5, 0, 3.5, rgb(i == 4 ? _T.green : _T.yellow));
      _text(
        c,
        _T.days[i],
        x0 + 12,
        0,
        15,
        _medium,
        rgb(on ? 0xFFFFFF : _T.ink),
        anchor: 0,
      );
      c.restore();
    }
    _paintSun(c, live, uv);

    final near = math.max(0, math.min(10, live.hour.round()));
    final nuv = _M
        .uvAt(near.toDouble(), live.from, live.to, live.tau)
        .roundToDouble();
    final soft = _M.smooth((live.hour - near).abs() * 2.2);
    final alpha = 1 - .75 * soft;
    final words = _T.words(nuv);
    final head =
        '${near == 3 ? 'From' : 'At'} ${_T.hours[near]}:00 it will be ${words.$1}';
    if (_open(
      c,
      const Rect.fromLTWH(0, 400, 402, 160),
      alpha,
      soft > .02 ? 3.2 * soft : 0,
    )) {
      final k = math.min(1.0, 366 / _width(head, _T.headlineSize, _nunito));
      c
        ..save()
        ..translate(201, _T.headlineY)
        ..scale(k);
      _text(c, head, 0, 0, _T.headlineSize, _nunito, rgb(_T.ink));
      c.restore();
      _circle(c, _T.badgeX, _T.badgeY, _T.badgeR, _barColor(nuv));
      _text(
        c,
        '${nuv.toInt()}',
        _T.badgeX,
        _T.badgeY,
        14,
        _semibold,
        rgb(_T.ink),
      );
      for (var i = 0; i < 2; i++) {
        _text(
          c,
          words.$2[i],
          201,
          _T.lineY[i],
          _T.lineSize,
          _regular,
          rgb(_T.ink),
        );
      }
      c.restore();
    }

    final props = _M.smooth((uv - 1.6) / 1.2);
    if (props > .01) {
      final ink = rgb(_T.ink, props);
      final s = 1.25 * (.7 + .3 * props);
      c
        ..save()
        ..translate(182, _T.iconsY)
        ..scale(s);
      _rect(c, -6, -10, 12, 20, 2.5, ink);
      _rect(c, -4, -12.5, 8, 3, 0, ink);
      _circle(c, 0, -1, 2.6, rgb(_T.yellow, props));
      c
        ..restore()
        ..save()
        ..translate(222, _T.iconsY + 1)
        ..scale(s);
      _path
        ..reset()
        ..moveTo(-12, 4)
        ..cubicTo(-12, -8, 6, -10, 8, 2)
        ..lineTo(14, 4)
        ..lineTo(12, 7)
        ..lineTo(-12, 7)
        ..close();
      _fill.color = ink;
      c
        ..drawPath(_path, _fill)
        ..restore();
    }

    final hx = _barX(0) + _T.barsW / 2 + live.hour * (_T.barsW + _T.barsGap);
    final vTop = _M.barValue(near, live.from, live.to, live.tau);
    final by = _T.barsBottom - _heightFor(vTop);
    final bend = math.max(-26.0, math.min(26.0, -live.hourV * 9));
    _path
      ..reset()
      ..moveTo(hx, _T.sheetBottom - 4)
      ..quadraticBezierTo(hx + bend, (_T.sheetBottom + by) / 2, hx, by);
    _line
      ..color = rgb(_T.sunDeep)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.butt;
    c.drawPath(_path, _line);
    _circle(c, hx, _T.sheetBottom - 2, 5, rgb(_T.cardBottom));
    for (var i = 0; i < 11; i++) {
      final value = _M.barValue(i, live.from, live.to, live.tau);
      final nearness = math.exp(-math.pow(i - live.hour, 2) / .35);
      final height =
          _heightFor(value) + 7 * nearness * math.min(1, live.hourV.abs() / 3);
      final x = _barX(i);
      _rect(
        c,
        x,
        _T.barsBottom - height,
        _T.barsW,
        height + 6,
        6,
        _barColor(value),
      );
      final label = value.round();
      _text(
        c,
        '$label',
        x + _T.barsW / 2,
        _T.barsBottom - 17,
        15,
        _medium,
        rgb(label == 0 ? 0x9A9CA4 : _T.ink),
      );
      _text(
        c,
        _T.hours[i],
        x + _T.barsW / 2,
        _T.barsLabelY,
        13.5,
        _regular,
        rgb(_T.grey),
      );
    }
    _rect(c, 0, _T.barsBottom, 402, 8, 0, rgb(_T.page));
    _rect(c, 0, 820, 402, 200, 26, rgb(0xFFFFFF));
    _text(
      c,
      _T.learn,
      22,
      _T.learnY + 8,
      22,
      _nunito,
      rgb(_T.ink),
      anchor: 0,
      baseline: true,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_SunUvBuddyPainter oldDelegate) => false;
}
