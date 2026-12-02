import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/pill_rise_splash/art.dart';
import 'package:native_cook_free_flutter/blocks/splash/pill_rise_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/pill_rise_splash/motion.dart';
import 'package:native_cook_free_flutter/blocks/splash/pill_rise_splash/pill_rise_splash.dart';

import '../support/port_support.dart';

PillRiseSplashState _state(WidgetTester tester) =>
    tester.state<PillRiseSplashState>(find.byType(PillRiseSplash));

void main() {
  testWidgets('the demo plays by itself: the capsule peeks, then rises', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PillRiseSplashResources.load);
    await tester.pumpWidget(portView(const PillRiseSplashDemo()));
    await tester.pump();
    final engine = _state(tester).liveEngine;
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(engine.phase, 1); // the rise began at 1.4 s
    expect(engine.s.value, greaterThan(PillRiseMotion.peek));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every beat paints', (tester) async {
    await preparePort(tester, loadResources: PillRiseSplashResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PillRiseSplash(previewTime: t),
      loop: PillRiseMotion.loop,
      between: [.9, 2.2, 2.75, 4.8, 9.4],
    );
  });

  testWidgets('a tap opens the board, the button goes back to the splash', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PillRiseSplashResources.load);
    await tester.pumpWidget(portView(const PillRiseSplash(autoPlay: false)));
    await tester.pump();
    final engine = _state(tester).liveEngine;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(engine.s.value, closeTo(PillRiseMotion.peek, 1e-6));
    await tester.tapAt(const Offset(196, 780));
    for (var i = 0; i < 70; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(engine.phase, 1);
    expect(engine.board.value, closeTo(1, 1e-9));
    // A tap on a jar drops a coin into it.
    final jar = engine.layout.jars[2];
    await tester.tapAt(Offset(jar.x, jar.mid));
    await tester.pump();
    expect(engine.coins.where((c) => c.jar == 2 && c.user), hasLength(1));
    await tester.tapAt(engine.layout.ctaRect.center);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(engine.phase, 0);
    expect(engine.exit.value, 0);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(engine.s.value, closeTo(PillRiseMotion.peek, 1e-6));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the peeking capsule', (tester) async {
    await preparePort(tester, loadResources: PillRiseSplashResources.load);
    await tester.pumpWidget(
      portView(const PillRiseSplashDemo(), reduced: true),
    );
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).liveEngine.s.value, PillRiseMotion.peek);
    await tester.pumpWidget(const SizedBox());
  });
}
