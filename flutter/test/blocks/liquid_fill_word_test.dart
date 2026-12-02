import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/liquid_fill_word/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/liquid_fill_word/liquid_fill_word.dart';
import 'package:native_cook_free_flutter/blocks/text/liquid_fill_word/motion.dart';

import '../support/port_support.dart';

const _loop = LiquidFillWordMotion.loop;

LiquidFillWordState _state(WidgetTester tester) =>
    tester.state(find.byType(LiquidFillWord));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: LiquidFillWordResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LiquidFillWord(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo swirls, then starts to drain', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LiquidFillWordResources.load);
    await tester.pumpWidget(portView(const LiquidFillWordDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final state = _state(tester);
    expect(state.clock, closeTo(2.5, .02));
    expect(state.liquid.lime, lessThan(LiquidFillWordMotion.full - .05));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag down drains the word; 2 s later it fills up and loops again',
    (tester) async {
      await preparePort(tester, loadResources: LiquidFillWordResources.load);
      await tester.pumpWidget(portView(const LiquidFillWordDemo()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final state = _state(tester);
      final gesture = await tester.startGesture(const Offset(196, 400));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 15));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.manual, isTrue);
      expect(state.liquid.lime, closeTo(LiquidFillWordMotion.full - .5, .01));
      await gesture.up();
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(state.manual, isTrue);
      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(state.manual, isFalse);
      expect(state.clock, lessThan(.3));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the full word', (tester) async {
    await preparePort(tester, loadResources: LiquidFillWordResources.load);
    await tester.pumpWidget(
      portView(const LiquidFillWordDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).liquid.lime, LiquidFillWordMotion.full);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
