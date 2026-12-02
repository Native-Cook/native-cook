import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/floating_letters_stir/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/floating_letters_stir/floating_letters_stir.dart';

import '../support/port_support.dart';

FloatingLettersStirState _state(WidgetTester tester) =>
    tester.state(find.byType(FloatingLettersStir));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// How far the furthest letter is from home (pt).
double _spread(FloatingLettersStirState s) => s.model.poses.fold(
  0.0,
  (a, p) => math.max(a, math.sqrt(p.dx * p.dx + p.dy * p.dy)),
);

void main() {
  testWidgets('paints every beat of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FloatingLettersStirResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FloatingLettersStir(previewTime: t),
      loop: FloatingLettersStir.loop,
      between: const [1, 3, 5, 7],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a stir takes over and the letters settle back into the loop',
    (tester) async {
      await preparePort(
        tester,
        loadResources: FloatingLettersStirResources.load,
      );
      await tester.pumpWidget(portView(const FloatingLettersStirDemo()));
      await tester.pump();
      final s = _state(tester);
      expect(_spread(s), lessThan(3));
      await _play(
        tester,
        1.5,
      ); // the ghost finger is on the water and the stir has begun
      expect(s.model.ghost[2], 1);
      expect(s.model.rips.where((v) => v > 0), isNotEmpty);
      await _play(tester, 1.5);
      expect(_spread(s), greaterThan(10));
      expect(s.model.rips.where((v) => v > 0), isNotEmpty);

      // A finger drags across the phrase.
      final l = s.layout!;
      final g = await tester.createGesture();
      await g.down(
        Offset(40, l.geo.cy),
        timeStamp: const Duration(milliseconds: 1),
      );
      await tester.pump();
      expect(s.model.touching, isTrue);
      for (var i = 1; i <= 20; i++) {
        await g.moveTo(
          Offset(40 + 15.0 * i, l.geo.cy + 5.0 * i),
          timeStamp: Duration(milliseconds: 1 + 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.model.touch[2], greaterThan(.5));
      await g.up();
      await _play(tester, .5);
      expect(s.model.touching, isTrue);
      expect(_spread(s), greaterThan(15));
      await _play(tester, 5); // 2 s quiet, the spring home, the last ring dies
      expect(s.model.touching, isFalse);
      expect(_spread(s), lessThan(5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the phrase rests, the water is still and touch does nothing',
    (tester) async {
      await preparePort(
        tester,
        loadResources: FloatingLettersStirResources.load,
      );
      await tester.pumpWidget(
        portView(const FloatingLettersStirDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.dragFrom(const Offset(60, 330), const Offset(250, 60));
      await tester.pump(const Duration(seconds: 1));
      expect(_state(tester).model.touching, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
