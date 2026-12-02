import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/zen_sand_garden/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/zen_sand_garden/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/zen_sand_garden/zen_sand_garden.dart';

import '../support/port_support.dart';

ZenSandGardenState _state(WidgetTester tester) =>
    tester.state(find.byType(ZenSandGarden));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('the shader loads', (tester) async {
    await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(
        'lib/blocks/playground/zen_sand_garden/zen_sand_light.frag',
      ),
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ZenSandGardenResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ZenSandGarden(previewTime: t),
      loop: ZenSandGarden.loop,
      between: [4.5, 9, 13.5],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays the spiral; a drag rakes, a tap rings a stone, two fingers sweep',
    (tester) async {
      await preparePort(tester, loadResources: ZenSandGardenResources.load);
      await tester.pumpWidget(portView(const ZenSandGardenDemo()));
      await tester.pump();
      await _play(tester, 2); // the spiral started at 0.8 s
      final s = _state(tester);
      final e = s.engine;
      expect(e.autoFinger, isTrue);
      expect(e.rakeAlpha, greaterThan(.9));
      expect(e.clock, closeTo(2, .05));

      // A drag takes the rake over.
      final g = await tester.startGesture(const Offset(80, 120));
      for (var i = 1; i <= 20; i++) {
        await g.moveBy(const Offset(10, 2));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(e.panning, isTrue);
      expect(e.autoFinger, isFalse);
      expect(e.head.dx, greaterThan(200));
      await g.up();
      await tester.pump();
      expect(e.fingerDown, isFalse);
      expect(e.hold, greaterThan(3.9));

      // A tap on the big stone rings it.
      final stone = ZsgMetrics.stones[0].centre(portScreen);
      await tester.tapAt(stone);
      await tester.pump();
      expect(e.ripples[0], greaterThanOrEqualTo(0));
      await _play(tester, 1.5);
      expect(e.ripples[0], lessThan(0));

      // Two fingers swiping up sweep the sand upwards.
      final a = await tester.startGesture(const Offset(150, 600));
      final b = await tester.startGesture(const Offset(250, 600));
      for (var i = 1; i <= 6; i++) {
        await a.moveBy(const Offset(0, -10));
        await b.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(e.sweepDir, 2);
      await a.up();
      await b.up();
      await _play(tester, 3);
      expect(e.sweepDir, 0);

      // The script picks up 4 s after the last touch.
      await _play(tester, 3);
      expect(e.hold, lessThanOrEqualTo(0));
      expect(e.clock, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: level sand, the frame still', (tester) async {
    await preparePort(tester, loadResources: ZenSandGardenResources.load);
    await tester.pumpWidget(portView(const ZenSandGardenDemo(), reduced: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).engine.rakeAlpha, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
