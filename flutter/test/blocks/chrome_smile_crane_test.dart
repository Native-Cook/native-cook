import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/chrome_smile_crane/chrome_smile_crane.dart';
import 'package:native_cook_free_flutter/blocks/playground/chrome_smile_crane/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/chrome_smile_crane/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/chrome_smile_crane/scene.dart';

import '../support/port_support.dart';

CraneFrame _frame(WidgetTester tester) =>
    ((tester.widget(find.byType(CustomPaint).last) as CustomPaint).painter!
            as ChromeSmileCranePainter)
        .frame;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ChromeSmileCraneResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ChromeSmileCrane(previewTime: t),
      loop: ChromeSmileCrane.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the claw rides left towards the smile', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ChromeSmileCraneResources.load);
    await tester.pumpWidget(portView(const ChromeSmileCraneDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    expect(_frame(tester).t, closeTo(2, .05));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap jumps to the catch; a drag steers the claw', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ChromeSmileCraneResources.load);
    await tester.pumpWidget(portView(const ChromeSmileCraneDemo()));
    await tester.pump();
    await _play(tester, .5);
    await tester.tapAt(const Offset(200, 400));
    await _play(tester, .1);
    expect(_frame(tester).t, closeTo(3.8, .01));

    final g = await tester.startGesture(const Offset(200, 400));
    await _play(tester, .05);
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(-15, 0));
      await _play(tester, .05);
    }
    final f = _frame(tester);
    expect(f.touching, isTrue);
    expect(f.tx, closeTo(110, 2));
    expect(f.t, closeTo(3.8 - 90 / 90, .01));
    await g.up();
    await _play(tester, 2.5); // coast, ease back, then the loop restarts
    expect(_frame(tester).touching, isFalse);
    expect(_frame(tester).t, lessThan(.3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first frame', (tester) async {
    await preparePort(tester, loadResources: ChromeSmileCraneResources.load);
    await tester.pumpWidget(
      portView(const ChromeSmileCraneDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => ChromeSmileCrane(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
