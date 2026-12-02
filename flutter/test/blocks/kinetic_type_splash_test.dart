import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/kinetic_type_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/kinetic_type_splash/kinetic_type_splash.dart';
import 'package:native_cook_free_flutter/blocks/splash/kinetic_type_splash/scene.dart';

import '../support/port_support.dart';

KineticTypeSplashState _state(WidgetTester tester) =>
    tester.state(find.byType(KineticTypeSplash));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: KineticTypeSplashResources.load);
    Widget at(double t) => KineticTypeSplash(previewTime: t);
    // The loop starts on the bare background, so the check is written out.
    await pumpAt(tester, at, 0);
    final first = await framePixels(tester);
    for (final t in [1.0, 2.6, 3.5, 4.6, 5.4, 7.0, 8.4, 8.8]) {
      await pumpAt(tester, at, t);
      expect(await framePixels(tester), isNot(equals(first)), reason: 't = $t');
    }
    await pumpAt(tester, at, KineticTypeSplash.loop);
    expect(await framePixels(tester), equals(first));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the lines in', (tester) async {
    await preparePort(tester, loadResources: KineticTypeSplashResources.load);
    await tester.pumpWidget(portView(const KineticTypeSplashDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.loopTime, closeTo(2, .03));
    expect(state.engine.intro.value, greaterThan(1.5));
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 30); // past the first roll at 2.2 s
    expect(state.engine.reel, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('taps skip ahead, a drag rolls the reel, then the script resumes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: KineticTypeSplashResources.load);
    await tester.pumpWidget(portView(const KineticTypeSplashDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    final e = state.engine;
    await tester.tapAt(const Offset(196, 400)); // finishes the intro at once
    await _frames(tester, 20);
    expect(e.intro.value, closeTo(1.535, .001));
    expect(e.hold, greaterThan(3));
    // A drag up by one window rolls to the next word.
    final gesture = await tester.startGesture(const Offset(196, 500));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump();
    await gesture.moveBy(Offset(0, -e.windowHeight + 10));
    await tester.pump();
    expect(e.dragging, isTrue);
    expect(e.reel, closeTo(1, .01));
    await gesture.up();
    await tester.pump();
    expect(e.reel, 1);
    expect(e.dragging, isFalse);
    // The hold keeps the script parked, then it picks up after the lines' entrance.
    await _frames(tester, 60);
    expect(e.clock, closeTo(.5, .05));
    await _frames(tester, 240);
    expect(e.hold, lessThanOrEqualTo(0));
    expect(e.clock, greaterThan(1.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion fades the first word in and holds it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: KineticTypeSplashResources.load);
    await tester.pumpWidget(
      portView(const KineticTypeSplashDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 150);
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).engine.reel, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
