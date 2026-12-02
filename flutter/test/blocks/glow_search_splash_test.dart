import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/glow_search_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/glow_search_splash/glow_search_splash.dart';

import '../support/port_support.dart';

GlowSearchSplashState _state(WidgetTester tester) =>
    tester.state(find.byType(GlowSearchSplash));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlowSearchSplash(previewTime: t),
      loop: GlowSearchSplash.loop,
      between: [1.5, 2.2, 3, 4, 6, 7.4, 9.1, 10.5, 11.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo squeezes the mark into the caret', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlowSearchSplashDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(_state(tester).loopTime, closeTo(2, .02));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap jumps to the next category; 2.6 s later the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const GlowSearchSplashDemo()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tapAt(const Offset(196, 600));
      await tester.pump();
      final state = _state(tester);
      expect(state.loopTime, 5);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(state.loopTime, 5);
      await tester.pump(const Duration(milliseconds: 800));
      expect(state.frame.$2, greaterThan(0)); // cross-fading to rest
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.loopTime, lessThan(.5));
      // A drag scrubs: half the width is 4 s.
      final gesture = await tester.startGesture(const Offset(100, 600));
      await tester.pump();
      final start = state.loopTime;
      await gesture.moveBy(const Offset(196.5, 0));
      await tester.pump();
      expect(state.loopTime, closeTo(start + 4, .01));
      await gesture.up();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the field with its cards', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GlowSearchSplashDemo(), reduced: true),
    );
    await tester.pump();
    expect(_state(tester).loopTime, 5);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
