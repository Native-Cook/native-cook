import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/particle_fold_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/particle_fold_splash/motion.dart';
import 'package:native_cook_free_flutter/blocks/splash/particle_fold_splash/particle_fold_splash.dart';

import '../support/port_support.dart';

void main() {
  testWidgets('the demo plays by itself: the grid folds into the cube', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ParticleFoldSplashDemo()));
    await tester.pump();
    final state = tester.state<ParticleFoldSplashState>(
      find.byType(ParticleFoldSplash),
    );
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(state.time, closeTo(2, .01));
    expect(ParticleFoldMotion.fold(state.time), greaterThan(.7));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ParticleFoldSplash(previewTime: t),
      loop: ParticleFoldMotion.loop,
      between: [2, 4, 6],
    );
  });

  testWidgets(
    'a drag scrubs, a tap selects 4.8 s, 2.6 s later the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const ParticleFoldSplash()));
      await tester.pump();
      final state = tester.state<ParticleFoldSplashState>(
        find.byType(ParticleFoldSplash),
      );

      final gesture = await tester.startGesture(const Offset(20, 400));
      await tester.pump();
      await gesture.moveTo(const Offset(196.5, 400));
      await tester.pump();
      expect(state.time, closeTo(3.7, .01)); // half the width of 7.4 s
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(state.time, closeTo(3.7, .01)); // held

      await tester.tapAt(const Offset(100, 400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(state.time, closeTo(4.8, .01));
      await tester.pump(const Duration(milliseconds: 800));
      expect(state.time, lessThan(4.8)); // easing back
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.time, closeTo(.2, .05)); // back to the loop
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the 4.8 s cube', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ParticleFoldSplash(), reduced: true),
    );
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(
      tester,
      (t) => ParticleFoldSplash(previewTime: t),
      ParticleFoldMotion.reducedTime,
    );
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
