import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = SpinMotion;

const _headline = 'SpinMorphIconsBricolageHeadline';
const _body = 'SpinMorphIconsInterMedium';

/// A habit picker: one glossy 120-ray icon morphs and spins through six focuses (drop, leaf, sun,
/// cloud, heart, triangle) while the screen takes on each one's colours. Drag sideways, 90 pt per
/// icon; a release snaps in 0.35 s, holds 2 s, then the loop resumes from the chosen icon.
class SpinMorphIcons extends StatefulWidget {
  const SpinMorphIcons({
    super.key,
    this.step = 'STEP 2 OF 3',
    this.question = 'What do you want\nto build first?',
    this.action = 'Choose this focus',
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = SpinMotion.loop;
  final String step, question, action;
  final bool autoPlay;
  final double? previewTime;

  @override
  State<SpinMorphIcons> createState() => SpinMorphIconsState();
}

class SpinMorphIconsState extends State<SpinMorphIcons>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = ValueNotifier(0);
  double origin = 0,
      frozenIndex = 0,
      grabbed = 0,
      dragged = 0,
      released = 0,
      releaseFrom = 0,
      snapTo = 0;
  bool touching = false, manual = false, activated = false;
  int lastStep = 0;
  final shownIndex = ValueNotifier(0);
  double value = 0;
  int? _pointer;
  Offset _start = Offset.zero;
  Rect _footer = Rect.zero;

  double indexAt(double now) {
    if (touching) return dragged;
    if (manual) {
      final since = math.max(0.0, now - released);
      if (since < _M.snap)
        return releaseFrom + (snapTo - releaseFrom) * _M.cubic(since / _M.snap);
      if (since <= _M.snap + _M.hold) return snapTo;
      final resumed =
          _M.wrap(snapTo) * _M.stepDuration + since - _M.snap - _M.hold;
      return widget.autoPlay ? _M.indexAt(resumed % _M.loop) : 0;
    }
    final t = math.max(0.0, now - origin) % _M.loop;
    return widget.autoPlay ? _M.indexAt(t) : 0;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || manual || touching);

  @override
  void initState() {
    super.initState();
    _update();
  }

  @override
  void didUpdateWidget(SpinMorphIcons oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      frozenIndex = indexAt(now);
      touching = false;
    }
    _update();
  }

  void _update() {
    final preview = widget.previewTime;
    if (preview != null) {
      value = reducedMotion ? 0 : _M.indexAt(preview % _M.loop);
    } else {
      value = reducedMotion ? frozenIndex : indexAt(now);
    }
    shownIndex.value = _M.wrap(_M.rounded(value)).toInt();
    frame.value++;
  }

  @override
  void onTick(double now, double dt) {
    if (manual && !touching && now >= released + _M.snap + _M.hold) {
      origin = released + _M.snap + _M.hold - _M.wrap(snapTo) * _M.stepDuration;
      manual = false;
    }
    _update();
  }

