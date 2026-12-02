import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/farli_dot_splash/artwork.dart';
import 'package:native_cook_free_flutter/blocks/splash/farli_dot_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/farli_dot_splash/farli_dot_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/farli_dot_splash/motion.dart';

import '../support/port_support.dart';

void main() {
  testWidgets('the demo plays by itself: the mark shrinks into the word', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FarliDotSplashResources.load);
    await tester.pumpWidget(portView(const FarliDotSplashDemo()));
    await tester.pump();
    final state = tester.state<FarliDotSplashState>(
      find.byType(FarliDotSplash),
    );
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(state.time, closeTo(2, .01));
    expect(
      FarliDotMotion.markOpacity(state.time),
      lessThan(.01),
    ); // first beat: the mark is gone
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: FarliDotSplashResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FarliDotSplash(previewTime: t),
      loop: FarliDotMotion.loop,
      between: [1.5, 2.6, 3.1, 4.5, 6.0, 6.8, 7.2],
    );
  });

  testWidgets('a drag scrubs, a tap launches, 2.6 s later the loop restarts', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FarliDotSplashResources.load);
    await tester.pumpWidget(portView(const FarliDotSplash()));
    await tester.pump();
    final state = tester.state<FarliDotSplashState>(
      find.byType(FarliDotSplash),
    );

    final gesture = await tester.startGesture(const Offset(20, 400));
    await tester.pump();
    await gesture.moveTo(const Offset(196.5, 400));
    await tester.pump();
    expect(state.time, closeTo(3.65, .01)); // half the width of 7.3 s
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    expect(state.time, closeTo(3.65, .01)); // held

    await tester.tapAt(const Offset(196.5, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.time, closeTo(2.95, .02)); // the launch plays from 2.45 s
    await tester.pump(const Duration(milliseconds: 1500));
    expect(state.time, closeTo(4.1, .01)); // and holds the open feed
    await tester.pump(const Duration(milliseconds: 700));
    expect(state.time, closeTo(.1, .05)); // back to the loop
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the open travel feed', (tester) async {
    await preparePort(tester, loadResources: FarliDotSplashResources.load);
    await tester.pumpWidget(portView(const FarliDotSplash(), reduced: true));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(
      tester,
      (t) => FarliDotSplash(previewTime: t),
      FarliDotMotion.reducedTime,
    );
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
