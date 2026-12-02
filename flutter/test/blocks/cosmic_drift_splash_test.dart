import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/cosmic_drift_splash/art.dart';
import 'package:native_cook_free_flutter/blocks/splash/cosmic_drift_splash/cosmic_drift_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/cosmic_drift_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/cosmic_drift_splash/motion.dart';

import '../support/port_support.dart';

void main() {
  testWidgets('the demo plays by itself: the end card fades away', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CosmicDriftSplashResources.load);
    await tester.pumpWidget(portView(const CosmicDriftSplashDemo()));
    await tester.pump();
    final state = tester.state<CosmicDriftSplashState>(
      find.byType(CosmicDriftSplash),
    );
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(state.time, closeTo(2, .01));
    // First beat: the copy has gone and the backdrop has sunk to night.
    expect(CosmicMotion.card(state.time, 1.0, 1.45, 8.1, 8.9), lessThan(.01));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: CosmicDriftSplashResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CosmicDriftSplash(previewTime: t),
      loop: CosmicDriftSplash.loop,
      between: [2.75, 4.9, 6.1, 8.25],
    );
  });

  testWidgets('a drag scrubs, a tap skips to the end card, then the loop', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CosmicDriftSplashResources.load);
    await tester.pumpWidget(portView(const CosmicDriftSplash()));
    await tester.pump();
    final state = tester.state<CosmicDriftSplashState>(
      find.byType(CosmicDriftSplash),
    );

    final gesture = await tester.startGesture(const Offset(100, 400));
    await tester.pump();
    await gesture.moveTo(const Offset(100 + 393 * .5, 450));
    await tester.pump();
    expect(state.time, closeTo(2.5, .02)); // half a width is 2.5 s
    expect(state.steer.dy, closeTo(20, .01));
    await gesture.up();
    await tester.pump(const Duration(seconds: 1));
    expect(state.time, closeTo(2.5, .02)); // held

    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.time, CosmicMotion.skipTo); // the end card
    await tester.pump(const Duration(milliseconds: 1900));
    expect(state.time, greaterThan(9.3)); // runs on to the loop's end
    await tester.pump(const Duration(milliseconds: 700));
    expect(state.time, closeTo(.3, .1)); // and plays again
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the end card', (tester) async {
    await preparePort(tester, loadResources: CosmicDriftSplashResources.load);
    await tester.pumpWidget(portView(const CosmicDriftSplash(), reduced: true));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(
      tester,
      (t) => CosmicDriftSplash(previewTime: t),
      CosmicMotion.restTime,
    );
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
