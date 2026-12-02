import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'art.dart';
import 'clock.dart';
import 'motion.dart';

export 'art.dart' show FbdResources;

typedef _H = FbdTheme;
typedef _M = FbdMotion;

/// A lamp details screen with a filament bulb hanging on its cord. Pull the bulb down to switch it,
/// swing it with a finger; drag round the arc for the intensity (rolling percent); scrub or tap the
/// five swatches for the light's colour; the pill switch powers it. The bulb is ray-marched in a
/// fragment shader (glass, brass, filament, cage) and lights the page and the cards; dust drifts in
/// its light and is pushed by its swing. With [autoPlay] a ghost finger plays a 10 s film; a touch takes
/// over and the film resumes once the lamp has settled 2 s after the last touch.
///
/// Swift renders the bulb in HDR with a six-level bloom; here the shader's own broad glow (the Kotlin
/// twin's) stands in for it, and the dust is 600 motes (Swift: 2600). The pull/release sounds are not
/// played.
class FilamentBulbDimmer extends StatefulWidget {
  const FilamentBulbDimmer({super.key, this.autoPlay = true, this.previewTime});

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<FilamentBulbDimmer> createState() => _FilamentBulbDimmerState();
}

class _FilamentBulbDimmerState extends State<FilamentBulbDimmer>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  late final _clock = FbdClock(_buzz);
  final art = FbdArt();
  final dust = FbdDust();
  final shown = FbdFrame();
  final _scratch = FbdFrame();
  FbdLayout? layout;
  double dpr = 3;
  bool _configured = false;

  // The back button's press (scale 0.96 over 0.15 s).
  double _backFrom = 1, _backTo = 1, _backAt = -10;

  // What the semantics show: on, percent, swatch.
  (bool, int, int) _announced = (true, 78, 2);

  int? _pointer;
  Offset _down = Offset.zero;
  bool _onBack = false;

  ui.FragmentShader? _scene, _light;

  void _buzz(int kind) {
    if (kind == 0) {
      HapticFeedback.selectionClick();
    } else if (kind == 1) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  bool get _auto => widget.autoPlay && widget.previewTime == null;

  /// The clock's current frame (tests read it).
  FbdFrame get frame => _clock.frame;

  bool get _backMoving => now - _backAt < .15;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (layout == null || !reducedMotion || _clock.running || _backMoving);

  @override
  void initState() {
    super.initState();
    if (!FbdResources.ready) {
      FbdResources.load().then((_) {
        if (mounted) {
          _frame.value++;
          setState(() {});
        }
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    art.labels.reset();
    _frame.value++;
  }

  @override
  void didChangeDependencies() {
    if (!_configured) {
      _configured = true;
      final reduced = MediaQuery.disableAnimationsOf(context);
      _clock.reset(_auto, reduced);
    }
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    _clock.configure(_auto, reduced);
    _frame.value++;
  }

  @override
  void didUpdateWidget(FilamentBulbDimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay ||
        oldWidget.previewTime != widget.previewTime) {
      _clock.configure(_auto, reducedMotion);
    }
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _scene?.dispose();
    _light?.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l == null) return;
    // A ticker's first frame carries no time; Swift counts a first frame as 1/60 s.
    _clock.sample(dt == 0 ? .016 : dt, _auto, reducedMotion, l);
    if (!reducedMotion) dust.push(l, _clock.frame);
    _frame.value++;
    final f = _clock.frame;
    final value = (
      f.on == 1,
      (f.level * 100).round(),
      f.trail.round().clamp(0, 4),
    );
    if (value != _announced) setState(() => _announced = value);
  }

  /// The frame to draw (the film's at a frozen time, else the clock's).
  FbdFrame frameFor(FbdLayout l) {
    final t = widget.previewTime;
    if (t == null) return _clock.frame;
    final time = t % _M.loop;
    _M.frameAt(time, shown);
    dust.replay(l, time, _scratch);
    return shown;
  }

  double get backPress {
    final p = ease((now - _backAt) / .15);
    return _backFrom + (_backTo - _backFrom) * p;
  }

  static double ease(double x) =>
      const Cubic(.23, 1, .32, 1).transform(x.clamp(0.0, 1.0));

  void _press(bool down) {
    _backFrom = backPress;
    _backTo = down && !reducedMotion ? .96 : 1;
    _backAt = now;
    wake();
  }

  Rect _backRect(FbdLayout l) => Rect.fromCenter(
    center: Offset(43 * l.sx, l.y(65)),
    width: 44,
    height: 44,
  );

  void _event(int state, PointerEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    _clock.touch(
      state,
      e.localPosition,
      e.localPosition - _down,
      l,
      reducedMotion,
      e.timeStamp.inMilliseconds,
    );
    _frame.value++;
    wake();
  }

  ui.FragmentShader? sceneShader() =>
      _scene ??= FbdResources.scene?.fragmentShader();
  ui.FragmentShader? lightShader() =>
      _light ??= FbdResources.light?.fragmentShader();

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: _H.color(0x262630),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final l = FbdLayout(
            size.width,
            size.height,
            padding.top,
            padding.bottom,
          );
          if (layout != l) {
            layout = l;
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          final (on, pct, selected) = _announced;
          Widget box(Rect r, Widget child) =>
              Positioned.fromRect(rect: r, child: child);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (_pointer != null || widget.previewTime != null) return;
              _pointer = e.pointer;
              _down = e.localPosition;
              _onBack = _backRect(l).contains(e.localPosition);
              if (_onBack) {
                _press(true);
                return;
              }
              _event(0, e);
            },
            onPointerMove: (e) {
              if (e.pointer != _pointer || _onBack) return;
              _event(1, e);
            },
            onPointerUp: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              if (_onBack) {
                _onBack = false;
                _press(false);
                return;
              }
              _event(2, e);
            },
            onPointerCancel: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              if (_onBack) {
                _onBack = false;
                _press(false);
                return;
              }
              _event(3, e);
            },
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _FbdPainter(this))),
                box(
                  Rect.fromLTWH(0, l.y(65) - 11, l.w, 22),
                  Semantics(
                    header: true,
                    label: 'Lamp Details',
                    child: const SizedBox.expand(),
                  ),
                ),
                box(
                  _backRect(l),
                  Semantics(
                    button: true,
                    label: 'Back',
                    onTap: () {},
                    child: const SizedBox.expand(),
                  ),
                ),
                box(
                  Rect.fromLTWH(
                    l.anchorX - 130,
                    l.restY - 12,
                    260,
                    3.74 * l.r + 8,
                  ),
                  Semantics(
                    toggled: on,
                    label: 'Living Room Lamp',
                    hint: 'Pull down to switch, or swing it',
                    onTap: () {
                      _clock
                        ..takeOver()
                        ..toggle();
                      wake();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
                box(
                  l.toggle,
                  Semantics(
                    toggled: on,
                    label: 'Lamp power',
                    onTap: () {
                      _clock.powerSwitch(reducedMotion);
                      wake();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
                box(
                  Rect.fromLTWH(
                    l.cx - l.rOut - 10,
                    l.cy - l.rOut - 10,
                    l.rOut * 2 + 20,
                    l.rOut + l.leg + 44,
                  ),
                  Semantics(
                    label: 'Intensity',
                    value: '$pct percent',
                    increasedValue: '${math.min(100, pct + 10)} percent',
                    decreasedValue: '${math.max(0, pct - 10)} percent',
                    onIncrease: () {
                      _clock.adjust(.1);
                      wake();
                    },
                    onDecrease: () {
                      _clock.adjust(-.1);
                      wake();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
                for (var i = 0; i < 5; i++)
                  box(
                    Rect.fromCenter(
                      center: Offset(_H.xs[i] * l.sx, l.dotsY),
                      width: 44,
                      height: 44,
                    ),
                    Semantics(
                      button: true,
                      selected: selected == i,
                      label: '${_H.names[i]} light',
                      onTap: () {
                        _clock.choose(i.toDouble(), reducedMotion);
                        wake();
                      },
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FbdPainter extends CustomPainter {
  _FbdPainter(this.s) : super(repaint: s._frame);
  final _FilamentBulbDimmerState s;
  static final _rect = Paint();
  static final _fingerFill = Paint();
  static final _fingerStroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final _pose = List<double>.filled(5, 0);
  final _lc = [0.0, 0.0, 0.0];
  final _ac = [0.0, 0.0, 0.0];

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    final f = s.frameFor(l);
    final dpr = s.dpr;
    final bounds = Offset.zero & size;
    l.pose(f, _pose);
    _H.lightColor(f.heat, f.colour, _lc);
    _H.accentLin(f.colour, 1, _ac);
    final lum = _M.lum(f.heat);
    final reduced = s.reducedMotion;

    final scene = s.sceneShader();
    if (scene != null) {
      var i = 0;
      i = _put(scene, i, l.w, l.h, dpr, f.time);
      i = _put(scene, i, l.anchorX, l.anchorY, l.r, 2.4 * l.r);
      i = _put(scene, i, _pose[0], _pose[1], f.th, f.tw);
      i = _put(
        scene,
        i,
        _pose[4],
        f.heat,
        lum,
        30 * lum + 1.4 * f.heat * f.heat,
      );
      i = _put(scene, i, _lc[0], _lc[1], _lc[2], f.on);
      i = _put(scene, i, _ac[0], _ac[1], _ac[2], 0);
      i = _put(scene, i, l.cx, l.cy, l.rOut, l.rIn);
      i = _put(scene, i, l.card.left, l.card.top, l.card.width, l.card.height);
      i = _put(
        scene,
        i,
        l.chipL.left,
        l.chipR.left,
        l.chipL.top,
        l.chipL.width,
      );
      _put(scene, i, l.chipL.height, 46 * l.sx, l.leg, reduced ? 0 : 2.4);
      canvas.drawRect(
        bounds,
        _rect
          ..shader = scene
          ..color = const Color(0xFFFFFFFF),
      );
    } else {
      canvas.drawRect(bounds, _rect..color = _H.color(0x262630));
    }
    final dot = FbdResources.dot;
    if (!reduced && dot != null) s.dust.draw(canvas, l, f, dot);
    s.art.draw(
      canvas,
      l,
      f,
      backPress: s.widget.previewTime == null ? s.backPress : 1,
    );

    final light = s.lightShader();
    if (light != null) {
      final g = lum * 2.2;
      var i = 0;
      i = _put(
        light,
        i,
        _pose[2],
        _pose[3],
        2.4 * l.r,
        math.pow(_lc[0], 1 / 2.2) * g,
      );
      i = _put(
        light,
        i,
        math.pow(_lc[1], 1 / 2.2) * g,
        math.pow(_lc[2], 1 / 2.2) * g,
        l.card.left,
        l.card.top,
      );
      i = _put(
        light,
        i,
        l.card.width,
        l.card.height,
        l.chipL.left,
        l.chipL.top,
      );
      i = _put(
        light,
        i,
        l.chipL.width,
        l.chipL.height,
        l.chipR.left,
        l.chipR.top,
      );
      i = _put(light, i, l.chipR.width, l.chipR.height, l.tab.left, l.tab.top);
      i = _put(light, i, l.tab.width, l.tab.height, 24, 16);
      _put(light, i, 32, 0, 0, 0, count: 2);
      canvas.drawRect(
        bounds,
        _rect
          ..shader = light
          ..color = const Color(0xFFFFFFFF),
      );
    }
    _rect.shader = null;

    if (f.finger > .001) {
      final p = l.finger(f), r = 22 * (1 - .12 * f.fingerPress);
      canvas
        ..drawCircle(
          p,
          r,
          _fingerFill..color = Color.fromRGBO(255, 255, 255, .12 * f.finger),
        )
        ..drawCircle(
          p,
          r,
          _fingerStroke
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              (.45 * f.finger).clamp(0.0, 1.0),
            ),
        );
    }
  }

  static int _put(
    ui.FragmentShader sh,
    int i,
    double a,
    double b,
    double c,
    double d, {
    int count = 4,
  }) {
    sh
      ..setFloat(i, a)
      ..setFloat(i + 1, b);
    if (count > 2) {
      sh
        ..setFloat(i + 2, c)
        ..setFloat(i + 3, d);
    }
    return i + count;
  }

  @override
  bool shouldRepaint(_FbdPainter old) => old.s != s;
}
