import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';
import 'scene.dart';

typedef _T = PendulumWaveTuning;

/// Fifteen brass-bob pendulums on a walnut frame, tuned to drift in and out of step through one
/// 30 s cycle: travelling waves, a snake, interleaved rows, apparent chaos, then one line again.
/// Drag sideways and a brass comb gathers the bobs and pulls them aside; let go to release them.
/// A tap turns the camera to the next view (3/4, top, side) with a morph.
///
/// [autoPlay] runs the source's 36 s script (comb, release, a tour of the views, the catch); a
/// touch pauses it for 4 s (longer while the comb is held), then it starts over. Reduce Motion:
/// no script, no sway, a change of view is immediate. The pendulums are stepped once a frame (a
/// frame counts for at most 1/30 s), as in Swift.
class PendulumWave extends StatefulWidget {
  const PendulumWave({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the script at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = _T.loop;

  @override
  State<PendulumWave> createState() => PendulumWaveState();
}

class PendulumWaveState extends State<PendulumWave>
    with SingleTickerProviderStateMixin, EngineClock {
  PendulumWaveEngine engine = PendulumWaveEngine();
  PendulumWaveEngine? _preview;
  (double, double, double)? _previewKey;
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);
  Size _size = Size.zero;
  int _pointers = 0;
  Offset _downAt = Offset.zero;
  Duration _downStamp = Duration.zero;
  double _downClock = 0;

  bool get _previewing => widget.previewTime != null;
  bool get _auto => widget.autoPlay && !reducedMotion;

  /// What is drawn: the live engine, or the frozen preview.
  PendulumWaveEngine get view => _previewing ? (_preview ?? engine) : engine;

  @override
  bool get moving =>
      !_previewing &&
      (!engine.configured || !reducedMotion || engine.busy || _pointers > 0);

  @override
  void didChangeDependencies() {
    reducedMotion = MediaQuery.disableAnimationsOf(context);
    engine.configure(auto: _auto, reduced: reducedMotion);
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(PendulumWave old) {
    super.didUpdateWidget(old);
    engine.configure(auto: _auto, reduced: reducedMotion);
    _repaint.value++;
    wake();
  }

  double _focal(Size s) => math.min(s.width, s.height * .5) * 1.75;

  void _layout(Size size) {
    final first = _size == Size.zero;
    _size = size;
    final t = widget.previewTime;
    if (t != null) {
      final key = (t % _T.loop, size.width, size.height);
      if (key != _previewKey) {
        _previewKey = key;
        _preview = _replay(key.$1, size);
      }
    }
    if (first) SchedulerBinding.instance.addPostFrameCallback((_) => wake());
  }

  /// A fresh engine played at 60 Hz up to [t].
  PendulumWaveEngine _replay(double t, Size size) {
    final e = PendulumWaveEngine()..configure(auto: true, reduced: false);
    final steps = (t * 60).round();
    for (var i = 0; i < steps; i++) {
      e.step(
        1 / 60,
        auto: true,
        width: 0,
        focal: _focal(size),
        centreY: size.height * .5,
      );
    }
    e.haptics.clear();
    return e;
  }

  @override
  void onTick(double now, double dt) {
    if (_previewing) return;
    engine.configure(auto: _auto, reduced: reducedMotion);
    engine.step(
      dt,
      auto: _auto,
      width: _size.width,
      focal: _focal(_size),
      centreY: _size.height * .5,
    );
    for (final h in engine.haptics) {
      if (h == 3) {
        HapticFeedback.selectionClick();
      } else {
        HapticFeedback.lightImpact();
      }
    }
    engine.haptics.clear();
    if (engine.viewChanged) {
      engine.viewChanged = false;
      setState(() {}); // the semantics label names the view
    }
    _repaint.value++;
  }

  void _down(PointerDownEvent e) {
    if (_previewing) return;
    _pointers++;
    if (_pointers == 1) {
      _downAt = e.localPosition;
      _downStamp = e.timeStamp;
      _downClock = now;
      engine.touchDown();
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (_previewing || _pointers == 0) return;
    final d = e.localPosition - _downAt;
    engine.touchMoved(d.dx, d.dy);
    _repaint.value++;
  }

  void _up(PointerUpEvent e) {
    if (_previewing || _pointers == 0) return;
    _pointers--;
    if (_pointers > 0) return;
    // Synthetic events in tests carry no time stamps: fall back to the block's clock.
    final held = e.timeStamp == Duration.zero && _downStamp == Duration.zero
        ? now - _downClock
        : (e.timeStamp - _downStamp).inMicroseconds / 1e6;
    engine.touchEnded(held);
    if (engine.viewChanged) {
      engine.viewChanged = false;
      setState(() {});
    }
    for (final h in engine.haptics) {
      h == 3 ? HapticFeedback.selectionClick() : HapticFeedback.lightImpact();
    }
    engine.haptics.clear();
    _repaint.value++;
    wake();
  }

  void _cancel(PointerCancelEvent e) {
    if (_previewing || _pointers == 0) return;
    _pointers = 0;
    engine.touchCancelled();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _painter
      ..insets = MediaQuery.paddingOf(context)
      ..scale = MediaQuery.devicePixelRatioOf(context);
    final name = _T.viewNames[view.viewTo];
    return Semantics(
      label:
          'Pendulum wave, $name view. Drag sideways to pull the pendulums '
          'aside and release them; tap to change the view.',
      child: LayoutBuilder(
        builder: (context, box) {
          _layout(box.biggest);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _cancel,
            child: ClipRect(
              child: CustomPaint(size: box.biggest, painter: _painter),
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final PendulumWaveState state;
  EdgeInsets insets = EdgeInsets.zero;
  double scale = 3;
  final _scene = PendulumWaveScene();
  final _bar = Paint();

  static const _ink = Color(0xFFEDE3D2);
  static final _inkSoft = rgb(0xEDE3D2, .5);
  static final _inkFaint = rgb(0xEDE3D2, .28);
  static const double _side = 24;

  static final _title = typeStyle(
    11,
    _ink,
    weight: FontWeight.w700,
    kerning: 3,
  );
  static final _subtitle = typeStyle(13, _inkSoft, weight: FontWeight.w500);
  static final _viewOn = typeStyle(
    12,
    _ink,
    weight: FontWeight.w700,
    kerning: 1.6,
  );
  static final _viewOff = typeStyle(
    12,
    _inkFaint,
    weight: FontWeight.w700,
    kerning: 1.6,
  );
  static final _hint = typeStyle(
    12,
    _inkSoft,
    weight: FontWeight.w500,
    kerning: .3,
  );
  static final _mono = TextStyle(
    fontFamily: 'Menlo',
    fontFamilyFallback: const ['Courier New', 'monospace'],
    fontWeight: FontWeight.w700,
    fontSize: 12,
    color: _inkSoft,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.view;
    final s = e.sim;
    final width = size.width, height = size.height;
    final cam = e.camera;
    _scene.v.set(
      cam,
      width: width,
      focal: math.min(width, height * .5) * 1.75,
      centreY: height * .5,
    );
    final topness = smoothstep((cam.pitch - 40) / (72 - 40));
    _scene.draw(canvas, s, size, topness, scale);

    // The cycle readout: a hairline that fills over the cycle, and the seconds since release.
    final readoutY = insets.top + 70;
    final running = s.sinceRelease >= 0;
    final t = running ? s.sinceRelease % _T.cycle : 0.0;
    _bar.color = rgb(0xEDE3D2, .14);
    canvas.drawRect(Rect.fromLTWH(_side, readoutY, width - _side * 2, 1), _bar);
    _bar.color = PendulumWaveScene.rgba(1, 214 / 255, 150 / 255, .85);
    canvas.drawRect(
      Rect.fromLTWH(
        _side,
        readoutY - .5,
        (width - _side * 2) * t / _T.cycle,
        2,
      ),
      _bar,
    );
    final label = running
        ? '${t.toStringAsFixed(1)} s / ${_T.cycle.toInt()} s'
        : '— / ${_T.cycle.toInt()} s';
    paintBaseline(
      canvas,
      textPainter(label, _mono),
      width - _side,
      readoutY - 10,
      anchor: 1,
    );

    // The title.
    final title = textPainter('PENDULUM WAVE', _title);
    title.paint(canvas, Offset(_side, insets.top + 18));
    textPainter(
      'Fifteen bobs, one ${_T.cycle.toInt()} s cycle',
      _subtitle,
    ).paint(canvas, Offset(_side, insets.top + 18 + title.height + 5));

    // The views and the hint, standing on the bottom edge.
    final hint = textPainter(
      'Drag sideways to release · Tap to change view',
      _hint,
    );
    final hintTop = height - insets.bottom - 22 - hint.height;
    hint.paint(canvas, Offset((width - hint.width) / 2, hintTop));
    var row = -22.0;
    var rowHeight = 0.0;
    for (var i = 0; i < _T.viewNames.length; i++) {
      final p = textPainter(_T.viewNames[i].toUpperCase(), _viewOff);
      row += p.width + 22;
      rowHeight = math.max(rowHeight, p.height);
    }
    var x = (width - row) / 2;
    for (var i = 0; i < _T.viewNames.length; i++) {
      final p = textPainter(
        _T.viewNames[i].toUpperCase(),
        i == e.viewTo ? _viewOn : _viewOff,
      );
      p.paint(canvas, Offset(x, hintTop - 10 - rowHeight));
      x += p.width + 22;
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
