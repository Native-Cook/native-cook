import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

/// Swift's IslandSleepDialMotion: the 9 s script of the sleep length and the "Sleep well" cloud bank.
abstract final class IslandSleepDialMotion {
  static const double loop = 9;

  static double clamp(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double smoother(double k) {
    final x = clamp(k);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  /// The script's sleep length (hours) at [time].
  static double hoursAt(double time) {
    final t = time % loop;
    if (t >= 1 && t < 3) return 6 + 3 * smoother((t - 1) / 2);
    if (t >= 3 && t < 3.6) return 9;
    if (t >= 3.6 && t < 7.6) return 9 - smoother(t - 3.6);
    if (t >= 7.6 && t < 8.8) return 8 - 2 * smoother((t - 7.6) / 1.2);
    return 6;
  }

  static double cloudAt(double time) {
    final t = time % loop;
    return t >= 5.6 && t < 7.6
        ? smoother((t - 5.6) / .8) * (1 - smoother((t - 7) / .6))
        : 0;
  }

  static int quarter(double h) => (h * 4 + .5).floor();

  static String duration(double h) {
    final m = quarter(h) * 15;
    return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
  }

  static String wake(double h) {
    final m = (23 * 60 + quarter(h) * 15) % (24 * 60);
    final hh = m ~/ 60;
    final shown = hh == 0 ? 12 : (hh > 12 ? hh - 12 : hh);
    return '$shown:${(m % 60).toString().padLeft(2, '0')} ${hh < 12 ? 'AM' : 'PM'}';
  }
}

typedef _M = IslandSleepDialMotion;

/// A bedtime screen at night: "Tonight", the sleep length ("6h 00m") and "Bedtime 11:00 PM · Wake 5:00 AM" over a
/// starry gradient; a ring dial with a moon on it circles a small floating island (a house with lit windows,
/// pines, fireflies that come out as the night gets longer); a "Rain on a tin roof" chip and a "Set alarm"
/// button at the bottom. Setting the alarm rolls a bank of clouds over the island with "Sleep well".
///
/// [autoPlay] runs a 9 s loop: the moon sweeps from 6 h to 9 h, eases back to 8 h, the clouds roll in and out,
/// and it returns to 6 h. Touch: drag the moon round the dial (quarter-hour steps from 4 h to 11 h, a selection
/// haptic per step), tap Set alarm (a success haptic and the clouds); 3.5 s after the last touch, once the
/// dial is back at 6 h, the loop runs again. Reduce Motion: no twinkle or bob and no script; the fireflies
/// still drift, as in the source.
class IslandSleepDial extends StatefulWidget {
  const IslandSleepDial({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = IslandSleepDialMotion.loop;

  @override
  State<IslandSleepDial> createState() => IslandSleepDialState();
}

class IslandSleepDialState extends State<IslandSleepDial>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final _painter = _IslandPainter(this, _repaint);

  // Swift's IslandSleepDialClock.
  double clock = 0, hours = 6, cloud = 0, drag = 0, dragK = 0;
  double _a0 = 0, _h0 = 6, _lastTouch = -100, _loopT = 0, _setAt = -10;
  bool _scripted = false, busy = false;
  int _lastStep = 24;

  int? _pointer;
  Offset _down = Offset.zero;
  bool _active = false, _onButton = false, pressed = false;
  String _label = '';

  // Screen geometry (Swift's IslandSleepDialArt).
  double w = 393, h = 852, top = 59, bottom = 34;
  double get cx => w / 2;
  double get cy => (h * .44).roundToDouble();
  double get r => (w * .4).roundToDouble();
  double get s => (w * .2).roundToDouble();
  double get buttonY => h - bottom - 18 - 28;

  /// The sleep length on screen.
  double get shownHours =>
      widget.previewTime != null ? _M.hoursAt(widget.previewTime!) : hours;
  double get shownCloud =>
      widget.previewTime != null ? _M.cloudAt(widget.previewTime!) : cloud;
  double get time => widget.previewTime ?? clock;

  bool get _canPauseReduced => hours < 5 && !busy && drag == 0 && dragK < .001;

  @override
  bool get moving =>
      widget.previewTime == null && !(reducedMotion && _canPauseReduced);

  @override
  void onTick(double now, double wall) {
    wall = wall.clamp(0.0, .5);
    clock += wall;
    final dt = math.min(wall, .05);
    dragK += (drag - dragK) * (1 - math.exp(-12 * dt));
    if (widget.autoPlay &&
        !reducedMotion &&
        drag == 0 &&
        clock - _lastTouch > 3.5 &&
        (_scripted || ((hours - 6).abs() < .01 && cloud < .001))) {
      if (!_scripted) {
        _scripted = true;
        _loopT = 0;
      }
      _loopT = (_loopT + wall) % _M.loop;
      hours = _M.hoursAt(_loopT);
      cloud = _M.cloudAt(_loopT);
    } else {
      _scripted = false;
      final u = clock - _setAt;
      cloud = u >= 0 && u < 2
          ? _M.smoother(u / .8) * (1 - _M.smoother((u - 1.4) / .6))
          : 0;
      final step = _M.quarter(hours);
      if (step != _lastStep) {
        _lastStep = step;
        HapticFeedback.selectionClick();
      }
    }
    if (busy && cloud == 0 && drag == 0 && dragK < .001) busy = false;
    _present();
  }

  void _present() {
    final label = _M.duration(shownHours) + (shownCloud > .5 ? '+' : '');
    if (label != _label) {
      _label = label;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void didUpdateWidget(IslandSleepDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _pan(Offset p) {
    final a = math.atan2(p.dy - cy, p.dx - cx);
    if (drag == 0) {
      drag = 1;
      _scripted = false;
      _a0 = a;
      _h0 = hours;
    } else {
      var d = a - _a0;
      if (d > math.pi) d -= math.pi * 2;
      if (d < -math.pi) d += math.pi * 2;
      _a0 = a;
      _h0 = (_h0 + d / (math.pi * 2) * 12).clamp(3.7, 11.3);
      hours = (_M.quarter(_h0) / 4).clamp(4.0, 11.0);
      _lastTouch = clock;
    }
    busy = true;
    wake();
  }

  void _endPan() {
    drag = 0;
    _lastTouch = clock;
    wake();
  }

  /// Sets the alarm (the button, and its semantic tap).
  void setAlarm() {
    if (widget.previewTime != null) return;
    HapticFeedback.heavyImpact();
    _setAt = clock;
    _scripted = false;
    _lastTouch = clock;
    busy = true;
    wake();
  }

  /// A quarter hour more or less (the adjustable semantic action).
  void adjust(double delta) {
    if (widget.previewTime != null) return;
    hours = (hours + delta).clamp(4.0, 11.0);
    _scripted = false;
    _lastTouch = clock;
    HapticFeedback.selectionClick();
    _lastStep = _M.quarter(hours);
    wake();
    _present();
  }

  bool _inButton(Offset p) =>
      (p.dx - cx).abs() <= (w - 40) / 2 && (p.dy - buttonY).abs() <= 28;
  bool _inDial(Offset p) => (p.dy - cy).abs() <= r + 40;

  void _onDown(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _active = false;
    _onButton = _inButton(e.localPosition);
    if (_onButton) {
      pressed = true;
      _repaint.value++;
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition;
    if (_onButton) {
      final inside = _inButton(p);
      if (inside != pressed) {
        pressed = inside;
        _repaint.value++;
      }
      return;
    }
    if (!_inDial(_down)) return;
    if (!_active && (p - _down).distance >= 2) _active = true;
    if (_active) _pan(p);
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_onButton) {
      if (pressed && e is PointerUpEvent) setAlarm();
      pressed = false;
      _repaint.value++;
    } else if (_inDial(_down)) {
      _active = false;
      _endPan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final live = widget.previewTime == null;
    final hrs = shownHours, asleep = shownCloud > .5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        w = size.width;
        h = size.height;
        top = pad.top;
        bottom = pad.bottom;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onUp,
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned(
                left: 24,
                right: 24,
                top: top + 12,
                height: 87,
                child: Semantics(
                  container: true,
                  label:
                      'Tonight. Sleep length ${_M.duration(hrs)}. Bedtime 11:00 PM, wake ${_M.wake(hrs)}',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: cy - r - 40,
                height: 2 * r + 80,
                child: Semantics(
                  label: 'Sleep length dial. Drag the moon around the island',
                  value: _M.duration(hrs),
                  increasedValue: _M.duration(math.min(11, hrs + .25)),
                  decreasedValue: _M.duration(math.max(4, hrs - .25)),
                  onIncrease: live ? () => adjust(.25) : null,
                  onDecrease: live ? () => adjust(-.25) : null,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: h - bottom - 18 - 56 - 12 - 34,
                height: 34,
                child: Semantics(
                  label: 'Rain on a tin roof',
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                top: buttonY - 28,
                height: 56,
                child: Semantics(
                  container: true,
                  button: true,
                  label: asleep ? 'Alarm set' : 'Set alarm',
                  onTap: live ? setAlarm : null,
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

class _IslandPainter extends CustomPainter {
  _IslandPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final IslandSleepDialState state;
  final _fill = Paint();
  final _layer = Paint();
  final _ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10
    ..strokeCap = StrokeCap.round;
  final _rim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = rgb(0x9FB2FF);
  final _window = Paint()
    ..color = rgb(0xFFD36B)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  final _firefly = Paint()
    ..color = rgb(0xFFF2A6, .8)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
  final _halo = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);

  ui.Picture? _island;
  double _islandS = -1;
  ui.Gradient? _sky;
  double _skyH = -1;

  static const _dir = 'IslandSleepDial';
  static final _tonight = typeStyle(
    14,
    rgb(0x9FA9E0),
    family: '${_dir}InterSemiBold',
    kerning: .5,
  );
  static final _duration = typeStyle(
    44,
    const Color(0xFFFFFFFF),
    family: '${_dir}InterBold',
    tabular: true,
  );
  static final _bedtime = typeStyle(
    14,
    rgb(0xC9D2FF),
    family: '${_dir}InterRegular',
  );
  static final _sleep = typeStyle(
    28,
    rgb(0x2A3470),
    family: '${_dir}InterBold',
  );
  static final _chip = typeStyle(
    13,
    rgb(0xC9D2FF),
    family: '${_dir}InterSemiBold',
  );
  static final _chipIcon = typeStyle(
    16,
    rgb(0xC9D2FF),
    family: '${_dir}Ionicons',
  );
  static final _button = typeStyle(
    17,
    rgb(0x141A3C),
    family: '${_dir}InterSemiBold',
  );
  static final _buttonIcon = typeStyle(
    20,
    rgb(0x141A3C),
    family: '${_dir}Ionicons',
  );
  static final _rain = String.fromCharCode(62570),
      _alarm = String.fromCharCode(61709);
  static final _wakes = <int, String>{};
  static final _durations = <int, String>{};

  /// UIKit's label bitmap drawn at (x − width / 2, y): [text]'s top-centre at ([x], [y]).
  void _text(
    Canvas c,
    String text,
    TextStyle style,
    double x,
    double y, [
    double alpha = 1,
  ]) {
    if (alpha <= .001) return;
    final p = textPainter(text, style);
    final at = Offset(x - p.width / 2, y);
    if (alpha < .999) {
      c.saveLayer(
        at & p.size,
        _layer..color = Color.fromRGBO(255, 255, 255, alpha),
      );
      p.paint(c, at);
      c.restore();
    } else {
      p.paint(c, at);
    }
  }

  ui.Picture _islandPicture(double s) {
    if (_islandS == s && _island != null) return _island!;
    _island?.dispose();
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.translate(s * 1.5, s);
    final p = Paint();
    c.drawPath(
      Path()
        ..moveTo(-s * 1.05, 0)
        ..quadraticBezierTo(-s * .6, s * .9, -s * .1, s * 1.35)
        ..quadraticBezierTo(s * .25, s * .8, s * 1.05, 0)
        ..close(),
      p..color = rgb(0x5B4E8C),
    );
    c.drawPath(
      Path()
        ..moveTo(-s * .2, 0)
        ..quadraticBezierTo(s * .1, s * .7, -s * .1, s * 1.35)
        ..quadraticBezierTo(s * .5, s * .6, s * 1.05, 0)
        ..close(),
      p..color = rgb(0x463C73),
    );
    c.drawOval(
      Rect.fromLTWH(-s * 1.1, -s * .32, s * 2.2, s * .6),
      p..color = rgb(0x4F9E63),
    );
    c.drawOval(
      Rect.fromLTWH(-s, -s * .36, s * 2, s * .5),
      p..color = rgb(0x62B873),
    );
    for (var k = 0; k < 3; k++) {
      final px = s * (.45 + k * .22), py = -s * .1 - k * s * .03;
      final sz = s * (.34 - k * .06);
      c.drawPath(
        Path()
          ..moveTo(px, py - sz * 1.8)
          ..lineTo(px + sz * .5, py)
          ..lineTo(px - sz * .5, py)
          ..close(),
        p..color = rgb(k % 2 == 1 ? 0x2E6B55 : 0x367A5F),
      );
    }
    final hx = -s * .35, hy = -s * .12;
    c.drawRect(
      Rect.fromLTWH(hx - s * .32, hy - s * .42, s * .64, s * .42),
      p..color = rgb(0x8A6A8F),
    );
    c.drawPath(
      Path()
        ..moveTo(hx - s * .42, hy - s * .4)
        ..lineTo(hx, hy - s * .78)
        ..lineTo(hx + s * .42, hy - s * .4)
        ..close(),
      p..color = rgb(0xE2667A),
    );
    _islandS = s;
    return _island = recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final st = state;
    final w = st.w, h = st.h, cx = st.cx, cy = st.cy, r = st.r, s = st.s;
    final hours = st.shownHours, cloud = st.shownCloud, t = st.time;
    final reduced = st.reducedMotion;
    final drag = st.widget.previewTime != null ? 0.0 : st.dragK;

    if (_skyH != h) {
      _skyH = h;
      _sky = ui.Gradient.linear(
        Offset.zero,
        Offset(0, h),
        [rgb(0x141A3C), rgb(0x26306A), rgb(0x3B3F86)],
        const [0, .5, 1],
      );
    }
    canvas.drawRect(Offset.zero & size, _fill..shader = _sky);
    _fill.shader = null;

    final calm = _M.clamp((hours - 4) / 7);
    for (var i = 0; i < 46 && i < 16 + calm * 30; i++) {
      final x = (i * 97 % 389) * w / 389;
      final y = (i * 61 % 433) * (h * .7) / 433;
      final tw = reduced
          ? .7
          : .45 + .4 * math.sin(t * 2 * math.pi * (1 + i % 3) / _M.loop + i);
      canvas.drawCircle(
        Offset(x, y),
        1 + (i % 3) * .5,
        _fill..color = Color.fromRGBO(255, 255, 255, tw.clamp(0.0, 1.0)),
      );
    }

    final centre = Offset(cx, cy);
    canvas.drawCircle(centre, r, _ring..color = const Color(0x1FFFFFFF));
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: r),
      -math.pi / 2,
      hours / 12 * 2 * math.pi,
      false,
      _ring..color = rgb(0x9FB2FF, .9),
    );
    _fill.color = const Color(0x66FFFFFF);
    for (var k = 0; k < 12; k++) {
      final a = -math.pi / 2 + k / 12 * math.pi * 2;
      canvas.drawCircle(
        Offset(cx + math.cos(a) * (r - 22), cy + math.sin(a) * (r - 22)),
        k % 3 == 0 ? 2.4 : 1.4,
        _fill,
      );
    }
    final bed = Offset(cx, cy - r);
    canvas.drawCircle(bed, 15, _fill..color = rgb(0x2A3470));
    canvas.drawCircle(bed, 15, _rim);

    final bob = reduced
        ? 0.0
        : math.sin(t * 2 * math.pi * 2 / _M.loop) * 5 - cloud * 40;
    final iy = cy + bob;
    canvas.save();
    canvas.translate(cx - s * 1.5, iy - s);
    canvas.drawPicture(_islandPicture(s));
    canvas.restore();
    final hx = cx - s * .35, hy = iy - s * .12;
    final g = .35 + .65 * calm;
    canvas.drawCircle(
      Offset(hx, hy - s * .2),
      s * .32,
      _window..color = rgb(0xFFD36B, .35 * g),
    );
    _fill.color = rgb(0xFFD36B, g);
    for (final dx in const [-.2, .06]) {
      canvas.drawRect(
        Rect.fromLTWH(hx + s * dx, hy - s * .3, s * .14, s * .14),
        _fill,
      );
    }
    final flies = (calm * 7).floor();
    for (var i = 0; i < flies; i++) {
      final ph = t * 2 * math.pi / _M.loop + i * 1.7;
      final fx =
          cx + math.cos(ph * (i % 2 == 1 ? 1 : -1) + i) * s * (.8 + .1 * i);
      final fy = iy - s * .6 + math.sin(ph * 2 + i) * s * .25 - i * 3;
      canvas.drawCircle(Offset(fx, fy), reduced ? 2 : 3, _firefly);
    }

    final a = -math.pi / 2 + hours / 12 * math.pi * 2;
    final mx = cx + math.cos(a) * r, my = cy + math.sin(a) * r;
    final haloR = 26 + (drag * 60).roundToDouble() / 10;
    canvas.drawCircle(
      Offset(mx, my),
      haloR,
      _halo..color = rgb(0xFFF4C9, .25 + .2 * drag),
    );
    canvas.drawCircle(
      Offset(mx, my),
      20 + 3 * drag,
      _fill..color = rgb(0xFFF1BF),
    );
    canvas.drawCircle(
      Offset(mx + 8, my - 5),
      17 + 3 * drag,
      _fill..color = rgb(0x2A3470),
    );

    if (cloud > 0) {
      canvas.saveLayer(
        Offset.zero & size,
        _layer
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            (.95 * cloud).clamp(0.0, 1.0),
          ),
      );
      _fill.color = rgb(0xE9ECFF);
      for (var k = 0; k < 6; k++) {
        final side = k % 2 == 1 ? 1.0 : -1.0;
        final x = cx + side * (w * .75 - cloud * w * (.45 + .08 * (k >> 1)));
        final y = cy + s * (.2 + .35 * (k >> 1)) - s * .3;
        canvas.drawCircle(Offset(x, y), s * .5, _fill);
        canvas.drawCircle(Offset(x + s * .45, y + s * .1), s * .38, _fill);
        canvas.drawCircle(Offset(x - s * .45, y + s * .12), s * .36, _fill);
      }
      canvas.restore();
    }

    final top = st.top, q = _M.quarter(hours);
    _text(canvas, 'Tonight', _tonight, cx - 1 / 3, top + 12);
    _text(
      canvas,
      _durations[q] ??= _M.duration(hours),
      _duration,
      cx - 1 / 6,
      top + 12 + 17,
    );
    _text(
      canvas,
      _wakes[q] ??= 'Bedtime 11:00 PM  ·  Wake ${_M.wake(hours)}',
      _bedtime,
      cx - 1 / 3,
      top + 12 + 17 + 53 + 1 / 3,
    );
    _text(canvas, 'Sleep well', _sleep, cx, cy - 20 + (1 - cloud) * 10, cloud);

    // The chip.
    final chipY = h - st.bottom - 18 - 56 - 12 - 34;
    final label = textPainter('Rain on a tin roof', _chip);
    final chipW = label.width + 16 + 8 + 28;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - chipW / 2, chipY, chipW, 34),
        const Radius.circular(17),
      ),
      _fill..color = const Color(0x1AFFFFFF),
    );
    _text(canvas, _rain, _chipIcon, cx - chipW / 2 + 14 + 8, chipY + 9 - 1 / 3);
    _text(canvas, 'Rain on a tin roof', _chip, cx + 12, chipY + 9);

    // The button.
    final bw = w - 40;
    canvas.save();
    canvas.translate(cx, st.buttonY);
    if (st.pressed) canvas.scale(.96);
    canvas.translate(-bw / 2, -28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, bw, 56),
        const Radius.circular(28),
      ),
      _fill..color = rgb(0xFFF1BF),
    );
    final title = cloud > .5 ? 'Alarm set' : 'Set alarm';
    final total = textPainter(title, _button).width + 28;
    _text(
      canvas,
      _alarm,
      _buttonIcon,
      bw / 2 - total / 2 + 10 - 1 / 3,
      18 - 1 / 3,
    );
    _text(canvas, title, _button, bw / 2 + 14 - 1 / 3, 17 + 2 / 3);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IslandPainter oldDelegate) => false;
}
