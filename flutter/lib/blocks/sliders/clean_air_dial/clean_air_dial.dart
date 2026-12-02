import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = CadMotion;
typedef _T = CadTheme;

/// An air purifier's screen: a dark dial ringed by sixty ticks that light green up to the fan speed,
/// with dust drifting inside it. Drag round the ring to set the speed; at High the dust spirals into the
/// centre, the PM 2.5 reading rolls down and the cap under it turns from Moderate to Good; slowing down lets
/// the dust drift back in from the rim. The chips under the dial step the speed, start a timer and switch
/// scenes; the buttons at the bottom toggle Auto, power and settings.
///
/// [autoPlay] turns the speed up to High, cleans the air, turns it back down and lets the dust return in a
/// 9 s loop. A touch takes over; 2 s after the last one the dial goes back to Medium and the loop starts
/// again. Reduce Motion: no loop and no drift, a change lands at once. The Swift build's sound cues are
/// not played (no audio here); its haptics are.
class CleanAirDial extends StatefulWidget {
  const CleanAirDial({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = CadMotion.loop;

  @override
  State<CleanAirDial> createState() => CleanAirDialState();
}

class CleanAirDialState extends State<CleanAirDial>
    with SingleTickerProviderStateMixin, EngineClock {
  CadDriver driver = CadDriver();
  final frame = CadFrame();
  final _scratch = CadFrame();
  final _art = CadArt();
  final _repaint = ValueNotifier(0);

  /// The finger's clock: frame deltas capped at 50 ms, as the Swift clock does.
  double _clock = 0;
  int? _pointer;
  int _zone = 0, _quality = 1;
  double _lastTick = 0;
  Offset _start = Offset.zero;

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _present();
  }

  @override
  void didUpdateWidget(CleanAirDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _reset() {
    driver = CadDriver();
    _quality = 1;
    _zone = 0;
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _present();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion || _pointer != null || _fading);

  /// Under Reduce Motion the press and toggle fades still play out (they are not loops).
  bool get _fading {
    final d = driver;
    final since = math.max(
      math.max(math.max(d.powerAt, d.timerAt), math.max(d.scenesAt, d.autoAt)),
      d.releaseAt,
    );
    return d.mode == 2 && _clock - since < .5;
  }

  @override
  void onTick(double now, double dt) {
    final live = EngineClock.liveStep(dt);
    _clock += live;
    _M.stepDriver(driver, dt, live, _clock, _auto);
    if (reducedMotion && driver.mode == 2 && driver.dragging == 0) {
      driver
        ..g = driver.power ? _T.levels[driver.level].ticks : 0
        ..gv = 0
        ..f = driver.power ? _T.levels[driver.level].target : -.5;
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.frameAt(preview % _M.loop, 0, frame);
    } else {
      _M.frameOf(driver, _clock, frame);
      if (reducedMotion) {
        frame
          ..amb = 0
          ..phi = 0;
      }
      final pm = _M.pmOf(frame.f);
      final next = pm < 6.5 ? 0 : (pm < 15.5 ? 1 : 2);
      if (next != _quality) {
        if (next == 0 && driver.mode == 2) HapticFeedback.heavyImpact();
        _quality = next;
      }
    }
    _repaint.value++;
  }

  // MARK: touch (the Swift touch surface: one zero-delay press for the ring, the chips and the buttons)

  Offset _toPin(Offset p) {
    final scale = context.size!.width / _T.refW;
    return Offset(p.dx / scale / _T.s + _T.x0, (p.dy / scale - _T.y0) / _T.s);
  }

  static double _ringTick(Offset p) {
    var angle = math.atan2(p.dx - _T.dialX, -(p.dy - _T.dialY)) * 180 / math.pi;
    if (angle < 0) angle += 360;
    return math.max(1, math.min(36, angle / 6 + .5));
  }

  static int _buttonAt(Offset p) {
    for (var i = 0; i < 3; i++) {
      if ((p.dx - _T.chipX[i]).abs() < _T.chipW / 2 + 6 &&
          (p.dy - _T.chipY).abs() < _T.chipH / 2 + 6) {
        return i;
      }
      if ((p.dx - _T.bottomX[i]).abs() < _T.chipW / 2 + 6 &&
          (p.dy - _T.bottomY).abs() < _T.chipH / 2 + 6) {
        return 3 + i;
      }
    }
    return -1;
  }

  /// The accessibility action: the next fan speed.
  void stepSpeed() {
    if (widget.previewTime != null) return;
    _M.takeOver(driver, _clock, _scratch);
    driver.level = (driver.level + 1) % _T.levels.length;
    _present();
    wake();
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    final p = _toPin(e.localPosition);
    _M.takeOver(driver, _clock, _scratch);
    _start = p;
    final distance = (p - const Offset(_T.dialX, _T.dialY)).distance;
    if (distance > _T.disk - 30 && distance < _T.r1 + 60 && driver.power) {
      _zone = 1;
      driver
        ..dragging = 1
        ..dragG = _ringTick(p);
      _lastTick = driver.dragG.roundToDouble();
      HapticFeedback.selectionClick();
    } else {
      _zone = 0;
      final button = _buttonAt(p);
      if (button >= 0) {
        driver
          ..press = button
          ..pressLast = button
          ..pressAt = _clock;
      }
    }
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _zone != 1) return;
    driver
      ..last = _clock
      ..dragG = _ringTick(_toPin(e.localPosition));
    final tick = driver.dragG.roundToDouble();
    if (tick != _lastTick) {
      _lastTick = tick;
      HapticFeedback.selectionClick();
    }
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final d = driver..last = _clock;
    final p = _toPin(e.localPosition);
    if (_zone == 1) {
      d
        ..level = _M.levelAt(d.dragG)
        ..g = d.dragG
        ..dragging = 0
        ..auto = false;
      HapticFeedback.lightImpact();
      _zone = 0;
      _present();
      wake();
      return;
    }
    final button = d.press;
    if (button >= 0) {
      d
        ..press = -1
        ..releaseAt = _clock;
    }
    if (e is PointerUpEvent &&
        button >= 0 &&
        (p - _start).distance <= 24 &&
        _buttonAt(p) == button) {
      _press(button, p);
    }
    _present();
    wake();
  }

  void _press(int button, Offset p) {
    final d = driver;
    switch (button) {
      case 0:
        if (!d.power) return;
        final arrows = p.dx > _T.chipX[0] + 14;
        final up = !arrows || p.dy < _T.chipY;
        d
          ..level = up
              ? (arrows
                    ? math.min(_T.levels.length - 1, d.level + 1)
                    : (d.level + 1) % _T.levels.length)
              : math.max(0, d.level - 1)
          ..auto = false
          ..autoAt = _clock - 1;
        HapticFeedback.selectionClick();
      case 1:
        d
          ..timer = !d.timer
          ..timerAt = _clock;
        HapticFeedback.lightImpact();
      case 2:
        d
          ..scenes = !d.scenes
          ..scenesAt = _clock;
        HapticFeedback.lightImpact();
      case 3:
        d
          ..auto = !d.auto
          ..autoAt = _clock;
        HapticFeedback.lightImpact();
      case 4:
        d
          ..power = !d.power
          ..powerAt = _clock;
        HapticFeedback.mediumImpact();
      default:
        HapticFeedback.lightImpact();
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Air purifier. PM 2.5: 12, moderate. Speed: medium.',
    hint: 'Double tap to change the fan speed.',
    onTap: stepSpeed,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: SizedBox.expand(
        child: CustomPaint(painter: _Painter(this, _repaint)),
      ),
    ),
  );
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final CleanAirDialState state;

  @override
  void paint(Canvas canvas, Size size) =>
      state._art.drawScene(canvas, size, state.frame);

  @override
  bool shouldRepaint(_Painter oldDelegate) => false;
}
