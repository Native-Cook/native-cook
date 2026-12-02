import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/paint_pour_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/paint_pour_splash/paint_pour_splash.dart';

import '../support/port_support.dart';

void main() {
  const loop = PaintPourSplash.loop;

  testWidgets('paint pour splash: shader and photo load', (tester) async {
    await tester.runAsync(PaintPourResources.load);
    expect(PaintPourResources.ready, isTrue);
  });

  testWidgets('paint pour splash: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PaintPourResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PaintPourSplash(previewTime: t),
      loop: loop,
      between: [loop / 4, loop / 2, loop * 3 / 4],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'paint pour splash: the untouched demo pours, a tap changes nothing',
    (tester) async {
      await preparePort(tester, loadResources: PaintPourResources.load);
      await tester.pumpWidget(portView(const PaintPourSplashDemo()));
      await tester.pump();
      final state = tester.state<PaintPourSplashState>(
        find.byType(PaintPourSplash),
      );
      final first = await framePixels(tester);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(state.clock, closeTo(2, .05), reason: 'one pour cycle ran');
      await tester.pump(const Duration(milliseconds: 500));
      expect(await framePixels(tester), isNot(equals(first)));
      expect(find.bySemanticsLabel('Hue. Colour for every wall.'), findsOne);
      // Swift takes no touch: a tap leaves the loop running.
      final before = state.clock;
      await tester.tapAt(const Offset(200, 400));
      await tester.pump(const Duration(milliseconds: 100));
      expect(state.clock, closeTo((before + .1) % loop, .02));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('paint pour splash: reduced motion holds the photograph', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PaintPourResources.load);
    await tester.pumpWidget(
      portView(const PaintPourSplashDemo(), reduced: true),
    );
    await tester.pump();
    final state = tester.state<PaintPourSplashState>(
      find.byType(PaintPourSplash),
    );
    expect(state.shaderTime, isNull);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
