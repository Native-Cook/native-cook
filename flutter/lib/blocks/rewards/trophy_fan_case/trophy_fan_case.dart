import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TfcMotion;

const _dir = 'lib/blocks/rewards/trophy_fan_case';
const _regular = 'TrophyFanCaseArchivoRegular';
const _medium = 'TrophyFanCaseArchivoMedium';
const _semi = 'TrophyFanCaseArchivoSemiBold';

/// The page shader and the four badges, loaded once.
abstract final class TrophyFanCaseResources {
  static ui.FragmentProgram? background;
  static final badges = <String, ui.Image>{};
  static Future<void>? _loading;

  static bool get ready => background != null && badges.length == 4;

  static Future<void> load() => _loading ??= () async {
    background = await ui.FragmentProgram.fromAsset('$_dir/background.frag');
    for (final t in tfcTrophies) {
      final data = await rootBundle.load('$_dir/assets/badge-${t.badge}.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      badges[t.badge] = (await codec.getNextFrame()).image;
    }
  }();
}

/// A running app's trophy case: four dark cards with glossy badges, held like a fan over a black page
/// that burns to orange at the bottom. The loop fans the hand open, scrubs a focus across it, lifts
/// the second card to the middle and turns it to its stats (pace, splits, delta to the best), puts it
/// back and closes the hand. Drag across the open fan to raise each card, pull a card up to lift it
/// (fling it up to open it), tap a card to open it, tap or pull down an open card to put it back.
/// The source's sounds play only while recording the site's video and are left out here.
class TrophyFanCase extends StatefulWidget {
  const TrophyFanCase({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  static const loop = _M.loop;

  @override
  State<TrophyFanCase> createState() => TrophyFanCaseState();
}

class TrophyFanCaseState extends State<TrophyFanCase>
    with SingleTickerProviderStateMixin, EngineClock {
  final hand = TfcHand();
  final _replay = TfcHand();
  final _next = TfcHand();
  final _preview = TfcHand();
  final want = TfcWant();
  final _scriptWant = TfcWant();
  final _frame = ValueNotifier(0);
  TfcLayout? layout;
  double time = 0;
  double _replayTime = 0;
  bool _replaying = false;
  double _last = -10;
  bool _running = false;
  bool _tracking = false;
  double? _previewAt;
  TfcLayout? _previewLayout;

  // The gesture (the source's Touch).
  Offset _start = Offset.zero;
  double _startAt = 0;
  int _card = -1, _mode = 0, _detent = -9;
  int? _pointer;
  VelocityTracker? _velocity;

  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null && (layout == null || _auto || _running);

  @override
  void onReducedMotion(bool reduced) {
    _reset(reduced);
    _frame.value++;
  }

  void _reset(bool reduced) {
    final l = layout;
    hand.reset();
    want
      ..spread = reduced ? 1 : 0
      ..focus = -9
      ..focusOn = 0
      ..sel = -1;
    if (l != null) _M.settle(hand, l, reduced);
    time = 0;
    _last = -10;
    _tracking = false;
    _replaying = false;
    _replayTime = 0;
    _running = false;
  }

  @override
  void initState() {
    super.initState();
    if (!TrophyFanCaseResources.ready) {
      TrophyFanCaseResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
  }

  @override
  void didUpdateWidget(TrophyFanCase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.previewTime != widget.previewTime) _previewAt = null;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    _frame.dispose();
    super.dispose();
  }

  void _setLayout(TfcLayout l) {
    if (layout == l) return;
    final first = layout == null;
    layout = l;
    if (first) {
      _M.settle(hand, l, reducedMotion);
      want.spread = reducedMotion ? 1 : 0;
      WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    }
  }

  /// The hand to draw: the live one, or the film replayed to [TrophyFanCase.previewTime].
  TfcHand handFor(TfcLayout l) {
    final t = widget.previewTime;
    if (t == null) return hand;
    if (_previewAt != t || _previewLayout != l) {
      _M.at(t % _M.loop, l, _preview, reducedMotion);
      _previewAt = t;
      _previewLayout = l;
    }
    return _preview;
  }

  @override
  void onTick(double now, double dt) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    dt = math.min(dt, .5);
    final touched = hand.held >= 0 || now - _last < 2;
    if (_auto && !touched) {
      if (!_replaying) {
        _replay.copyFrom(hand);
        _replayTime = time;
        _replaying = true;
      }
      time += dt;
      if (time >= _M.loop) {
        time -= _M.loop;
        _M.settle(_replay, l);
        _replayTime = 0;
      }
      // Whole fixed steps feed the replay; a partial display step never does.
      while (_replayTime + _M.fixedStep <= time) {
        _M.script(_replayTime, _scriptWant);
        _M.step(_replay, _M.fixedStep, _scriptWant, l);
        _replayTime += _M.fixedStep;
      }
      hand.copyFrom(_replay);
      if (time > _replayTime) {
        _M.script(_replayTime, _scriptWant);
        _M.step(hand, time - _replayTime, _scriptWant, l);
      }
      _M.script(time, want);
    } else {
      _replaying = false;
      _M.step(hand, math.min(dt, .05), want, l);
    }
    if (!_auto && !_tracking && _running && _stable()) _running = false;
    _frame.value++;
  }

  bool _stable() {
    final l = layout;
    if (l == null || hand.held >= 0) return false;
    _next.copyFrom(hand);
    _M.step(_next, _M.fixedStep, want, l);
    if ((_next.spread - hand.spread).abs() > 1e-8 ||
        (_next.focusOn - hand.focusOn).abs() > 1e-8)
      return false;
    for (var i = 0; i < 4; i++) {
      final b = hand.cards[i], n = _next.cards[i];
      if (b.ph != n.ph ||
          (n.x - b.x).abs() > 1e-7 ||
          (n.y - b.y).abs() > 1e-7 ||
          (n.r - b.r).abs() > 1e-8 ||
          (n.s - b.s).abs() > 1e-9 ||
          (n.f - b.f).abs() > 1e-7) {
        return false;
      }
    }
    return true;
  }

  void _wakeUp() {
    _running = true;
    wake();
  }

  void _buzz(int kind) {
    if (kind == 0) {
      HapticFeedback.selectionClick();
    } else if (kind == 1) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  void _choose(int i) {
    want
      ..spread = 1
      ..focusOn = 0
      ..sel = i;
  }

  /// VoiceOver's activate on a card: turns it over, or puts it back.
  void openCard(int i) {
    _last = now;
    want
      ..spread = 1
      ..focusOn = 0
      ..sel = want.sel == i ? -1 : i;
    _buzz(1);
    _wakeUp();
  }

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.localPosition);
    _last = now;
    _start = e.localPosition;
    _startAt = e.timeStamp.inMicroseconds / 1e6;
    _card = _M.cardAt(hand, _start.dx, _start.dy);
    _mode = 0;
    _detent = -9;
    want.spread = hand.spread > 0.5 || hand.sel >= 0 ? 1 : 0;
    _tracking = true;
    _wakeUp();
  }

