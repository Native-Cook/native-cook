import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/foil_monogram_splash/art.dart';
import 'package:native_cook_free_flutter/blocks/splash/foil_monogram_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/foil_monogram_splash/foil_monogram_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/foil_monogram_splash/motion.dart';

import '../support/port_support.dart';

FoilMonogramSplashState _state(WidgetTester tester) =>
    tester.state(find.byType(FoilMonogramSplash));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: FoilMonogramSplashResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FoilMonogramSplash(previewTime: t),
      loop: FoilMonogramSplash.loop,
      between: [.9, 2.25, 3.5, 4.3, 4.5, 6.75, 8.4],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo draws the knot on', (tester) async {
    await preparePort(tester, loadResources: FoilMonogramSplashResources.load);
    await tester.pumpWidget(portView(const FoilMonogramSplashDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    final t = _state(tester).time;
    expect(t, closeTo(2, .05));
    expect(FoilMonogramSplashScript.drawn(t, 0, false), greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap speeds the splash up; a drag holds it and moves the light',
    (tester) async {
      await preparePort(
        tester,
        loadResources: FoilMonogramSplashResources.load,
      );
      await tester.pumpWidget(portView(const FoilMonogramSplashDemo()));
      await tester.pump();
      await _frames(tester, .5);
      final state = _state(tester);
      await tester.tapAt(const Offset(196, 600));
      await tester.pump();
      final before = state.time;
      await _frames(tester, .5);
      expect(
        state.time - before,
        closeTo(.5 * FoilMonogramSplashScript.skipSpeed, .1),
      );
      // A drag holds the script while the finger is down.
      await tester.pumpWidget(
        portView(const FoilMonogramSplashDemo(key: ValueKey(2))),
      );
      await tester.pump();
      await _frames(tester, 1);
      final gesture = await tester.startGesture(const Offset(100, 400));
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      final held = _state(tester).time;
      await _frames(tester, .5);
      expect(_state(tester).time, held);
      expect(_state(tester).clock.down, isTrue);
      await gesture.up();
      await tester.pump();
      await _frames(tester, 1); // the 1.5 s pause after a drag
      expect(_state(tester).time, held);
      await _frames(tester, 1);
      expect(_state(tester).time, greaterThan(held + .3));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('the header mark on the open app replays the close', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FoilMonogramSplashResources.load);
    await tester.pumpWidget(
      portView(const FoilMonogramSplash(autoPlay: false)),
    );
    await tester.pump();
    await _frames(tester, 6.2);
    final state = _state(tester);
    expect(state.time, FoilMonogramSplashScript.appRest);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tapAt(const Offset(32, 62 + 28));
    await tester.pump();
    expect(state.time, FoilMonogramSplashScript.closeAt);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the app', (tester) async {
    await preparePort(tester, loadResources: FoilMonogramSplashResources.load);
    await tester.pumpWidget(
      portView(const FoilMonogramSplashDemo(), reduced: true),
    );
    await tester.pump();
    expect(_state(tester).time, FoilMonogramSplashScript.appRest);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
