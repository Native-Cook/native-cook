import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'scene.dart';

typedef _M = HoloCashCardMotion;

const _dir = 'lib/blocks/cards/holo_cash_card';

/// The three card shaders, compiled once.
abstract final class HoloCashCardResources {
  static ui.FragmentProgram? lines, rim, foil;
  static Future<void>? _loading;

  static bool get ready => lines != null && rim != null && foil != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    lines = await ui.FragmentProgram.fromAsset('$_dir/holo_lines.frag');
    rim = await ui.FragmentProgram.fromAsset('$_dir/holo_rim.frag');
    foil = await ui.FragmentProgram.fromAsset('$_dir/holo_foil.frag');
  }
}

/// A loud neobank home: a black debit card with a holographic LOUDCASH foil, rainbow rim and
/// fine lines that catch the light as it tilts in perspective; a balance that accrues digit by
/// digit on rolling odometers; a "boost to 8%" sticker that pops and speeds the accrual up; and
/// the usual actions, loyalty panel and a tab bar with a big SEND button. Drag the card to tilt
/// it; tap the eye to hide the balance, the sticker to boost, Add Balance to add $50. The 8 s
/// loop tilts the card, boosts from 3.2 s to 6.4 s and rolls the balance back at the end; 2 s
/// after a touch it carries on. Reduce Motion shows the still balance. The source's sound cues
/// are not played (no audio here); its haptics are.
class HoloCashCard extends StatefulWidget {
  const HoloCashCard({super.key, this.autoPlay = true, this.previewTime});

  static const loop = _M.loop;
  final bool autoPlay;

  /// Freezes the loop at one moment (seconds); touch is off.
  final double? previewTime;

  @override
  State<HoloCashCard> createState() => _HoloCashCardState();
}

