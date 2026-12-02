import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

const _dir = 'lib/blocks/dashboards/tumble_card_routine/assets';
const _regular = 'TumbleCardRoutineGeistRegular',
    _semibold = 'TumbleCardRoutineGeistSemiBold';

/// The two photos (water, activity) and the avatar.
abstract final class TumbleCardRoutineResources {
  static ui.Image? water, activity, avatar;
  static Future<void>? _loading;

  static bool get ready => water != null && activity != null && avatar != null;

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/$name');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  }

  static Future<void> load() => _loading ??= () async {
    water = await _image('photo-water.jpg');
    activity = await _image('photo-activity.jpg');
    avatar = await _image('avatar.jpg');
  }();
}

/// A daily-routine screen holding a deck of four activity cards (Food, Water, Weight, Activity). The
/// 9 s loop throws the front card up and away with a directional motion blur while the next one
/// rises out of a depth-blurred slot, lands with a springy bump and rolls its numbers in. Swipe up
/// or down to change cards, hold the slot beside the + button to peek at the next one, tap the
/// front card to press it and + to nod it. The day titles and the suggestion chips scroll sideways.
class TumbleCardRoutine extends StatefulWidget {
  const TumbleCardRoutine({super.key, this.autoPlay = false, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  static const loop = TcrMotion.loop;

  @override
  State<TumbleCardRoutine> createState() => TumbleCardRoutineState();
}

class TumbleCardRoutineState extends State<TumbleCardRoutine>
    with SingleTickerProviderStateMixin, EngineClock {
  final deck = TcrDeck();
  final _repaint = ValueNotifier(0);

  // TumbleCardRoutineDriver.
  double _time = 0, _clock = 0, _idle = 0;
  bool live = false, _touching = false, _settling = false, _dragging = false;
  double position = 0,
      _velocity = 0,
      _springFrom = 0,
      _springVelocity = 0,
      _springTarget = 0,
      _springStart = 0;
  double peek = 0,
      _peekTarget = 0,
      _drop = 0,
      _reveal = .8,
      _bump = 0,
      _ant = 0;
  int _bumpIndex = -1;
  double _base = 0,
      _start = 0,
      _spin = 0,
      _spinTarget = 0,
      _spinStart = 0,
      press = 0,
      nod = 0;
  double? _holdAt;
  bool _didHold = false;

  /// The selected day title (0 "Today's routine").
  int day = 0;
  double titleScroll = 0, chipScroll = 0;

  bool get _preview => widget.previewTime != null;

  @override
  bool get moving {
    if (_preview) return false;
    if (!live) return widget.autoPlay && !reducedMotion;
    if (_touching || _settling) return true;
    if (widget.autoPlay && !reducedMotion) return true;
    return peek != 0 ||
        _drop != 0 ||
        press != 0 ||
        nod != 0 ||
        _peekTarget != peek;
  }

  @override
  void initState() {
    super.initState();
    _scriptAt(_preview ? widget.previewTime! : 0);
    if (!TumbleCardRoutineResources.ready) {
      TumbleCardRoutineResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _scriptAt(double t) {
    _time = TcrMotion.wrap(t);
    TcrMotion.frame(_time, deck);
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced && !live) _scriptAt(0);
    _repaint.value++;
  }

  @override
  void didUpdateWidget(TumbleCardRoutine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_preview) {
      live = false;
      _scriptAt(widget.previewTime!);
    }
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  static int _mod4(int i) => ((i % 4) + 4) % 4;

  @override
  void onTick(double now, double dt) {
    dt = EngineClock.liveStep(dt);
    _clock += dt;
    final hold = _holdAt;
    if (hold != null && now >= hold) {
      _holdAt = null;
      _didHold = true;
      peekNext();
    }
    if (!live) {
      if (widget.autoPlay && !reducedMotion) _scriptAt(_time + dt);
      _repaint.value++;
      return;
    }
    final old = position;
    if (_settling && !_touching) {
      final age = _clock - _springStart;
      position = TcrMotion.spring(
        age,
        _springFrom,
        _springTarget,
        _springVelocity,
        15.1,
        93.4,
      );
      _velocity =
          (TcrMotion.spring(
                age + 0.00001,
                _springFrom,
                _springTarget,
                _springVelocity,
                15.1,
                93.4,
              ) -
              position) /
          0.00001;
      if ((position - _springTarget).abs() < 0.0001 &&
          _velocity.abs() < 0.001) {
        position = _springTarget;
        _velocity = 0;
        _settling = false;
      }
    }
    final step = dt / 0.3;
    peek += (_peekTarget - peek).clamp(-step, step);
    _drop = math.max(0, _drop - dt * 700);
    _reveal = math.min(0.8, _reveal + dt);
    _bump *= math.exp(-dt * 15);
    _ant *= math.exp(-dt * 20);
    press = math.max(0, press - dt * 5);
    nod = math.max(0, nod - dt * 9);
    _spin =
        _spinTarget * TcrMotion.out(TcrMotion.seg(_clock - _spinStart, 0, 0.6));
    final before = (old + 0.000001).floor(),
        after = (position + 0.000001).floor();
    if (after != before) {
      _reveal = 0.8;
      if (after > before) peek = _peekTarget = 0;
    }
    if (!_touching) {
      _idle += dt;
      if ((position - position.roundToDouble()).abs() < 0.001)
        _spin = _spinTarget = 0;
      if (widget.autoPlay &&
          !reducedMotion &&
          _idle > 2 &&
          !_settling &&
          peek < 0.002 &&
          _drop < 0.5) {
        final i = _mod4(position.round());
        position = i.toDouble();
        live = false;
        _scriptAt(TcrMotion.rest[i]);
        _repaint.value++;
        return;
      }
    }
    deck
      ..clear()
      ..pos = position
      ..peek = peek
      ..drop = _drop
      ..ant = _ant
      ..bump = _bump
      ..bumpIndex = _bumpIndex
      ..live = true
      ..clock = _clock
      ..rate = _touching ? _velocity : (position - old) / math.max(dt, 0.0001)
      ..spin = _spin
      ..press = press
      ..nod = nod;
    final k = (position + 0.000001).floor(),
        h = math.max(0.0, position - k),
        ha = math.max(h, 0.22 * peek);
    deck.reveal[_mod4(k)] = _reveal;
    deck.reveal[_mod4(k + 1)] = 0.8 * TcrMotion.seg(ha, 0.35, 1);
    _repaint.value++;
  }

  void begin() {
    if (!live) {
      position = deck.pos >= 4 ? deck.pos - 4 : deck.pos;
      peek = deck.peek;
      _drop = deck.drop;
      _bump = deck.bump;
      _bumpIndex = deck.bumpIndex;
      _ant = deck.ant;
      _reveal = deck.reveal[_mod4((position + 0.000001).floor())];
      live = true;
    }
    _settling = false;
    _velocity = 0;
    _touching = true;
    _dragging = false;
    _idle = 0;
    _peekTarget = peek;
    _start = position;
    _base = (position - 0.22 * peek + 0.5).floorToDouble();
    wake();
  }

  /// A held slot raises the next card a little (not under Reduce Motion).
  void peekNext() {
    if (!reducedMotion) {
      _peekTarget = 1;
      wake();
    }
  }

  void drag(double translation, double velocity) {
    if (!_dragging) {
      _dragging = true;
      _start = position;
      _base = (position - 0.22 * peek + 0.5).floorToDouble();
      if (peek > 0.001) {
        position = _base + 0.22 * peek;
        _start = position;
      }
    }
    if (reducedMotion) return;
    var p = _start - translation / 240;
    final edge = p.clamp(_base - 1, _base + 1);
    final over = (p - edge).abs() * 240;
    if (p != edge)
      p = edge + (p > edge ? 1 : -1) * (over / (1 + over / 120)) / 240;
    if (translation > 6 && peek > 0 && p < _base + 0.22 * peek) _peekTarget = 0;
    position = p;
    _velocity = -velocity / 240;
  }

  void _settle(double target, double velocity) {
    if (reducedMotion) {
      position = target;
      _settling = false;
      _repaint.value++;
      return;
    }
    _springFrom = position;
    _springTarget = target;
    _springVelocity = velocity;
    _springStart = _clock;
    _settling = true;
  }

  void end(double translation, double velocity, {bool cancelled = false}) {
    if (_dragging) {
      final v = cancelled ? 0.0 : -velocity / 240;
      final double target;
      if (cancelled) {
        target = _base;
      } else if (reducedMotion) {
        target =
            _base + (translation.abs() > 30 ? (translation < 0 ? 1 : -1) : 0);
      } else {
        target = (position + v * 0.14 + 0.5).floorToDouble().clamp(
          _base - 1,
          _base + 1,
        );
      }
      _settle(target, v);
      if (target > _base && !reducedMotion) {
        final i = _mod4((position + 0.000001).floor());
        _spinTarget =
            math.min(v.abs() * 30, 90) * (tcrCards[i].tilt < 0 ? -1 : 1) * 0.6;
        _spinStart = _clock;
      }
      if (!cancelled) HapticFeedback.lightImpact();
    } else {
      _settle((position + 0.5).floorToDouble(), 0);
    }
    _peekTarget = 0;
    _touching = false;
    _dragging = false;
    _idle = 0;
    wake();
  }

  void tap({required bool add}) {
    if (add) {
      nod = 1.5;
    } else {
      press = 1;
    }
    HapticFeedback.lightImpact();
    wake();
  }

  /// Moves the deck one card on (the accessibility action).
  void step(int by) {
    begin();
    _dragging = true;
    end(-by * 40.0, -by * 600.0);
  }

  // Layout, in design points (402 wide).
  double scale = 1, top = 0, bottom = 0, height = 852;

  // Pointers.
  int? _pointer;
  Offset _down = Offset.zero;
  int _mode = 0; // 1 deck, 2 titles, 3 chips
  bool _panning = false, _failed = false;
  double _scroll0 = 0;
  VelocityTracker? _tracker;

  Offset _design(Offset p) => p / scale;

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || _preview) return;
    final p = _design(e.localPosition);
    _pointer = e.pointer;
    _down = p;
    _panning = _failed = false;
    _tracker = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    if (p.dy < 160) {
      _mode = (p.dy - (133 + top)).abs() < 20 ? 2 : 0;
      _scroll0 = titleScroll;
    } else if (p.dy < 719 + bottom) {
      _mode = 1;
      _didHold = false;
      begin();
      if (p.dy > 515 + bottom && (p.dx - 201).abs() > 40) _holdAt = now + 0.18;
    } else {
      _mode = (p.dy - (817 + bottom)).abs() < 17 ? 3 : 0;
      _scroll0 = chipScroll;
    }
    if (_mode == 0) _pointer = null;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    final d = _design(e.localPosition) - _down;
    if (_mode >= 2) {
      if (!_panning && d.dx.abs() > 8) _panning = true;
      if (_panning) {
        if (_mode == 2) {
          titleScroll = (_scroll0 - d.dx).clamp(0.0, _titleMax);
        } else {
          chipScroll = (_scroll0 - d.dx).clamp(0.0, _chipMax);
        }
        _repaint.value++;
      }
      return;
    }
    if (!_panning && !_failed && d.distance >= 10) {
      if (d.dy.abs() >= d.dx.abs()) {
        _panning = true;
        _holdAt = null;
      } else {
        _failed = true;
      }
    }
    if (_panning)
      drag(d.dy, (_tracker?.getVelocity().pixelsPerSecond.dy ?? 0) / scale);
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final cancelled = e is PointerCancelEvent;
    if (_mode >= 2) {
      if (!_panning && !cancelled && _mode == 2) _tapTitle(_down.dx);
      return;
    }
    _holdAt = null;
    final d = _design(e.localPosition) - _down;
    if (_panning) {
      end(
        d.dy,
        cancelled
            ? 0
            : (_tracker?.getVelocity().pixelsPerSecond.dy ?? 0) / scale,
        cancelled: cancelled,
      );
    } else if (cancelled) {
      end(0, 0, cancelled: true);
    } else {
      if (!_didHold)
        tap(add: _down.dy > 620 + bottom && (_down.dx - 201).abs() < 38);
      end(0, 0);
    }
  }

  // The day titles: a row from x = 116 with 52 between titles; the chips from x = 19, 8 apart.
  static const days = ["Today's routine", 'Friday', 'Saturday', 'Sunday'];
  static const chips = [
    'Plan a high-protein day',
    'Easy ways to drink more',
    'Recover after a long ride',
  ];
  static TextStyle titleStyle(int i, int day) => typeStyle(
    22,
    rgb(i == day ? 0x111113 : 0xC0C2C2),
    family: _semibold,
    kerning: -0.44,
  );
  static TextStyle chipStyle = typeStyle(13, rgb(0xB0B0B5), family: _regular);

  double get _titleMax {
    var w = 116.0;
    for (var i = 0; i < days.length; i++) {
      w +=
          textPainter(days[i], titleStyle(i, day)).width +
          (i < days.length - 1 ? 52 : 0);
    }
    return math.max(0, w);
  }

  double get _chipMax {
    var w = 19.0;
    for (final c in chips) {
      w += textPainter(c, chipStyle).width + 24 + 8;
    }
    return math.max(0, w - 8 + 19 - 402);
  }

  void _tapTitle(double x) {
    var left = 116 - titleScroll;
    for (var i = 0; i < days.length; i++) {
      final w = textPainter(days[i], titleStyle(i, day)).width;
      if (x >= left - 26 && x < left + w + 26) {
        setState(() => day = i);
        _repaint.value++;
        return;
      }
      left += w + 52;
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        scale = size.width / 402;
        top = insets.top / scale - 62;
        bottom = (size.height - insets.bottom) / scale - 840;
        height = size.height / scale;
        final k = (deck.pos + 0.000001).floor();
        final front = tcrCards[_mod4(k)].name;
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onUp,
                child: CustomPaint(painter: _TcrPainter(this, _repaint)),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 160 * scale,
              height: (719 + bottom - 160) * scale,
              child: Semantics(
                label: "Today's routine. Swipe up or down to change cards.",
                value: '$front card',
                increasedValue: '${tcrCards[_mod4(k + 1)].name} card',
                decreasedValue: '${tcrCards[_mod4(k - 1)].name} card',
                onIncrease: _preview ? null : () => step(1),
                onDecrease: _preview ? null : () => step(-1),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned(
              left: 169 * scale,
              top: (635 + bottom) * scale,
              width: 64 * scale,
              height: 64 * scale,
              child: Semantics(
                button: true,
                label: 'Add',
                onTap: _preview
                    ? null
                    : () {
                        begin();
                        tap(add: true);
                        end(0, 0);
                      },
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TcrPainter extends CustomPainter {
  _TcrPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final TumbleCardRoutineState s;

  static final _paint = Paint()..isAntiAlias = true;
  static final _shade = Paint()..isAntiAlias = true;
  static final _pose = TcrPose();
  static final _matrix = Matrix4.identity();
  static final _lens = Matrix4.identity()..setEntry(3, 2, -1 / 900);
  static final _rot = Matrix4.identity();

  /// Faces at rest: [i][0] waiting (reveal 0, the photo zoomed in) and [i][1] settled.
  static final _faces = List<List<ui.Picture?>>.generate(
    4,
    (_) => [null, null],
  );
  static bool _fontHook = false;

  static void _dropFaces() {
    for (final f in _faces) {
      f[0]?.dispose();
      f[1]?.dispose();
      f[0] = f[1] = null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (!_fontHook) {
      _fontHook = true;
      PaintingBinding.instance.systemFonts.addListener(_dropFaces);
    }
    final d = s.deck, top = s.top, bottom = s.bottom;
    canvas
      ..drawRect(Offset.zero & size, _paint..color = rgb(0x0F0F11))
      ..save()
      ..scale(s.scale)
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, 402, 719 + bottom),
          const Radius.circular(32),
        ),
      )
      ..drawRect(
        Rect.fromLTWH(0, 0, 402, 719 + bottom),
        _paint..color = rgb(0xFBFBFB),
      );
    _centered(
      canvas,
      'Nov 12, 2026',
      typeStyle(13, rgb(0x8E8E93), family: _regular),
      201,
      97 + top,
    );
    var left = 116 - s.titleScroll;
    for (var i = 0; i < TumbleCardRoutineState.days.length; i++) {
      final t = textPainter(
        TumbleCardRoutineState.days[i],
        TumbleCardRoutineState.titleStyle(i, s.day),
      );
      t.paint(canvas, Offset(left, 133 + top - t.height / 2));
      left += t.width + 52;
    }

    for (var role = 2; role >= 0; role--) {
      for (var i = 0; i < 4; i++) {
        TcrMotion.pose(i, d, top, bottom, _pose);
        if (_pose.visible && _pose.role == role) _card(canvas, i, _pose);
      }
      if (role == 1) {
        final h = math.max(
          d.pos - (d.pos + 0.000001).floorToDouble(),
          0.22 * d.peek,
        );
        final a = 0.9 - 0.55 * d.peek * (1 - TcrMotion.seg(h, 0.22, 0.5));
        _shade.shader = ui.Gradient.linear(
          Offset(0, 600 + bottom),
          Offset(0, 719 + bottom),
          [rgb(0xFBFBFB, 0), rgb(0xFBFBFB, a)],
        );
        canvas.drawRect(Rect.fromLTWH(0, 600 + bottom, 402, 119), _shade);
        _shade.shader = null;
      }
    }
    _row(canvas, bottom);
    canvas.restore();
    _field(canvas, bottom);
    canvas.restore();
  }

  void _row(Canvas canvas, double bottom) {
    final y = 667 + bottom;
    canvas.drawCircle(Offset(41, y), 20, _paint..color = rgb(0xF1F1F1));
    TcrIcons.paint(canvas, TcrIcons.chart, 31, y - 10, 20);
    canvas.drawCircle(Offset(201, y), 32, _paint..color = rgb(0x0F0F11));
    TcrIcons.paint(canvas, TcrIcons.plus, 192, y - 9, 18, box: 18);
    final avatar = TumbleCardRoutineResources.avatar;
    final circle = Rect.fromCircle(center: Offset(364, y), radius: 19);
    if (avatar != null) {
      canvas
        ..save()
        ..clipPath(Path()..addOval(circle));
      _photo(canvas, avatar, circle, 1, 0);
      canvas.restore();
    }
    canvas.drawCircle(
      Offset(364, y),
      19,
      _paint
        ..color = rgb(0xE6E6E6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    _paint.style = PaintingStyle.fill;
  }

  void _field(Canvas canvas, double bottom) {
    if (s.height <= 719 + bottom) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(19, 736 + bottom, 364, 52),
        const Radius.circular(14),
      ),
      _paint..color = rgb(0x262628),
    );
    final ask = textPainter(
      'Ask me…',
      typeStyle(15, rgb(0x9A9AA0), family: _regular),
    );
    ask.paint(canvas, Offset(35, 762 + bottom - ask.height / 2));
    TcrIcons.paint(canvas, TcrIcons.microphone, 347, 752 + bottom, 20);
    var left = 19 - s.chipScroll;
    for (final label in TumbleCardRoutineState.chips) {
      final t = textPainter(label, TumbleCardRoutineState.chipStyle);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, 800 + bottom, t.width + 24, 34),
          const Radius.circular(10),
        ),
        _paint..color = rgb(0x262628),
      );
      t.paint(canvas, Offset(left + 12, 817 + bottom - t.height / 2));
      left += t.width + 32;
    }
  }

  void _card(Canvas canvas, int i, TcrPose p) {
    if (p.alpha <= 0.001) return;
    final c = tcrCards[i];
    final reach = 0.6 * math.sqrt(c.w * c.w + c.h * c.h) * 1.1 * p.scale + 80;
    final bounds = Rect.fromCircle(center: Offset.zero, radius: reach);
    canvas
      ..save()
      ..translate(p.x, p.y);
    var layers = 0;
    if (p.alpha < 0.999) {
      canvas.saveLayer(
        bounds,
        // Alpha through a colour matrix, not the layer paint's opacity: Impeller hands a
        // layer's opacity down to its children and fails validation on blurred ones.
        Paint()..colorFilter = ColorFilter.matrix(<double>[
          1, 0, 0, 0, 0, //
          0, 1, 0, 0, 0, //
          0, 0, 1, 0, 0, //
          0, 0, 0, p.alpha, 0,
        ]),
      );
      layers++;
    }
    if (p.streak >= 1) {
      // The throw's directional blur: a Gaussian of sigma .35 * streak along the flight.
      final sigma = 0.35 * p.streak;
      canvas.saveLayer(
        bounds.inflate(sigma * 3),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: math.max(0.01, sigma * math.cos(p.blurAngle).abs()),
            sigmaY: math.max(0.01, sigma * math.sin(p.blurAngle).abs()),
            tileMode: TileMode.decal,
          ),
      );
      layers++;
    }
    canvas
      ..rotate(p.rotation * math.pi / 180)
      ..scale(p.scale * 1.1);
    if (p.rx != 0) {
      _rot.setRotationX(p.rx * math.pi / 180);
      _matrix
        ..setFrom(_lens)
        ..multiply(_rot);
      canvas.transform(_matrix.storage);
    }
    canvas.translate(-c.w / 2, -c.h / 2);

    final rect = Rect.fromLTWH(0, 0, c.w, c.h);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(c.r));
    final lift = p.lift;
    canvas
      ..drawRRect(
        rrect.shift(const Offset(0, 2)),
        _paint
          ..color = rgb(c.shadow, 0.18 * (1 - lift))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
      )
      ..drawRRect(
        rrect.shift(Offset(0, 22 + 10 * lift)),
        _paint
          ..color = rgb(
            c.shadow,
            (0.34 - 0.1 * lift) * (p.role == 0 ? 1 : 0.35),
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, (24 + 8 * lift) / 2),
      );
    _paint.maskFilter = null;

    if (p.blur <= 0.3) {
      _face(canvas, i, p.reveal);
    } else if (p.role == 0) {
      canvas.saveLayer(
        rect.inflate(p.blur * 3),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: p.blur,
            sigmaY: p.blur,
            tileMode: TileMode.decal,
          ),
      );
      _face(canvas, i, p.reveal);
      canvas.restore();
    } else {
      // Sharp above y0, out of focus below y0 + 120 (the slot's focus pull).
      final wide = rect.inflate(p.blur * 3);
      final sharp = ui.Gradient.linear(Offset(0, p.y0), Offset(0, p.y0 + 120), [
        const Color(0xFFFFFFFF),
        const Color(0x00FFFFFF),
      ]);
      final soft = ui.Gradient.linear(Offset(0, p.y0), Offset(0, p.y0 + 120), [
        const Color(0x00FFFFFF),
        const Color(0xFFFFFFFF),
      ]);
      canvas
        ..saveLayer(wide, Paint())
        ..saveLayer(rect, Paint());
      _face(canvas, i, p.reveal);
      canvas
        ..drawRect(
          rect,
          _shade
            ..blendMode = BlendMode.dstIn
            ..shader = sharp,
        )
        ..restore()
        ..saveLayer(wide, Paint()..blendMode = BlendMode.plus)
        ..saveLayer(
          wide,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: p.blur,
              sigmaY: p.blur,
              tileMode: TileMode.decal,
            ),
        );
      _face(canvas, i, p.reveal);
      canvas
        ..restore()
        ..drawRect(wide, _shade..shader = soft)
        ..restore()
        ..restore();
      _shade
        ..blendMode = BlendMode.srcOver
        ..shader = null;
    }
    for (var l = 0; l < layers; l++) {
      canvas.restore();
    }
    canvas.restore();
  }

  void _face(Canvas canvas, int i, double reveal) {
    final ready = TumbleCardRoutineResources.ready;
    if (reveal > 0 && reveal < 0.8 || !ready) {
      _drawFace(canvas, i, reveal);
      return;
    }
    final slot = reveal <= 0 ? 0 : 1;
    final picture = _faces[i][slot] ??= () {
      final recorder = ui.PictureRecorder();
      _drawFace(Canvas(recorder), i, slot == 0 ? 0 : 0.8);
      return recorder.endRecording();
    }();
    canvas.drawPicture(picture);
  }

  static void _photo(
    Canvas canvas,
    ui.Image image,
    Rect box,
    double zoom,
    double parallax,
  ) {
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = math.max(box.width / iw, box.height / ih) * zoom;
    final w = iw * k, h = ih * k;
    final y = math.min(
      0.0,
      math.max(box.height - h, (box.height - h) / 2 + parallax),
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromLTWH(box.left + (box.width - w) / 2, box.top + y, w, h),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = true,
    );
  }

  static void _centered(
    Canvas canvas,
    String text,
    TextStyle style,
    double cx,
    double cy,
  ) {
    final t = textPainter(text, style);
    t.paint(canvas, Offset(cx - t.width / 2, cy - t.height / 2));
  }

  /// Two runs on one line, centred together.
  static void _pair(
    Canvas canvas,
    String a,
    TextStyle sa,
    String b,
    TextStyle sb,
    double cx,
    double cy,
  ) {
    final ta = textPainter(a, sa), tb = textPainter(b, sb);
    final x = cx - (ta.width + tb.width) / 2;
    ta.paint(canvas, Offset(x, cy - ta.height / 2));
    tb.paint(canvas, Offset(x + ta.width, cy - tb.height / 2));
  }

  static const _dotCounts = [5, 5, 0, 4], _dotsOn = [3, 2, 0, 4];
  static final _heads = [
    TcrIcons.forkKnife,
    TcrIcons.droplet,
    TcrIcons.scale,
    TcrIcons.bolt,
  ];

  static void _drawFace(Canvas canvas, int i, double rv) {
    final c = tcrCards[i];
    final rect = Rect.fromLTWH(0, 0, c.w, c.h);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(c.r));
    final paint = Paint()..isAntiAlias = true;
    final ink = i == 0 ? 0x3A1606 : 0xFFFFFF;
    canvas
      ..save()
      ..clipRRect(rrect);
    if (i == 0) {
      canvas
        ..drawRect(rect, paint..color = rgb(0xF56419))
        ..drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 36, 234, 242),
            const Radius.circular(8),
          ),
          paint..color = rgb(0xFBFBFB),
        );
    } else if (i == 2) {
      paint.shader = ui.Gradient.linear(Offset.zero, Offset(0, c.h), [
        rgb(0x16191D),
        rgb(0x111316),
      ]);
      canvas.drawRect(rect, paint);
      paint.shader = null;
    } else {
      final image = i == 1
          ? TumbleCardRoutineResources.water
          : TumbleCardRoutineResources.activity;
      if (image == null) {
        canvas.drawRect(rect, paint..color = rgb(0x182422));
      } else {
        final settle = TcrMotion.clamp(
          TcrMotion.spring(rv, 1, 0, 0, 22.1, 157.9),
        );
        _photo(canvas, image, rect, 1 + 0.12 * settle, 8 * settle);
      }
      paint.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, c.h),
        [
          rgb(i == 1 ? 0x061211 : 0x0A0906, 0.3),
          const Color(0x00000000),
          const Color(0x00000000),
          rgb(0x061616, i == 1 ? 0.42 : 0),
        ],
        [0, (i == 1 ? 70 : 64) / c.h, 0.68, 1],
      );
      canvas.drawRect(rect, paint);
      paint.shader = null;
    }

    // Header: icon, name, then the chip or the dots.
    final headY = i == 0 ? 18.0 : 22.0, pad = i == 0 ? 11.0 : 13.0;
    TcrIcons.paint(canvas, _heads[i], pad, headY - 9, 18, tint: ink);
    final name = textPainter(
      c.name,
      typeStyle(i == 0 ? 14 : 15, rgb(ink), family: _semibold),
    );
    name.paint(canvas, Offset(pad + 22, headY - name.height / 2));
    if (i == 2) {
      final chip = textPainter(
        '− 1.8 (2.7%)',
        typeStyle(11, rgb(0x0D2B14), family: _semibold),
      );
      final w = chip.width + 16;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(c.w - pad - w, headY - 10, w, 20),
          const Radius.circular(10),
        ),
        paint..color = rgb(0x6FCC82),
      );
      chip.paint(canvas, Offset(c.w - pad - w + 8, headY - chip.height / 2));
    } else {
      final count = _dotCounts[i], on = _dotsOn[i];
      for (var j = 0; j < count; j++) {
        var k = 1.0;
        if (j < on && rv > 0 && rv < 0.8)
          k =
              1 +
              0.4 *
                  math.sin(
                    math.pi *
                        TcrMotion.seg(rv, 0.12 + 0.04 * j, 0.32 + 0.04 * j),
                  );
        paint.color = rgb(ink, j < on ? 1 : (i == 0 ? 0.3 : 0.35));
        canvas.drawCircle(
          Offset(c.w - pad - 3 - (count - 1 - j) * 9, headY),
          3 * k,
          paint,
        );
      }
    }

    final r12 = typeStyle(12, rgb(0x8E8E93), family: _regular);
    switch (i) {
      case 0:
        _centered(canvas, 'left 960', r12, 125, 61);
        _number(canvas, '1640', 'kcal', 125, 150, 0x211D12, rv, 0);
        _pair(
          canvas,
          '63% of ',
          r12,
          'daily goal',
          typeStyle(12, rgb(0x211D12), family: _semibold),
          125,
          235,
        );
        _centered(
          canvas,
          '2600 kcal',
          typeStyle(12, rgb(0x211D12), family: _semibold),
          125,
          251,
        );
      case 1:
        _number(canvas, '450', 'ml', 114, 151, 0xFFFFFF, rv, 0);
        _pair(
          canvas,
          'water drunk of ',
          typeStyle(12, rgb(0xFFFFFF, 0.85), family: _regular),
          '2000 ml',
          typeStyle(12, rgb(0xFFFFFF), family: _semibold),
          114,
          244,
        );
        _centered(
          canvas,
          'your daily goal',
          typeStyle(12, rgb(0xFFFFFF), family: _semibold),
          114,
          260,
        );
      case 2:
        _number(canvas, '64', 'kg', 111, 98, 0xFFFFFF, rv, 0);
        for (var j = 0; j < 4; j++) {
          final h = _barHeight(j, rv), x = 22.0 + 46 * j;
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 196 - h, 40, h),
              Radius.circular(math.min(9, h / 2)),
            ),
            paint..color = rgb(j == 3 ? 0x3FD05A : 0x2A2D31),
          );
        }
        _centered(
          canvas,
          'Your goal',
          typeStyle(12, rgb(0x7C8088), family: _regular),
          111,
          225,
        );
        _centered(
          canvas,
          'Lose weight',
          typeStyle(12, rgb(0xFFFFFF), family: _semibold),
          111,
          241,
        );
      default:
        final label = textPainter(
          'You burned',
          typeStyle(12, rgb(0xFFFFFF, 0.85), family: _regular),
        );
        final x = 150 - (14 + 4 + label.width) / 2;
        TcrIcons.paint(canvas, TcrIcons.flame, x, 90, 14, alpha: 0.85);
        label.paint(canvas, Offset(x + 18, 97 - label.height / 2));
        _number(canvas, '310', 'kcal', 150, 144, 0xFFFFFF, rv, 0);
        _number(canvas, '5.2', 'km', 150, 194, 0xFFFFFF, rv, 0.08);
    }

    // The top edge's light.
    paint
      ..shader = ui.Gradient.linear(Offset.zero, Offset(0, c.h / 2), [
        rgb(0xFFFFFF, i == 0 ? 0.3 : 0.14),
        const Color(0x00FFFFFF),
      ])
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas
      ..drawRRect(rrect, paint)
      ..restore();
  }

  static double _barHeight(int j, double rv) {
    if (!(rv > 0 && rv < 0.8)) return 56;
    if (j < 3) {
      return 56 *
          (1 -
              0.7 *
                  math.sin(
                    math.pi *
                        TcrMotion.out(
                          TcrMotion.seg(rv, 0.08 + 0.05 * j, 0.48 + 0.05 * j),
                        ),
                  ));
    }
    return 56 *
        math.max(
          0,
          rv < 0.3
              ? 1 - 0.85 * math.sin(math.pi / 2 * TcrMotion.seg(rv, 0.08, 0.3))
              : TcrMotion.spring(rv - 0.3, 0.15, 1, 0, 19, 195),
        );
  }

  /// TumbleCardRoutineNumber: tabular rolling digit columns, then the unit, centred on (cx, cy).
  static void _number(
    Canvas canvas,
    String value,
    String unit,
    double cx,
    double cy,
    int color,
    double rv,
    double delay,
  ) {
    final style = typeStyle(40, rgb(color), family: _semibold);
    var cell = 0.0;
    for (var d = 0; d < 10; d++) {
      cell = math.max(cell, textPainter('$d', style).width);
    }
    cell -= 1.2;
    final dot = textPainter('.', style).width - 1.2;
    final unitText = textPainter(
      unit,
      typeStyle(40, rgb(color), family: _semibold, kerning: -1.2),
    );
    var digitsWidth = 0.0;
    for (var k = 0; k < value.length; k++) {
      digitsWidth += value[k] == '.' ? dot : cell;
    }
    var x = cx - (digitsWidth + 8 + unitText.width) / 2;
    for (var index = 0; index < value.length; index++) {
      final ch = value[index];
      final w = ch == '.' ? dot : cell;
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(x, cy - 21, w, 42));
      if (ch == '.') {
        _centered(canvas, '.', style, x + w / 2, cy);
      } else {
        final e = TcrMotion.out(
          TcrMotion.seg(rv - delay, index * 0.045, index * 0.045 + 0.42),
        );
        final digit = int.parse(ch), q = e * 10, k = q.floor(), f = q - k;
        _centered(
          canvas,
          _digits[(digit + k) % 10],
          style,
          x + w / 2,
          cy - f * 40,
        );
        if (e > 0 && e < 1)
          _centered(
            canvas,
            _digits[(digit + k + 1) % 10],
            style,
            x + w / 2,
            cy + (1 - f) * 40,
          );
      }
      canvas.restore();
      x += w;
    }
    unitText.paint(canvas, Offset(x + 8, cy - unitText.height / 2));
  }

  static const _digits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];

  @override
  bool shouldRepaint(_TcrPainter old) => true;
}
