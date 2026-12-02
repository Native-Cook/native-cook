import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/jelly_googly_mascot/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/jelly_googly_mascot/jelly_googly_mascot.dart';
import 'package:native_cook_free_flutter/blocks/playground/jelly_googly_mascot/motion.dart';

import '../support/port_support.dart';

JellyGooglyMascotState _state(WidgetTester tester) =>
    tester.state(find.byType(JellyGooglyMascot));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the loop pokes at 1.6, 4.3 and 7 s and comes back to Lemon', () {
    final f = JgmFrame();
    JgmMotion.autoFrame(1, f);
    expect(f.poke.flavour, 0);
    JgmMotion.autoFrame(2, f);
    expect(f.poke.flavour, closeTo(1, 1e-9));
    expect(f.poke.squash.abs(), greaterThan(0));
    JgmMotion.autoFrame(5, f);
    expect(f.poke.flavour, closeTo(2, 1e-9));
    JgmMotion.autoFrame(7.5, f);
    expect(f.poke.flavour, closeTo(0, 1e-9));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => JellyGooglyMascot(previewTime: t),
      loop: JgmMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag is watched, a tap pokes, 2 s later the loop resumes',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const JellyGooglyMascotDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first poke at 1.6 s: Blueberry
      expect(_state(tester).frame.poke.flavour, closeTo(1, .01));
      expect(await framePixels(tester), isNot(equals(first)));

      // A drag to the lower left: the jelly leans there and stops following the ghost.
      final g = await tester.startGesture(const Offset(200, 430));
      for (var i = 1; i <= 10; i++) {
        await g.moveTo(Offset(200 - 12.0 * i, 430 + 20.0 * i));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _play(tester, .5);
      final s = _state(tester);
      expect(s.frame.manual, isTrue);
      expect(s.frame.targetX, closeTo(80 - 196.5, .01));
      expect(s.frame.targetY, closeTo(630 - 426, .01));
      expect(s.frame.pupilsX, lessThan(-60));
      await g.up();

      // A tap pokes: next flavour, a squash.
      await tester.tapAt(const Offset(196, 400));
      await _play(tester, .4);
      expect(s.frame.poke.flavour, closeTo(2, .01));

      // 2 s of quiet + 0.6 s of blending, then the loop has the controls again.
      await _play(tester, 2.8);
      expect(s.frame.manual, isFalse);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the rest frame, no ticker', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const JellyGooglyMascotDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).frame.poke.flavour, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
