import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/sketch_coffee_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/sketch_coffee_splash/motion.dart';
import 'package:native_cook_free_flutter/blocks/splash/sketch_coffee_splash/sketch_coffee_splash.dart';

import '../support/port_support.dart';

typedef _S = SketchCoffeeMotion;

SketchCoffeeSplashState _state(WidgetTester tester) =>
    tester.state<SketchCoffeeSplashState>(find.byType(SketchCoffeeSplash));

void main() {
  testWidgets('the demo plays by itself: the welcome leaves', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SketchCoffeeSplashDemo()));
    await tester.pump();
    final state = _state(tester);
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(state.time, closeTo(2, .01)); // past the exit at 1.2 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every beat paints', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SketchCoffeeSplash(previewTime: t),
      loop: _S.loop,
      between: [1.5, 2.6, 4.2, 6.9, 7.6],
    );
  });

  testWidgets(
    'a tap plays the loader, a stir pushes the percentage, a tap skips back',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const SketchCoffeeSplash(autoPlay: false)),
      );
      await tester.pump();
      final state = _state(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.time, 0);
      await tester.tapAt(const Offset(200, 300));
      await tester.pump();
      expect(state.time, closeTo(_S.exitAt, .02));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final before = state.time; // about 3.2 s: the spoon stirs
      expect(before, greaterThan(_S.scrubFrom));
      // Drag a quarter turn clockwise round the cup.
      const centre = Offset(196.5, 426);
      final gesture = await tester.startGesture(centre + const Offset(60, 0));
      await tester.pump();
      for (var i = 1; i <= 10; i++) {
        final a = i * math.pi / 20;
        await gesture.moveTo(
          centre + Offset(60 * math.cos(a), 60 * math.sin(a)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      final held = state.time;
      expect(held, greaterThan(before));
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.time, held); // held while the finger stirs
      await gesture.up();
      await tester.pump();
      await tester.tapAt(const Offset(200, 300));
      await tester.pump();
      expect(state.time, closeTo(_S.skipTo, .02));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion shows the welcome still', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SketchCoffeeSplashDemo(), reduced: true),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
