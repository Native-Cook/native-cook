import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = BfpMotion;

/// The all-time passport of an invented flight tracker: routes fly again across a dotted world
/// map while the counters roll up, then a blacklight spreads out of its button, turns the page
/// violet and pink and wakes hidden security ink. Tap Blacklight to switch it; drag over the
/// passport in daylight to shine a blacklight torch on it. Draws under the system bars.
class BlacklightFlightPassport extends StatefulWidget {
  const BlacklightFlightPassport({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = BfpMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at this many seconds.
  final double? previewTime;

  @override
  State<BlacklightFlightPassport> createState() =>
      BlacklightFlightPassportState();
}

class BlacklightFlightPassportState extends State<BlacklightFlightPassport>
    with SingleTickerProviderStateMixin, EngineClock {
  final driver = BfpDriver();
  final frame = BfpFrame();
  final _still = BfpDriver();
  final _uvFrame = _M.frameAt(_M.uvPeak, BfpFrame());
  final _repaint = ValueNotifier(0);
  bool _dark = false;
  bool _ready = BfpArt.map != null;

  // Touch, in design points.
  int? _pointer;
  Offset _start = Offset.zero;
  int _target = 0;
  bool _moved = false;

  // Reduce Motion's cross-fade.
  double crossfade = 0;
  double _fadeFrom = 0, _fadeAim = 0, _fadeStart = -1;

  Size _size = Size.zero;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  bool get moving =>
      _ready && !_previewing && (!reducedMotion || _fadeStart >= 0);

  @override
  void initState() {
    super.initState();
    _M.frameAt(0, frame);
    if (!_ready) {
      BfpArt.load().then((_) {
        if (!mounted) return;
        _ready = true;
        _repaint.value++;
        wake();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void onTick(double now, double dt) {
    final step = math.min(math.max(0.0, dt), .05);
    if (reducedMotion) {
      if (_fadeStart >= 0) {
        final p = _M.clamp((now - _fadeStart) / _M.crossfade);
        crossfade = _fadeFrom + (_fadeAim - _fadeFrom) * _M.quadInOut(p);
        if (p >= 1) _fadeStart = -1;
      }
    } else {
      _M.step(driver, step, now, _auto);
      _M.frameAt(driver.t, frame);
      _setDark(frame.uv > .5);
    }
    _repaint.value++;
  }

  void _setDark(bool dark) {
    if (dark == _dark) return;
    setState(() => _dark = dark);
  }

  @override
  void onReducedMotion(bool reduced) {
    driver.reset();
    _M.frameAt(0, frame);
    crossfade = 0;
    _fadeStart = -1;
    _dark = false;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BlacklightFlightPassport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      driver.reset();
      _M.frameAt(0, frame);
    }
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  void _crossfade() {
    _fadeFrom = crossfade;
    _fadeAim = crossfade > .5 ? 0 : 1;
    _fadeStart = now;
    wake();
  }

  /// The Blacklight button's action (taps and assistive technology).
  void toggle() {
    if (reducedMotion) {
      _crossfade();
      return;
    }
    _M.touched(driver, now);
    _M.toggle(driver);
    wake();
  }

  Offset _design(Offset p) {
    final scale = _size.width / BfpArt.width;
    final dy = (_size.height - BfpArt.height * scale) / 2;
    return Offset(p.dx / scale, (p.dy - dy) / scale);
  }

  void _down(PointerDownEvent event) {
    if (_previewing || _pointer != null || !_ready) return;
    _pointer = event.pointer;
    _start = event.localPosition;
    _moved = false;
    final p = _design(event.localPosition);
    if (p.dx > 139 && p.dx < 261 && p.dy > 656 && p.dy < 707) {
      _target = 1;
    } else if (p.dx > 21 && p.dx < 382 && p.dy > 178 && p.dy < 650) {
      _target = 2;
    } else {
      _target = 0;
    }
    if (!reducedMotion) {
      _M.touched(driver, now);
      if (_target == 1) driver.pressAim = 1;
      if (_target == 2 && !_M.isUv(driver.t)) {
        driver
          ..torchAim = 1
          ..tx = p.dx
          ..ty = p.dy - 40;
      }
    }
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || reducedMotion) return;
    driver.last = now;
    if ((event.localPosition - _start).distance > 10) _moved = true;
    if (_target == 2 && driver.torchAim > 0) {
      final p = _design(event.localPosition);
      driver
        ..tx = p.dx
        ..ty = p.dy - 40;
    }
  }

  void _end(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final target = _target;
    _target = 0;
    driver
      ..pressAim = 0
      ..torchAim = 0
      ..last = now;
    // Like the source, a cancelled touch that has not moved still toggles.
    if (target == 1 && !_moved) {
      if (reducedMotion) {
        _crossfade();
      } else {
        _M.touched(driver, now);
        final on = _M.toggle(driver);
        on ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact();
      }
    }
    wake();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _dark && !reducedMotion
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Semantics(
        button: true,
        label:
            'Your all-time passport: 27 flights, 128,714 kilometres, 7 days 1 hour in the air, 21 airports, 14 airlines.',
        hint: 'Switches the blacklight on or off.',
        onTap: toggle,
        excludeSemantics: true,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _end,
          onPointerCancel: _end,
          child: LayoutBuilder(
            builder: (context, constraints) {
              _size = constraints.biggest;
              return CustomPaint(
                size: _size,
                painter: _Painter(this),
                isComplex: true,
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._repaint);
  final BlacklightFlightPassportState state;

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    final preview = s.widget.previewTime;
    if (s.reducedMotion) {
      _M.frameAt(0, s.frame);
      s._still.reset();
      paintBfpScene(canvas, size, s.frame, s._still);
      if (s.crossfade > .001) {
        paintGroup(canvas, Offset.zero & size, s.crossfade, () {
          paintBfpScene(canvas, size, s._uvFrame, s._still);
        });
      }
      return;
    }
    if (preview != null) {
      final t = preview % _M.loop;
      s._still
        ..reset()
        ..t = t
        ..amb = t;
      paintBfpScene(canvas, size, _M.frameAt(t, s.frame), s._still);
      return;
    }
    paintBfpScene(canvas, size, s.frame, s.driver);
  }

  @override
  bool shouldRepaint(_Painter old) => old.state != state;
}
