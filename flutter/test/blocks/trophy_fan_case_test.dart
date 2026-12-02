import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_fan_case/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_fan_case/motion.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_fan_case/trophy_fan_case.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TrophyFanCaseState _state(WidgetTester tester) =>
    tester.state(find.byType(TrophyFanCase));

void main() {
  test(
    'the script fans, lifts and turns the second card, and closes again',
    () {
      const l = TfcLayout(393, 62);
      final hd = TfcHand();
      TfcMotion.at(2, l, hd);
      expect(hd.spread, greaterThan(.9));
      TfcMotion.at(4.5, l, hd);
      expect(hd.cards[1].ph, 2);
      expect(hd.cards[1].f, closeTo(180, 2));
      TfcMotion.at(7.99, l, hd);
      expect(hd.spread, lessThan(.05));
      expect(hd.cards[1].ph, 0);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrophyFanCaseResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TrophyFanCase(previewTime: t),
      loop: TrophyFanCase.loop,
      between: [2, 4, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo fans the hand open within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrophyFanCaseResources.load);
    await tester.pumpWidget(portView(const TrophyFanCaseDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    expect(_state(tester).hand.spread, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion holds the open fan; a tap turns a card over and a second tap puts it back',
    (tester) async {
      await preparePort(tester, loadResources: TrophyFanCaseResources.load);
      await tester.pumpWidget(
        portView(const TrophyFanCaseDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));

      final state = _state(tester);
      expect(state.hand.spread, 1);
      final card = state.hand.cards[2];
      await tester.tapAt(Offset(card.x, card.y));
      await tester.pump();
      await _frames(tester, 2);
      expect(state.hand.cards[2].ph, 2);
      expect(state.hand.cards[2].f, closeTo(180, 2));
      await tester.tapAt(Offset(196, state.layout!.sy));
      await tester.pump();
      await _frames(tester, 3);
      expect(state.hand.sel, -1);
      expect(state.hand.cards[2].ph, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
