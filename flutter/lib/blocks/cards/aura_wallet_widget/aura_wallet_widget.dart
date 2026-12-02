import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'machine.dart';
import 'motion.dart';
import 'scene.dart';
import 'uniforms.dart';

const _dir = 'lib/blocks/cards/aura_wallet_widget';

/// The page and shell shaders and the six portraits, loaded once.
abstract final class AuraWalletWidgetResources {
  static ui.FragmentProgram? page, shell;
  static List<ui.Image>? images;
  static Future<void>? _loading;
  static bool get ready => page != null && shell != null && images != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    page = await ui.FragmentProgram.fromAsset('$_dir/aura_page.frag');
    shell = await ui.FragmentProgram.fromAsset('$_dir/aura_shell.frag');
    final list = <ui.Image>[];
    for (final name in const ['ana', 'kofi', 'maya', 'theo', 'raj', 'skye']) {
      final data = await rootBundle.load('$_dir/assets/$name.png');
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      list.add(frame.image);
    }
    images = list;
  }
}

enum _Target { none, friend, action, cushion }

/// A square wallet widget of smoked glass: a violet cushion holds the balance, five friends hang on
/// its lower lip, the last transaction sits on a pane, four pillow buttons below. Tap a friend and
/// the pool wraps them in a drop; pull it down and the neck stretches while the amount climbs ten
/// dollars a step and the balance rolls; let go and the drop falls onto the pane, whose ripple writes
/// the new transaction. One runtime shader draws glass, cushion, drop and pillows (the Kotlin AGSL,
/// the Swift Metal source term for term); type, faces and icons are painted over it.
///
/// A manual block, as in Swift: it rests until touched, nudging the friends every 6 s until the
/// first touch (with [autoPlay]). Differs from Swift: the digits roll and fade without iOS's
/// numeric-text blur; Reduce Transparency has no Flutter setting, so the glass is always clear.
class AuraWalletWidget extends StatefulWidget {
  const AuraWalletWidget({super.key, this.autoPlay = true});

  /// Whether the idle nudge plays (2.4 s after it appears, then every 6 s until a touch).
  final bool autoPlay;

  @override
  State<AuraWalletWidget> createState() => AuraWalletWidgetState();
}