  @override
  void dispose() {
    frame.dispose();
    shownIndex.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent e) {
    if (reducedMotion ||
        _pointer != null ||
        widget.previewTime != null ||
        _footer.contains(e.localPosition))
      return;
    _pointer = e.pointer;
    _start = e.localPosition;
    final current = indexAt(now);
    grabbed = _M.rounded(current * 100) / 100;
    dragged = current;
    lastStep = _M.rounded(current).toInt();
    touching = true;
    manual = true;
    activated = false;
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.localPosition - _start;
    if (d.distance >= 4) activated = true;
    if (!activated) return;
    dragged = grabbed - d.dx / _M.perIcon;
    final step = _M.rounded(dragged).toInt();
    if (step != lastStep) {
      lastStep = step;
      HapticFeedback.selectionClick();
    }
    _update();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (!touching) return;
    releaseFrom = dragged;
    snapTo = _M.rounded(dragged);
    released = now;
    touching = false;
    activated = false;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom,
        top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        final footerTop = size.height - bottom - 16 - 56;
        _footer = Rect.fromLTWH(
          24,
          footerTop,
          size.width - 48,
          size.height - footerTop,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: ValueListenableBuilder(
                valueListenable: shownIndex,
                builder: (context, shown, child) => Semantics(
                  container: true,
                  label: 'Focus icon. Swipe to change.',
                  value: SpinFocus.all[shown].name,
                  child: child,
                ),
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(
                    painter: _SpinPainter(this, top, bottom),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 24,
              top: footerTop,
              width: size.width - 48,
              height: 56,
              child: Semantics(
                container: true,
                button: true,
                label: widget.action,
                child: const SizedBox.expand(),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SpinPainter extends CustomPainter {
  _SpinPainter(this.state, this.top, this.bottom) : super(repaint: state.frame);
  final SpinMorphIconsState state;
  final double top, bottom;

  static final _fill = Paint();
  static final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 18);
  static final _shine = Paint()
    ..color = const Color(0x52FFFFFF)
    ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 14);
  // mix(color, white, .35) -> color -> mix(color, black, .18) is white and black laid over the colour.
  static final _gloss = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(-_M.iconSize, -_M.iconSize),
      const Offset(_M.iconSize, _M.iconSize),
      const [
        Color(0x59FFFFFF),
        Color(0x00FFFFFF),
        Color(0x00000000),
        Color(0x2E000000),
      ],
      const [0, .5, .5, 1],
    );
  static final _icon = Path();
  static final _layer = Paint();
  static final _minis = [
    for (var k = 0; k < 6; k++)
      _outline(_M.profiles[k], _M.profiles[k], 0, 1, 0, Path()),
  ];

  /// One outline of 120 rays about the origin.
  static Path _outline(
    List<double> a,
    List<double> b,
    double u,
    double scale,
    double spin,
    Path path,
  ) {
    path.reset();
    for (var k = 0; k < _M.rays; k++) {
      final r = (a[k] * (1 - u) + b[k] * u) * scale;
      final angle = k / _M.rays * math.pi * 2 - math.pi / 2 + spin;
      final x = math.cos(angle) * r, y = math.sin(angle) * r;
      if (k == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final value = state.value;
    final w = size.width, h = size.height;
    final center = Offset(w / 2, h * .44);
    final deep = _M.blend(value, SpinFocus.deeps);
    canvas.drawRect(
      Offset.zero & size,
      _fill..color = rgb(_M.blend(value, SpinFocus.tints)),
    );
    _header(canvas, w, rgb(deep));
    _drawIcon(canvas, center, value, deep);
    final footerTop = h - bottom - 16 - 56;
    _drawStrip(canvas, value, center.dx, footerTop - 46);
    _labels(canvas, value, w - 40, center.dy + 150);
    final button = RRect.fromRectAndRadius(
      Rect.fromLTWH(24, footerTop, w - 48, 56),
      const Radius.circular(28),
    );
    canvas.drawRRect(button, _fill..color = rgb(deep));
    final label = textPainter(
      state.widget.action,
      const TextStyle(
        fontFamily: _body,
        fontSize: 17,
        color: Color(0xFFFFFFFF),
      ),
    );
    label.paint(
      canvas,
      button.center - Offset(label.width / 2, label.height / 2),
    );
  }

  /// The step line and the question, inked through one colour filter so the blended colour costs no text layout.
  void _header(Canvas canvas, double w, Color color) {
    final step = textPainter(
      state.widget.step,
      const TextStyle(
        fontFamily: _body,
        fontSize: 12,
        color: Color(0xB3FFFFFF),
        letterSpacing: 2,
      ),
    );
    final question = textPainter(
      state.widget.question,
      const TextStyle(
        fontFamily: _headline,
        fontSize: 32,
        height: 36 / 32,
        leadingDistribution: TextLeadingDistribution.even,
        letterSpacing: -.6,
        color: Color(0xFFFFFFFF),
      ),
    );
    final y = top + 14;
    final bounds = Rect.fromLTWH(24, y - 10, w - 48, 120);
    canvas.saveLayer(
      bounds,
      _layer..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
    );
    step.paint(canvas, Offset(24, y));
    question.paint(canvas, Offset(24, y + step.height + 10));
    canvas.restore();
  }

  void _drawIcon(Canvas canvas, Offset center, double index, int deep) {
    final base = index.floorToDouble();
    final u = index - base;
    final scale = _M.iconSize * (1 - .22 * math.sin(math.pi * u));
    final path = _outline(
      _M.profiles[_M.wrap(base).toInt()],
      _M.profiles[_M.wrap(base + 1).toInt()],
      u,
      scale,
      math.pi * 2 * u,
      _icon,
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    // The shadow: the deep colour, solid blur 18, 18 pt down, at 32 %.
    canvas.save();
    canvas.translate(0, 18);
    canvas.drawPath(path, _shadow..color = rgb(deep, .32));
    canvas.restore();
    canvas.drawPath(
      path,
      _fill..color = rgb(_M.blend(index, SpinFocus.colors)),
    );
    canvas.drawPath(path, _gloss);
    canvas.save();
    canvas.clipPath(path);
    canvas.drawOval(
      Rect.fromLTWH(
        -_M.iconSize * .75,
        -_M.iconSize * .85,
        _M.iconSize * .9,
        _M.iconSize * .55,
      ),
      _shine,
    );
    canvas.restore();
    canvas.restore();
  }

  void _drawStrip(Canvas canvas, double index, double centerX, double y) {
    for (var k = 0; k < 6; k++) {
      final focus = SpinFocus.all[k];
      final distance = (_M.wrap(index) - k).abs();
      final d = math.min(distance, 6 - distance);
      final selected = 1 - _M.smooth(d / .6);
      final cx = centerX + (k - 2.5) * 50;
      if (selected > .01) {
        canvas.drawCircle(
          Offset(cx, y),
          23 * (.7 + .3 * selected),
          _fill..color = rgb(0xFFFFFF, selected),
        );
      }
      canvas.save();
      canvas.translate(cx, y);
      canvas.scale(_M.miniSize * (1 + .35 * selected));
      canvas.drawPath(
        _minis[k],
        _fill
          ..color = rgb(
            selected > .5 ? focus.color : focus.deep,
            .3 + .7 * selected,
          ),
      );
      canvas.restore();
    }
  }

  void _labels(Canvas canvas, double index, double width, double top) {
    for (var k = 0; k < 6; k++) {
      final focus = SpinFocus.all[k];
      final distance = (_M.wrap(index) - k).abs();
      final d = math.min(distance, 6 - distance);
      final opacity = 1 - _M.smooth(d / .45);
      if (opacity <= .001) continue;
      final name = textPainter(
        focus.name,
        TextStyle(
          fontFamily: _headline,
          fontSize: 64,
          height: 72 / 64,
          leadingDistribution: TextLeadingDistribution.even,
          letterSpacing: -1.5,
          color: rgb(focus.deep),
        ),
      );
      final line = textPainter(
        focus.line,
        TextStyle(
          fontFamily: _body,
          fontSize: 16,
          height: 22 / 16,
          leadingDistribution: TextLeadingDistribution.even,
          color: rgb(focus.deep, .8),
        ),
      );
      final cx = 20 + width / 2;
      final y = top + 14 * (1 - opacity);
      final bounds = Rect.fromLTWH(20, y - 20, width, 140);
      paintGroup(canvas, bounds, opacity, () {
        paintAbout(canvas, Offset(cx, y + 48), scale: .94 + .06 * opacity, () {
          name.paint(
            canvas,
            Offset(cx - name.width / 2, y + (72 - name.height) / 2),
          );
          line.paint(
            canvas,
            Offset(cx - line.width / 2, y + 74 + (22 - line.height) / 2),
          );
        });
      });
    }
  }

  @override
  bool shouldRepaint(_SpinPainter old) =>
      old.top != top || old.bottom != bottom;
}
