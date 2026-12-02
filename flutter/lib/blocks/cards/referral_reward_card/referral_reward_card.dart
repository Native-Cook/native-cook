import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'model.dart';
import 'motion.dart';

typedef _R = RrMath;

const _ink = Color(0xFF0C0C0D);
const _white = Color(0xFFFFFFFF);

/// A referral card under thick glass: a row of seven friends slides through a lens, the button
/// sends a comet round the lens to invite the next one, points roll up and every second or third
/// friend unlocks a reward that flies to the header. Drag the row to look at a friend; tap the lens
/// to see their name and invite them from there. With [autoPlay] it invites a friend every 2–3 s,
/// unlocks all three rewards and starts over (14.8 s).
class ReferralRewardCard extends StatefulWidget {
  const ReferralRewardCard({super.key, this.autoPlay = true, this.previewTime});

  static const loop = 14.8;

  final bool autoPlay;

  /// Freezes the card at this time (seconds, `% loop`) of the autoplay cycle; touch is off.
  final double? previewTime;

  @override
  State<ReferralRewardCard> createState() => _ReferralRewardCardState();
}

/// The model at [t] seconds into a steady autoplay cycle, which starts at the first Start over.
RrModel _simulate(RrLayout l, double t) {
  final m = RrModel(haptics: false)
    ..configure(l)
    ..start(0, autoPlay: true);
  var frame = 0, start = -1;
  final end = (t % ReferralRewardCard.loop * 60).round();
  while (true) {
    final before = m.count;
    m.tick(frame * 1000 / 60);
    if (start < 0 && before == 7 && m.count == 2) start = frame;
    if (start >= 0 && frame - start >= end) return m;
    frame++;
  }
}

