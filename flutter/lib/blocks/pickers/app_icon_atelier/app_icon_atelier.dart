import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = AppIconAtelierMotion;

/// The App Icon page of an invented couples' journal, Amora: the icon large on a pedestal as a ray-marched
/// glass pebble holding a white heart, five glasses to pick from, a Home Screen preview and Use This Icon.
///
/// [autoPlay] is a 10 s film: a swipe pours Pearl into the pebble, a chip tap pours Amber, a touch and hold
/// flies the icon into its Home Screen slot and back, a tap on Lilac Glass returns. Swiping the pebble pours
/// the next glass along the finger, a chip tap sweeps to it, touch and hold previews it on the Home Screen,
/// Use This Icon sets it. 2 s after the last touch it glides back to Lilac Glass and the film restarts.
/// Reduce Motion: no film, glasses change in 0.22 s.
class AppIconAtelier extends StatefulWidget {
  const AppIconAtelier({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = AppIconAtelierMotion.loop;

  @override
  State<AppIconAtelier> createState() => _AppIconAtelierState();
}

const _press = Cubic(.23, 1, .32, 1);

class _AppIconAtelierState extends State<AppIconAtelier>
    with SingleTickerProviderStateMixin, EngineClock {
  late final _driver = AppIconAtelierDriver(widget.autoPlay);
  final _scene = AppIconAtelierScene();
  final _repaint = ValueNotifier(0);
  late final _painter = AppIconAtelierPainter(_scene, _repaint);
  final _scratch = AppIconAtelierFrame();

  // The name's cross-fade, on the block's clock.
  int _label = 0, _previous = 0;
  double _swapAt = -100;

  // Touch: what the finger went down on (5 hero, 0...4 chips, 6 button, 7 back), and the hero's gestures.
  int? _pointer;
  int _target = -1;
  Offset _origin = Offset.zero, _last = Offset.zero;
  Duration _lastStamp = Duration.zero;
  double _vx = 0;
  double? _holdAt;
  bool _drag = false, _failed = false, _hold = false;

  // Button presses (Swift's press style): which button, down or up, since when.
  int _pressed = -1;
  bool _pressDown = false;
  double _pressAt = -100;

  int _shown = 0, _applied = 0;
  bool _updated = false;

  /// The driver, for tests.
  AppIconAtelierDriver get driver => _driver;

  bool get _preview => widget.previewTime != null;

  @override
  void initState() {
    super.initState();
    _driver.configure(false, widget.autoPlay);
    if (!AppIconAtelierResources.ready) {
      AppIconAtelierResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _present();
  }

  @override
  bool get moving =>
      !_preview &&
      (_driver.moving ||
          _holdAt != null ||
          now - _swapAt < .25 ||
          now - _pressAt < .2);

  @override
  void onReducedMotion(bool reduced) {
    _driver.configure(reduced, widget.autoPlay);
    _present();
  }

  @override
  void onTick(double now, double dt) {
    final holdAt = _holdAt;
    if (holdAt != null && now >= holdAt) {
      _holdAt = null;
      if (!_drag && !_failed) {
        _hold = true;
        _driver.heroHold();
      }
    }
    _driver.step(dt);
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    final f = _scene.frame;
    if (preview != null) {
      final t = preview % _M.loop;
      _M.at(t, f);
      f.applied = 0;
      _scene.updated = false;
      // The last change of glass before t, so a frozen frame shows the name's cross-fade too.
      _scene.label = f.shown;
      _scene.swap = 1;
      for (var back = 1; back <= 60; back++) {
        final s = _M.shownAt(t - back / 240, _scratch);
        if (t - back / 240 < 0) break;
        if (s != _scene.label) {
          _scene.previous = s;
          _scene.swap = (back / 240) / .22;
          break;
        }
      }
    } else {
      final d = _driver.f;
      f
        ..a = d.a
        ..b = d.b
        ..dir = d.dir
        ..front = d.front
        ..lean = d.lean
        ..bob = d.bob
        ..press = d.press
        ..peek = d.peek
        ..land = d.land
        ..finger = d.finger
        ..fingerX = d.fingerX
        ..fingerPress = d.fingerPress
        ..fingerAt = d.fingerAt
        ..phase = d.phase
        ..pop = d.pop
        ..applied = d.applied;
      _scene.updated = _driver.updated;
      final shown = f.shown;
      if (shown != _label) {
        _previous = _label;
        _label = shown;
        _swapAt = now;
      }
      _scene.label = _label;
      _scene.previous = _previous;
      _scene.swap = (now - _swapAt) / .22;
      final p = reducedMotion
          ? 1.0
          : _press.transform(((now - _pressAt) / .15).clamp(0.0, 1.0));
      final s = _pressDown ? 1 - .04 * p : .96 + .04 * p;
      _scene.ctaScale = _pressed == 6 && !reducedMotion ? s : 1;
      _scene.backScale = _pressed == 7 && !reducedMotion ? s : 1;
      for (final b in _driver.buzz) {
        switch (b) {
          case AppIconAtelierBuzz.select:
            HapticFeedback.selectionClick();
          case AppIconAtelierBuzz.land:
            HapticFeedback.lightImpact();
          case AppIconAtelierBuzz.success:
            HapticFeedback.mediumImpact();
        }
      }
      _driver.buzz.clear();
    }
    _scene.reduced = reducedMotion;
    if (f.shown != _shown ||
        f.applied != _applied ||
        _scene.updated != _updated) {
      _shown = f.shown;
      _applied = f.applied;
      _updated = _scene.updated;
      if (mounted &&
          SchedulerBinding.instance.schedulerPhase !=
              SchedulerPhase.persistentCallbacks) {
        setState(() {});
      }
    }
    _repaint.value++;
  }

  @override
  void didUpdateWidget(AppIconAtelier oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void dispose() {
    _painter.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _act(void Function() action) {
    if (_preview) return;
    action();
    _present();
    wake();
  }

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    _pointer = e.pointer;
    final l = _scene.layout, x = e.localPosition.dx, y = e.localPosition.dy;
    _origin = _last = e.localPosition;
    _lastStamp = e.timeStamp;
    _vx = 0;
    _drag = _failed = _hold = false;
    if (y >= l.top + 44 && y <= l.eyebrowTop) {
      _target = 5;
      _driver.heroDown();
      _holdAt = now + .38;
    } else if (y >= l.chipsTop - 6 && y <= l.chipsTop + 58) {
      _target = -1;
      for (var i = 0; i < 5; i++) {
        if ((x - l.chip(i.toDouble())).abs() <= 32) _target = i;
      }
    } else if (y >= l.ctaTop &&
        y <= l.ctaTop + 56 &&
        x >= 16 &&
        x <= l.w - 16) {
      _target = 6;
      final f = _driver.f;
      if (f.shown != f.applied || _driver.updated) _pressBy(6, true);
    } else if (y >= l.top && y <= l.top + 44 && x < 130) {
      _target = 7;
      _pressBy(7, true);
    } else {
      _target = -1;
    }
    _present();
    wake();
  }

  void _pressBy(int which, bool down) {
    _pressed = which;
    _pressDown = down;
    _pressAt = now;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition, dx = p.dx - _origin.dx, dy = p.dy - _origin.dy;
    final dt = (e.timeStamp - _lastStamp).inMicroseconds / 1e6;
    _vx = (p.dx - _last.dx) / (dt < .001 ? .001 : dt);
    _last = p;
    _lastStamp = e.timeStamp;
    if (_target != 5) return;
    final size = _scene.layout.heroS;
    if (Offset(dx, dy).distance > 14) _holdAt = null;
    if (!_drag && !_hold && dy.abs() > 24) _failed = true;
    if (!_drag && !_hold && !_failed && dx.abs() > 10) {
      _drag = true;
      _holdAt = null;
      _driver.heroDragStart(dx, size);
    }
    if (_drag) _driver.heroDrag(dx, _vx, size);
    _present();
    wake();
  }

  void _up(PointerEvent e, {bool cancel = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _holdAt = null;
    final l = _scene.layout;
    if (_target == 5) {
      _driver.heroUp(_vx, l.heroS, cancel: cancel);
    } else if (!cancel && (e.localPosition - _origin).distance < 16) {
      if (_target >= 0 && _target <= 4) {
        _driver.pick(_target);
      } else if (_target == 6) {
        _driver.apply();
      }
    }
    if (_pressed >= 0 && _pressDown) _pressBy(_pressed, false);
    _target = -1;
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest, padding = MediaQuery.paddingOf(context);
      final layout = AppIconAtelierLayout(
        size.width,
        size.height,
        padding.top,
        padding.bottom,
      );
      if (!layout.same(_scene.layout)) _scene.layout = layout;
      _scene.dpr = MediaQuery.devicePixelRatioOf(context);
      final l = _scene.layout;
      final names = [for (final g in AppIconAtelierGlass.all) g.name];
      final current = _shown == _applied && !_updated;
      final cta = _updated
          ? 'Icon Updated'
          : (_shown == _applied ? 'Current Icon' : 'Use This Icon');
      Widget at(double x, double y, double w, double h, Widget child) =>
          Positioned(left: x, top: y, width: w, height: h, child: child);
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: (e) => _up(e, cancel: true),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: CustomPaint(painter: _painter, size: Size.infinite),
            ),
            at(0, l.top, l.w, 44, Semantics(header: true, label: 'App Icon')),
            at(
              8,
              l.top,
              110,
              44,
              Semantics(button: true, label: 'Back to Settings', onTap: () {}),
            ),
            at(
              0,
              l.top + 44,
              l.w,
              l.eyebrowTop - l.top - 44,
              Semantics(
                label: 'Amora app icon',
                hint:
                    'Swipe left or right to change the glass. Touch and hold to preview it on the Home Screen.',
                value: names[_shown],
                increasedValue: _shown < 4 ? names[_shown + 1] : null,
                decreasedValue: _shown > 0 ? names[_shown - 1] : null,
                onIncrease: _shown < 4
                    ? () => _act(() => _driver.stepBy(1))
                    : null,
                onDecrease: _shown > 0
                    ? () => _act(() => _driver.stepBy(-1))
                    : null,
              ),
            ),
            for (var i = 0; i < 5; i++)
              at(
                l.chip(i.toDouble()) - 32,
                l.chipsTop - 6,
                64,
                64,
                Semantics(
                  button: true,
                  selected: i == _shown,
                  label: names[i],
                  onTap: () => _act(() => _driver.pick(i)),
                ),
              ),
            at(
              l.cardX,
              l.cardY,
              l.cardW,
              168,
              Semantics(
                label: 'Home Screen preview. Amora uses ${names[_applied]}.',
              ),
            ),
            at(
              16,
              l.ctaTop,
              l.w - 32,
              56,
              Semantics(
                button: true,
                enabled: !current,
                label: cta,
                onTap: current ? null : () => _act(_driver.apply),
              ),
            ),
          ],
        ),
      );
    },
  );
}
