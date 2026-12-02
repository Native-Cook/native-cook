import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

part 'flavour_painter.dart';

const _width = 393.0;
const _cuts = [1.0, 3.25, 5.5, 7.75];
const _settledAt = [9.6, 3.1, 5.35, 7.6];
const _settledAge = 4.0;
const _dragSpan = 300.0;
const _idle = 2.0;

/// An offline, four-flavour pantry display. Swipe left for the next page.
class PickleFlavourWipe extends StatefulWidget {
  const PickleFlavourWipe({super.key, this.autoPlay = false, this.previewTime});

  static const loop = 10.0;

  final bool autoPlay;
  final double? previewTime;

  /// Decode the six bundled images before capturing a frame.
  static Future<void> preload() async => _Artwork.load();

  @override
  State<PickleFlavourWipe> createState() => _PickleFlavourWipeState();
}

typedef _Scene = ({
  int from,
  double fromAge,
  int to,
  double toAge,
  double reveal,
  double dir,
  double fade,
});

_Scene _still(int page, [double age = _settledAge]) => (
  from: page,
  fromAge: age,
  to: page,
  toAge: age,
  reveal: 0,
  dir: 1,
  fade: -1,
);

_Scene _wipe(
  int from,
  double fromAge,
  int to,
  double toAge,
  double reveal,
  double dir,
) => (
  from: from,
  fromAge: fromAge,
  to: to,
  toAge: toAge,
  reveal: reveal,
  dir: dir,
  fade: -1,
);

double _out(double t) {
  final v = 1 - clamp01(t);
  return 1 - v * v * v;
}

_Scene _loopScene(double t) {
  final index = _cuts.lastIndexWhere((at) => t >= at);
  final from = index < 0 ? _cuts.length - 1 : index;
  final to = (from + 1) % _cuts.length;
  final age =
      t - (index < 0 ? _cuts.last - PickleFlavourWipe.loop : _cuts[index]);
  if (age >= .8) return _still(to, age);
  final u = age / .8;
  final v = 1 - u;
  return _wipe(
    from,
    _settledAge,
    to,
    age,
    u < .5 ? 4 * u * u * u : 1 - 4 * v * v * v,
    1,
  );
}

int _neighbor(int page, double dir) =>
    (page + (dir > 0 ? 1 : -1)) % _cuts.length;
int _visiblePage(_Scene scene) =>
    scene.reveal > .5 || scene.fade > .5 ? scene.to : scene.from;

double _step(double t, double damping, double response) => spring(
  0,
  1,
  math.max(0, t),
  stiffness: springStiffness(response),
  damping: damping,
);

double _titleIn(double age) => _step(age - .5, .75, .45);
double _copyIn(double age) => _out(segment(age, .85, 1.2));
double _ingredientIn(double age, int i) => _step(age - .45 - .07 * i, .55, .5);

double _wave(double t, int frequency, double phase) =>
    math.sin(2 * math.pi * frequency * t / PickleFlavourWipe.loop + phase);

typedef _Release = ({
  double clock,
  int from,
  int to,
  double reveal,
  double dir,
  bool commit,
  double age,
});

class _WipeTouch {
  bool touching = false;
  int page = 0;
  double _ageBase = -100;
  double _last = -100;
  double _start = 0;
  double _signed = 0;
  _Release? _release;
  double _fadeAt = -100;
  int _fadeFrom = 0;

  double get restsAfter => _last + _idle;
  bool fading(double now) => now - _fadeAt < .3;

