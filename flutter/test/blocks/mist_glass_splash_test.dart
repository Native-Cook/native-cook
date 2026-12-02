import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/mist_glass_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/mist_glass_splash/mist_glass_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/mist_glass_splash/motion.dart';

import '../support/port_support.dart';

void main() {
  const loop = MistGlassSplash.loop;

  testWidgets('mist glass splash: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MistGlassSplash(previewTime: t),
      loop: loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mist glass splash: the demo draws the ribbon, a finger scrubs', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MistGlassSplashDemo()));
    await tester.pump();
    final state = tester.state<MistGlassSplashState>(
      find.byType(MistGlassSplash),
    );
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(
      MistGlassMotion.pose(state.time).trace,
      greaterThan(.5),
      reason: 'the ribbon is half drawn at 2 s',
    );
    expect(tester.takeException(), isNull);

    // The finger's x scrubs: three quarters across is 5.55 s.
    final g = await tester.startGesture(const Offset(100, 500));
    await tester.pump();
    expect(state.touching, isTrue);
    await g.moveTo(const Offset(294.75, 500));
    await tester.pump();
    expect(state.time, closeTo(5.55, 1e-6));
    await g.up();
    await tester.pump(const Duration(milliseconds: 1500));
    expect(state.time, closeTo(5.55, 1e-6));
    // 2 s after the release it eases back to rest, then the film restarts.
    await tester.pump(const Duration(milliseconds: 1300));
    expect(state.time, lessThan(.5));

    // A tap opens the welcome.
    await tester.tapAt(const Offset(30, 300));
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.time, MistGlassMotion.welcome);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('mist glass splash: reduced motion holds the welcome', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MistGlassSplashDemo(), reduced: true),
    );
    await tester.pump();
    final state = tester.state<MistGlassSplashState>(
      find.byType(MistGlassSplash),
    );
    expect(state.time, MistGlassMotion.welcome);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
