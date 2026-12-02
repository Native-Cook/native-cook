import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

export 'motion.dart';

typedef _M = SeasonTierMedalsMotion;
typedef _H = SeasonTierMedalsTheme;

/// The medal shader (a struck coin with chevrons, lit by a studio), loaded once.
abstract final class SeasonTierMedalsResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    try {
      program = await ui.FragmentProgram.fromAsset(
        'lib/blocks/rewards/season_tier_medals/medal.frag',
      );
    } catch (_) {
      program = null; // flat medals stand in
    }
  }
}

/// A season-perks screen: three tier medals on a rail. Drag or fling the rail to another level; the
/// medal that lands spins once and flashes. Full screen; reads the top safe-area inset.
class SeasonTierMedals extends StatefulWidget {
  const SeasonTierMedals({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.onBack,
    this.onHelp,
    this.onClaim,
    this.onLevel,
  });

  /// Plays the 8 s film: up to Gold at 1.4 s, back to Silver at 4.4 s, a light sweep at 6 s.
  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [SeasonTierMedalsMotion.loop]).
  final double? previewTime;
  final VoidCallback? onBack, onHelp, onClaim;

  /// Called with the level the rail settles on after a touch.
  final ValueChanged<int>? onLevel;

  @override
  State<SeasonTierMedals> createState() => SeasonTierMedalsState();
}