class _HoloCashCardState extends State<HoloCashCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final _paint = HoloCashPaintInput();
  late final _painter = HoloCashPainter(_paint, _repaint);
  HoloCashState _live = HoloCashState();
  double? _previewAt;
  HoloCashState? _preview;

  int? _pointer;
  int _target = -1; // 0 add, 1 withdraw, 2 card, 3 sticker, 4 eye, 5 chat
  Offset _start = Offset.zero;
  bool _hidden = false, _boosted = false;

  @override
  bool get moving => widget.previewTime == null && !reducedMotion;

  @override
  void initState() {
    super.initState();
    if (HoloCashCardResources.ready) {
      _shaders();
    } else {
      HoloCashCardResources.load().then((_) {
        if (mounted) _shaders();
      });
    }
    _present();
  }

  void _shaders() {
    _paint
      ..lines = HoloCashCardResources.lines!.fragmentShader()
      ..rim = HoloCashCardResources.rim!.fragmentShader()
      ..foil = HoloCashCardResources.foil!.fragmentShader();
    _repaint.value++;
  }

  @override
  void didUpdateWidget(HoloCashCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _present();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _live = HoloCashState();
      _pointer = null;
      _target = -1;
    }
    _present();
  }

  @override
  void onTick(double now, double dt) {
    final d = math.min(math.max(0.0, dt), .5);
    final steps = math.max(1, (d * 60).ceil()), h = d / steps;
    for (var i = 0; i < steps; i++) {
      _live.step(h, auto: widget.autoPlay, reduced: reducedMotion);
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      if (_previewAt != preview) {
        _previewAt = preview;
        _preview = _M.at(preview);
      }
      _paint.state = _preview!;
    } else {
      _paint.state = _live;
    }
    _paint.now = now;
    _repaint.value++;
    final s = _paint.state;
    if ((s.hideTarget == 1) != _hidden || s.boost != _boosted) {
      _hidden = s.hideTarget == 1;
      _boosted = s.boost;
      if (mounted) setState(() {});
    }
  }

  /// Applies a tap's change at once under Reduce Motion, where nothing is stepped.
  void _settle() {
    if (!reducedMotion) return;
    _live
      ..hide = _live.hideTarget
      ..boostK = _live.boost ? 1 : 0
      ..step(0, auto: false, reduced: true);
  }

  void _toggleHidden() {
    _live.hideTarget = _live.hideTarget == 0 ? 1 : 0;
    HapticFeedback.selectionClick();
    _settle();
    _present();
  }

  void _toggleBoost() {
    _live
      ..last = _live.clock
      ..setBoost(!_live.boost);
    if (_live.boost) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.selectionClick();
    }
    _settle();
    _present();
  }

  void _addFifty() {
    _live
      ..last = _live.clock
      ..extra += 5000000
      ..value += 5000000;
    HapticFeedback.mediumImpact();
    _settle();
    _present();
  }

  int _hit(HoloCashLayout l, Offset p) {
    if (l.add.contains(p)) return 0;
    if (l.withdraw.contains(p)) return 1;
    if (l.cardZone.contains(p)) return 2;
    if (l.sticker(_live.boost).inflate(10).contains(p)) return 3;
    if (l.eye.inflate(8).contains(p)) return 4;
    if (l.chat.inflate(8).contains(p)) return 5;
    return -1;
  }

  void _down(PointerDownEvent e) {
    final l = _paint.layout;
    if (widget.previewTime != null || _pointer != null || l == null) return;
    final target = _hit(l, e.localPosition);
    if (target < 0) return;
    _pointer = e.pointer;
    _target = target;
    _start = e.localPosition;
    if (target <= 1) {
      _paint
        ..pressed = target
        ..pressAt = now;
    }
    if (target == 2 && !reducedMotion) {
      _live
        ..last = _live.clock
        ..on = true
        ..son = false
        ..tx = _live.rx
        ..ty = _live.ry;
    }
    _present();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_target == 2 && !reducedMotion) {
      final d = e.localPosition - _start;
      _live
        ..last = _live.clock
        ..tx = (-d.dy * .14).clamp(-16.0, 16.0)
        ..ty = (d.dx * .12).clamp(-16.0, 16.0);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final l = _paint.layout!, inside = _hit(l, e.localPosition) == _target;
    final cancelled = e is PointerCancelEvent;
    _paint.pressed = -1;
    switch (_target) {
      case 0 when inside && !cancelled:
        _addFifty();
      case 2 when !reducedMotion:
        _live
          ..last = _live.clock
          ..on = false;
        HapticFeedback.lightImpact();
      case 3 when inside && !cancelled:
        _toggleBoost();
      case 4 when inside && !cancelled:
        _toggleHidden();
    }
    _target = -1;
    _present();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final old = _paint.layout;
        final l =
            old != null &&
                old.width == size.width &&
                old.height == size.height &&
                old.topInset == insets.top &&
                old.bottomInset == insets.bottom
            ? old
            : HoloCashLayout(
                size.width,
                size.height,
                insets.top,
                insets.bottom,
              );
        _paint.layout = l;
        Widget node(
          Rect r,
          String label, {
          VoidCallback? tap,
          bool image = false,
          String? value,
        }) => Positioned.fromRect(
          rect: r,
          child: Semantics(
            container: true,
            button: tap != null,
            image: image,
            label: label,
            value: value,
            onTap: tap,
            child: const SizedBox.expand(),
          ),
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _painter)),
              node(
                l.eye,
                _hidden ? 'Show balance' : 'Hide balance',
                tap: _toggleHidden,
              ),
              node(l.chat, 'Support chat', tap: () {}),
              node(
                Rect.fromLTWH(18, l.balanceY, l.cw - 80, 126),
                _hidden
                    ? 'Balance hidden'
                    : 'Balance 5,020 dollars and 20 cents, accruing',
              ),
              node(
                l.sticker(_boosted),
                'Boost rewards to 8 percent',
                value: _boosted ? 'On' : 'Off',
                tap: _toggleBoost,
              ),
              node(
                Rect.fromLTWH(18, l.cardY, l.cw, l.ch),
                'LOUDCASH debit card',
                image: true,
              ),
              node(l.add, 'Add 50 dollars', tap: _addFifty),
              node(l.withdraw, 'Withdraw', tap: () {}),
            ],
          ),
        );
      },
    );
  }
}