  _Scene scene(double now, bool autoPlay, bool reduced) {
    if (reduced) {
      if (!fading(now)) return _still(page);
      return (
        from: _fadeFrom,
        fromAge: _settledAge,
        to: page,
        toAge: _settledAge,
        reveal: 0,
        dir: 1,
        fade: segment(now - _fadeAt, 0, .3),
      );
    }
    if (!touching && now >= restsAfter) {
      if (!autoPlay) return _loopScene(_settledAt[page]);
      final baseline = _last > -50 ? restsAfter - _settledAt[page] : 0;
      return _loopScene((now - baseline) % PickleFlavourWipe.loop);
    }
    if (touching) {
      final reveal = _signed.abs();
      if (reveal < .0001) return _still(page, now - _ageBase);
      final dir = _signed.sign;
      return _wipe(
        page,
        now - _ageBase,
        _neighbor(page, dir),
        .9 * math.min(reveal, 1),
        reveal,
        dir,
      );
    }
    final release = _release;
    if (release == null) return _still(page);
    final tau = now - release.clock;
    final response = release.commit ? .42 : .38;
    final reveal = spring(
      release.reveal,
      release.commit ? 1 : 0,
      tau,
      stiffness: springStiffness(response),
      damping: .86,
    );
    if (release.commit) {
      if (tau > 1.2) return _still(release.to, release.age + tau);
      return _wipe(
        release.from,
        _settledAge,
        release.to,
        release.age + tau,
        reveal,
        release.dir,
      );
    }
    if (tau > 1.2 || (reveal.abs() < .0001 && tau > .3)) {
      return _still(release.from, now - _ageBase);
    }
    return _wipe(
      release.from,
      now - _ageBase,
      release.to,
      .9 * math.max(0, reveal),
      reveal,
      release.dir,
    );
  }

  void begin(double now, bool autoPlay) {
    final frame = scene(now, autoPlay, false);
    page = _visiblePage(frame);
    final arrived = frame.from == frame.to || frame.reveal > .5;
    _ageBase = now - (arrived ? frame.toAge : frame.fromAge);
    _start = frame.from == frame.to
        ? 0
        : arrived
        ? -frame.dir * (1 - frame.reveal)
        : frame.dir * frame.reveal;
    _signed = _start;
    touching = true;
    _last = now;
  }

  void drag(double now, double dx) {
    final raw = _start - dx / _dragSpan;
    final overshoot = raw.abs() - 1;
    _signed = overshoot > 0
        ? raw.sign * (1 + overshoot / (1 + overshoot / .12))
        : raw;
    _last = now;
  }

  bool end(double now, double vx, {bool canceled = false}) {
    touching = false;
    final speed = -vx / _dragSpan;
    final dir = _signed > 0 || (_signed == 0 && speed > 0) ? 1.0 : -1.0;
    final reveal = _signed.abs();
    final age = .9 * math.min(reveal, 1);
    final commit =
        !canceled && (reveal > .35 || (speed * dir > 2 && reveal > .04));
    final to = _neighbor(page, dir);
    _release = (
      clock: now,
      from: page,
      to: to,
      reveal: reveal,
      dir: dir,
      commit: commit,
      age: age,
    );
    if (commit) {
      page = to;
      _ageBase = now - age;
    }
    _last = now;
    return commit;
  }

  bool fadeSwipe(double now, double dx) {
    if (dx.abs() <= 50) return false;
    _fadeFrom = page;
    page = _neighbor(page, -dx.sign);
    _fadeAt = now;
    _last = now;
    return true;
  }
}

