import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/cheese_drip_burger/art.dart';
import 'package:native_cook_free_flutter/blocks/splash/cheese_drip_burger/cheese_drip_burger.dart';
import 'package:native_cook_free_flutter/blocks/splash/cheese_drip_burger/demo.dart';

import '../support/port_support.dart';

const _frame = Duration(microseconds: 16667);

void main() {
  testWidgets('the demo plays by itself: the word rows light up', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CheeseDripBurgerResources.load);
    await tester.pumpWidget(portView(const CheeseDripBurgerDemo()));
    await tester.pump();
    final state = tester.state<CheeseDripBurgerState>(
      find.byType(CheeseDripBurger),
    );
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(_frame);
    }
    expect(tester.takeException(), isNull);
    expect(state.time, closeTo(2, .01));
    expect(state.lit[0], greaterThan(.9)); // first beat: the yellow rows
    expect(state.cheese.melt, greaterThan(0)); // and the melt has begun
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: CheeseDripBurgerResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CheeseDripBurger(previewTime: t),
      loop: CheeseDripBurger.loop,
      between: [2, 4.3, 4.7, 6],
    );
  });

  testWidgets('a tap drops the burger in, a hold melts and lets drops go', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CheeseDripBurgerResources.load);
    await tester.pumpWidget(portView(const CheeseDripBurger()));
    await tester.pump();
    final state = tester.state<CheeseDripBurgerState>(
      find.byType(CheeseDripBurger),
    );

    await tester.tapAt(const Offset(196.5, 500));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(state.drop.$1, lessThan(-100)); // still falling from above
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.drop.$1, 0); // landed, squashing
    expect(state.drop.$3, isNot(1));

    final gesture = await tester.startGesture(const Offset(196.5, 500));
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(state.time, isNull); // the finger owns it
    expect(state.cheese.melt, greaterThan(.9));
    expect(state.touch.events, isNotEmpty); // a drop is under way
    await gesture.up();
    for (var i = 0; i < 82; i++) {
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(state.time, closeTo(0, .1)); // 2 s later the loop restarts
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest poster', (tester) async {
    await preparePort(tester, loadResources: CheeseDripBurgerResources.load);
    await tester.pumpWidget(portView(const CheeseDripBurger(), reduced: true));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => CheeseDripBurger(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
