import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'engine.dart';
import 'motion.dart';
import 'panels.dart';
import 'scene.dart';

typedef _G = PrismaticGeometry;

/// Prismatic Game Profile: a game profile whose selected badge peels into a pearl-and-gold
/// Player Card. Port of the Swift block (UIKit + Metal); the card and badge materials are
/// fragment shaders, everything else one painter on the 393 x 852 canvas.
class PrismaticGameProfile extends StatefulWidget {
  const PrismaticGameProfile({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const double loop = PrismaticGeometry.loop;

  final bool autoPlay;

  /// Freezes the showcase at this loop time (taken `% loop`).
  final double? previewTime;

  @override
  State<PrismaticGameProfile> createState() => PrismaticGameProfileState();
}

class PrismaticGameProfileState extends State<PrismaticGameProfile>
    with SingleTickerProviderStateMixin, EngineClock {
  final engine = PrismaticEngine();
  final press = PgPress();
  final _repaint = _Repaint();
  final _layouts = <(double, String), PrismaticLayout>{};
  PrismaticScene? _scene;
  double _fontScale = 1;
  bool _localReduced = false;
  PrismaticPanelKind? _panel;
  final _friends = <String>[];
  bool _savedGame = false;
  double _lastTouch = -10;

  // Pointer state (UIPanGestureRecognizer + UITapGestureRecognizer of the stage).
  int? _pointer;
  Offset _start = Offset.zero;
  String? _pressed;
  bool _gestureAllowed = false;
  int _axis = 0, _token = -1;
  (double, double) _tiltStart = (0, 0);
  final _samples = <(double, Offset)>[];

  static const _names = ['Crown', 'Shield', 'Diamond'];

  PrismaticLayout get layout {
    final caption = engine.selected == 1 ? 'Skills' : _names[engine.selected];
    return _layouts[(_fontScale, caption)] ??= PrismaticLayout(
      _fontScale,
      caption,
    );
  }

  @override
  void initState() {
    super.initState();
    engine.haptic = HapticFeedback.lightImpact;
    engine.onClose = () => _repaint.bump();
    if (PrismaticResources.ready) {
      _scene = PrismaticScene();
    } else {
      PrismaticResources.load().then((_) {
        if (!mounted) return;
        setState(() => _scene = PrismaticScene());
        _repaint.bump();
      });
    }
  }

  @override
  void didChangeDependencies() {
    final fs = MediaQuery.textScalerOf(context).scale(32) / 32;
    _fontScale = fs;
    engine.source = layout.source;
    _configure(MediaQuery.disableAnimationsOf(context));
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(PrismaticGameProfile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure(MediaQuery.disableAnimationsOf(context));
    wake();
  }

  void _configure(bool systemReduced) {
    engine.configure(
      autoPlay: widget.autoPlay,
      previewTime: widget.previewTime,
      reduced: systemReduced || _localReduced,
    );
    _repaint.bump();
  }

  @override
  void dispose() {
    _scene?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  bool get _idleReturn =>
      widget.autoPlay &&
      widget.previewTime == null &&
      engine.manual &&
      _panel == null &&
      !engine.reduced &&
      engine.active;

  @override
  bool get moving => engine.wantsClock || press.moving(now) || _idleReturn;

  /// Loop time of the showcase (for tests).
  double get time => engine.raw.time;

  @override
  void onTick(double now, double dt) {
    engine.advance(now);
    // Swift keeps a touched profile manual until the demo is reopened; the port eases back to
    // the showcase 2 s after the last touch: close the card, return to the Shield, restart.
    if (_idleReturn &&
        _pointer == null &&
        !engine.dragging &&
        !engine.channelsRunning &&
        now - _lastTouch >= 2) {
      if (engine.kind > 0) {
        engine.close();
      } else if ((engine.raw.rail - 1).abs() > 1e-6) {
        engine.select(1, 0, false);
      } else {
        engine.restartShowcase();
      }
    }
    _repaint.bump();
  }

  void _event() {
    engine.advance(now);
    _lastTouch = now;
  }

  void _changed() {
    _repaint.bump();
    wake();
    setState(() {});
  }

  // MARK: actions

  void _showPanel(PrismaticPanelKind kind) {
    _event();
    engine.pauseForOverlay();
    setState(() => _panel = kind);
    _repaint.bump();
  }

  void _closePanel() {
    setState(() => _panel = null);
    engine.resumeAfterOverlay();
    _lastTouch = now;
    _changed();
  }

  void _activate(String id) {
    _event();
    switch (id) {
      case 'settings':
        _showPanel(PrismaticPanelKind.settings);
      case 'friend':
        _showPanel(PrismaticPanelKind.friend);
      case 'statistics':
        engine.openStatistics();
      case 'previous':
        engine.select(engine.selected - 1);
      case 'next':
        engine.select(engine.selected + 1);
      case 'play':
      case 'tab2':
        _showPanel(PrismaticPanelKind.game);
      case 'tab0':
        _showPanel(PrismaticPanelKind.home);
      case 'tab3':
        _showPanel(PrismaticPanelKind.store);
      case 'tab1':
        if (engine.kind > 0) engine.close();
      case 'back':
      case 'statsClose':
        engine.close();
    }
    _changed();
  }

  /// The button under [p] and whether it is enabled; null when none takes the touch.
  (String, bool)? _buttonAt(Offset p) {
    final l = layout, kind = engine.kind;
    if (kind == 1 && engine.content > 0 && l.back.contains(p))
      return ('back', engine.content >= .999);
    if (kind == 2 && engine.content > 0 && l.statsClose.contains(p))
      return ('statsClose', true);
    if (kind != 0) return null;
    final buttons = <(String, Rect, bool)>[
      ('settings', l.settings, true),
      ('friend', l.friend, true),
      ('statistics', l.statistics, true),
      ('previous', l.previous, engine.selected > 0),
      ('next', l.next, engine.selected < 2),
      ('play', l.play, true),
      for (var i = 0; i < 4; i++) ('tab$i', l.tab(i), true),
    ];
    for (final (id, rect, enabled) in buttons) {
      if (rect.contains(p)) return (id, enabled);
    }
    return null;
  }

  // MARK: pointers

  void _down(PointerDownEvent e) {
    if (_panel != null || _pointer != null || !PrismaticResources.ready) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _axis = 0;
    _token = -1;
    _samples
      ..clear()
      ..add((e.timeStamp.inMicroseconds / 1e6, e.localPosition));
    _event();
    final hit = _buttonAt(_start);
    if (hit != null) {
      _pressed = hit.$2 ? hit.$1 : null;
      if (_pressed != null) {
        press
          ..from = press.value(_pressed!, now)
          ..id = _pressed
          ..to = .97
          ..at = now
          ..down = true;
      }
      _gestureAllowed = false;
    } else {
      _pressed = null;
      _gestureAllowed =
          engine.kind > 0 ||
          (_start.dy >= layout.source.railTop &&
              _start.dy <= layout.source.railTop + layout.source.rail.size);
      _tiltStart = (engine.tiltX, engine.tiltY);
    }
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final t = e.timeStamp.inMicroseconds / 1e6;
    _samples.add((t, e.localPosition));
    while (_samples.length > 2 && t - _samples.first.$1 > .1) {
      _samples.removeAt(0);
    }
    if (_pressed != null || !_gestureAllowed) return;
    _event();
    final d = e.localPosition - _start;
    if (_axis == 0) _recognize(d);
    if (_axis == 0 || _token != engine.generation) return;
    switch (_axis) {
      case 1:
        engine.updateHorizontal(d.dx);
      case 2:
        engine.updatePull(d.dy);
      case 3:
        engine.updateTilt(
          _tiltStart.$1 - d.dy / 90 * 6,
          _tiltStart.$2 + d.dx / 90 * 6,
        );
    }
    _changed();
  }

  Rect _presented() {
    if (engine.kind == 2) {
      final p = engine.progress, s = layout.source.statistics;
      return Rect.fromLTWH(
        _G.mix(s.x, 70, p),
        _G.mix(s.y, 356, p),
        _G.mix(s.width, 253, p),
        _G.mix(s.height, 178, p),
      );
    }
    final b = _G.surface(engine.progress, engine.origin, engine.reduced);
    return Rect.fromLTWH(b.x, b.y, b.width, b.height);
  }

  void _recognize(Offset d) {
    if (math.max(d.dx.abs(), d.dy.abs()) < 6 || engine.reduced) return;
    if (engine.kind > 0) {
      if (!_presented().inflate(16).contains(_start)) return;
      if (engine.kind == 2 ||
          (d.dy >= 0 && d.dx.abs() < d.dy.abs() * .8) ||
          engine.progress < .97) {
        _axis = 2;
        engine.beginPull(d.dy, false);
      } else {
        _axis = 3;
        engine.beginTilt();
      }
    } else if (d.dx.abs() >= d.dy.abs()) {
      _axis = 1;
      engine.beginHorizontal(d.dx);
    } else {
      final index = _G.clamp(engine.raw.rail.roundToDouble(), 0, 2).toInt();
      final pose = _G.sourceBadge(engine.raw.rail, index, layout.source);
      if (d.dy >= 0 ||
          (_start - Offset(pose.x, pose.y)).distance > pose.size / 2 + 8)
        return;
      _axis = 2;
      engine.beginPull(d.dy, true);
    }
    _token = engine.generation;
  }

  Offset get _velocity {
    if (_samples.length < 2) return Offset.zero;
    final a = _samples.first, b = _samples.last, dt = b.$1 - a.$1;
    return dt <= 0 ? Offset.zero : (b.$2 - a.$2) / dt;
  }

  void _up(PointerEvent e, {required bool cancelled}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _event();
    final pressed = _pressed;
    if (pressed != null) {
      _pressed = null;
      press
        ..from = press.value(pressed, now)
        ..to = 1
        ..at = now
        ..down = false;
      final rect = _rectOf(pressed);
      if (!cancelled &&
          rect != null &&
          rect.inflate(24).contains(e.localPosition))
        _activate(pressed);
      _changed();
      return;
    }
    final d = e.localPosition - _start;
    if (_axis != 0) {
      if (_token == engine.generation) {
        final v = _velocity;
        switch (_axis) {
          case 1:
            engine.endHorizontal(d.dx, v.dx, cancelled);
          case 2:
            engine.endPull(v.dy, cancelled);
          case 3:
            engine.endTilt(cancelled, _tiltStart.$1, _tiltStart.$2, v.dx, v.dy);
        }
      }
      _axis = 0;
      _token = -1;
    } else if (!cancelled && _gestureAllowed && d.distance < 10) {
      _tap(_start);
    }
    _changed();
  }

  Rect? _rectOf(String id) {
    final l = layout;
    return switch (id) {
      'settings' => l.settings,
      'friend' => l.friend,
      'statistics' => l.statistics,
      'previous' => l.previous,
      'next' => l.next,
      'play' => l.play,
      'back' => l.back,
      'statsClose' => l.statsClose,
      _ => id.startsWith('tab') ? l.tab(int.parse(id.substring(3))) : null,
    };
  }

  void _tap(Offset p) {
    if (engine.kind > 0) {
      if (!_presented().inflate(16).contains(p)) engine.close();
      return;
    }
    final q = engine.raw.rail;
    final index = _G
        .clamp((q + (p.dx - 196.5) / 146).roundToDouble(), 0, 2)
        .toInt();
    final pose = _G.sourceBadge(q, index, layout.source);
    if ((p - Offset(pose.x, pose.y)).distance > pose.size / 2 + 8) return;
    if ((q - index).abs() < .04) {
      engine.openPlayer();
    } else {
      engine.select(index);
    }
  }

  // MARK: build

  List<Widget> _semantics() {
    final l = layout, kind = engine.kind;
    Widget node(
      Rect r,
      String label, {
      String? hint,
      VoidCallback? onTap,
      bool button = true,
      bool header = false,
      VoidCallback? onIncrease,
      VoidCallback? onDecrease,
    }) => Positioned.fromRect(
      rect: r,
      child: Semantics(
        button: button,
        header: header,
        label: label,
        hint: hint,
        onTap: onTap,
        onIncrease: onIncrease,
        onDecrease: onDecrease,
        child: const SizedBox.expand(),
      ),
    );
    final selected = engine.selected;
    if (_panel != null) return const [];
    if (kind == 1) {
      if (engine.content < .999) return const [];
      return [
        node(
          Rect.fromLTWH(64.5, l.identity.headingTop, 270, 18),
          'Player card, Everen, @evanoff92',
          button: false,
          header: true,
        ),
        node(l.back, 'Back to profile', onTap: () => _activate('back')),
      ];
    }
    if (kind == 2) {
      return [
        node(
          const Rect.fromLTWH(86, 365, 170, 28),
          'Your skills. Level 75, Games 28, Time 9h23m',
          button: false,
          header: true,
        ),
        node(
          l.statsClose,
          'Close profile details',
          onTap: () => _activate('statsClose'),
        ),
      ];
    }
    return [
      node(l.settings, 'Profile settings', onTap: () => _activate('settings')),
      node(l.friend, 'Add a local friend', onTap: () => _activate('friend')),
      node(
        Rect.fromLTWH(24, l.source.balances.y, 345, l.source.balances.height),
        'Ruby balance, 72,498. Coin balance, 15,380',
        button: false,
      ),
      node(
        l.statistics,
        'Statistics. Open profile statistics',
        onTap: () => _activate('statistics'),
      ),
      node(
        l.rail,
        '${_names[selected]} badge, ${selected + 1} of 3',
        hint: engine.reduced
            ? 'Activate to open your player card; Back returns to your profile.'
            : 'Swipe left or right to browse. Pull upward to form your player card, or activate it. Pull the card downward to return.',
        onTap: () {
          _event();
          engine.openPlayer();
          _changed();
        },
        onIncrease: () => _activate('next'),
        onDecrease: () => _activate('previous'),
      ),
      if (selected > 0)
        node(l.previous, 'Previous badge', onTap: () => _activate('previous')),
      if (selected < 2)
        node(l.next, 'Next badge', onTap: () => _activate('next')),
      node(
        l.play,
        'Play Neon Run local preview',
        onTap: () => _activate('play'),
      ),
      for (var i = 0; i < 4; i++)
        node(
          l.tab(i),
          i == 1
              ? 'Profile, current tab'
              : '${const ['Home', 'Profile', 'Games', 'Store'][i]}, local preview',
          onTap: () => _activate('tab$i'),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final panel = _panel;
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: 393,
          height: 852,
          child: ClipRect(
            child: Semantics(
              label: 'Game profile with a peelable player card',
              explicitChildNodes: true,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: (e) => _up(e, cancelled: false),
                      onPointerCancel: (e) => _up(e, cancelled: true),
                      child: CustomPaint(
                        painter: _ProfilePainter(this),
                        size: const Size(393, 852),
                      ),
                    ),
                  ),
                  ..._semantics(),
                  if (panel != null)
                    Positioned.fill(
                      child: PrismaticPanel(
                        key: ValueKey(panel),
                        kind: panel,
                        reduced: engine.reduced,
                        friends: _friends,
                        saved: _savedGame,
                        onClose: _closePanel,
                        onReduced: (value) {
                          _localReduced = value;
                          _configure(MediaQuery.disableAnimationsOf(context));
                          engine.pauseForOverlay();
                        },
                        onAddFriend: (value) {
                          if (!_friends.contains(value)) _friends.add(value);
                        },
                        onSave: () => _savedGame = !_savedGame,
                        onPreview: (index) {
                          _closePanel();
                          engine.select(index);
                          _changed();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Repaint extends ChangeNotifier {
  void bump() => notifyListeners();
}

class _ProfilePainter extends CustomPainter {
  _ProfilePainter(this.state) : super(repaint: state._repaint);
  final PrismaticGameProfileState state;

  @override
  void paint(Canvas canvas, Size size) {
    final scene = state._scene;
    if (scene == null) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = const Color(0xFFFFFFFF),
      );
      return;
    }
    scene.paint(canvas, state.engine, state.layout, state.press);
  }

  @override
  bool shouldRepaint(_ProfilePainter oldDelegate) => oldDelegate.state != state;
}
