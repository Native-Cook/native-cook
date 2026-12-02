import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/spin_to_logo_splash/controller.dart';
import 'package:native_cook_free_flutter/blocks/splash/spin_to_logo_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/spin_to_logo_splash/spin_to_logo_splash.dart';

import '../support/port_support.dart';

SpinToLogoSplashState _state(WidgetTester tester) =>
    tester.state(find.byType(SpinToLogoSplash));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the film and closes the loop', (tester) async {
    await preparePort(tester, loadResources: SpinToLogoResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SpinToLogoSplash(previewTime: t),
      loop: SpinToLogoSplash.loop,
      between: [2.5, 4.6, 6, 7, 9, 10.5, 12.8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo gives the sculpture its first flick', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SpinToLogoResources.load);
    await tester.pumpWidget(portView(const SpinToLogoSplashDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    final f = _state(tester).frame;
    expect(f.t, closeTo(2, .03));
    expect(f.yaw, greaterThan(30));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag turns the sculpture, then the film comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SpinToLogoResources.load);
    await tester.pumpWidget(portView(const SpinToLogoSplashDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final gesture = await tester.startGesture(const Offset(120, 480));
    await tester.pump();
    for (var i = 1; i <= 20; i++) {
      await gesture.moveTo(
        Offset(120 + i * 10.0, 480),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = _state(tester);
    expect(state.controller.mode, SpinMode.manual);
    expect(state.frame.yaw, closeTo(190 * .45, .5));
    await gesture.up(timeStamp: const Duration(milliseconds: 330));
    await tester.pump();
    await _frames(tester, 1);
    expect(state.frame.yaw, greaterThan(90));
    expect(state.frame.t, closeTo(.5, .05));
    await _frames(tester, 4);
    expect(state.controller.mode, SpinMode.auto);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Skip completes the turn and plays the fold', (tester) async {
    await preparePort(tester, loadResources: SpinToLogoResources.load);
    await tester.pumpWidget(portView(const SpinToLogoSplashDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(const Offset(196.5, 788));
    await tester.pump();
    expect(_state(tester).controller.mode, SpinMode.story);
    await _frames(tester, 2);
    expect(_state(tester).frame.t, greaterThan(6.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the welcome screen', (tester) async {
    await preparePort(tester, loadResources: SpinToLogoResources.load);
    await tester.pumpWidget(
      portView(const SpinToLogoSplashDemo(), reduced: true),
    );
    await tester.pump();
    expect(_state(tester).frame.t, 10);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
