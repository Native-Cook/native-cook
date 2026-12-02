import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_wave_wall/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_wave_wall/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_wave_wall/weight_wave_wall.dart';

import '../support/port_support.dart';

WeightWaveWallState _state(WidgetTester tester) =>
    tester.state(find.byType(WeightWaveWall));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WeightWaveWall(previewTime: t),
      loop: WeightWaveWallMotion.loop,
      between: [1, 1.75, 2.6, 5.25], // 3.5 s is one wave period: the same frame
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo rolls its waves', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const WeightWaveWallDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(_state(tester).time, closeTo(2, .01));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a touch drops a stone; 2 s after the lift the loop restarts and the field fades',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const WeightWaveWallDemo()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      final state = _state(tester);
      final gesture = await tester.startGesture(const Offset(200, 300));
      await tester.pump();
      expect(state.dragging, isTrue);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 5));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.field, 1);
      expect(state.finger, const Offset(200, 350));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(state.field, 1);
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.field, inExclusiveRange(0, 1));
      expect(state.time, lessThan(.25));
      await tester.pump(const Duration(milliseconds: 600));
      expect(state.field, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the first frame and ignores touch', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const WeightWaveWallDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.tapAt(const Offset(200, 300));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).field, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
