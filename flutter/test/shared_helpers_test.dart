import 'dart:io';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/shared/engine_clock.dart';
import 'package:native_cook_free_flutter/shared/paint_kit.dart';

import 'support/port_support.dart';

// A minimal block on the shared helpers: a dot crossing the screen once per loop; a touch parks it.
class _Probe extends StatefulWidget {
  const _Probe({this.previewTime});
  final double? previewTime;

  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with SingleTickerProviderStateMixin, EngineClock {
  late final _loop = AutoplayLoop(loop: 4, previewTime: widget.previewTime);
  final _frame = ValueNotifier(0);
  final steps = <double>[];
  int restarts = 0;

  @override
  bool get moving => _loop.moving;

  @override
  void onTick(double now, double dt) {
    steps.add(dt);
    if (_loop.advance(now, dt)) restarts++;
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _loop.reduced = reduced;

  @override
  void didUpdateWidget(_Probe oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loop.previewTime = widget.previewTime;
    _frame.value++;
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) {
      _loop.touchDown(now);
      wake();
    },
    onPointerUp: (_) => _loop.touchUp(now),
    child: CustomPaint(painter: _ProbePainter(_loop, _frame)),
  );
}

class _ProbePainter extends CustomPainter {
  _ProbePainter(this.loop, Listenable frame) : super(repaint: frame);
  final AutoplayLoop loop;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(0x101820));
    final x = 40 + 300 * (1 - loop.returning) * loop.time / loop.loop;
    paintGroup(canvas, Rect.fromLTWH(x - 20, 380, 40, 40), .5, () {
      canvas.drawCircle(Offset(x, 400), 20, Paint()..color = rgb(0xC8F560));
    });
    paintBaseline(canvas, textPainter('Probe', typeStyle(17, rgb(0xFFFFFF), lineHeight: 22)), 196.5, 200, anchor: .5);
  }

  @override
  bool shouldRepaint(_ProbePainter old) => false;
}

void main() {
  test('paint kit: colours, eases, springs, hashes', () {
    expect(rgb(0x112233), const Color(0xFF112233));
    expect(rgb(0x112233, .5).a, closeTo(.5, .01));
    expect(ease(easeOutStrong, -1), 0);
    expect(ease(easeOutStrong, 2), 1);
    expect(segment(5, 4, 8), .25);
    expect(smoothstep(.5), .5);
    expect(interpolate(.5, [0, 1, 2], [0, 10, 40]), 5);
    expect(interpolate(9, [0, 1, 2], [0, 10, 40]), 40);

    // The pilots' swipe spring: 400 ms perceptual, damping ratio 0.8.
    expect(spring(0, 1, 0, velocity: 3, stiffness: 653.4, damping: .8), 0);
    expect(spring(0, 1, .05, velocity: 3, stiffness: 653.4, damping: .8), greaterThan(.3));
    for (final damping in [.5, .8, 1.0, 1.6]) {
      final k = springStiffness(.4);
      double at(double t) => spring(2, 5, t, velocity: -7, stiffness: k, damping: damping);
      expect((at(1e-6) - at(0)) / 1e-6, closeTo(-7, .01), reason: 'initial velocity, damping $damping');
      final settle = springSettleTime(stiffness: k, damping: damping);
      expect(at(settle + .2), closeTo(5, .02), reason: 'settles, damping $damping');
    }

    final values = [for (var i = 0; i < 2000; i++) hash01(7, i)];
    expect(values.every((v) => v >= 0 && v < 1), isTrue);
    expect(values.reduce((a, b) => a + b) / 2000, closeTo(.5, .03));
    expect(hash01(7, 3), hash01(7, 3));
    expect(hash01(7, 3), isNot(hash01(8, 3)));
    expect(hashRange(1, 2, 10, 20), inInclusiveRange(10, 20));
  });

  testWidgets('paint kit: exact line height and cached painters', (tester) async {
    final style = typeStyle(14, rgb(0), lineHeight: 19);
    final one = textPainter('One line', style);
    expect(one.height, 19);
    expect(identical(textPainter('One line', style), one), isTrue);
    final wrapped = textPainter('wraps over lines ' * 4, style, width: 120, align: TextAlign.center);
    expect(wrapped.width, 120);
    expect(wrapped.height % 19, 0);
    expect(wrapped.height, greaterThan(19));
    expect(systemFamily(20), 'CupertinoSystemDisplay');
    expect(systemFamily(17), 'CupertinoSystemText');
    clearTextPainters();
  });

  testWidgets('port test: the probe loop closes and saves a PNG', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: (t) => _Probe(previewTime: t), loop: 4);
    expect(tester.hasRunningAnimations, isFalse); // a preview asks for no frames
    final file = await savePng(tester, 'shared_helpers_probe', dir: '${Directory.systemTemp.path}/port_png_test');
    expect(file.lengthSync(), greaterThan(500));
    file.deleteSync();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('engine clock: first tick is zero, touch takes over, 2 s later the loop restarts', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const _Probe()));
    final state = tester.state<_ProbeState>(find.byType(_Probe));
    await tester.pump(); // the ticker's zero
    final first = await framePixels(tester);
    expect(state.steps.last, 0);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
      expect(state.steps.last, 1);
    }
    expect(state.now, 4);
    expect(await framePixels(tester), equals(first)); // one loop later

    await tester.pump(const Duration(seconds: 1));
    final gesture = await tester.startGesture(const Offset(200, 600));
    await tester.pump(const Duration(seconds: 5)); // a resting finger holds the loop
    expect(state._loop.live, isTrue);
    expect(state._loop.time, 1);
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 1900));
    expect(state._loop.live, isTrue);
    expect(state._loop.returning, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(state._loop.returning, inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.restarts, 1);
    expect(state._loop.live, isFalse);
    expect(state._loop.time, 0);
    expect(await framePixels(tester), equals(first));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('engine clock: Reduce Motion holds the rest frame and stops the ticker', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const _Probe(), reduced: true));
    final state = tester.state<_ProbeState>(find.byType(_Probe));
    expect(state.reducedMotion, isTrue);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    // Motion comes back: the clock wakes by itself.
    await tester.pumpWidget(portView(const _Probe()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(SchedulerBinding.instance.transientCallbackCount, greaterThan(0));
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