class AuraWalletWidgetState extends State<AuraWalletWidget>
    with SingleTickerProviderStateMixin, EngineClock {
  late final machine = AuraMachine(feedback: _feedback);
  final look = AuraLook();
  final _frame = ValueNotifier(0);
  AuraLayout? layout;
  ui.FragmentShader? _shell;
  AuraShellUniforms? _uniforms;
  double _dpr = 0;
  Timer? _cue, _sentTimer;
  int _sentId = -1;
  bool _cueStarted = false;
  int? _key;

  // The one finger the widget follows.
  int? _pointer;
  _Target _target = _Target.none;
  int _index = -1;
  bool _accepted = false, _held = false, _pulling = false;
  Offset _start = Offset.zero,
      _pullStart = Offset.zero,
      _previous = Offset.zero;
  Duration _previousTime = Duration.zero;
  Offset _velocity = Offset.zero;

  double get _ms => now * 1000;

  @override
  void initState() {
    super.initState();
    if (!AuraWalletWidgetResources.ready) {
      AuraWalletWidgetResources.load().then((_) {
        if (!mounted) return;
        setState(() {});
        _frame.value++;
      });
    }
    _syncLook(animate: false);
  }

  @override
  void didChangeDependencies() {
    // Reduce Motion is read before EngineClock wakes, so the first frame already rests.
    final reduced = MediaQuery.disableAnimationsOf(context);
    machine.reduced = reduced;
    if (reduced) machine.settleArrival();
    look.textScale = MediaQuery.textScalerOf(context).scale(1);
    super.didChangeDependencies();
    if (!_cueStarted) {
      _cueStarted = true;
      _scheduleCue(AuraFlow.cueFirst);
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    machine.reduced = reduced;
    if (reduced) {
      machine.settleArrival();
      _cue?.cancel();
    }
    _frame.value++;
  }

  @override
  void didUpdateWidget(AuraWalletWidget old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay) _scheduleCue(AuraFlow.cueFirst);
  }

  void _scheduleCue(int ms) {
    _cue?.cancel();
    _cue = null;
    if (!widget.autoPlay || machine.reduced || machine.touched) return;
    _cue = Timer(Duration(milliseconds: ms), () {
      if (!mounted || machine.touched) return;
      machine.cue(_ms);
      wake();
      _frame.value++;
      _scheduleCue(AuraFlow.cueEvery);
    });
  }

  @override
  bool get moving =>
      machine.needsFrames ||
      look.balance.animating(_ms) ||
      look.amount.animating(_ms) ||
      _ms - look.hintAt < AuraFlow.hintFade;

  @override
  void onTick(double now, double dt) {
    machine.frame(now * 1000);
    _syncLook();
    _frame.value++;
  }

  /// Turns the machine's discrete state into the strings the painter rolls and fades.
  void _syncLook({bool animate = true}) {
    final ms = _ms;
    look.ms = ms;
    // Strings are only rebuilt when a discrete part of the state changed.
    final d = machine.drive;
    final key = Object.hash(
      machine.displayedBalance,
      d.amount,
      d.phase,
      d.chosen,
      machine.landed,
      machine.sent?.id,
      machine.receipt.id,
    );
    if (key == _key && animate) return;
    _key = key;
    final roll = animate && !machine.reduced;
    look.balance.set(
      '\$ ${auraCents(machine.displayedBalance)}',
      ms,
      animate: roll,
    );
    look.amount.set(
      machine.drive.amount > 0 ? '\$${machine.drive.amount}' : '',
      ms,
      animate: roll,
    );
    final (kind, text) = AuraWords.hint(machine);
    if (kind != look.hintKind) {
      look
        ..hintBefore = look.hint
        ..hintKind = kind
        ..hintAt = animate && !machine.reduced ? ms : -1e9;
    }
    look.hint = text;
    final sent = machine.sent;
    if (sent != null && sent.id != _sentId) {
      _sentId = sent.id;
      _sentTimer?.cancel();
      _sentTimer = Timer(const Duration(milliseconds: AuraFlow.sentHold), () {
        if (!mounted) return;
        machine.clearSent(sent.id);
        _syncLook();
        wake();
        _frame.value++;
      });
    }
    if (animate) {
      scheduleMicrotask(() {
        if (mounted) setState(() {});
      });
    }
  }

  void _feedback(int kind) {
    switch (kind) {
      case 0:
        HapticFeedback.selectionClick();
      case 1:
        HapticFeedback.lightImpact();
      default:
        HapticFeedback.mediumImpact();
    }
  }

  @override
  void dispose() {
    _cue?.cancel();
    _sentTimer?.cancel();
    _shell?.dispose();
    _frame.dispose();
    super.dispose();
  }

  // MARK: touch

  void _after() {
    _syncLook();
    wake();
    _frame.value++;
  }

  (_Target, int) _hit(Offset p) {
    final l = layout;
    if (l == null) return (_Target.none, -1);
    final u = l.u;
    final q = Offset((p.dx - l.x) / u, (p.dy - l.y) / u);
    if (q.dx < 0 ||
        q.dy < 0 ||
        q.dx > AuraDesign.design ||
        q.dy > AuraDesign.design)
      return (_Target.none, -1);
    // Chip, View all and Account details answer nothing (quiet touches above the rest).
    if (Rect.fromLTWH(126, 47, 110, 22).contains(q)) return (_Target.none, -1);
    if (Rect.fromLTWH(181, 219 - 22 / u, 155, 44 / u).contains(q))
      return (_Target.none, -1);
    if (Rect.fromCenter(
      center: const Offset(326, 37),
      width: 44 / u,
      height: 44 / u,
    ).contains(q)) {
      return (_Target.none, -1);
    }
    final frames = AuraActionFrames().of(
      machine.reduced
          ? (machine.drive.wide.value < .5 ? 0 : 1)
          : machine.drive.wide.value,
    );
    for (var i = 3; i >= 0; i--) {
      if (Rect.fromLTWH(
        frames.xs[i],
        AuraDesign.actionsY,
        frames.widths[i],
        AuraDesign.actionsH,
      ).contains(q)) {
        return (_Target.action, i);
      }
    }
    final side = math.max(AuraDesign.avatar, AuraDesign.touchMinimum / u);
    for (var i = 4; i >= 0; i--) {
      if (Rect.fromCenter(
        center: Offset(auraSlotX(i), AuraDesign.lipCy),
        width: side,
        height: side,
      ).contains(q)) {
        return (_Target.friend, i);
      }
    }
    if (Rect.fromLTWH(
      AuraDesign.heroX,
      AuraDesign.heroY,
      AuraDesign.heroW,
      AuraDesign.heroH,
    ).contains(q)) {
      return (_Target.cushion, -1);
    }
    return (_Target.none, -1);
  }

  bool _insideAction(Offset p) {
    final l = layout!;
    final frames = AuraActionFrames().of(machine.drive.wide.value);
    final r = l
        .rect(
          frames.xs[_index],
          AuraDesign.actionsY,
          frames.widths[_index],
          AuraDesign.actionsH,
        )
        .inflate(AuraDesign.retention);
    return r.contains(p);
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null ||
        _pointer != null ||
        machine.arriving ||
        !l.card.contains(e.localPosition))
      return;
    _pointer = e.pointer;
    final (target, index) = _hit(e.localPosition);
    _target = target;
    _index = index;
    machine.touch(_ms);
    _cue?.cancel();
    final face = target == _Target.friend;
    _accepted =
        !(face || (target == _Target.action && index == 3)) || !machine.locked;
    _start = _previous = e.localPosition;
    _previousTime = e.timeStamp;
    _velocity = Offset.zero;
    _pulling = false;
    _held = _accepted && (target == _Target.friend || target == _Target.action);
    if (_held) machine.press(index, true, _ms, friend: face);
    _after();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = e.localPosition, u = layout!.u;
    final elapsed = math.max(
      .001,
      (e.timeStamp - _previousTime).inMicroseconds / 1e6,
    );
    _velocity = (p - _previous) / elapsed;
    _previous = p;
    _previousTime = e.timeStamp;
    if (_accepted && _target == _Target.action) {
      final inside = _insideAction(p);
      if (_held != inside) {
        _held = inside;
        machine.press(_index, inside, _ms);
      }
    }
    if (_accepted && _target == _Target.friend) {
      if (!_pulling && (p - _start).distance > AuraFlow.pullSlop) {
        _pulling = true;
        _pullStart = p;
        machine.beginPull(_index, _ms);
      }
      if (_pulling)
        machine.movePull(
          _index,
          (p.dx - _pullStart.dx) / u,
          (p.dy - _pullStart.dy) / u,
          _ms,
        );
    }
    _after();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is PointerCancelEvent;
    final p = e.localPosition, u = layout!.u;
    if ((e.timeStamp - _previousTime).inMicroseconds > 100000)
      _velocity = Offset.zero;
    final face = _target == _Target.friend;
    if (_target == _Target.friend || _target == _Target.action)
      machine.press(_index, false, _ms, friend: face);
    if (face && _pulling) {
      machine.endPull(
        _index,
        _velocity.dx / u,
        _velocity.dy / u,
        cancelled,
        _ms,
      );
    } else if (_accepted && !cancelled) {
      if (face) {
        if ((p - _start).distance <= AuraFlow.pullSlop)
          machine.pick(_index, _ms);
      } else if (_target == _Target.action) {
        if (_index == 3 && _insideAction(p)) machine.send(_ms);
      } else if (_target == _Target.cushion) {
        final l = layout!;
        if (l
            .rect(
              AuraDesign.heroX,
              AuraDesign.heroY,
              AuraDesign.heroW,
              AuraDesign.heroH,
            )
            .inflate(AuraDesign.retention)
            .contains(p)) {
          machine.dismiss(_ms);
        }
      }
    }
    _target = _Target.none;
    _accepted = _held = _pulling = false;
    _after();
  }

  void _semanticTap(void Function() action) {
    if (machine.arriving) return;
    machine.touch(_ms);
    _cue?.cancel();
    action();
    _after();
  }

  // MARK: build

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final l = AuraLayout(size, padding);
        if (layout?.card != l.card ||
            _dpr != dpr ||
            (_shell == null && AuraWalletWidgetResources.ready)) {
          layout = l;
          _dpr = dpr;
          final program = AuraWalletWidgetResources.shell;
          if (program != null) {
            _shell?.dispose();
            _shell = program.fragmentShader();
            _uniforms = AuraShellUniforms(l.width, dpr)
              ..apply(_shell!, all: true);
          }
        }
        final layoutNow = layout!;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: AuraPagePainter(
                      AuraWalletWidgetResources.page,
                      layoutNow,
                      dpr,
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: AuraCardPainter(
                    repaint: _frame,
                    machine: machine,
                    look: look,
                    layout: layoutNow,
                    shell: _shell,
                    uniforms: _uniforms,
                    images: AuraWalletWidgetResources.images,
                  ),
                ),
              ),
              ..._semantics(layoutNow),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _semantics(AuraLayout l) {
    final d = machine.drive;
    final cents = auraCents(machine.displayedBalance).split('.');
    final expanded = d.phase != AuraPhase.rest && !machine.landed;
    final r = machine.receipt;
    Widget box(Rect rect, Widget child) =>
        Positioned.fromRect(rect: rect, child: child);
    return [
      box(
        l.card,
        Semantics(
          container: true,
          label: 'Aura wallet',
          hint: look.hint,
          liveRegion: true,
          child: const SizedBox.expand(),
        ),
      ),
      box(
        l.rect(12, 77, 338, 42),
        Semantics(
          label:
              '${machine.preview ? 'Balance after' : 'Your balance'}, ${cents[0]} dollars and ${cents[1]} cents',
          child: const SizedBox.expand(),
        ),
      ),
      box(
        Rect.fromCenter(
          center: l.rect(326, 37, 0, 0).topLeft,
          width: 44,
          height: 44,
        ),
        Semantics(
          button: true,
          label: AuraWords.account,
          onTap: () {},
          child: const SizedBox.expand(),
        ),
      ),
      box(
        l.rect(28, 234, 306, 36),
        Semantics(
          label: r.friend < 0
              ? 'Orbit Pro, Jan 17, 20:12, 60.00 dollars'
              : '${AuraWords.names[r.friend]}, just now, minus ${(r.cents / 100).toStringAsFixed(2)} dollars',
          child: const SizedBox.expand(),
        ),
      ),
      for (var i = 0; i < 5; i++)
        box(
          Rect.fromCenter(
            center: l.rect(auraSlotX(i), AuraDesign.lipCy, 0, 0).topLeft,
            width: math.max(AuraDesign.avatar * l.u, 44),
            height: math.max(AuraDesign.avatar * l.u, 44),
          ),
          Semantics(
            button: true,
            selected: d.chosen == i && d.phase != AuraPhase.rest,
            label: AuraWords.names[i],
            hint: AuraWords.friendHint,
            onTap: () => _semanticTap(() => machine.pick(i, _ms)),
            child: const SizedBox.expand(),
          ),
        ),
      for (var i = 0; i < 4; i++)
        box(
          l.rect(
            [12.0, 70.0, 128.0, 254.0][i],
            AuraDesign.actionsY,
            [52.0, 52.0, 120.0, 96.0][i],
            AuraDesign.actionsH,
          ),
          Semantics(
            button: true,
            label: i == 3 && expanded && d.amount > 0
                ? '${AuraWords.actions[i]} \$${d.amount}'
                : AuraWords.actions[i],
            onTap: () => _semanticTap(() {
              if (i == 3) machine.send(_ms);
            }),
            child: const SizedBox.expand(),
          ),
        ),
    ];
  }
}
