import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'theme.dart';

typedef _T = PwbTheme;

/// The dock's tabs (Swift `PaddockWidgetBentoDock.tabs`).
enum PwbTab {
  home('Home', PwbIcon.house),
  calendar('Calendar', PwbIcon.calendar),
  results('Results', PwbIcon.trophy),
  circuits('Circuits', PwbIcon.globe),
  customize('Customize', PwbIcon.plusRectangles);

  const PwbTab(this.title, this.icon);
  final String title;
  final PwbIcon icon;
}

/// The lens's motion: it springs to a tapped tab (`.spring(duration: .42, bounce: .28)`) and stretches
/// on the way, 1 -> 1.16 in 110 ms, then springs back (`.spring(duration: .32, bounce: .4)`).
/// Closed forms of the block's clock.
class PwbDockMotion {
  double _from = 0, _to = 0, _start = -10, _velocity = 0;
  bool quiet = false;
  int tab = 0;

  static final _kMove = springStiffness(.42), _kBack = springStiffness(.32);

  void select(int index, double now) {
    if (index == tab) return;
    final current = position(now);
    _velocity = velocity(now);
    _from = current;
    _to = index.toDouble();
    _start = now;
    tab = index;
  }

  double position(double now) {
    final t = now - _start;
    if (quiet) return _from + (_to - _from) * ease(easeOutStrong, t / .16);
    return spring(
      _from,
      _to,
      t,
      velocity: _velocity,
      stiffness: _kMove,
      damping: .72,
    );
  }

  double velocity(double now) => (position(now + 1e-4) - position(now)) / 1e-4;

  double stretch(double now) {
    if (quiet) return 1;
    final t = now - _start;
    if (t < 0 || t > 1.2) return 1;
    if (t < .11) return 1 + .16 * ease(easeOutStrong, t / .11);
    return spring(1.16, 1, t - .11, stiffness: _kBack, damping: .6);
  }

  bool moving(double now) => now - _start < 1.2;
}

/// The floating Liquid Glass dock: blurred feed under a dark tint, a lighter lens on the active tab.
/// iOS 26's refraction has no Flutter twin; the glass is a light blur with a rim.
class PwbDock extends StatelessWidget {
  const PwbDock({
    super.key,
    required this.scale,
    required this.motion,
    required this.clock,
    required this.repaint,
    required this.onSelect,
  });

  final double scale;
  final PwbDockMotion motion;
  final double Function() clock;
  final Listenable repaint;
  final void Function(PwbTab tab) onSelect;

  @override
  Widget build(BuildContext context) {
    final w = _T.dockWidth * scale, h = _T.dockHeight * scale;
    final pitch =
        (_T.dockWidth - 2 * _T.dockPad) / PwbTab.values.length * scale;
    return SizedBox(
      width: w,
      height: h,
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(_T.rDock * scale),
        child: Stack(
          children: [
            Positioned.fill(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: 2.5,
                  sigmaY: 2.5,
                  tileMode: TileMode.clamp,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DockPainter(scale, motion, clock, repaint),
                ),
              ),
            ),
            Positioned(
              left: _T.dockPad * scale,
              top: 0,
              bottom: 0,
              child: Row(
                children: [
                  for (final tab in PwbTab.values)
                    Semantics(
                      button: true,
                      selected: tab.index == motion.tab,
                      label: tab.title,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect(tab),
                        child: SizedBox(width: pitch, height: h),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DockPainter extends CustomPainter {
  _DockPainter(this.s, this.motion, this.clock, Listenable repaint)
    : super(repaint: repaint);
  final double s;
  final PwbDockMotion motion;
  final double Function() clock;
  final _paint = Paint();
  static final _sheen = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _T.dockHeight),
    const [Color(0x24FFFFFF), Color(0x00FFFFFF), Color(0x10FFFFFF)],
    const [0, .55, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final now = clock();
    canvas
      ..save()
      ..scale(s);
    const w = _T.dockWidth, h = _T.dockHeight;
    final shape = RSuperellipse.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, w, h),
      const Radius.circular(_T.rDock),
    );
    _paint
      ..style = PaintingStyle.fill
      ..color = _T.dockGlassTint;
    canvas.drawRSuperellipse(shape, _paint);
    // A soft sheen on the upper half, as the glass catches light.
    _paint.shader = _sheen;
    canvas.drawRSuperellipse(shape, _paint);
    _paint.shader = null;
    const pitch = (w - 2 * _T.dockPad) / 5;
    final position = motion.position(now);
    final stretch = motion.stretch(now);
    final baseLeft = _T.dockPad + (pitch - _T.lensWidth) / 2;
    final lens = Rect.fromLTWH(
      baseLeft + position * pitch,
      _T.dockLensInset,
      _T.lensWidth,
      _T.lensHeight,
    );
    canvas
      ..save()
      ..translate(lens.center.dx, lens.center.dy)
      ..scale(stretch, 1 / math.sqrt(stretch))
      ..translate(-lens.center.dx, -lens.center.dy);
    final lensShape = RSuperellipse.fromRectAndRadius(
      lens,
      const Radius.circular(_T.rLens),
    );
    _paint.color = _T.dockLens;
    canvas.drawRSuperellipse(lensShape, _paint);
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / 3 / s
      ..color = _T.dockLensStroke;
    canvas
      ..drawRSuperellipse(lensShape, _paint)
      ..restore();
    for (final tab in PwbTab.values) {
      final selected = tab.index == motion.tab;
      drawPwbIcon(
        canvas,
        tab.icon,
        Offset(_T.dockPad + pitch * (tab.index + .5), h / 2),
        _T.dockIconSize * 1.05,
        selected ? _T.dockIconActive : _T.dockIcon,
        weight: selected ? 1.15 : 1,
      );
    }
    _paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / 3 / s
      ..color = _T.dockStroke;
    canvas
      ..drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          const Rect.fromLTWH(0, 0, w, h).deflate(.5 / 3 / s),
          const Radius.circular(_T.rDock),
        ),
        _paint,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_DockPainter old) => old.s != s || old.motion != motion;
}