  void _move(PointerMoveEvent e) {
    final l = layout;
    if (l == null || e.pointer != _pointer) return;
    _velocity?.addPosition(e.timeStamp, e.localPosition);
    final x = e.localPosition.dx, y = e.localPosition.dy, dy = y - _start.dy;
    _last = now;
    _wakeUp();
    if (hand.sel >= 0) {
      if (_card == hand.sel && dy > 0) hand.cards[hand.sel].y = l.sy + dy * 0.6;
      return;
    }
    if (_mode == 1) {
      hand
        ..hx = x
        ..hy = y;
      return;
    }
    if (want.spread < 0.5) {
      want.spread = 1;
      return;
    }
    final spread = want.spread, sel = want.sel;
    final f = math.max(-0.4, math.min(3.4, ((x - l.cx) / 100) + 1.5));
    want
      ..focus = f
      ..focusOn = 1;
    final d = math.max(0.0, math.min(3.0, f)).round();
    if (d != _detent) {
      _detent = d;
      _buzz(0);
    }
    if (dy < -36 && _card >= 0) {
      hand
        ..held = d
        ..hx = x
        ..hy = y;
      _mode = 1;
      _card = d;
      _detent = d;
      want
        ..spread = spread
        ..sel = sel
        ..focusOn = 0;
      _buzz(1);
    }
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final v = e is PointerUpEvent
        ? (_velocity?.getVelocity().pixelsPerSecond ?? Offset.zero)
        : Offset.zero;
    _velocity = null;
    final t = e.localPosition - _start;
    final dy = t.dy;
    _last = now;
    _tracking = false;
    _wakeUp();
    final tap =
        t.distance < 8 && e.timeStamp.inMicroseconds / 1e6 - _startAt < 0.35;
    if (hand.sel >= 0) {
      if (tap || dy > 60 || v.dy > 700) {
        want.sel = -1;
        _buzz(1);
      }
      return;
    }
    if (_mode == 1) {
      final i = hand.held;
      hand.held = -1;
      if (i < 0) return;
      final b = hand.cards[i];
      if (b.ph == 1) b.ph = 0;
      b
        ..vx = v.dx
        ..vy = v.dy;
      if (dy < -90 || v.dy < -600) {
        _choose(i);
        _buzz(2);
      } else {
        want.focusOn = 0;
      }
      return;
    }
    if (tap) {
      if (want.spread < 0.5) {
        want.spread = 1;
        _buzz(1);
      } else if (_card >= 0) {
        _choose(_card);
        _buzz(2);
      }
      return;
    }
    want.focusOn = 0;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        _setLayout(TfcLayout(size.width, top));
        return Semantics(
          label: 'Trophy case, 4 of 12 trophies, 2026 season',
          hint:
              'Drag across the cards to raise one, tap a card to turn it over',
          container: true,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _up,
            onPointerCancel: _up,
            child: CustomPaint(
              size: size,
              painter: _TfcPainter(this, top, bottom, _frame),
            ),
          ),
        );
      },
    );
  }
}

