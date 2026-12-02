import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/slinky_stairs/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/slinky_stairs/slinky_stairs.dart';

import '../support/port_support.dart';

const _loop = SlinkyStairs.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SlinkyStairsState _state(WidgetTester tester) =>
    tester.state(find.byType(SlinkyStairs));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => SlinkyStairs(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SlinkyStairs(previewTime: t),
      loop: _loop,
      between: [1.5, 3.0, 4.5, 6.2, 7.7],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo tips over onto the next step', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SlinkyStairsDemo()));
    await tester.pump();
    final state = _state(tester);
    final g = state.geo!;
    expect(state.engine.pose.label, 0);
    expect(state.engine.pose.rings[(40 - 1) * 4], closeTo(g.baseX[0], 1e-6));
    await _frames(tester, 2);
    // Step 1 is under way: the top end has left the stack and the label rolled.
    expect(state.engine.pose.label, greaterThan(.9));
    final last = (40 - 1) * 4;
    expect(state.engine.pose.rings[last], greaterThan(g.baseX[0] + 10));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pulling the top coil stretches it and it springs back', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SlinkyStairs(autoPlay: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final state = _state(tester);
    final g = state.geo!;
    final rest = g.restTopY(0);
    final start = Offset(g.baseX[0], rest + 2);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(start + Offset(4.0 * i, -15.0 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final e = state.engine;
    expect(e.grab, isTrue);
    expect(e.py, lessThan(rest - 100));
    final last = (40 - 1) * 4;
    expect(e.pose.rings[last + 1], lessThan(rest - 100));
    await gesture.up();
    await _frames(tester, 1.2);
    expect(e.grab, isFalse);
    expect(e.py, closeTo(rest, 3));
    // 2 s after the last touch the loop takes over again and the clock sleeps.
    await _frames(tester, 1.2);
    expect(e.mode, SlinkyStairsMode.auto);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SlinkyStairsDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
