import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/flame_mascot_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/flame_mascot_splash/flame_mascot_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/flame_mascot_splash/motion.dart';

import '../support/port_support.dart';

void main() {
  testWidgets(
    'the demo plays by itself: the orange screen shrinks into the flame',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const FlameMascotSplashDemo()));
      await tester.pump();
      final state = tester.state<FlameMascotSplashState>(
        find.byType(FlameMascotSplash),
      );
      final first = await framePixels(tester);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(tester.takeException(), isNull);
      expect(state.time, closeTo(2, .01));
      final stage = FlameStage();
      FlameMotion.stage(state.time, stage);
      expect(stage.size, closeTo(150, 1)); // first beat: the shrink is over
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FlameMascotSplash(previewTime: t),
      loop: FlameMotion.loop,
      between: [1.4, 2.0, 3.3, 4.5, 6.8, 7.5],
    );
  });

  testWidgets('a tap makes the flame hop while the clock runs on', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FlameMascotSplash()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    final state = tester.state<FlameMascotSplashState>(
      find.byType(FlameMascotSplash),
    );
    await tester.tapAt(const Offset(196, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(state.hop, closeTo(26, .5));
    expect(state.time, closeTo(4.25, .02));
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.hop, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without autoplay a tap hops and then the clock sleeps', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FlameMascotSplash(autoPlay: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final state = tester.state<FlameMascotSplashState>(
      find.byType(FlameMascotSplash),
    );
    final rest = await framePixels(tester);
    await tester.tapAt(const Offset(196, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(state.hop, closeTo(26, .5));
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the welcome page', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FlameMascotSplash(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.tapAt(const Offset(196, 300));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(
      tester,
      (t) => FlameMascotSplash(previewTime: t),
      FlameMotion.restTime,
    );
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