class _ReferralRewardCardState extends State<ReferralRewardCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  RrModel model = RrModel();
  RrLayout? _layout;
  double? _previewed;
  late final _painter = _Painter(this, _frame);
  Offset cardAt = Offset.zero;
  double scale = 3;
  bool _started = false;
  (int, int, int)? _said;

  // Touch.
  int? _railPointer, _buttonPointer;
  Offset _railStart = Offset.zero;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  @override
  bool get moving => widget.previewTime == null && (!_started || model.moving);

  @override
  void initState() {
    super.initState();
    if (!ReferralRewardResources.ready) {
      ReferralRewardResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _layout = null;
    _previewed = null;
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => model.setReduced(reduced);

  @override
  void didUpdateWidget(ReferralRewardCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) model.autoPlay = widget.autoPlay;
    wake();
  }

  @override
  void onTick(double now, double dt) {
    if (_layout == null) return;
    if (!_started) {
      _started = true;
      model.start(now * 1000, autoPlay: widget.autoPlay);
    }
    model.tick(now * 1000);
    _frame.value++;
    final said = (model.focus, model.count, model.shownTier);
    if (said != _said) {
      _said = said;
      setState(() {});
    }
  }

  void _ensure(double width) {
    final w = 2 * (math.min(width - 32, 370) / 2).floorToDouble();
    if (_layout?.width != w) {
      _layout = RrLayout(w);
      _previewed = null;
      model.configure(_layout!);
    }
    final t = widget.previewTime;
    if (t != null && _previewed != t) {
      _previewed = t;
      model = _simulate(_layout!, t);
    }
  }

  Offset _local(Offset p) => p - cardAt;

  bool _onButton(Offset c, double grow) {
    final l = model.layout;
    return Rect.fromCenter(
      center: Offset(l.width / 2, l.footerTop + l.buttonHeight / 2),
      width: l.buttonWidth + grow * 2,
      height: l.buttonHeight + grow * 2,
    ).contains(c);
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _layout == null) return;
    model.touch();
    final c = _local(e.localPosition), l = model.layout;
    if (_railPointer == null &&
        c.dx >= 0 &&
        c.dx <= l.width &&
        c.dy >= l.railTop &&
        c.dy <= l.railTop + 212) {
      _railPointer = e.pointer;
      _railStart = c - Offset(0, l.railTop);
      _velocity.addPosition(e.timeStamp, e.localPosition);
      model.gestureChanged(_railStart, _railStart, Offset.zero);
    } else if (_buttonPointer == null && _onButton(c, 8)) {
      _buttonPointer = e.pointer;
      model.buttonDown(true);
    }
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _railPointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final p = _local(e.localPosition) - Offset(0, model.layout.railTop);
    model.gestureChanged(_railStart, p, p - _railStart);
    wake();
  }

  void _up(PointerEvent e) {
    if (e.pointer == _railPointer) {
      _railPointer = null;
      if (e is PointerUpEvent) {
        final p = _local(e.localPosition) - Offset(0, model.layout.railTop);
        model.gestureEnded(p, _velocity.getVelocity().pixelsPerSecond.dx);
      } else {
        model.cancelGesture();
      }
    } else if (e.pointer == _buttonPointer) {
      _buttonPointer = null;
      model.buttonDown(false);
      if (e is PointerUpEvent && _onButton(_local(e.localPosition), 24)) {
        model.touch();
        model.activate();
      }
    }
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    scale = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: const Color(0xFF000000),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final room = Size(
            size.width,
            size.height - insets.top - insets.bottom,
          );
          _ensure(room.width);
          final l = _layout!;
          final hint = textPainter(
            RrCopy.hint,
            rrStyle(13, FontWeight.w400, line: 18),
            width: room.width - 48,
            align: TextAlign.center,
          );
          final y = ((room.height - 48 - l.height - 24 - hint.height) / 2)
              .roundToDouble();
          cardAt = Offset(
            ((room.width - l.width) / 2).floorToDouble(),
            insets.top + y,
          );
          final m = model;
          Widget at(double x, double y, double w, double h, Widget child) =>
              Positioned(
                left: cardAt.dx + x,
                top: cardAt.dy + y,
                width: w,
                height: h,
                child: child,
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
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              at(
                24,
                24,
                l.copyWidth,
                l.titleHeight,
                Semantics(header: true, label: RrCopy.title),
              ),
              at(
                24,
                28 + l.titleHeight,
                l.copyWidth,
                l.subtitleHeight,
                Semantics(label: RrCopy.subtitle),
              ),
              at(
                l.markX - 3,
                l.markY - 18,
                132,
                36,
                Semantics(label: RrCopy.rewards(m.shownTier)),
              ),
              at(
                0,
                l.railTop,
                l.width,
                212,
                Semantics(
                  label: RrCopy.friends,
                  value: _friend(m, m.focus),
                  increasedValue: _friend(m, (m.focus + 1) % 7),
                  decreasedValue: _friend(m, (m.focus + 6) % 7),
                  onIncrease: widget.previewTime == null
                      ? () => setState(() => _step(1))
                      : null,
                  onDecrease: widget.previewTime == null
                      ? () => setState(() => _step(-1))
                      : null,
                ),
              ),
              at(
                (l.width - l.buttonWidth) / 2,
                l.footerTop,
                l.buttonWidth,
                l.buttonHeight,
                Semantics(
                  button: true,
                  label: m.done ? RrCopy.reset : RrCopy.refer,
                  onTap: widget.previewTime == null
                      ? () => setState(() {
                          model
                            ..touch()
                            ..activate();
                          wake();
                        })
                      : null,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static String _friend(RrModel m, int i) =>
      RrCopy.friend(RrFriend.all[i].name, m.joined[i], i + 1);

  void _step(int by) {
    model.step(by);
    wake();
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final _ReferralRewardCardState s;

  final _body = RrButtonBody();
  final _ribbon = RrRibbon();
  final _rgb = [0.0, 0.0, 0.0];
  ui.FragmentShader? _shader;
  final _shaderPaint = Paint();
  final _p = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _sat = () {
    const s = .62,
        r = .2126 * (1 - s),
        g = .7152 * (1 - s),
        b = .0722 * (1 - s);
    return ColorFilter.matrix([
      r + s,
      g,
      b,
      0,
      0,
      r,
      g + s,
      b,
      0,
      0,
      r,
      g,
      b + s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]);
  }();
  static const _dim = [.74, .74, .52, .3, .3];
  static const _soft = <double>[0, 0, 1.1, 3, 4.5];

  Color _tint(RrModel m, [double a = 1]) {
    RrFriend.blend(m.scroll.value, _rgb);
    return Color.from(alpha: a, red: _rgb[0], green: _rgb[1], blue: _rgb[2]);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = s._layout;
    if (l == null || !ReferralRewardResources.ready) return;
    final m = s.model;
    _body.update(m);
    canvas
      ..save()
      ..translate(s.cardAt.dx, s.cardAt.dy);
    _surface(canvas, m, l);
    var p = _R.out((m.enter.value) / 380);
    _group(
      canvas,
      Rect.fromLTWH(0, 0, l.width, l.railTop),
      p,
      m.reduced ? 0 : (1 - p) * 8,
      () => _header(canvas, m, l),
    );
    p = _R.out((m.enter.value - 80) / 380);
    canvas
      ..save()
      ..translate(0, l.railTop);
    _group(
      canvas,
      Rect.fromLTWH(-20, -20, l.width + 40, 252),
      p == 0 ? .012 : p,
      m.reduced ? 0 : (1 - p) * 8,
      () {
        _rail(canvas, m, l);
        _points(canvas, m, l);
        _capsule(canvas, m, l);
      },
    );
    canvas.restore();
    p = _R.out((m.enter.value - 160) / 380);
    _group(
      canvas,
      Rect.fromLTWH(0, l.footerTop - 10, l.width, l.buttonHeight + 30),
      p,
      m.reduced ? 0 : (1 - p) * 8,
      () => _footer(canvas, m, l),
    );
    _flight(canvas, m, l);
    final hint = textPainter(
      RrCopy.hint,
      rrStyle(13, FontWeight.w400, color: const Color(0x99FFFFFF), line: 18),
      width: size.width - 48,
      align: TextAlign.center,
    );
    hint.paint(canvas, Offset(24 - s.cardAt.dx, l.height + 24));
    canvas.restore();
  }

  void _group(
    Canvas c,
    Rect bounds,
    double opacity,
    double dy,
    VoidCallback draw,
  ) {
    if (opacity <= 0) return;
    c
      ..save()
      ..translate(0, dy);
    if (opacity < 1)
      c.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    draw();
    if (opacity < 1) c.restore();
    c.restore();
  }

  // MARK: glass

  void _surface(Canvas c, RrModel m, RrLayout l) {
    final program = ReferralRewardResources.glass;
    final b = _body;
    if (program == null) {
      final card = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, l.width, l.height),
        const Radius.circular(32),
      );
      c
        ..drawRRect(card, _p..color = const Color(0xFF0C0C0D))
        ..drawRRect(
          card.deflate(.5),
          _stroke
            ..color = const Color(0x1FFFFFFF)
            ..strokeWidth = 1,
        );
      if (!b.hidden && b.arrived > 0) {
        final k = _R.clamp(m.press.value) * 10;
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(
                l.width / 2,
                l.origin.dy + (m.reduced ? 0 : (1 - b.arrived) * 8),
              ),
              width: b.width * b.scale,
              height: b.height * b.scale,
            ),
            Radius.circular(b.radius * b.scale),
          ),
          _p
            ..color = Color.fromARGB(
              (255 * b.arrived).round(),
              (28 + k).round(),
              (28 + k).round(),
              (30 + k).round(),
            ),
        );
      }
      return;
    }
    final sh = _shader ??= program.fragmentShader();
    var i = 0;
    void f(double v) => sh.setFloat(i++, v);
    f(l.width);
    f(l.height);
    f(l.lensY);
    for (var lamp = 0; lamp < 3; lamp++) {
      RrFriend.blend(m.scroll.value, _rgb, lamp);
      f(_rgb[0]);
      f(_rgb[1]);
      f(_rgb[2]);
    }
    f(m.phase);
    f(m.arrival);
    f(m.glow.value);
    f(m.flash.value);
    f(s.scale);
    f(l.width / 2);
    f(l.origin.dy + (m.reduced ? 0 : (1 - b.arrived) * 8));
    f(b.width * b.scale / 2);
    f(b.height * b.scale / 2);
    f(b.radius * b.scale);
    f(b.hidden ? 0 : b.arrived);
    f(m.press.value);
    f(m.opaque ? 1 : 0);
    c
      ..save()
      ..translate(-96, -96)
      ..drawRect(
        Rect.fromLTWH(0, 0, l.width + 192, l.height + 192),
        _shaderPaint..shader = sh,
      )
      ..restore();
  }

  // MARK: header

  void _header(Canvas c, RrModel m, RrLayout l) {
    textPainter(
      RrCopy.title,
      rrStyle(26, FontWeight.w700, line: 32, tracking: -.5),
      width: l.copyWidth,
    ).paint(c, const Offset(24, 24));
    textPainter(
      RrCopy.subtitle,
      rrStyle(16, FontWeight.w400, color: const Color(0xB8FFFFFF), line: 24),
      width: l.copyWidth,
    ).paint(c, Offset(24, 28 + l.titleHeight));
    final note = textPainter(
      RrCopy.rewardNote(m.shownTier),
      rrStyle(
        12,
        FontWeight.w400,
        color: const Color(0xE6FFFFFF),
        line: 16,
        tabular: true,
      ),
    );
    final nx = l.stacked ? 24 + 138.0 : l.width - 24 - 126,
        ny = l.stacked ? 24 + l.markY - 24 - 8 : 24 + 39.0;
    final nw = l.stacked ? l.width - 48 - 138 : 126.0;
    note.paint(c, Offset(nx + nw - note.width, ny));
    _tiers(c, m, l.markX - 3, l.markY - 18);
  }

  void _tiers(Canvas c, RrModel m, double ox, double oy) {
    c
      ..save()
      ..translate(ox, oy)
      ..saveLayer(const Rect.fromLTWH(-4, -4, 140, 44), Paint());
    for (var i = 2; i >= 0; i--) {
      final x = 18 + i * 28.0;
      final fill = math.max(m.level.value - i, 0.0);
      final disc = math.min(fill * 1.4, 1.0);
      final k = fill <= 0 ? 1.0 : .84 + .16 * math.min(fill, 1.2);
      c
        ..save()
        ..translate(x, 18)
        ..scale(k)
        ..drawCircle(
          Offset.zero,
          16.5,
          _p
            ..color = Color.fromRGBO(255, 255, 255, disc)
            ..blendMode = BlendMode.dstOut,
        )
        ..drawCircle(Offset.zero, 15, _p..blendMode = BlendMode.srcOver)
        ..drawCircle(
          Offset.zero,
          14.25,
          _stroke
            ..color = Color.fromRGBO(
              255,
              255,
              255,
              .26 * (1 - math.min(fill * 2, 1)),
            )
            ..strokeWidth = 1.5,
        )
        ..translate(-8.4, -8.4 - (i == 1 ? 0 : 1))
        ..scale(.7)
        ..drawPath(
          RrIcons.rewards[i],
          _stroke
            ..color = fill > .5 ? _ink : const Color(0xB8FFFFFF)
            ..strokeWidth = 1.5 / .7
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        )
        ..restore();
    }
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    c
      ..restore()
      ..translate(114, 18)
      ..scale(1 + .12 * m.bump.value)
      ..drawCircle(Offset.zero, 15, _p..color = _white)
      ..translate(-15.6, -15.6)
      ..scale(1.3)
      ..drawPath(RrIcons.spark, _p..color = _ink)
      ..restore();
  }

  // MARK: rail

  void _badge(
    Canvas c,
    double x,
    double y,
    double k,
    double opacity,
    double trim,
  ) {
    if (opacity <= 0) return;
    c
      ..save()
      ..translate(x, y)
      ..scale(k)
      ..drawCircle(
        Offset.zero,
        10.5,
        _p
          ..color = Color.fromRGBO(255, 255, 255, opacity)
          ..blendMode = BlendMode.dstOut,
      )
      ..drawCircle(Offset.zero, 8, _p..blendMode = BlendMode.srcOver);
    _stroke
      ..color = _ink.withValues(alpha: opacity)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    if (trim >= 1) {
      c.drawPath(RrIcons.check, _stroke);
    } else if (trim > 0) {
      c.drawPath(
        RrIcons.checkMetric.extractPath(0, RrIcons.checkMetric.length * trim),
        _stroke,
      );
    }
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    c.restore();
  }

  void _portrait(Canvas c, int i, double x, double y, double r) {
    final image = ReferralRewardResources.portraits[i]!;
    c
      ..save()
      ..clipPath(
        Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)),
      )
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCircle(center: Offset(x, y), radius: r),
        _p..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  void _rail(Canvas c, RrModel m, RrLayout l) {
    final width = l.width, cx = width / 2;
    const cy = 112.0;
    final peek = m.peek.value,
        closed = 1 - _R.clamp(peek),
        arrival = m.arrival,
        loose = m.loose;
    final ringWidth = 84 + (width - 48 - 84) * peek;
    final ring = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - ringWidth / 2, cy - 42, ringWidth, 84),
      const Radius.circular(42),
    );
    final ga = arrival * (.2 + .55 * m.glow.value) * (1 - .5 * loose);
    if (ga > 0) {
      c.drawCircle(
        Offset(cx, cy),
        34,
        Paint()
          ..color = _tint(m, ga)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }
    // The row behind the lens.
    c.saveLayer(Rect.fromLTWH(0, 0, width, 212), Paint());
    for (var i = 0; i < 7; i++) {
      final offset = _R.offset(i, m.scroll.value), a = offset.abs();
      final spread = 1 + .3 * (1 - arrival);
      final x =
          cx +
          (offset >= 0 ? 1 : -1) *
              ((a * 56 + 6 * _R.smooth(a)) * spread +
                  (width / 2 - 24 - 36) * peek);
      final soft = m.reduced ? 0.0 : _R.ramp(a, _soft);
      final opacity =
          math.max(
            arrival * _R.ramp(a, _dim) * (1 - _R.smooth((a - 3) * 2)),
            arrival == 0 ? .012 : 0.0,
          ) *
          closed;
      if (opacity <= .001) continue;
      final bx = soft + math.min(m.rush * .43, 5.0), by = soft;
      final layer = Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..colorFilter = _sat;
      if (bx > .01 || by > .01)
        layer.imageFilter = ui.ImageFilter.blur(
          sigmaX: bx,
          sigmaY: by,
          tileMode: TileMode.decal,
        );
      c.saveLayer(
        Rect.fromCircle(
          center: Offset(x, cy),
          radius: 26 + 3 * math.max(bx, by),
        ),
        layer,
      );
      _portrait(c, i, x, cy, 26);
      c.restore();
      final detail = math.max(1 - soft / 1.1, 0.0);
      c.drawCircle(
        Offset(x, cy),
        25.5,
        _stroke
          ..color = Color.fromRGBO(255, 255, 255, .1 * detail * opacity)
          ..strokeWidth = 1,
      );
      _badge(
        c,
        x + 15,
        cy + 15,
        .62,
        _R.clamp(m.marks[i].value) * detail * opacity,
        1,
      );
    }
    c
      ..drawRRect(
        ring,
        _p
          ..color = _white
          ..blendMode = BlendMode.dstOut,
      )
      ..drawRect(
        Rect.fromLTWH(0, 0, width, 212),
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(width, 0),
            const [Color(0x00000000), _white, _white, Color(0x00000000)],
            const [0, .3, .7, 1],
          ),
      )
      ..restore();
    _p.blendMode = BlendMode.srcOver;
    c.drawRRect(ring, _p..color = Color.fromRGBO(4, 4, 8, .46 * (1 - closed)));

    // The lens.
    final pop = (1 + .05 * m.pop.value) * (.9 + .1 * arrival);
    final clipWidth = 74 + (width - 48 - 10 - 74) * peek;
    final lensRect = Rect.fromLTWH(cx - clipWidth / 2, cy - 37, clipWidth, 74);
    c
      ..save()
      ..translate(cx, cy)
      ..scale(pop)
      ..translate(-cx, -cy)
      ..saveLayer(
        lensRect.inflate(2),
        Paint()
          ..color = Color.fromRGBO(
            0,
            0,
            0,
            math.max(arrival, arrival == 0 ? .012 : 0),
          ),
      )
      ..clipRRect(RRect.fromRectAndRadius(lensRect, const Radius.circular(37)));
    final rushBlur = math.min(m.rush * .6, 7.0);
    if (rushBlur > .01) {
      c.saveLayer(
        lensRect.inflate(30),
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: rushBlur,
            sigmaY: 0,
            tileMode: TileMode.decal,
          ),
      );
    }
    for (var i = 0; i < 7; i++) {
      final x =
          cx + _R.offset(i, m.scroll.value) * 78 - (width / 2 - 66) * peek;
      if ((x - cx).abs() >= clipWidth / 2 + 36 + 21) continue;
      final op = i == m.focus ? 1.0 : 1 - _R.clamp(peek / .33);
      if (op <= 0) continue;
      if (op < 1)
        c.saveLayer(
          Rect.fromCircle(center: Offset(x, cy), radius: 48),
          Paint()..color = Color.fromRGBO(0, 0, 0, op),
        );
      _portrait(c, i, x, cy, 36);
      c.drawCircle(
        Offset(x, cy),
        35.5,
        _stroke
          ..color = const Color(0x1AFFFFFF)
          ..strokeWidth = 1,
      );
      final mark = m.marks[i].value;
      _badge(
        c,
        x + 19,
        cy + 19,
        .6 + .4 * mark,
        _R.clamp(mark * 6),
        _R.clamp((mark - .3) / .6),
      );
      if (op < 1) c.restore();
    }
    if (rushBlur > .01) c.restore();
    if (closed > 0) {
      c.drawCircle(
        Offset(cx, cy),
        37,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, closed)
          ..shader = ui.Gradient.radial(
            Offset(cx, cy),
            37,
            const [Color(0x00000000), Color(0x00000000), Color(0x4D000000)],
            const [0, .74, 1],
          ),
      );
      c
        ..save()
        ..translate(cx, cy)
        ..drawArc(
          Rect.fromCircle(center: Offset.zero, radius: 33.5),
          -152 * math.pi / 180,
          44 * math.pi / 180,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round
            ..color = Color.fromRGBO(255, 255, 255, .3 * closed)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8),
        )
        ..restore();
    }
    c
      ..restore()
      ..restore();

    // Rings, arc and ticks.
    final wave = m.wave.value, crest = m.crest.value, ripple = m.ripple.value;
    _ring(
      c,
      cx,
      cy,
      42 + 40 * wave,
      .5 * math.pow(math.max(1 - wave, 0.0), 1.5),
      .5 + 1.5 * (1 - wave),
    );
    _ring(
      c,
      cx,
      cy,
      42 + 58 * crest,
      .7 * math.pow(math.max(1 - crest, 0.0), 1.4),
      .5 + 2.5 * (1 - crest),
    );
    final ringScale = (42 + (2.5 * loose - 1.2 * m.lock.value) * closed) / 42;
    c
      ..save()
      ..translate(cx, cy)
      ..scale(ringScale)
      ..translate(-cx, -cy)
      ..drawRRect(
        ring,
        _stroke
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            _R.clamp(.26 * arrival * (1 - .45 * loose)),
          )
          ..strokeWidth = 1.5,
      );
    _ring(c, cx, cy, 42, m.flash.value * closed, 2.5);
    final start = _R.clamp(m.arcStart.value), end = _R.clamp(m.arcEnd.value);
    if (end - start >= .004) {
      const full = 359.99 * math.pi / 180;
      c.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: 42),
        -math.pi / 2 + start * full,
        (end - start) * full,
        false,
        _stroke
          ..color = Color.fromRGBO(
            255,
            255,
            255,
            _R.clamp(arrival * (1 - .3 * loose) * closed),
          )
          ..strokeWidth = 2 + 1.25 * m.flash.value
          ..strokeCap = StrokeCap.round,
      );
      _stroke.strokeCap = StrokeCap.butt;
    }
    c.restore();
    final kick = m.kick.value, lock = m.lock.value;
    final a = 42 + (13 + 6 * kick + 2 * loose) * closed;
    final b =
        a +
        math.max(
          (23 * (1 - .5 * loose) + 9 * kick + 4 * lock) * arrival * closed,
          0.0,
        );
    final tickOpacity = _R.clamp(
      closed *
          arrival *
          (.38 - .16 * loose + .5 * math.max(kick, 0.0) + .2 * lock),
    );
    if (b > a && tickOpacity > 0) {
      _stroke
        ..color = Color.fromRGBO(255, 255, 255, tickOpacity)
        ..strokeWidth = 1.25
        ..strokeCap = StrokeCap.round;
      for (var k = 0; k < 4; k++) {
        final angle = math.pi / 4 + k * math.pi / 2,
            co = math.cos(angle),
            si = math.sin(angle);
        c.drawLine(
          Offset(cx + co * a, cy + si * a),
          Offset(cx + co * b, cy + si * b),
          _stroke,
        );
      }
      _stroke.strokeCap = StrokeCap.butt;
    }
    _ring(
      c,
      cx,
      cy - 75,
      12 + 20 * _R.out(ripple),
      .45 * math.pow(math.max(1 - ripple, 0.0), 1.6),
      1.25,
    );
  }

  void _ring(
    Canvas c,
    double x,
    double y,
    double r,
    num opacity,
    double width,
  ) {
    if (opacity <= 0) return;
    c.drawCircle(
      Offset(x, y),
      r,
      _stroke
        ..color = Color.fromRGBO(255, 255, 255, _R.clamp(opacity.toDouble()))
        ..strokeWidth = width,
    );
  }

  // MARK: points

  void _points(Canvas c, RrModel m, RrLayout l) {
    final adv = l.digitAdvance;
    final style = rrStyle(30, FontWeight.w700, tabular: true);
    c
      ..save()
      ..translate(l.width / 2, 37)
      ..scale(1 + .1 * m.bump.value)
      ..translate(-(3 - m.columns.value) * adv / 2, 0);
    for (var order = 0; order < 3; order++) {
      final turn = m.turns[order].value, shown = m.shown[order].value;
      if (shown <= .001) continue;
      final colX = (1 - order) * adv,
          colY = m.reduced ? 0.0 : (1 - shown) * 14.4;
      for (var digit = 0; digit < 10; digit++) {
        final away = _R.wrap(digit - turn + 5, 10) - 5;
        final far = math.min(away.abs(), 1.0);
        final opacity =
            math.pow(math.max(1 - far / .75, 0.0), 1.4).toDouble() * shown;
        if (opacity <= .002) continue;
        final t = textPainter('$digit', style);
        final y = colY + (m.reduced ? 0 : away * 28.8);
        final blur = m.reduced ? 0.0 : 5 * far;
        final layer = Paint()..color = Color.fromRGBO(0, 0, 0, opacity);
        if (blur > .01)
          layer.imageFilter = ui.ImageFilter.blur(
            sigmaX: blur,
            sigmaY: blur,
            tileMode: TileMode.decal,
          );
        c
          ..saveLayer(
            Rect.fromCenter(
              center: Offset(colX, y),
              width: adv + 16 + 6 * blur,
              height: 36 + 6 * blur,
            ),
            layer,
          )
          ..translate(colX, y)
          ..scale(1, m.reduced ? 1 : 1 - .3 * far);
        t.paint(c, Offset(-t.width / 2, -t.height / 2));
        c.restore();
      }
    }
    c.restore();
  }

  // MARK: capsule (the friend's name and Invite, while the lens is open)

  void _blurred(
    Canvas c,
    Rect bounds,
    double opacity,
    double blur,
    VoidCallback draw,
  ) {
    if (opacity <= .001) return;
    final layer = Paint()..color = Color.fromRGBO(0, 0, 0, _R.clamp(opacity));
    if (blur > .01)
      layer.imageFilter = ui.ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.decal,
      );
    c.saveLayer(bounds.inflate(3 * blur + 2), layer);
    draw();
    c.restore();
  }

  void _capsule(Canvas c, RrModel m, RrLayout l) {
    final peek = m.peek.value;
    final shift = m.reduced ? 0.0 : m.capsuleShift;
    final copyWidth = m.capsuleCopyWidth, h = m.capsuleCopyHeight;
    final nameP = _R.clamp((peek - .35) / .4),
        statusP = _R.clamp((peek - .42) / .4);
    final clipW = math.max(copyWidth - 2 * shift, 0.0);
    if (clipW > 0 && (nameP > 0 || statusP > 0)) {
      final left = 114 + shift, top = 112 - h / 2;
      final contentTop = 112 - (26 + m.capsuleStatusHeight) / 2;
      c
        ..save()
        ..clipRect(Rect.fromLTWH(left, top, clipW, h));
      final name = textPainter(
        RrFriend.all[m.capsuleIndex].name,
        rrStyle(17, FontWeight.w600, line: 22),
        maxLines: 1,
      );
      final nx = left + (m.reduced ? 0 : 10 * (1 - nameP));
      _blurred(
        c,
        Rect.fromLTWH(nx, contentTop, name.width, 22),
        nameP,
        m.reduced ? 0 : 4 * (1 - nameP),
        () => name.paint(c, Offset(nx, contentTop)),
      );
      final status = textPainter(
        m.capsuleStatus,
        rrStyle(13, FontWeight.w400, color: const Color(0xB8FFFFFF), line: 20),
        width: copyWidth,
        maxLines: 2,
      );
      final sx = left + (m.reduced ? 0 : 10 * (1 - statusP)),
          sy = contentTop + 26;
      _blurred(
        c,
        Rect.fromLTWH(sx, sy, copyWidth, m.capsuleStatusHeight),
        statusP,
        m.reduced ? 0 : 4 * (1 - statusP),
        () => status.paint(c, Offset(sx, sy)),
      );
      c.restore();
    }
    if (m.capsuleJoined) return;
    final launching = !m.reduced && m.capsuleLaunching >= 0;
    final at = launching ? m.capsuleLaunching : peek;
    final arrived = _R.clamp((at - .5) / .4);
    final shape = launching ? m.capsuleShape.value : 0.0;
    final p = launching ? arrived + (1 - arrived) * shape : arrived;
    if (p <= .001) return;
    final fade = launching ? m.capsuleLabel.value : 0.0;
    final ax = l.actionX - (m.reduced ? 0 : (l.width / 2 - 66) * (1 - at));
    final k = (m.reduced ? 1 : .92 + .08 * p) * (1 - .04 * m.actionPress.value);
    c
      ..save()
      ..translate(ax, 112)
      ..scale(k);
    _blurred(
      c,
      Rect.fromCenter(center: Offset.zero, width: l.actionWidth, height: 44),
      p,
      m.reduced ? 0 : 4 * (1 - p),
      () {
        if (shape < 1) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: l.actionWidth + (12 - l.actionWidth) * shape,
                height: 44 + (12 - 44) * shape,
              ),
              Radius.circular(math.max(22 + (6 - 22) * shape, 0)),
            ),
            _p..color = _white,
          );
        }
        final t = textPainter(
          RrCopy.invite,
          rrStyle(14, FontWeight.w600, color: _ink),
        );
        _blurred(
          c,
          Rect.fromCenter(
            center: Offset.zero,
            width: t.width,
            height: t.height,
          ),
          1 - fade,
          m.reduced ? 0 : 4 * fade,
          () => t.paint(c, Offset(-t.width / 2, -t.height / 2)),
        );
      },
    );
    c.restore();
  }

  // MARK: footer and flight

  void _footer(Canvas c, RrModel m, RrLayout l) {
    final b = _body;
    final cx = l.width / 2, cy = l.footerTop + l.buttonHeight / 2;
    final shape = m.reduced ? 0.0 : m.shape.value;
    final fit = m.reduced
        ? 1.0
        : (1 - m.label.value) * (1 - _R.clamp((shape - .1) / .3));
    final dot = b.hidden ? 0.0 : math.pow(_R.clamp(shape), 4).toDouble();
    if (dot > 0) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: math.max(b.width, 0) * b.scale,
            height: math.max(b.height, 0) * b.scale,
          ),
          Radius.circular(math.max(b.radius, 0) * b.scale),
        ),
        _p..color = Color.fromRGBO(255, 255, 255, dot),
      );
    }
    final blur = m.reduced ? 0.0 : 4 * m.label.value;
    final style = rrStyle(16, FontWeight.w500, line: 22, tracking: -.2);
    for (var k = 0; k < 2; k++) {
      final o = (k == 0 ? 1 - m.swap.value : m.swap.value) * fit;
      final t = textPainter(
        k == 0 ? RrCopy.refer : RrCopy.reset,
        style,
        width: l.buttonWidth - 48,
        align: TextAlign.center,
      );
      final y =
          cy -
          t.height / 2 +
          (m.reduced
              ? 0
              : (k == 0 ? -4 * m.swap.value : 4 * (1 - m.swap.value)));
      _blurred(
        c,
        Rect.fromLTWH(cx - t.width / 2, y, t.width, t.height),
        o,
        blur,
        () => t.paint(c, Offset(cx - t.width / 2, y)),
      );
    }
  }

  void _flight(Canvas c, RrModel m, RrLayout l) {
    final route = m.path;
    if (route != null && m.comet.value < 1.2) {
      final progress = m.comet.value;
      final shape = m.fromCapsule ? m.capsuleShape.value : m.shape.value;
      if (progress < 0) {
        if (shape >= 1)
          _comet(
            c,
            m,
            Path()..addOval(Rect.fromCircle(center: route.origin, radius: 6)),
          );
      } else {
        _comet(c, m, _ribbon.build(progress, 6, route));
      }
    }
    final progress = m.flight.value;
    final from = Offset(l.width / 2, l.lensY - 75),
        to = Offset(l.markX + 15 + m.rewardIndex * 28, l.markY);
    final landed = _R.clamp((progress - 1) / .2);
    if (landed > 0 && landed < 1)
      _ring(
        c,
        to.dx,
        to.dy,
        15 + 13 * _R.out(landed),
        .55 * math.pow(1 - landed, 1.4),
        1.25,
      );
    if (progress > 0 && progress < 1.2)
      _comet(c, m, _ribbon.build(progress, 0, null, from, to));
  }

  void _comet(Canvas c, RrModel m, Path? path) {
    if (path == null) return;
    c
      ..drawPath(
        path,
        Paint()
          ..color = _tint(m)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..drawPath(path, _p..color = _white);
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