class SeasonTierMedalsState extends State<SeasonTierMedals>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  late final driver = SeasonTierMedalsDriver(
    buzz: (kind) => switch (kind) {
      0 => HapticFeedback.selectionClick(),
      1 => HapticFeedback.lightImpact(),
      _ => HapticFeedback.mediumImpact(),
    },
  );
  final _preview = SeasonTierMedalsFrame();
  double? _previewAt;
  bool _previewReduced = false;

  bool pressed = false;
  int? _pointer;
  bool _onRail = false;
  Offset _down = Offset.zero;
  VelocityTracker? _velocity;
  int _level = 1;

  // Layout, set in build.
  double w = 0, h = 0, top = 0, dpr = 1;
  double get k => top + 62;
  double get my => top + 248;
  double get rc => math.min(84.0, w * .21);
  double claimY = 0;

  bool get _auto => widget.autoPlay && !reducedMotion;

  /// The frame on screen.
  SeasonTierMedalsFrame get shown {
    final t = widget.previewTime;
    if (t == null) return driver.frame;
    final lt = _M.modulo(t);
    if (_previewAt != lt || _previewReduced != reducedMotion) {
      _M.at(lt, reduced: reducedMotion, into: _preview);
      _previewAt = lt;
      _previewReduced = reducedMotion;
    }
    return _preview;
  }

  @override
  void initState() {
    super.initState();
    if (!SeasonTierMedalsResources.ready) {
      SeasonTierMedalsResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _base?.dispose();
    _base = null;
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _base?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(SeasonTierMedals oldWidget) {
    super.didUpdateWidget(oldWidget);
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving => widget.previewTime == null && (_auto || !driver.settled);

  @override
  void onTick(double now, double dt) {
    driver.step(dt, auto: widget.autoPlay, reduced: reducedMotion);
    final level = driver.frame.current;
    if (level != _level) {
      _level = level;
      setState(() {}); // the rail's accessibility value
    }
    _repaint.value++;
  }

  // ------------------------------------------------------------- the static page

  ui.Picture? _base;
  double _baseW = 0, _baseH = 0, _baseTop = 0, _baseDpr = 0;

  ui.Picture base() {
    if (_base != null &&
        _baseW == w &&
        _baseH == h &&
        _baseTop == top &&
        _baseDpr == dpr)
      return _base!;
    _base?.dispose();
    _baseW = w;
    _baseH = h;
    _baseTop = top;
    _baseDpr = dpr;
    final recorder = ui.PictureRecorder();
    _paintBase(Canvas(recorder));
    return _base = recorder.endRecording();
  }

  static TextStyle style(
    String weight,
    double size,
    Color color, {
    double? line,
    double tracking = 0,
    bool tabular = false,
  }) => typeStyle(
    size,
    color,
    family: weight == 'Display'
        ? 'SeasonTierMedalsBarlowCondensedExtraBold'
        : 'SeasonTierMedalsInter$weight',
    lineHeight: line,
    kerning: tracking,
    tabular: tabular,
  );

  /// UIKit's `draw(with:)` in a rect: one line of fixed height [line] (or the font's own when null),
  /// aligned in the rect's width, from its top.
  static void text(
    Canvas c,
    String s,
    Rect r,
    String weight,
    double size, {
    double? line,
    Color color = const Color(0xFFFFFFFF),
    TextAlign align = TextAlign.center,
    double tracking = 0,
    bool tabular = false,
  }) {
    final p = textPainter(
      s,
      style(
        weight,
        size,
        color,
        line: line,
        tracking: tracking,
        tabular: tabular,
      ),
      width: r.width,
      align: align,
    );
    p.paint(c, r.topLeft);
  }

  int _lines(String s, String weight, double size, double width) => textPainter(
    s,
    style(weight, size, const Color(0xFFFFFFFF)),
    width: width,
  ).computeLineMetrics().length;

  void _layout() {
    final textW = w - 122;
    final rowH = math.max(
      44.0,
      _lines('7% back on clothing and shoes', 'Medium', 17, textW) * 22 +
          2 +
          _lines(
                'Paid as bonus points with a Season card',
                'Regular',
                14,
                textW,
              ) *
              19.0,
    );
    claimY = k + 516 + 16 + rowH + 14;
  }

  static final _chevron = Path();

  void _paintBase(Canvas c) {
    final b = 1 / dpr;
    final fill = Paint();
    text(c, '‹', Rect.fromLTWH(8, top + 3, 44, 38), 'Regular', 34, line: 38);
    final navLine = textPainter(
      'Season perks',
      style('SemiBold', 17, const Color(0xFFFFFFFF)),
    ).height;
    text(
      c,
      'Season perks',
      Rect.fromLTWH(52, top + 2 + (44 - navLine) / 2, w - 104, navLine),
      'SemiBold',
      17,
    );
    c.drawCircle(
      Offset(w - 30, top + 24),
      12,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFFFFFFF),
    );
    text(
      c,
      '?',
      Rect.fromLTWH(w - 43, top + 13, 26, 22),
      'SemiBold',
      15,
      line: 22,
    );
    final card = Rect.fromLTWH(24, k + 292, w - 48, 140);
    c.drawRRect(
      RRect.fromRectAndRadius(card, const Radius.circular(32)),
      fill..color = const Color.fromRGBO(66, 68, 74, .62),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(card.deflate(b / 2), Radius.circular(32 - b / 2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = b
        ..color = rgb(0xFFFFFF, .14),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(48 + b, k + 361 + b, w - 234 - 2 * b, 10),
        const Radius.circular(5),
      ),
      fill..color = rgb(0xFFFFFF, .16),
    );
    final mark = Rect.fromLTWH(w - 66 - b, k + 357 + b, 18, 18);
    c.drawOval(mark, fill..color = const Color(0xFFFFFFFF));
    _chevron
      ..reset()
      ..moveTo(mark.left + 1 + 16 * .28, mark.top + 1 + 16 * .62)
      ..lineTo(mark.left + 1 + 8, mark.top + 1 + 16 * .4)
      ..lineTo(mark.left + 1 + 16 * .72, mark.top + 1 + 16 * .62);
    c.drawPath(
      _chevron,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(0x141416),
    );
    text(
      c,
      'Claim your rewards',
      Rect.fromLTWH(0, k + 470, w, 32),
      'SemiBold',
      26,
      line: 32,
    );
    for (var i = 0; i < 2; i++) {
      final y = k + 516 + i * 148;
      final textW = w - 122;
      final title = i == 0
          ? '7% back on clothing and shoes'
          : 'Double points at cafés';
      final subtitle = i == 0
          ? 'Paid as bonus points with a Season card'
          : 'Every weekend until the season ends';
      final tl = _lines(title, 'Medium', 17, textW),
          sl = _lines(subtitle, 'Regular', 14, textW);
      final rowH = math.max(44.0, tl * 22 + 2 + sl * 19.0);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(16, y, w - 32, 32 + rowH + (i == 0 ? 62 : 0)),
          const Radius.circular(26),
        ),
        fill..color = rgb(0x29292D),
      );
      final iconY = y + 16 + (rowH - 44) / 2;
      c.drawCircle(
        Offset(54, iconY + 22),
        22,
        fill..color = rgb(i == 0 ? 0xC070D8 : 0xE0A33C),
      );
      if (i == 0) {
        final tee = Path()
          ..moveTo(9, 6)
          ..lineTo(13, 4)
          ..cubicTo(14, 6.5, 18, 6.5, 19, 4)
          ..lineTo(23, 6)
          ..lineTo(26, 11)
          ..lineTo(22.5, 13)
          ..lineTo(21.5, 11.5)
          ..lineTo(21.5, 24)
          ..lineTo(10.5, 24)
          ..lineTo(10.5, 11.5)
          ..lineTo(9.5, 13)
          ..lineTo(6, 11)
          ..close();
        c.save();
        c.translate(38, iconY + 8);
        c.drawPath(tee, fill..color = const Color(0xFFFFFFFF));
        c.restore();
      } else {
        text(
          c,
          '×2',
          Rect.fromLTWH(32, iconY + 11, 44, 22),
          'SemiBold',
          16,
          line: 22,
        );
      }
      final textY = y + 16 + (rowH - (tl * 22 + 2 + sl * 19)) / 2;
      text(
        c,
        title,
        Rect.fromLTWH(90, textY, textW, tl * 22),
        'Medium',
        17,
        line: 22,
        align: TextAlign.left,
      );
      text(
        c,
        subtitle,
        Rect.fromLTWH(90, textY + tl * 22 + 2, textW, sl * 19),
        'Regular',
        14,
        line: 19,
        color: rgb(0xFFFFFF, .6),
        align: TextAlign.left,
      );
    }
  }

  // ------------------------------------------------------------- touches

  Rect get _rail => Rect.fromLTWH(0, my - rc * 1.3, w, rc * 2.6);
  Rect get claimRect => Rect.fromLTWH(32, claimY, w - 64, 48);

  void _onDown(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = e.localPosition;
    if (_rail.contains(p)) {
      _onRail = true;
      driver.begin();
      _velocity = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    } else if (claimRect.contains(p)) {
      _onRail = false;
      pressed = true;
    } else if (Rect.fromLTWH(0, top - 6, 60, 60).contains(p)) {
      widget.onBack?.call();
      return;
    } else if (Rect.fromLTWH(w - 60, top - 6, 60, 60).contains(p)) {
      widget.onHelp?.call();
      return;
    } else {
      return;
    }
    _pointer = e.pointer;
    _down = p;
    wake();
    _repaint.value++;
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    if (_onRail) {
      _velocity?.addPosition(e.timeStamp, e.localPosition);
      driver.drag(e.localPosition.dx - _down.dx, w);
    } else {
      pressed = claimRect.contains(e.localPosition);
    }
    _repaint.value++;
  }

  void _onUp(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    if (_onRail) {
      final vx = _velocity?.getVelocity().pixelsPerSecond.dx ?? 0;
      _velocity = null;
      final before = driver.rail.target;
      driver.end(
        p.dx,
        p.dy - (my - rc * 1.3),
        p.dx - _down.dx,
        vx,
        w,
        my,
        reducedMotion,
      );
      if (driver.rail.target != before)
        widget.onLevel?.call(driver.rail.target);
    } else if (pressed) {
      pressed = false;
      if (e is PointerUpEvent) {
        driver.buzz?.call(1);
        widget.onClaim?.call();
      }
    }
    wake();
    _repaint.value++;
  }

  /// One level up or down (the rail's accessibility action).
  void step(int dir) {
    driver.adjust(dir, reducedMotion);
    widget.onLevel?.call(driver.rail.target);
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    top = MediaQuery.paddingOf(context).top;
    dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: rgb(0x121214),
      child: LayoutBuilder(
        builder: (context, box) {
          w = box.maxWidth;
          h = box.maxHeight;
          _layout();
          final current = shown.current;
          final pinned = widget.previewTime != null;
          Widget node(Rect r, Widget child) =>
              Positioned.fromRect(rect: r, child: child);
          const fillBox = SizedBox.expand();
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _onDown,
            onPointerMove: _onMove,
            onPointerUp: _onUp,
            onPointerCancel: _onUp,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: _Painter(this)),
                  ),
                ),
                if (!pinned) ...[
                  node(
                    Rect.fromLTWH(0, top - 6, 60, 60),
                    Semantics(
                      button: true,
                      label: 'Back',
                      onTap: widget.onBack,
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(60, top + 2, w - 120, 44),
                    Semantics(
                      header: true,
                      label: 'Season perks',
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(w - 60, top - 6, 60, 60),
                    Semantics(
                      button: true,
                      label: 'How levels work',
                      onTap: widget.onHelp,
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(0, k, w, 78),
                    Semantics(
                      label: '${_H.kickers[current]}. ${_H.names[current]}',
                      child: fillBox,
                    ),
                  ),
                  node(
                    _rail,
                    Semantics(
                      label: 'Season level',
                      value:
                          '${_H.names[current].toLowerCase()}, level ${current + 1} of 3',
                      increasedValue: current < 2
                          ? '${_H.names[current + 1].toLowerCase()}, level ${current + 2} of 3'
                          : null,
                      decreasedValue: current > 0
                          ? '${_H.names[current - 1].toLowerCase()}, level $current of 3'
                          : null,
                      onIncrease: current < 2 ? () => step(1) : null,
                      onDecrease: current > 0 ? () => step(-1) : null,
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(24, k + 292, w - 48, 140),
                    Semantics(
                      label:
                          '${_H.titles[current]}. ${_H.nums[current]}. ${_H.feet[current]}',
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(0, k + 470, w, 32),
                    Semantics(
                      header: true,
                      label: 'Claim your rewards',
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(16, k + 516, w - 32, claimY - k - 516),
                    Semantics(
                      label:
                          '7% back on clothing and shoes. Paid as bonus points with a Season card',
                      child: fillBox,
                    ),
                  ),
                  node(
                    claimRect,
                    Semantics(
                      button: true,
                      label: 'Claim 7% back on clothing and shoes',
                      onTap: widget.onClaim,
                      child: fillBox,
                    ),
                  ),
                  node(
                    Rect.fromLTWH(16, k + 664, w - 32, 76),
                    Semantics(
                      label:
                          'Double points at cafés. Every weekend until the season ends',
                      child: fillBox,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s._repaint);
  final SeasonTierMedalsState s;

  static final _fill = Paint();
  static final _halo = Paint();
  static final _medal = SeasonTierMedalsMedal();
  static final _order = [0, 1, 2];
  static final _shaders = List<ui.FragmentShader?>.filled(3, null);
  static ui.FragmentProgram? _program;
  static double _blurRc = -1;
  static MaskFilter? _haloBlur, _coreBlur;

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.shown;
    final w = s.w,
        h = s.h,
        k = s.k,
        my = s.my,
        rc = s.rc,
        p = f.rail.p,
        b = 1 / s.dpr;

    // The page: a tinted glow under the medals, then the halo and its core.
    final page = _H.blended(_H.pages, p);
    final pageColor = rgb(page);
    canvas.drawRect(
      Offset.zero & size,
      _fill
        ..shader = ui.Gradient.radial(Offset(w / 2, my - 40), h * .75, [
          pageColor.withValues(alpha: .85),
          rgb(0x121214, 0),
        ]),
    );
    _fill.shader = null;
    final flash = f.flash;
    if (_blurRc != rc) {
      _blurRc = rc;
      _haloBlur = MaskFilter.blur(BlurStyle.normal, rc * .75);
      _coreBlur = MaskFilter.blur(BlurStyle.normal, rc * .35);
    }
    _halo.maskFilter = _haloBlur;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, my),
        width: rc * 3.1,
        height: rc * 2.1,
      ),
      _halo..color = rgb(_H.blended(_H.halos, p), .2 + .12 * flash),
    );
    _halo.maskFilter = _coreBlur;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, my),
        width: rc * 2.1,
        height: rc * 1.9,
      ),
      _halo..color = rgb(0xFFFFFF, .1 + .1 * flash),
    );

    // The medals, far ones first.
    final program = SeasonTierMedalsResources.program;
    if (program != _program) {
      _program = program;
      _shaders.fillRange(0, 3, null);
    }
    f.order(_order);
    for (final i in _order) {
      final m = _medal;
      f.medal(i, w, my, m);
      if (!m.visible) continue;
      if (program != null) {
        final metal = _H.metals[i], deep = _H.deeps[i];
        final sh = _shaders[i] ??= program.fragmentShader();
        sh
          ..setFloat(0, m.x)
          ..setFloat(1, m.y)
          ..setFloat(2, m.radius)
          ..setFloat(3, m.yaw)
          ..setFloat(4, .1)
          ..setFloat(5, 0)
          ..setFloat(6, i + 1.0)
          ..setFloat(7, metal[0])
          ..setFloat(8, metal[1])
          ..setFloat(9, metal[2])
          ..setFloat(10, deep[0])
          ..setFloat(11, deep[1])
          ..setFloat(12, deep[2])
          ..setFloat(13, i == 1 ? 1 : 0)
          ..setFloat(14, m.sweep)
          ..setFloat(15, m.glow);
        canvas.drawRect(
          Rect.fromCircle(center: Offset(m.x, m.y), radius: m.radius * 1.25),
          _fill..shader = sh,
        );
        _fill.shader = null;
      } else {
        _fallback(canvas, m);
      }
    }

    // The page's static art, then the level's own words.
    canvas.drawPicture(s.base());
    final cp = p.clamp(0.0, 2.0);
    final index = math.min(1, cp.floor());
    final fillK = _M.mix(_H.fills[index], _H.fills[index + 1], cp - index);
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(48 + b, k + 361 + b, (w - 234 - 2 * b) * fillK, 10),
      const Radius.circular(5),
    );
    canvas.save();
    canvas.clipRRect(bar);
    for (var i = 0; i < 3; i++) {
      canvas.drawRect(
        bar.outerRect,
        _fill..color = rgb(_H.bars[i], _M.clamp(1 - (p - i).abs())),
      );
    }
    canvas.restore();
    for (var i = 0; i < 3; i++) {
      final weight = f.layer(i);
      if (weight <= 0) continue;
      final dx = (i - p) * 28;
      paintGroup(
        canvas,
        Rect.fromLTWH(-w, k, 3 * w, 440),
        math.pow(weight, 1.3).toDouble(),
        () {
          SeasonTierMedalsState.text(
            canvas,
            _H.kickers[i],
            Rect.fromLTWH(dx, k, w, 22),
            'Medium',
            15,
            color: rgb(0xE8E8EA),
          );
          canvas.save();
          canvas.translate(w / 2 + (i - p) * 70, k + 50);
          final scale = _M.mix(.92, 1, weight);
          canvas.scale(scale);
          SeasonTierMedalsState.text(
            canvas,
            _H.names[i],
            Rect.fromLTWH(-w / 2, -28, w, 56),
            'Display',
            50,
            line: 56,
            color: rgb(0xF4F4F6),
            tracking: .5,
          );
          canvas.restore();
          SeasonTierMedalsState.text(
            canvas,
            _H.titles[i],
            Rect.fromLTWH(48 + b + dx, k + 314 + b, w - 96 - 2 * b, 26),
            'Medium',
            20,
            line: 26,
          );
          SeasonTierMedalsState.text(
            canvas,
            _H.nums[i],
            Rect.fromLTWH(w - 176 - b + dx, k + 354 + b, 100, 24),
            'Regular',
            16,
            line: 24,
            align: TextAlign.right,
            tabular: true,
          );
          SeasonTierMedalsState.text(
            canvas,
            _H.feet[i],
            Rect.fromLTWH(48 + b + dx, k + 390 + b, w - 96 - 2 * b, 20),
            'Regular',
            14,
            line: 20,
            color: rgb(0xFFFFFF, .72),
          );
        },
      );
    }

    // The three dots under the name.
    var total = 0.0;
    for (var i = 0; i < 3; i++) {
      total += _M.mix(22, 30, _M.clamp(1 - (p - i).abs()));
    }
    var x = (w - total - 12) / 2;
    for (var i = 0; i < 3; i++) {
      final near = _M.clamp(1 - (p - i).abs());
      final dw = _M.mix(22, 30, near);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, k + 446, dw, 4),
          const Radius.circular(2),
        ),
        _fill..color = rgb(0xFFFFFF, _M.mix(.28, 1, near)),
      );
      x += dw + 6;
    }

    // Claim (no shine on it): a press scales it to .97 at .9 opacity, as its ButtonStyle does.
    final claim = s.claimRect;
    void drawClaim() {
      canvas.drawRRect(
        RRect.fromRectAndRadius(claim, const Radius.circular(16)),
        _fill..color = rgb(0x0D0D0F),
      );
      final line = textPainter(
        'Claim',
        SeasonTierMedalsState.style('SemiBold', 17, const Color(0xFFFFFFFF)),
      ).height;
      SeasonTierMedalsState.text(
        canvas,
        'Claim',
        Rect.fromLTWH(
          claim.left,
          claim.top + (48 - line) / 2,
          claim.width,
          line,
        ),
        'SemiBold',
        17,
      );
    }

    if (s.pressed) {
      paintAbout(
        canvas,
        claim.center,
        () => paintGroup(canvas, claim, .9, drawClaim),
        scale: .97,
      );
    } else {
      drawClaim();
    }
  }

  void _fallback(Canvas canvas, SeasonTierMedalsMedal m) {
    canvas.save();
    canvas.translate(m.x, m.y);
    canvas.scale(math.cos(m.yaw).abs() + .17 * math.sin(m.yaw).abs(), 1);
    final r = m.radius;
    canvas.drawCircle(
      Offset.zero,
      r,
      _fill
        ..shader = ui.Gradient.linear(
          Offset(-r, -r),
          Offset(r, r),
          [rgb(0xFFF1DB), rgb(_H.bars[m.index]), rgb(0x30241E)],
          [0, .5, 1],
        ),
    );
    _fill.shader = null;
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
