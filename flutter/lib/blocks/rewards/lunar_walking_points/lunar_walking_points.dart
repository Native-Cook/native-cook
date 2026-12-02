import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

/// A walking-rewards dashboard: a runner leaps over a little moon while friends orbit it. The 8 s film
/// swings the orbit once and lifts the runner; drag across the field to swing it yourself (it settles
/// on a spring and the film starts again 2 s later). Tap a friend to read their callout, search
/// friends, switch tabs and the bar; the buttons open the system alert. SF Symbols are drawn as paths.
/// Under Reduce Motion the orbit holds still.
class LunarWalkingPoints extends StatefulWidget {
  const LunarWalkingPoints({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this time (seconds, taken modulo [loop]).
  final double? previewTime;

  static const loop = LwpMotion.loop;

  @override
  State<LunarWalkingPoints> createState() => LunarWalkingPointsState();
}

/// The bundled moon, runner and avatar atlas (four faces in a 2 x 2 grid).
abstract final class LunarWalkingPointsResources {
  static ui.Image? moon, runner, avatars;
  static Future<void>? _loading;
  static bool get ready => moon != null && runner != null && avatars != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    moon = await _image('moon.webp');
    runner = await _image('runner.webp');
    avatars = await _image('avatars.webp');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load(
      'lib/blocks/rewards/lunar_walking_points/assets/$name',
    );
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

class _Friend {
  const _Friend(
    this.id,
    this.name,
    this.level,
    this.color,
    this.diameter,
    this.center,
    this.avatar,
  );
  final int id;
  final String name, level;
  final int color;
  final double diameter;
  final Offset center;
  final int avatar;
  Size get hit => id == 0
      ? const Size(86, 88)
      : (id == 1 ? const Size(60, 82) : const Size(48, 54));
  Size get badge => id == 0
      ? const Size(28, 32)
      : (id == 1 ? const Size(22, 25) : const Size(18, 21));
  Offset get badgeOffset =>
      Offset(id == 0 ? 29 : (id == 1 ? 19 : 14), id == 2 ? -16 : -28);
}

const _friends = [
  _Friend(0, 'Ari', 'L3', 0x22A5E9, 61, Offset(54, 293), 0),
  _Friend(1, 'Mika', 'L6', 0xEE45AC, 49, Offset(344, 405), 1),
  _Friend(2, 'Jules', 'L4', 0xF7DC21, 33, Offset(42, 453), 2),
];
const _tabNames = ['We Walk', 'Aster', 'Nimbly', 'Arc'];
const _tabX = [51.0, 134.0, 215.0, 281.0];
const _navs = ['Home', 'Walkathons', 'Feed', 'Shop'];
const _field = Rect.fromLTWH(0, 216, 393, 390);
const _searchRect = Rect.fromLTWH(17, 166, 359, 44);

class _Contact {
  _Contact(
    this.originQ,
    this.originEnvelope,
    this.originRaw,
    this.originRubber,
    this.lastUpdate,
  );
  final double originQ, originEnvelope, originRaw, originRubber;
  double translationX = 0, velocity = 0, lastTranslationX = 0, lastUpdate;
}

class _Settle {
  const _Settle(
    this.originQ,
    this.originEnvelope,
    this.velocity,
    this.envelopeVelocity,
    this.startedAt,
  );
  final double originQ, originEnvelope, velocity, envelopeVelocity, startedAt;
}

/// A short eased change between two discrete states (tab, bar item, selected friend).
class _Switch {
  _Switch(this.value);
  int value, previous = -1;
  double at = -100;
  void set(int v, double now) {
    previous = value;
    value = v;
    at = now;
  }

  double mix(double now, double duration) =>
      ease(Curves.easeOut, (now - at) / duration);
  bool busy(double now, double duration) => now - at < duration;
}

class LunarWalkingPointsState extends State<LunarWalkingPoints>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  final search = TextEditingController();
  final searchFocus = FocusNode();
  double _epoch = 0;
  _Contact? _contact;
  _Settle? _settle;
  double? _pausedQ;
  double _pausedEnvelope = 0;
  bool _dragDidMove = false;
  double _ignoreFriendTapUntil = -100;
  String? message;
  final tab = _Switch(1), nav = _Switch(0), friend = _Switch(0);
  int displayedFriend = 0;
  double _calloutAt = -100;
  bool _calloutReduced = false;
  double _scale = 1;
  Offset _origin = Offset.zero;

  /// The orbit as drawn now.
  LwpOrbit orbit = LwpOrbit.rest;

  int? _pointer;
  Offset _downAt = Offset.zero;
  bool _onField = false;
  int? _friendHit;
  String? _button;
  String? pressed;

  @override
  void initState() {
    super.initState();
    if (!LunarWalkingPointsResources.ready) {
      LunarWalkingPointsResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    search.addListener(_searchChanged);
    searchFocus.addListener(_focusChanged);
    _pose();
  }

  @override
  void dispose() {
    search.dispose();
    searchFocus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  bool get _preview => widget.previewTime != null;
  bool get _paused =>
      reducedMotion ||
      searchFocus.hasFocus ||
      message != null ||
      _pausedQ != null;

  @override
  bool get moving {
    if (_preview) return false;
    if (tab.busy(now, .18) ||
        nav.busy(now, .18) ||
        friend.busy(now, .18) ||
        now - _calloutAt < .25)
      return true;
    if (_paused) return false;
    return widget.autoPlay || _contact != null || _settle != null;
  }

  @override
  void onReducedMotion(bool reduced) {
    _resetOrbit();
    displayedFriend = friend.value;
    _calloutAt = -100;
    _pose();
  }

  @override
  void didUpdateWidget(LunarWalkingPoints old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime)
      _resetOrbit();
    _pose();
    wake();
  }

  void _resetOrbit() {
    _contact = null;
    _settle = null;
    _pausedQ = null;
    _pausedEnvelope = 0;
    _dragDidMove = false;
    _epoch = now;
  }

  @override
  void onTick(double now, double dt) {
    final s = _settle;
    if (s != null && now - s.startedAt >= 2) {
      _settle = null;
      _epoch = now;
    }
    if (_calloutAt > -99 && !_calloutReduced && now - _calloutAt >= .07)
      displayedFriend = friend.value;
    _pose();
  }

  void _pose() {
    orbit = _orbitAt(now);
    _repaint.value++;
  }

  LwpOrbit _orbitAt(double now) {
    if (reducedMotion) return LwpOrbit.rest;
    final p = widget.previewTime;
    if (p != null) return LwpMotion.loopOrbit(p);
    final c = _contact;
    if (c != null) {
      final raw = c.originRaw + c.translationX / 420;
      final q = (c.originQ + LwpMotion.rubber(raw) - c.originRubber).clamp(
        -.065,
        .065,
      );
      final envelope = (c.originEnvelope + (q.abs() - c.originQ.abs()) / .06495)
          .clamp(0.0, 1.0);
      return LwpOrbit(q, envelope);
    }
    final s = _settle;
    if (s != null) {
      final age = math.max(0.0, now - s.startedAt);
      return LwpOrbit(
        LwpMotion.spring(age, s.originQ, s.velocity),
        LwpMotion.spring(
          age,
          s.originEnvelope,
          s.envelopeVelocity,
        ).clamp(0.0, 1.0),
      );
    }
    final pq = _pausedQ;
    if (pq != null) return LwpOrbit(pq, _pausedEnvelope);
    if (widget.autoPlay) return LwpMotion.loopOrbit(now - _epoch);
    return LwpOrbit.rest;
  }

  void _beginSettle(
    double q, {
    double envelope = 0,
    double velocity = 0,
    bool carryEnvelope = false,
  }) {
    if (reducedMotion || _preview) return;
    _pausedQ = null;
    _contact = null;
    final v = LwpMotion.boundedVelocity(velocity.clamp(-1.0, 1.0), q);
    _settle = _Settle(
      q,
      envelope,
      v,
      carryEnvelope ? LwpMotion.envelopeReleaseVelocity(q, envelope, v) : 0,
      now,
    );
    wake();
  }

  void _interruptOrbit() {
    if (reducedMotion ||
        _preview ||
        searchFocus.hasFocus ||
        message != null ||
        _pausedQ != null)
      return;
    final v = _orbitAt(now);
    _beginSettle(v.q, envelope: v.envelope);
  }

  void _pauseOrbit() {
    if (_pausedQ == null) {
      final v = _orbitAt(now);
      _pausedQ = v.q;
      _pausedEnvelope = v.envelope;
    }
    _contact = null;
    _settle = null;
    _dragDidMove = false;
  }

  void _resumeOrbit() {
    final q = _pausedQ;
    if (message != null || searchFocus.hasFocus || reducedMotion || q == null)
      return;
    _beginSettle(q, envelope: _pausedEnvelope);
  }

  void _focusChanged() {
    if (searchFocus.hasFocus) {
      _pauseOrbit();
    } else {
      _resumeOrbit();
    }
    _pose();
    wake();
  }

  void _searchChanged() {
    if (mounted) setState(() {});
    _repaint.value++;
  }

  void showMessage(String text) {
    _interruptOrbit();
    setState(() => message = text);
    _pauseOrbit();
    _pose();
  }

  void dismissMessage() {
    setState(() => message = null);
    _resumeOrbit();
    _pose();
    wake();
  }

  List<_Friend> get matching {
    final q = search.text.trim().toLowerCase();
    if (q.isEmpty) return _friends;
    return [
      for (final f in _friends)
        if (f.name.toLowerCase().contains(q) ||
            f.level.toLowerCase().contains(q))
          f,
    ];
  }

  void chooseFriend(int id) {
    if (_dragDidMove || now < _ignoreFriendTapUntil) return;
    _interruptOrbit();
    if (friend.value == id) return;
    friend.set(id, now);
    HapticFeedback.selectionClick();
    _calloutAt = now;
    _calloutReduced = reducedMotion;
    if (reducedMotion) displayedFriend = id;
    wake();
    _pose();
    setState(() {});
  }

  double get calloutOpacity {
    final t = now - _calloutAt;
    if (_calloutAt < -99 || t >= .25) return 1;
    if (_calloutReduced)
      return t < .12
          ? 1 - .16 * ease(Curves.easeOut, t / .12)
          : .84 + .16 * ease(Curves.easeOut, (t - .12) / .10);
    return t < .07
        ? 1 - ease(Curves.easeOut, t / .07)
        : ease(Curves.easeOut, (t - .07) / .10);
  }

  // Design points <-> screen.
  Offset _design(Offset p) => (p - _origin) / _scale;

  Rect _friendRect(_Friend f) => Rect.fromCenter(
    center: LwpMotion.orbitPoint(f.center, orbit.q),
    width: f.hit.width,
    height: f.hit.height,
  );

  /// Every plain button: its design rect and what it does.
  Map<String, (Rect, VoidCallback)> get _buttons => {
    'profile': (
      Rect.fromCenter(center: const Offset(39, 72), width: 44, height: 44),
      () => showMessage('Maya’s walking profile.'),
    ),
    'balance': (_balanceRect, () => showMessage('Your point balance is 3745.')),
    'bell': (
      Rect.fromCenter(center: const Offset(354, 72), width: 44, height: 44),
      () => showMessage('You’re all caught up.'),
    ),
    for (var i = 0; i < 4; i++)
      'tab$i': (
        Rect.fromCenter(center: Offset(_tabX[i], 132), width: 75, height: 44),
        () {
          _interruptOrbit();
          if (tab.value != i) tab.set(i, now);
          wake();
          setState(() {});
        },
      ),
    if (search.text.isNotEmpty)
      'clear': (
        Rect.fromLTWH(_searchRect.right - 44, _searchRect.top, 44, 44),
        () {
          _interruptOrbit();
          search.clear();
        },
      ),
    'activity': (
      _pill(111, 113),
      () => showMessage('Walking summary: 233 km and 127 points.'),
    ),
    'milestone': (
      _pill(196.5, 44),
      () => showMessage('Keep walking to reach your next activity milestone.'),
    ),
    'leaderboard': (
      _pill(282, 113),
      () => showMessage('Your current rank is 34.'),
    ),
    for (var i = 0; i < 4; i++)
      'nav$i': (
        Rect.fromLTWH(24 + i * 86.25, 757, 86.25, 74),
        () {
          _interruptOrbit();
          if (nav.value != i) nav.set(i, now);
          wake();
          setState(() {});
        },
      ),
  };

  static Rect _pill(double x, double w) =>
      Rect.fromCenter(center: Offset(x, 701), width: w, height: 44);
  static const _balanceRect = Rect.fromLTWH(244, 50, 76, 44);

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null || message != null) return;
    final p = _design(e.localPosition);
    _pointer = e.pointer;
    _downAt = p;
    _onField = false;
    _friendHit = null;
    _button = null;
    for (final f in matching) {
      if (_friendRect(f).contains(p)) _friendHit = f.id;
    }
    if (_friendHit != null || _field.contains(p)) {
      if (searchFocus.hasFocus) {
        searchFocus.unfocus();
      }
      _onField = true;
      _startContact(e.timeStamp.inMicroseconds / 1e6);
      return;
    }
    for (final entry in _buttons.entries) {
      if (entry.value.$1.contains(p)) {
        _button = entry.key;
        pressed = entry.key;
        _repaint.value++;
        return;
      }
    }
    if (!_searchRect.contains(p) && searchFocus.hasFocus) searchFocus.unfocus();
  }

  void _startContact(double stamp) {
    if (reducedMotion || _preview || searchFocus.hasFocus || message != null)
      return;
    final presented = _orbitAt(now);
    final raw = LwpMotion.inverseRubber(presented.q);
    _settle = null;
    _dragDidMove = false;
    _contact = _Contact(
      presented.q,
      presented.envelope,
      raw,
      LwpMotion.rubber(raw),
      stamp,
    );
    if (_friendHit != null) pressed = 'friend$_friendHit';
    wake();
    _pose();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final p = _design(e.localPosition);
    if (_button != null) {
      final inside = _buttons[_button]?.$1.contains(p) ?? false;
      final next = inside ? _button : null;
      if (next != pressed) {
        pressed = next;
        _repaint.value++;
      }
      return;
    }
    final c = _contact;
    if (!_onField || c == null) return;
    final translation = p.dx - _downAt.dx;
    final stamp = e.timeStamp.inMicroseconds / 1e6;
    final dt = stamp - c.lastUpdate;
    if (dt > .001) c.velocity = (translation - c.lastTranslationX) / dt;
    c.translationX = translation;
    c.lastTranslationX = translation;
    c.lastUpdate = stamp;
    if (translation.abs() > 5) {
      _dragDidMove = true;
      if (pressed != null) pressed = null;
    }
    _pose();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = _design(e.localPosition);
    final cancelled = e is PointerCancelEvent;
    pressed = null;
    final b = _button;
    if (b != null) {
      _button = null;
      final entry = _buttons[b];
      if (!cancelled && entry != null && entry.$1.contains(p)) entry.$2();
      _repaint.value++;
      return;
    }
    if (!_onField) return;
    _onField = false;
    final hit = _friendHit;
    final moved = _dragDidMove;
    _finishContact(cancelled);
    if (!cancelled && !moved && hit != null) {
      final f = _friends[hit];
      if (_friendRect(f).contains(p)) chooseFriend(hit);
    }
    _dragDidMove = false;
    _repaint.value++;
  }

  void _finishContact(bool cancelled) {
    final c = _contact;
    if (c == null) return;
    _contact = null;
    final raw = c.originRaw + c.translationX / 420;
    final q = (c.originQ + LwpMotion.rubber(raw) - c.originRubber).clamp(
      -.065,
      .065,
    );
    final rawEnvelope = c.originEnvelope + (q.abs() - c.originQ.abs()) / .06495;
    final envelope = rawEnvelope.clamp(0.0, 1.0);
    final moved = _dragDidMove && !cancelled && !reducedMotion;
    final velocity = moved
        ? LwpMotion.rubberDerivative(raw) * c.velocity / 420
        : 0.0;
    _beginSettle(
      q,
      envelope: envelope,
      velocity: velocity,
      carryEnvelope: moved && rawEnvelope >= 0 && rawEnvelope <= 1,
    );
    if (moved) HapticFeedback.lightImpact();
    if (_dragDidMove) _ignoreFriendTapUntil = now + .25;
  }

  void _submit(String _) {
    final m = matching;
    if (m.isNotEmpty) chooseFriend(m.first.id);
    searchFocus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: rgb(0x02013A),
      child: LayoutBuilder(
        builder: (context, box) {
          _scale = math.min(box.maxWidth / 393, box.maxHeight / 852);
          _origin = Offset(
            (box.maxWidth - 393 * _scale) / 2,
            (box.maxHeight - 852 * _scale) / 2,
          );
          Rect screen(Rect r) => Rect.fromLTWH(
            _origin.dx + r.left * _scale,
            _origin.dy + r.top * _scale,
            r.width * _scale,
            r.height * _scale,
          );
          final field = screen(
            Rect.fromLTWH(
              _searchRect.left + 16 + 12 + 9,
              _searchRect.top,
              _searchRect.width - 53 - (search.text.isEmpty ? 16 : 44),
              44,
            ),
          );
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(
                    painter: _Painter(this),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: field,
                child: Center(
                  child: Semantics(
                    label: 'Search friends',
                    textField: true,
                    child: EditableText(
                      controller: search,
                      focusNode: searchFocus,
                      style: TextStyle(
                        fontFamily: systemFamily(12),
                        fontSize: 12 * _scale,
                        color: const Color(0xFFFFFFFF),
                      ),
                      cursorColor: rgb(0xFFE000),
                      backgroundCursorColor: const Color(0xFF808080),
                      keyboardAppearance: Brightness.dark,
                      autocorrect: false,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _submit,
                    ),
                  ),
                ),
              ),
              for (final entry in _buttons.entries)
                Positioned.fromRect(
                  rect: screen(entry.value.$1),
                  child: Semantics(
                    button: true,
                    selected:
                        entry.key == 'tab${tab.value}' ||
                        entry.key == 'nav${nav.value}',
                    label:
                        _labels[entry.key] ??
                        _labels[entry.key.substring(0, 3)],
                    onTap: entry.value.$2,
                  ),
                ),
              Positioned.fromRect(
                rect: screen(_field),
                child: Semantics(
                  label: _calloutLabel,
                  child: const SizedBox.expand(),
                ),
              ),
              for (final f in matching)
                Positioned.fromRect(
                  rect: screen(_friendRect(f)),
                  child: Semantics(
                    button: true,
                    selected: friend.value == f.id,
                    label: '${f.name}, level ${f.level}',
                    onTap: () => chooseFriend(f.id),
                  ),
                ),
              if (message != null) _alert(),
            ],
          );
        },
      ),
    );
  }

  String get _calloutLabel {
    if (search.text.isNotEmpty && matching.isEmpty) return 'No friends found';
    final f = _friends[displayedFriend];
    return f.id == 0
        ? 'Ari just scored 345 points by 5 kilometre walk'
        : '${f.name}, level ${f.level}, walking friend';
  }

  static final _labels = {
    'profile': 'Maya’s profile',
    'balance': 'Point balance, 3745 points',
    'bell': 'Notifications',
    'clear': 'Clear search',
    'activity': 'Activity',
    'milestone': 'Next milestone',
    'leaderboard': 'Leaderboard',
    for (var i = 0; i < 4; i++) 'tab$i': _tabNames[i],
    for (var i = 0; i < 4; i++) 'nav$i': _navs[i],
  };

  /// The system alert ("Walking Activity", OK), drawn like the dark iOS alert.
  Widget _alert() {
    final k = _scale;
    return Positioned.fill(
      child: ColoredBox(
        color: const Color(0x52000000),
        child: Center(
          child: Semantics(
            scopesRoute: true,
            explicitChildNodes: true,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14 * k),
              child: Container(
                width: 270 * k,
                color: const Color(0xF0252527),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16 * k,
                        19 * k,
                        16 * k,
                        19 * k,
                      ),
                      child: Column(
                        children: [
                          Text(
                            'Walking Activity',
                            textAlign: TextAlign.center,
                            style: typeStyle(
                              17 * k,
                              const Color(0xFFFFFFFF),
                              weight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 4 * k),
                          Text(
                            message ?? '',
                            textAlign: TextAlign.center,
                            style: typeStyle(13 * k, const Color(0xFFFFFFFF)),
                          ),
                        ],
                      ),
                    ),
                    Container(height: .5, color: const Color(0x5C545458)),
                    Semantics(
                      button: true,
                      label: 'OK',
                      onTap: dismissMessage,
                      excludeSemantics: true,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: dismissMessage,
                        child: SizedBox(
                          height: 44 * k,
                          child: Center(
                            child: Text(
                              'OK',
                              style: typeStyle(
                                17 * k,
                                const Color(0xFF0A84FF),
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s._repaint);
  final LunarWalkingPointsState s;

  static final _fill = Paint();
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _bg = ui.Gradient.linear(
    const Offset(0, 0),
    const Offset(0, 852),
    [rgb(0x02013A), rgb(0x02013A), rgb(0x110248)],
    const [0, .5, 1],
  );
  static final _bgGlow = ui.Gradient.radial(const Offset(196.5, 800), 230, [
    rgb(0x3F0070, .18),
    rgb(0x3F0070, 0),
  ]);
  static final _orbitLine = Path()
    ..moveTo(-30, 292)
    ..cubicTo(165, 258, 330, 355, 440, 520);
  static final _moonGlow = ui.Gradient.radial(
    const Offset(199, 496),
    120,
    [rgb(0xFF4400, .18), rgb(0xFF4400, .18), rgb(0xFF4400, 0)],
    const [0, .5, 1],
  );
  static final _aura = ui.Gradient.radial(
    Offset.zero,
    120,
    [
      rgb(0xFFD24A, 0),
      rgb(0xFFD24A, .30),
      rgb(0xFF6A00, .16),
      rgb(0xFF6A00, 0),
    ],
    const [0, .58, .78, 1],
  );
  static final _navGlow = ui.Gradient.radial(Offset.zero, 16, [
    rgb(0xFFE000, .28),
    rgb(0xFFE000, 0),
  ]);
  static final _sparkleShader = ui.Gradient.linear(
    Offset.zero,
    const Offset(1, 1),
    [const Color(0x8CFFFFFF), const Color(0x05FFFFFF)],
  );
  static final _hex = Path();
  static final _ring = Path();

  TextPainter _t(String text, double size, Color color, {FontWeight? weight}) =>
      textPainter(text, typeStyle(size, color, weight: weight));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(s._origin.dx, s._origin.dy);
    canvas.scale(s._scale);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 393, 852));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 393, 852), _fill..shader = _bg);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 393, 852),
      _fill..shader = _bgGlow,
    );
    _fill.shader = null;
    _fill.color = const Color(0x38FFFFFF);
    for (var i = 0; i < 38; i++) {
      final x = ((i * 97 + 31) % 390).toDouble(),
          y = ((i * 61 + 120) % 680).toDouble();
      final d = i % 4 == 0 ? 2.0 : 1.0;
      canvas.drawOval(Rect.fromLTWH(x, y, d, d), _fill);
    }
    canvas.drawPath(
      _orbitLine,
      _stroke
        ..color = const Color(0x0BFFFFFF)
        ..strokeWidth = 1,
    );
    _header(canvas);
    _tabs(canvas);
    _search(canvas);
    _orbit(canvas);
    for (final (x, value, title) in const [
      (111.0, '233 km', 'Distance'),
      (201.0, '127', 'Points'),
      (286.0, '34', 'My Rank'),
    ]) {
      final a = _t(value, 17, const Color(0xFFFFFFFF), weight: FontWeight.w700),
          b = _t(title, 11.5, rgb(0xBFB5D3));
      final top = 626 - (a.height + 6 + b.height) / 2;
      a.paint(canvas, Offset(x - a.width / 2, top));
      b.paint(canvas, Offset(x - b.width / 2, top + a.height + 6));
    }
    final done = Rect.fromCenter(
      center: const Offset(111, 678),
      width: 88,
      height: 10,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(done, const Radius.circular(4)),
      _fill..color = rgb(0x342B5A),
    );
    final dp = _t('50% Completed', 7, const Color(0xFFFFFFFF));
    dp.paint(canvas, done.center - Offset(dp.width / 2, dp.height / 2));
    _pill(canvas, 'activity', 111, 113, 'Activity');
    _pill(canvas, 'milestone', 196.5, 37, null);
    _pill(canvas, 'leaderboard', 282, 113, 'Leaderboard');
    _sparkle(
      canvas,
      const Rect.fromLTWH(9, 664, 22, 28),
      shader: _sparkleShader,
    );
    _sparkle(
      canvas,
      const Rect.fromLTWH(295.5, 354.5, 7, 9),
      color: const Color(0xD9FFFFFF),
    );
    _bar(canvas);
    canvas.restore();
  }

  /// SwiftUI ButtonStyle: 0.88 opacity and 0.975 scale while pressed.
  void _button(Canvas canvas, String id, Rect r, void Function() draw) {
    if (s.pressed != id) return draw();
    paintAbout(
      canvas,
      r.center,
      () => paintGroup(canvas, r.inflate(4), .88, draw),
      scale: s.reducedMotion ? 1 : .975,
    );
  }

  void _sparkle(Canvas canvas, Rect r, {ui.Shader? shader, Color? color}) {
    canvas
      ..save()
      ..translate(r.left, r.top)
      ..scale(r.width, r.height);
    _fill
      ..shader = shader
      ..color = color ?? const Color(0xFFFFFFFF);
    canvas.drawPath(LwpIcons.sparkle, _fill);
    _fill.shader = null;
    canvas.restore();
  }

  void _icon(
    Canvas canvas,
    Path path,
    Offset c,
    double size,
    Color color, {
    bool stroke = false,
    double width = 0,
  }) {
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(size);
    if (stroke) {
      canvas.drawPath(
        path,
        _line
          ..color = color
          ..strokeWidth = width / size,
      );
    } else {
      canvas.drawPath(path, _fill..color = color);
    }
    canvas.restore();
  }

  void _avatar(Canvas canvas, int index, Offset c, double d) {
    canvas.drawCircle(c, d / 2, _fill..color = rgb(0x8D8E85));
    final img = LunarWalkingPointsResources.avatars;
    if (img == null) return;
    final w = img.width / 2, h = img.height / 2;
    canvas
      ..save()
      ..clipPath(
        _ring
          ..reset()
          ..addOval(Rect.fromCircle(center: c, radius: d / 2)),
      )
      ..drawImageRect(
        img,
        Rect.fromLTWH((index % 2) * w, (index ~/ 2) * h, w, h),
        Rect.fromCircle(center: c, radius: d / 2),
        _image,
      )
      ..restore();
  }

  void _header(Canvas canvas) {
    _button(
      canvas,
      'profile',
      Rect.fromCenter(center: const Offset(39, 72), width: 44, height: 44),
      () {
        _avatar(canvas, 3, const Offset(39, 72), 43);
      },
    );
    // L1 ring: trimmed 0.1...0.93 from three o'clock, clockwise.
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(90, 72), radius: 16),
      .1 * 2 * math.pi,
      .83 * 2 * math.pi,
      false,
      _stroke
        ..color = rgb(0xD3BC00)
        ..strokeWidth = 2,
    );
    final l1 = _t('L1', 10, rgb(0xEED934), weight: FontWeight.w600);
    l1.paint(
      canvas,
      const Offset(90, 72) - Offset(l1.width / 2, l1.height / 2),
    );
    _button(canvas, 'balance', LunarWalkingPointsState._balanceRect, () {
      final n = _t(
        '3745',
        13,
        const Color(0xFFFFFFFF),
        weight: FontWeight.w500,
      );
      const right = 320.0, icon = 17.0;
      final plusC = const Offset(right - icon / 2, 72);
      final textLeft = right - icon - 5 - n.width;
      final dollarC = Offset(textLeft - 5 - icon / 2, 72);
      canvas.drawCircle(dollarC, 8.3, _fill..color = rgb(0xF7D80B));
      final dollar = _t(r'$', 11, rgb(0x02013A), weight: FontWeight.w800);
      dollar.paint(
        canvas,
        dollarC - Offset(dollar.width / 2, dollar.height / 2),
      );
      n.paint(canvas, Offset(textLeft, 72 - n.height / 2));
      canvas.drawCircle(plusC, 8.3, _fill..color = rgb(0x49405E));
      _icon(
        canvas,
        LwpIcons.plus,
        plusC,
        17,
        rgb(0x0E0A33),
        stroke: true,
        width: 1.8,
      );
    });
    _button(
      canvas,
      'bell',
      Rect.fromCenter(center: const Offset(354, 72), width: 44, height: 44),
      () {
        _icon(
          canvas,
          LwpIcons.bell,
          const Offset(354, 72),
          17,
          const Color(0xFFFFFFFF),
        );
        canvas.drawCircle(
          const Offset(360.5, 64),
          2,
          _fill..color = const Color(0xFFFF3B30),
        );
      },
    );
  }

  void _tabs(Canvas canvas) {
    final mix = s.tab.mix(s.now, .18);
    for (var i = 0; i < 4; i++) {
      final on = i == s.tab.value ? mix : (i == s.tab.previous ? 1 - mix : 0.0);
      _button(
        canvas,
        'tab$i',
        Rect.fromCenter(center: Offset(_tabX[i], 132), width: 75, height: 44),
        () {
          final off = _t(_tabNames[i], 14, rgb(0xA49CB5)),
              sel = _t(
                _tabNames[i],
                14,
                const Color(0xFFFFFFFF),
                weight: FontWeight.w600,
              );
          final top = 132 - (sel.height + 8) / 2;
          if (on < 1)
            paintGroup(
              canvas,
              Rect.fromCenter(
                center: Offset(_tabX[i], 132),
                width: 75,
                height: 44,
              ),
              1 - on,
              () {
                off.paint(canvas, Offset(_tabX[i] - off.width / 2, top));
              },
            );
          if (on > 0) {
            paintGroup(
              canvas,
              Rect.fromCenter(
                center: Offset(_tabX[i], 132),
                width: 75,
                height: 44,
              ),
              on,
              () {
                sel.paint(canvas, Offset(_tabX[i] - sel.width / 2, top));
                canvas.drawRect(
                  Rect.fromLTWH(_tabX[i] - 20, top + sel.height + 6, 40, 2),
                  _fill..color = rgb(0xF1D633),
                );
              },
            );
          }
        },
      );
    }
  }

  void _search(Canvas canvas) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(_searchRect, const Radius.circular(4)),
      _fill..color = rgb(0x030020),
    );
    final c = Offset(_searchRect.left + 16 + 6, 188);
    canvas.drawCircle(
      c - const Offset(.8, .8),
      4.2,
      _line
        ..color = rgb(0x837A99)
        ..strokeWidth = 1.3,
    );
    canvas.drawLine(
      c + const Offset(2.3, 2.3),
      c + const Offset(5.4, 5.4),
      _line,
    );
    if (s.search.text.isEmpty) {
      final p = _t('Search Friends', 12, rgb(0xEBEBF5, .3));
      p.paint(
        canvas,
        Offset(_searchRect.left + 16 + 12 + 9, 188 - p.height / 2),
      );
    } else {
      final cc = Offset(_searchRect.right - 22, 188);
      _button(
        canvas,
        'clear',
        Rect.fromCenter(center: cc, width: 44, height: 44),
        () {
          canvas.drawCircle(cc, 6.6, _fill..color = rgb(0x9189A5));
          _icon(
            canvas,
            LwpIcons.xmark,
            cc,
            13,
            rgb(0x030020),
            stroke: true,
            width: 1.5,
          );
        },
      );
    }
  }

  void _pill(Canvas canvas, String id, double x, double w, String? title) {
    final r = Rect.fromCenter(center: Offset(x, 701), width: w, height: 36);
    _button(canvas, id, r, () {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(6)),
        _fill..color = rgb(0xFFE000),
      );
      if (title == null) {
        _icon(canvas, LwpIcons.bolt, r.center, 15, const Color(0xFF000000));
      } else {
        final p = _t(
          title,
          12,
          const Color(0xFF000000),
          weight: FontWeight.w700,
        );
        p.paint(canvas, r.center - Offset(p.width / 2, p.height / 2));
      }
    });
  }

  void _bar(Canvas canvas) {
    final r = Rect.fromCenter(
      center: const Offset(196.5, 794),
      width: 365,
      height: 74,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(16)),
      _fill..color = rgb(0x32264E),
    );
    final mix = s.nav.mix(s.now, .18);
    for (var i = 0; i < 4; i++) {
      final on = i == s.nav.value ? mix : (i == s.nav.previous ? 1 - mix : 0.0);
      final color = Color.lerp(rgb(0xA29AAE), rgb(0xEBDC3D), on)!;
      final cell = Rect.fromLTWH(24 + i * 86.25, 757, 86.25, 74);
      _button(canvas, 'nav$i', cell, () {
        final label = _t(
          _navs[i],
          10,
          i == s.nav.value ? rgb(0xEBDC3D) : rgb(0xA29AAE),
        );
        final top = 794 - (18 + 4 + label.height) / 2;
        final ic = Offset(cell.center.dx, top + 9);
        if (on > 0) {
          canvas
            ..save()
            ..translate(ic.dx, ic.dy)
            ..drawCircle(Offset.zero, 18, _fill..shader = _navGlow)
            ..restore();
          _fill
            ..shader = null
            ..color = const Color(0xFFFFFFFF);
        }
        switch (i) {
          case 0:
            _icon(canvas, LwpIcons.shoeprints, ic, 19, color);
          case 1:
            canvas.drawCircle(
              ic + const Offset(.6, -7),
              1.9,
              _fill..color = color,
            );
            _icon(
              canvas,
              LwpIcons.figureWalk,
              ic,
              19,
              color,
              stroke: true,
              width: 2,
            );
          case 2:
            _icon(canvas, LwpIcons.newspaper, ic, 19, color);
          default:
            final (body, handle) = LwpIcons.bag;
            _icon(canvas, body, ic, 19, color);
            _icon(canvas, handle, ic, 19, color, stroke: true, width: 1.6);
        }
        // The label crossfades between the two inks.
        final sel = _t(_navs[i], 10, rgb(0xEBDC3D)),
            off = _t(_navs[i], 10, rgb(0xA29AAE));
        final at = Offset(cell.center.dx - label.width / 2, top + 22);
        if (on < 1)
          paintGroup(
            canvas,
            at & off.size,
            1 - on,
            () => off.paint(canvas, at),
          );
        if (on > 0)
          paintGroup(canvas, at & sel.size, on, () => sel.paint(canvas, at));
      });
    }
  }

  void _orbit(Canvas canvas) {
    final o = s.orbit;
    final h = s.reducedMotion ? 0.0 : clamp01(o.envelope);
    final lift = 16 * h;
    final roll = -2 * (o.q / .065).clamp(-1.0, 1.0) * h;
    final aura = h * h * (3 - 2 * h);
    final shadow = .16 * math.min(1.0, h / .12) * (1 - h);
    canvas.drawRect(
      Rect.fromCircle(center: const Offset(199, 496), radius: 120),
      _fill..shader = _moonGlow,
    );
    if (aura > 0) {
      final c = Offset(199 - 45 * o.q, 496 - 3 * h);
      canvas
        ..save()
        ..translate(c.dx, c.dy)
        ..scale(1 + .04 * aura);
      paintGroup(canvas, const Rect.fromLTWH(-120, -120, 240, 240), aura, () {
        canvas.drawRect(
          const Rect.fromLTWH(-120, -120, 240, 240),
          _fill..shader = _aura,
        );
      });
      canvas.restore();
    }
    _fill.shader = null;
    final moon = LunarWalkingPointsResources.moon;
    if (moon != null)
      _fit(
        canvas,
        moon,
        Rect.fromCenter(
          center: const Offset(199, 496),
          width: 180,
          height: 180,
        ),
      );
    if (h > 0) {
      final w = 30 * (1 - .4 * h), hh = 4 * (1 - .375 * h);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(199 - 70 * o.q, 435),
          width: w,
          height: hh,
        ),
        _fill
          ..color = rgb(0x02013A, shadow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.25),
      );
      _fill.maskFilter = null;
    }
    final runner = LunarWalkingPointsResources.runner;
    if (runner != null) {
      canvas
        ..save()
        ..translate(199, 379)
        ..rotate(roll * math.pi / 180)
        ..translate(-70 * o.q, -lift);
      _fit(
        canvas,
        runner,
        Rect.fromCenter(center: Offset.zero, width: 129, height: 142),
      );
      canvas.restore();
    }
    for (final f in s.matching) {
      _friend(canvas, f, LwpMotion.orbitPoint(f.center, o.q), o.q);
    }
    _callout(canvas, o.q);
  }

  void _fit(Canvas canvas, ui.Image img, Rect box) {
    final k = math.min(box.width / img.width, box.height / img.height);
    final dst = Rect.fromCenter(
      center: box.center,
      width: img.width * k,
      height: img.height * k,
    );
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      dst,
      _image,
    );
  }

  void _friend(Canvas canvas, _Friend f, Offset c, double q) {
    final sel = s.friend.value == f.id;
    final mix = s.friend.mix(s.now, .18);
    // How emphasised (yellow, larger badge) this friend is, eased over the selection change.
    double emphasis(int id) => id != 0 && id == s.friend.value ? 1 : 0;
    final was = f.id == s.friend.previous
        ? (f.id != 0 ? 1.0 : 0.0)
        : (sel ? 0.0 : emphasis(f.id));
    final e = was + (emphasis(f.id) - was) * mix;
    final roundness =
        (sel ? math.min(1.0, q.abs() / .065) : 0.0) *
        (sel ? mix : 1 - (f.id == s.friend.previous ? mix : 1));
    _button(
      canvas,
      'friend${f.id}',
      Rect.fromCenter(center: c, width: f.hit.width, height: f.hit.height),
      () {
        final d = f.diameter;
        _avatar(canvas, f.avatar, c, d);
        final ring = Color.lerp(const Color(0xFFFFFFFF), rgb(0xFFE000), e)!;
        canvas.drawCircle(
          c,
          d / 2,
          _stroke
            ..color = ring
            ..strokeWidth = 1 + .5 * e,
        );
        final small = d < 40;
        final bd = small ? 12.0 : 17.0;
        final bc = c + Offset(d * .24, d * .48);
        canvas.drawCircle(bc, bd / 2, _fill..color = const Color(0xFFFFFFFF));
        final lv = _t(
          f.level,
          small ? 5 : 6,
          const Color(0xFF000000),
          weight: FontWeight.w700,
        );
        lv.paint(canvas, bc - Offset(lv.width / 2, lv.height / 2));
        final scale = s.reducedMotion ? 1.0 : 1 + .06 * e;
        final hc = c + f.badgeOffset;
        final r = Rect.fromCenter(
          center: hc,
          width: f.badge.width,
          height: f.badge.height,
        );
        _hexagon(r, roundness);
        paintAbout(canvas, hc, () {
          canvas.drawPath(_hex, _fill..color = rgb(f.color));
          canvas.drawPath(
            _hex,
            _stroke
              ..color = Color.lerp(const Color(0xE6FFFFFF), rgb(0xFFE000), e)!
              ..strokeWidth = 1.5 + .5 * e,
          );
        }, scale: scale);
      },
    );
  }

  /// LunarWalkingPointsHexagonMorph: a pointy-top hexagon whose sides bow out into a rounded contour.
  void _hexagon(Rect r, double progress) {
    final amount = clamp01(progress);
    _hex.reset();
    double vx(int i) =>
        r.center.dx + math.cos(i * math.pi / 3 - math.pi / 2) * r.width / 2;
    double vy(int i) =>
        r.center.dy + math.sin(i * math.pi / 3 - math.pi / 2) * r.height / 2;
    _hex.moveTo(vx(0), vy(0));
    for (var i = 0; i < 6; i++) {
      final j = (i + 1) % 6;
      final mx = (vx(i) + vx(j)) / 2, my = (vy(i) + vy(j)) / 2;
      final cx = mx + (mx - r.center.dx) * .309401 * amount,
          cy = my + (my - r.center.dy) * .309401 * amount;
      _hex.quadraticBezierTo(cx, cy, vx(j), vy(j));
    }
    _hex.close();
  }

  void _callout(Canvas canvas, double q) {
    final ari = LwpMotion.orbitPoint(_friends[0].center, q);
    final c = Offset(
      184 + ari.dx - _friends[0].center.dx,
      272.5 + ari.dy - _friends[0].center.dy,
    );
    final r = Rect.fromCenter(center: c, width: 154, height: 59);
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(8));
    final none = s.search.text.isNotEmpty && s.matching.isEmpty;
    final opacity = s.calloutOpacity;
    if (opacity <= 0) return;
    paintGroup(canvas, r.inflate(12), opacity, () {
      final edge = _stroke
        ..color = const Color(0x1FFFFFFF)
        ..strokeWidth = 1;
      if (none) {
        canvas.drawRRect(rr, _fill..color = rgb(0x1D1B43));
        canvas.drawRRect(rr, edge);
        final p = _t('No friends found', 12, rgb(0xA49CB5));
        p.paint(canvas, c - Offset(p.width / 2, p.height / 2));
        return;
      }
      final tail = _ring
        ..reset()
        ..moveTo(c.dx - 72, c.dy - 7)
        ..lineTo(c.dx - 82, c.dy)
        ..lineTo(c.dx - 72, c.dy + 7)
        ..close();
      canvas.drawPath(tail, _fill..color = rgb(0x1D1B43));
      canvas.drawRRect(rr, _fill);
      canvas.drawRRect(rr, edge);
      canvas.drawPath(tail, edge);
      final f = _friends[s.displayedFriend];
      final TextPainter a, b;
      if (f.id == 0) {
        a = _scored;
        b = _t('by 5 km walk', 12, rgb(0xBFB5D3));
      } else {
        a = _t(
          '${f.name} · ${f.level}',
          12,
          const Color(0xFFFFFFFF),
          weight: FontWeight.w600,
        );
        b = _t('Walking friend', 12, rgb(0xBFB5D3));
      }
      final top = c.dy - (a.height + 3 + b.height) / 2;
      if (a.width > 130) {
        // minimumScaleFactor(0.9): shrink the line to fit the 130 pt text width.
        final k = math.max(.9, 130 / a.width);
        canvas
          ..save()
          ..translate(r.left + 12, top + a.height * (1 - k) / 2)
          ..scale(k);
        a.paint(canvas, Offset.zero);
        canvas.restore();
      } else {
        a.paint(canvas, Offset(r.left + 12, top));
      }
      b.paint(canvas, Offset(r.left + 12, top + a.height + 3));
    });
  }

  static TextPainter? _scoredPainter;
  static Object? _scoredFonts;

  /// "Ari just scored **345 pts**": one painter with two runs, rebuilt when the fonts change.
  TextPainter get _scored {
    final fonts = _t('x', 12, const Color(0xFFFFFFFF));
    if (_scoredFonts != fonts || _scoredPainter == null) {
      _scoredFonts = fonts;
      _scoredPainter = TextPainter(
        text: TextSpan(
          style: typeStyle(12, rgb(0xE0DFEB)),
          children: [
            const TextSpan(text: 'Ari just scored '),
            TextSpan(
              text: '345 pts',
              style: typeStyle(
                12,
                const Color(0xFFFFFFFF),
                weight: FontWeight.w700,
              ),
            ),
          ],
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    }
    return _scoredPainter!;
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
