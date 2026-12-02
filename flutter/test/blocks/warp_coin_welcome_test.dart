import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/onboarding/warp_coin_welcome/demo.dart';
import 'package:native_cook_free_flutter/blocks/onboarding/warp_coin_welcome/motion.dart';
import 'package:native_cook_free_flutter/blocks/onboarding/warp_coin_welcome/warp_coin_welcome.dart';

import '../support/port_support.dart';

void main() {
  const loop = WarpCoinWelcome.loop;

  test('warp coin welcome: travel over a loop is whole tunnel lengths', () {
    expect(WarpMotion.travel(loop), closeTo(10, 1e-9));
    expect(WarpMotion.settle(1.8), 0);
  });

  testWidgets('warp coin welcome: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WarpCoinWelcome(previewTime: t),
      loop: loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'warp coin welcome: the untouched demo warps, a drag drives it, a tap spins',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const WarpCoinWelcomeDemo()));
      await tester.pump();
      final state = tester.state<WarpCoinWelcomeState>(
        find.byType(WarpCoinWelcome),
      );
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(state.frame.phase, closeTo(2, .05));
      expect(state.frame.warp, greaterThan(.8), reason: 'the warp spun up');
      expect(
        state.frame.pose.lnZ,
        greaterThan(.5),
        reason: 'the coin dives into the warp',
      );
      expect(tester.takeException(), isNull);

      // Drag up: full warp.
      final g = await tester.startGesture(const Offset(196, 600));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.touch.touching, isTrue);
      expect(state.frame.speed, greaterThan(WarpMotion.restSpeed + 2));
      await g.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      // Tap the coin (it rests 162 pt under the vanishing point): it spins.
      final coinY = WarpMotion.vanishY(state.designHeight) + 162;
      await tester.tapAt(Offset(196.5, coinY));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.frame.pose.spin, greaterThan(1));
      // 2 s after the last touch the loop starts again from rest.
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.touch.held(state.now), isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('warp coin welcome: reduced motion holds the rest pose', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const WarpCoinWelcomeDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
