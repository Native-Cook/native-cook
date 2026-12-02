import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';

part 'story_painter.dart';

/// A four-page story told with words and light. Tap to advance or drag down to go back.
class EmberGlowStory extends StatefulWidget {
  const EmberGlowStory({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.nextLabel = 'Next',
    this.doneLabel = 'Unlock',
    this.onPageChange,
    this.onDone,
  });

  static const loop = 11.0;

  final bool autoPlay;
  final double? previewTime;
  final String nextLabel;
  final String doneLabel;
  final ValueChanged<int>? onPageChange;
  final VoidCallback? onDone;

  @override
  State<EmberGlowStory> createState() => _EmberGlowStoryState();
}

const _autoTaps = [2.6, 5.2, 7.8, 10.2];
const _returnTime = .8;
const _pressFor = .15;
const _userHold = 3.0;

enum _Arrival { forward, whole, flooded }

typedef _Scene = ({int page, int from, double at, _Arrival how});
typedef _Press = ({bool down, double at, double x});

const _opening = (page: 0, from: 3, at: -_returnTime, how: _Arrival.flooded);

double _smooth(double t, double start, double end) =>
    smoothstep(segment(t, start, end));

double _out(double t) {
  final u = 1 - clamp01(t);
  return 1 - u * u * u;
}

double _inOut(double t) {
  final u = clamp01(t);
  final v = 1 - u;
  return u < .5 ? 4 * u * u * u : 1 - 4 * v * v * v;
}

double _pressAt(_Press press, double t) =>
    press.down ? _out((t - press.at) / .2) : 1 - _out((t - press.at) / .3);

class _EmberGlowStoryState extends State<EmberGlowStory>
    with SingleTickerProviderStateMixin, EngineClock<EmberGlowStory> {
  final _frames = ValueNotifier(0.0);
  _Scene _scene = _opening;
  _Press _press = (down: false, at: -10, x: 0.0);
  double _automaticStart = 0;
  double? _returnAt;
  int _autoIndex = 0;
  bool _autoPressed = false;
  int? _pointer;
  Offset _start = Offset.zero;
  bool _moved = false;
  double _width = 393;

  @override
  bool get moving =>
      widget.previewTime == null &&
      (!reducedMotion ||
          widget.autoPlay ||
          now - _scene.at < 3 ||
          now - _press.at < .3);

  void _hold(bool down, [double? x]) {
    if (down == _press.down) return;
    _press = (down: down, at: now, x: x ?? _press.x);
    wake();
  }

  void _go(int page, _Arrival how, double at, {bool manual = false}) {
    if (manual) HapticFeedback.selectionClick();
    setState(() => _scene = (page: page, from: _scene.page, at: at, how: how));
    widget.onPageChange?.call(page);
    if (how == _Arrival.flooded) widget.onDone?.call();
    wake();
  }

  void _advance(double at, {bool manual = false}) {
    final last = _scene.page == _pages.length - 1;
    _go(
      last ? 0 : _scene.page + 1,
      last ? _Arrival.flooded : _Arrival.forward,
      at,
      manual: manual,
    );
  }

  @override
  void onTick(double now, double dt) {
    if (widget.autoPlay) {
      final returnAt = _returnAt;
      if (returnAt != null && now >= returnAt) {
        _returnAt = null;
        if (_scene.page != 0) _go(0, _Arrival.whole, returnAt);
        _automaticStart = returnAt + _returnTime;
        _autoIndex = 0;
        _autoPressed = false;
      }
      if (_returnAt == null) {
        while (now >= _automaticStart + _autoTaps[_autoIndex] - _pressFor) {
          final at = _automaticStart + _autoTaps[_autoIndex];
          if (!_autoPressed) {
            _press = (down: true, at: at - _pressFor, x: _width / 2);
            _autoPressed = true;
          }
          if (now < at) break;
          _press = (down: false, at: at, x: _width / 2);
          _advance(at);
          _autoPressed = false;
          _autoIndex++;
          if (_autoIndex == _autoTaps.length) {
            _autoIndex = 0;
            _automaticStart += EmberGlowStory.loop;
          }
        }
      }
    }
    _frames.value = now;
  }

  @override
  void didUpdateWidget(EmberGlowStory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.previewTime != null && oldWidget.previewTime == null) {
      _pointer = null;
      _hold(false);
    }
    if (widget.autoPlay && !oldWidget.autoPlay) _returnAt = now;
    wake();
  }

  void _begin(PointerDownEvent event, double buttonTop) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = event.pointer;
    _returnAt = now + _userHold;
    _start = event.localPosition;
    _moved = false;
    if (_start.dy >= buttonTop &&
        _start.dy <= buttonTop + 54 &&
        _start.dx >= 28 &&
        _start.dx <= _width - 28) {
      _hold(true, _start.dx);
    }
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    if ((event.localPosition - _start).distance > 12) {
      _moved = true;
      _hold(false);
    }
  }

  void _end(PointerEvent event, {bool canceled = false}) {
    if (_pointer != event.pointer) return;
    _pointer = null;
    _hold(false);
    if (!canceled) {
      final drag = event.localPosition - _start;
      if (!_moved && drag.distance <= 12) {
        _advance(now, manual: true);
      } else if (drag.dy > 40 && drag.dy > drag.dx.abs() && _scene.page > 0) {
        _go(_scene.page - 1, _Arrival.whole, now, manual: true);
      }
    }
    wake();
  }

  void _semanticTap() {
    if (widget.previewTime != null) return;
    _returnAt = now + _userHold;
    _advance(now, manual: true);
  }

  _Scene get _visibleScene {
    final preview = widget.previewTime;
    if (preview == null) return _scene;
    final t = preview % EmberGlowStory.loop;
    final index = _autoTaps.lastIndexWhere((at) => t >= at);
    if (index < 0) return _opening;
    final page = (index + 1) % _pages.length;
    return (
      page: page,
      from: index,
      at: _autoTaps[index],
      how: page == 0 ? _Arrival.flooded : _Arrival.forward,
    );
  }

  _Press get _visiblePress {
    final preview = widget.previewTime;
    if (preview == null) return _press;
    final t = preview % EmberGlowStory.loop;
    final index = _autoTaps.lastIndexWhere((at) => t >= at - _pressFor);
    if (index < 0) return (down: false, at: -10, x: _width / 2);
    final at = _autoTaps[index];
    return (down: t < at, at: t < at ? at - _pressFor : at, x: _width / 2);
  }

  @override
  void dispose() {
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = math.max(MediaQuery.paddingOf(context).bottom + 3, 20.0);
    final page = _visibleScene.page;
    return LayoutBuilder(
      builder: (context, box) {
        _width = box.maxWidth;
        final buttonTop = box.maxHeight - bottom - 54;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => _begin(event, buttonTop),
          onPointerMove: _move,
          onPointerUp: _end,
          onPointerCancel: (event) => _end(event, canceled: true),
          child: RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _StoryPainter(this, bottom)),
                Semantics(
                  label: _pages[page].text,
                  child: const SizedBox.expand(),
                ),
                Positioned(
                  left: 28,
                  right: 28,
                  bottom: bottom,
                  height: 54,
                  child: Semantics(
                    button: true,
                    label: page == _pages.length - 1
                        ? widget.doneLabel
                        : widget.nextLabel,
                    onTap: widget.previewTime == null ? _semanticTap : null,
                    child: const Listener(
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox.expand(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
