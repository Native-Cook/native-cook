import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/pull_cord_light/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/pull_cord_light/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/pull_cord_light/pull_cord_light.dart';

import '../support/port_support.dart';

PullCordLightEngine _engine(WidgetTester tester) =>
    (tester.state(find.byType(PullCordLight)) as dynamic).engine
        as PullCordLightEngine;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// Where the bead hangs at rest on the 393 x 852 phone.
const _bead = Offset(393 / 2 + 26, -24 + 852 * .27 + 86 + 190);

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PullCordLightResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PullCordLight(previewTime: t),
      loop: PullCordLight.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the first pull switches the light on', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PullCordLightResources.load);
    await tester.pumpWidget(portView(const PullCordLightDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    final e = _engine(tester);
    expect(e.on, isTrue);
    expect(e.glow, greaterThan(.3));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a pull on the bead switches the light; the lamp can be swung', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PullCordLightResources.load);
    final toggles = <bool>[];
    await tester.pumpWidget(portView(PullCordLight(onToggle: toggles.add)));
    await tester.pump();
    await _play(tester, .2);
    final e = _engine(tester);
    expect(e.on, isFalse);
    final g = await tester.startGesture(_bead);
    await _play(tester, .1);
    expect(e.grabbed, greaterThan(0));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 11));
      await _play(tester, .05);
    }
    expect(e.armed, isTrue);
    await g.up();
    await _play(tester, .5);
    expect(e.on, isTrue);
    expect(toggles, [true]);

    // The lamp: grab the shade and push it sideways.
    final shade = Offset(393 / 2, -24 + 852 * .27 + 40);
    final l = await tester.startGesture(shade);
    await _play(tester, .05);
    expect(e.lampHeld, isTrue);
    for (var i = 0; i < 8; i++) {
      await l.moveBy(const Offset(-12, 0));
      await _play(tester, .05);
    }
    expect(e.angle, greaterThan(.05));
    await l.up();
    await _play(tester, .3);
    expect(e.lampHeld, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion: the dark room rests; the action switches the light',
    (tester) async {
      await preparePort(tester, loadResources: PullCordLightResources.load);
      await tester.pumpWidget(
        portView(const PullCordLightDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final semantics = tester.ensureSemantics();
      tester.semantics.tap(
        find.semantics.byLabel(
          'Pendant lamp. Pull the cord to switch the light.',
        ),
      );
      await _play(tester, 3);
      expect(_engine(tester).on, isTrue);
      expect(_engine(tester).glow, closeTo(1, .01));
      await _play(tester, 1.5); // the 4 s hold after a touch runs out
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