/// The card faces (front and back per trophy), recorded once per font change.
abstract final class _Faces {
  static final fronts = <ui.Picture?>[null, null, null, null];
  static final backs = <ui.Picture?>[null, null, null, null];
  static bool _badges = false;
  static bool _watching = false;

  static void _drop() {
    for (var i = 0; i < 4; i++) {
      fronts[i]?.dispose();
      backs[i]?.dispose();
      fronts[i] = null;
      backs[i] = null;
    }
  }

  static ui.Picture face(int i, bool back) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(_drop);
    }
    if (!_badges && TrophyFanCaseResources.ready) {
      _badges = true;
      _drop();
    }
    final list = back ? backs : fronts;
    return list[i] ??= _record(tfcTrophies[i], back);
  }

  static TextPainter _text(
    String value,
    double size,
    double lineHeight,
    String family, {
    Color color = const Color(0xFFFFFFFF),
    double tracking = 0,
    bool tabular = false,
    double width = 120,
    int? lines = 1,
  }) {
    return textPainter(
      value,
      typeStyle(
        size,
        color,
        lineHeight: lineHeight,
        kerning: tracking,
        family: family,
        tabular: tabular,
      ),
      width: width,
      maxLines: lines,
    );
  }

  static double _ceil3(double v) => (v * 3).ceil() / 3;

  static ui.Picture _record(TfcTrophy d, bool back) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final shape = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 150, 228),
      const Radius.circular(20),
    );
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawRect(
        shape.outerRect,
        Paint()..color = rgb(back ? 0x1a1310 : 0x15161a),
      );
    if (back) {
      _text(d.title, 13, 17, _semi).paint(canvas, const Offset(15, 15));
      _text(
        d.when,
        10,
        14,
        _regular,
        color: rgb(0xffffff, .55),
        lines: null,
      ).paint(canvas, const Offset(15, 34));
      final pace = _text(d.pace, 30, 34, _medium, tabular: true);
      pace.paint(canvas, const Offset(15, 62));
      final paceWidth = _ceil3(_textWidth(pace));
      _text(
        '/km',
        12,
        20,
        _regular,
        color: rgb(0xffffff, .6),
        width: 40,
      ).paint(canvas, Offset(18 + paceWidth, 76));
      final top = d.splits.reduce(math.max);
      for (var i = 0; i < d.splits.length; i++) {
        final split = d.splits[i];
        final height = 6 + 28 * split / top;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(15 + i * 25.0, 146 - height, 20, height),
            const Radius.circular(3),
          ),
          Paint()..color = split == top ? rgb(0xff6a1f) : rgb(0xffffff, .22),
        );
      }
      _text(
        d.best,
        10,
        14,
        _regular,
        color: rgb(0xffffff, .6),
        lines: null,
      ).paint(canvas, const Offset(15, 160));
      _text(
        d.delta,
        16,
        20,
        _semi,
        color: rgb(0xff7a33),
      ).paint(canvas, const Offset(15, 176));
    } else {
      final badge = TrophyFanCaseResources.badges[d.badge];
      if (badge != null) {
        canvas.drawImageRect(
          badge,
          Rect.fromLTWH(0, 0, badge.width.toDouble(), badge.height.toDouble()),
          const Rect.fromLTWH(9, 13, 88, 88),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      final title = _text(d.title, 14, 18, _semi, width: 122, lines: 2);
      title.paint(canvas, Offset(15, 171 - _ceil3(title.height)));
      _text(
        d.time,
        28,
        34,
        _medium,
        tracking: -0.5,
        tabular: true,
        width: 122,
      ).paint(canvas, const Offset(15, 175));
    }
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0.5, 0.5, 149, 227),
          const Radius.circular(19.5),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = back ? rgb(0xff7832, .35) : rgb(0xffffff, .1),
      )
      ..restore();
    return recorder.endRecording();
  }

  /// The width the text uses (TextKit's used rect), not the box it was laid out in.
  static double _textWidth(TextPainter p) {
    var w = 0.0;
    for (final line in p.computeLineMetrics()) {
      w = math.max(w, line.width);
    }
    return w;
  }
}

