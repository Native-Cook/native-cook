import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'painter.dart';

typedef _M = BubbleWrapPopMetrics;

const _dir = 'lib/blocks/playground/bubble_wrap_pop';

/// The backdrop and crinkle shaders, compiled once.
abstract final class BubbleWrapPopResources {
  static ui.FragmentProgram? backdrop, crinkle;
  static Future<void>? _loading;

  static bool get ready => backdrop != null && crinkle != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    backdrop = await ui.FragmentProgram.fromAsset('$_dir/backdrop.frag');
    crinkle = await ui.FragmentProgram.fromAsset('$_dir/crinkle.frag');
  }
}

/// A sheet of bubble wrap over a soft pastel backdrop that shows through the clear film. Each
/// bubble is a glossy dome that magnifies the colours behind it. Pressed, a bubble squashes,
/// trembles and pops into a crumpled film with a burst of tiny air rings; a slide pops a whole row,
/// and the film's edge can be tugged. A rolling counter shows how many are popped; when none are
/// left a fresh sheet slides in. Autoplay pops a smiley, sweeps the rest and lets a fresh sheet
/// slide in on a 12 s loop; a touch holds it for 3 s after the last move. Reduce Motion stops the
/// loop and the shake; touch still pops.
class BubbleWrapPop extends StatefulWidget {
  const BubbleWrapPop({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onPop,
  });

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  /// Called with the running count and the sheet's size after each pop by hand.
  final void Function(int popped, int total)? onPop;

  @override
  State<BubbleWrapPop> createState() => _BubbleWrapPopState();
}

class _BubbleWrapPopState extends State<BubbleWrapPop>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final _frame = BubbleWrapPopFrame();
  late final _painter = BubbleWrapPopPainter(_frame, _repaint);
  BubbleWrapPopEngine? _live;
  (double, double, double, bool)? _layout;
  ({double at, (double, double, double, bool) layout})? _previewKey;
  BubbleWrapPopEngine? _preview;
  bool _configured = false;

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving =>
      !_previewing &&
      (!_configured || (_live?.moving ?? true) || !reducedMotion);

  @override
  void initState() {
    super.initState();
    if (BubbleWrapPopResources.ready) {
      _shaders();
    } else {
      BubbleWrapPopResources.load().then((_) {
        if (mounted) _shaders();
      });
    }
  }

  void _shaders() {
    _frame
      ..backdrop = BubbleWrapPopResources.backdrop!.fragmentShader()
      ..crinkle = BubbleWrapPopResources.crinkle!.fragmentShader();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(BubbleWrapPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _live = null;
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _live = null;
    _configured = false;
  }

  BubbleWrapPopEngine _engine(bool autoPlay) {
    final layout = _layout!;
    return BubbleWrapPopEngine(autoPlay: autoPlay)..configure(
      width: layout.$1,
      top: layout.$2,
      bottom: layout.$3,
      calm: layout.$4,
    );
  }

  /// Makes the engines for this layout; returns true when the live one is new.
  void _configure(Size size, EdgeInsets insets) {
    final layout = (
      size.width,
      insets.top + _M.header,
      size.height - insets.bottom - _M.footer,
      reducedMotion,
    );
    _frame
      ..insetTop = insets.top
      ..insetBottom = insets.bottom;
    if (layout != _layout) {
      _layout = layout;
      _live = null;
    }
    if (_live == null) {
      _live = _engine(widget.autoPlay && !reducedMotion);
      if (!_configured) {
        _configured = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => wake());
      }
    }
    _present();
  }

  void _present() {
    if (_layout == null) return;
    final preview = widget.previewTime;
    if (preview != null) {
      final at = preview % _M.loop;
      final key = (at: at, layout: _layout!);
      if (_previewKey != key) {
        _previewKey = key;
        // A fresh sheet stepped at 60 Hz up to t; the backdrop's clock counted in frames.
        final e = _engine(widget.autoPlay);
        final steps = (at * 60).round();
        for (var i = 0; i < steps; i++) {
          e.step(1 / 60);
        }
        e.elapsed = steps / 60;
        _preview = e;
      }
      _frame
        ..sheet = _preview!.sheet
        ..elapsed = _preview!.elapsed;
    } else {
      _frame
        ..sheet = _live?.sheet
        ..elapsed = _live?.elapsed ?? 0;
    }
    _repaint.value++;
  }

  @override
  void onTick(double now, double dt) {
    final e = _live;
    if (e == null) return;
    e.step(dt);
    if (e.popsByUser) {
      e.popsByUser = false;
      HapticFeedback.heavyImpact();
      final s = e.sheet!;
      final onPop = widget.onPop;
      if (onPop != null) scheduleMicrotask(() => onPop(s.pops, s.count));
    }
    if (e.swapped) {
      e.swapped = false;
      HapticFeedback.mediumImpact();
    }
    _present();
  }

  void _down(PointerDownEvent event) {
    if (_previewing) return;
    _live?.touchDown(
      event.pointer,
      event.localPosition.dx,
      event.localPosition.dy,
    );
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (_previewing) return;
    _live?.touchMove(
      event.pointer,
      event.localPosition.dx,
      event.localPosition.dy,
    );
    wake();
  }

  void _up(PointerEvent event) {
    if (_previewing) return;
    _live?.touchUp(event.pointer);
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return Semantics(
      label: 'Bubble wrap',
      hint:
          'Press a bubble to pop it, slide across a row, or tug the edge of the sheet',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _configure(constraints.biggest, insets);
            return CustomPaint(painter: _painter, size: constraints.biggest);
          },
        ),
      ),
    );
  }
}
