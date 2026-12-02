import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_breathing_glyph/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_breathing_glyph/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/weight_breathing_glyph/weight_breathing_glyph.dart';

import '../support/port_support.dart';

WeightBreathingGlyphState _state(WidgetTester tester) =>
    tester.state(find.byType(WeightBreathingGlyph));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WeightBreathingGlyph(previewTime: t),
      loop: WeightBreathingGlyphMotion.loop,
      between: [1, 2, 3, 5, 6, 7],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo breathes to black', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const WeightBreathingGlyphDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).weight, closeTo(100, .001));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(_state(tester).weight, closeTo(900, 1));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a sideways drag sets the weight, 2 s later it eases back and the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const WeightBreathingGlyphDemo()));
      await tester.pump();
      final state = _state(tester);
      final gesture = await tester.startGesture(const Offset(100, 400));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(
          const Offset(17.25, 0),
        ); // 172.5 pt = 400 of the 345 pt axis
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.touched, closeTo(500, .01));
      expect(state.weight, closeTo(500, .01));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(state.weight, closeTo(500, .01));
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.weight, inExclusiveRange(100, 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.touched, isNull);
      expect(state.loopTime, lessThan(.2));
      await tester.pump(const Duration(seconds: 1));
      expect(state.weight, greaterThan(300)); // breathing again
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds Regular; a drag sets the weight and it stays',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const WeightBreathingGlyphDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_state(tester).weight, 400);
      expect(await framePixels(tester), equals(rest));
      final gesture = await tester.startGesture(const Offset(100, 400));
      await tester.pump();
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump(const Duration(seconds: 4));
      expect(_state(tester).weight, 100);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