class _TfcPainter extends CustomPainter {
  _TfcPainter(this.state, this.top, this.bottom, Listenable frame)
    : super(repaint: frame);

  final TrophyFanCaseState state;
  final double top, bottom;
  static ui.FragmentShader? _shader;
  static final _m = Float64List(16);
  static final _paint = Paint();
  static final _shadow = Paint()
    ..color = const Color.fromRGBO(0, 0, 0, .55)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  static final _shape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-75, -114, 150, 228),
    const Radius.circular(20),
  );
  static final _shadowShape = _shape.shift(const Offset(0, 10));

  @override
  void paint(Canvas canvas, Size size) {
    final program = TrophyFanCaseResources.background;
    if (program != null) {
      final shader = _shader ??= program.fragmentShader();
      shader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height);
      canvas.drawRect(
        Offset.zero & size,
        _paint
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _paint.shader = null;
    } else {
      canvas.drawRect(
        Offset.zero & size,
        _paint..color = const Color(0xFF000000),
      );
    }

    final caption = textPainter(
      'TROPHY CASE',
      typeStyle(13, rgb(0xf2f2f2), kerning: 1.6, family: _medium),
    );
    caption.paint(
      canvas,
      Offset((size.width - caption.width) / 2, top + 64 + 1 / 3),
    );

    final l = state.layout;
    if (l != null) _cards(canvas, state.handFor(l));

    final note = textPainter(
      '4 of 12 trophies · 2026 season',
      typeStyle(13, rgb(0xffebdc, .7), family: _regular),
    );
    note.paint(
      canvas,
      Offset(
        (size.width - note.width) / 2,
        size.height - bottom - 28 + 1 / 3 - note.height,
      ),
    );
  }

  void _cards(Canvas canvas, TfcHand hd) {
    final top = hd.top;
    for (var i = 0; i < 4; i++) {
      if (i != top) _card(canvas, hd, i);
    }
    if (top >= 0) _card(canvas, hd, top);
  }

  void _card(Canvas canvas, TfcHand hd, int i) {
    final b = hd.cards[i];
    final flip = b.f * math.pi / 180;
    final ky = math.tan(math.sin(b.f * math.pi / 90) * -6 * math.pi / 180);
    final kx = math.tan(
      math.max(-7, math.min(7, -b.vx * 0.006)) * math.pi / 180,
    );
    final sx = b.s * math.max(0.02, math.cos(flip).abs());
    final sy = b.s * (1 + 0.06 * math.sin(flip).abs());
    final cr = math.cos(b.r * math.pi / 180),
        sr = math.sin(b.r * math.pi / 180);
    // T · rotateZ · scaleX · scaleY · skewY · skewX, about the card's centre.
    _m
      ..fillRange(0, 16, 0)
      ..[0] = cr * sx - sr * sy * ky
      ..[1] = sr * sx + cr * sy * ky
      ..[4] = cr * sx * kx - sr * sy * (1 + ky * kx)
      ..[5] = sr * sx * kx + cr * sy * (1 + ky * kx)
      ..[10] = 1
      ..[12] = b.x
      ..[13] = b.y
      ..[15] = 1;
    final dim = hd.sel >= 0 && hd.sel != i;
    canvas.save();
    canvas.transform(_m);
    if (dim)
      canvas.saveLayer(
        _shape.outerRect.inflate(40),
        _paint..color = const Color.fromRGBO(255, 255, 255, .55),
      );
    canvas.drawRRect(_shadowShape, _shadow);
    canvas
      ..save()
      ..translate(-75, -114)
      ..drawPicture(_Faces.face(i, b.f >= 90))
      ..restore();
    final shade = math.sin(flip).abs() * .55;
    if (shade > .001)
      canvas.drawRRect(_shape, _paint..color = Color.fromRGBO(0, 0, 0, shade));
    if (dim) canvas.restore();
    canvas.restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final l = state.layout;
    if (l == null) return const [];
    return [
      for (var i = 0; i < 4; i++)
        CustomPainterSemantics(
          rect: Rect.fromCenter(
            center: Offset(l.cx + (i - 1.5) * 70, l.fy),
            width: 70,
            height: _M.height,
          ),
          properties: SemanticsProperties(
            button: true,
            label: '${tfcTrophies[i].title}, ${tfcTrophies[i].time}',
            hint: 'Turns the card over',
            textDirection: TextDirection.ltr,
            onTap: () => state.openCard(i),
          ),
        ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_TfcPainter old) => false;

  @override
  bool shouldRepaint(_TfcPainter old) => old.top != top || old.bottom != bottom;
}