class _PickleFlavourWipeState extends State<PickleFlavourWipe>
    with SingleTickerProviderStateMixin, EngineClock<PickleFlavourWipe> {
  final _frames = ValueNotifier(0.0);
  final _touch = _WipeTouch();
  _Artwork? _art = _Artwork.ready;
  int _shown = 0;
  int? _pointer;
  Offset _start = Offset.zero;
  VelocityTracker? _velocity;
  late final AppLifecycleListener _lifecycle;
  bool _active = true;
  bool _resuming = false;
  double _clock = 0;

  @override
  void initState() {
    super.initState();
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _active =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(onStateChange: _lifecycleChanged);
    if (_art == null) _load();
  }

  void _lifecycleChanged(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_active == active) return;
    _active = active;
    if (active) {
      _resuming = true;
      wake();
    } else {
      _cancelGesture();
    }
  }

  Future<void> _load() async {
    final art = await _Artwork.load();
    if (!mounted) return;
    setState(() => _art = art);
    wake();
  }

  double get _ambient => widget.previewTime == null && reducedMotion
      ? 0
      : (widget.previewTime ?? _clock) % PickleFlavourWipe.loop;

  _Scene get _scene => widget.previewTime != null
      ? (reducedMotion ? _still(0) : _loopScene(_ambient))
      : _touch.scene(_clock, widget.autoPlay, reducedMotion);

  @override
  bool get moving =>
      _art != null &&
      _active &&
      widget.previewTime == null &&
      (reducedMotion
          ? _touch.fading(_clock)
          : widget.autoPlay || _touch.touching || _clock <= _touch.restsAfter);

  @override
  void onTick(double now, double dt) {
    if (!_active) return;
    if (!_resuming) _clock += dt;
    _resuming = false;
    final active = _visiblePage(_scene);
    if (active != _shown) setState(() => _shown = active);
    _frames.value = now;
  }

  @override
  void didUpdateWidget(PickleFlavourWipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.previewTime != null && oldWidget.previewTime == null) {
      _cancelGesture();
    }
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (_touch.touching) _touch.end(_clock, 0, canceled: true);
  }

  void _cancelGesture() {
    _pointer = null;
    _velocity = null;
    if (_touch.touching) _touch.end(_clock, 0, canceled: true);
  }

  void _begin(PointerDownEvent event) {
    if (!_active || widget.previewTime != null || _pointer != null) return;
    _pointer = event.pointer;
    _start = event.localPosition;
    _velocity = VelocityTracker.withKind(event.kind)
      ..addPosition(event.timeStamp, event.localPosition);
  }

  void _drag(PointerEvent event, double scale) {
    if (event.pointer != _pointer) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    final dx = (event.localPosition.dx - _start.dx) / scale;
    if (reducedMotion) return;
    if (!_touch.touching && dx.abs() > 6) {
      _touch.begin(_clock, widget.autoPlay);
      wake();
    }
    if (_touch.touching) _touch.drag(_clock, dx);
  }

  void _end(PointerEvent event, double scale, {bool canceled = false}) {
    if (event.pointer != _pointer) return;
    if (!canceled) _drag(event, scale);
    _pointer = null;
    final vx = (_velocity?.getVelocity().pixelsPerSecond.dx ?? 0) / scale;
    _velocity = null;
    final dx = (event.localPosition.dx - _start.dx) / scale;
    final bool committed;
    if (reducedMotion) {
      committed = !canceled && _touch.fadeSwipe(_clock, dx);
    } else {
      committed = _touch.touching && _touch.end(_clock, vx, canceled: canceled);
    }
    if (committed) HapticFeedback.lightImpact();
    wake();
  }

  void _stepPage(double dir) {
    if (widget.previewTime != null) return;
    if (reducedMotion) {
      _touch.fadeSwipe(_clock, -100 * dir);
    } else {
      _touch.begin(_clock, widget.autoPlay);
      _touch.drag(_clock, -120 * dir);
      _touch.end(_clock, -1000 * dir);
    }
    HapticFeedback.lightImpact();
    wake();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final page = _pages[_visiblePage(_scene)];
    final live = widget.previewTime == null;
    return LayoutBuilder(
      builder: (context, box) {
        final scale = box.maxWidth / _width;
        if (scale <= 0) return const SizedBox.shrink();
        final layout = _Layout(
          box.maxHeight / scale,
          safe.top / scale,
          safe.bottom / scale,
        );
        return RepaintBoundary(
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _FlavourPainter(this, _art, layout, scale)),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: math.max(0, layout.cta - 8) * scale,
                child: Semantics(
                  label:
                      'Flavours. ${page.title} ${page.subtitle}. ${page.line}. ${page.price}, ${page.weight}',
                  onIncrease: live ? () => _stepPage(1) : null,
                  onDecrease: live ? () => _stepPage(-1) : null,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: _begin,
                    onPointerMove: (event) => _drag(event, scale),
                    onPointerUp: (event) => _end(event, scale),
                    onPointerCancel: (event) =>
                        _end(event, scale, canceled: true),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned(
                left: 179 * scale,
                top: layout.cta * scale,
                width: 190 * scale,
                height: 56 * scale,
                child: Semantics(
                  button: true,
                  label: page.cta,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: live ? HapticFeedback.lightImpact : null,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
