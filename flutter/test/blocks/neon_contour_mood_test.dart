import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/neon_contour_mood/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/neon_contour_mood/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/neon_contour_mood/neon_contour_mood.dart';

import '../support/port_support.dart';

NeonContourMoodState _state(WidgetTester tester) =>
    tester.state(find.byType(NeonContourMood));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// The centre of slider stop [k] (0 PANIC ... 6 MANIA).
Offset _stop(WidgetTester tester, int k) {
  final l = _state(tester).layout!;
  return Offset(
    l.firstX + k / 6 * (l.lastX - l.firstX),
    l.sliderY + l.sliderHeight / 2,
  );
}

void main() {
  test('the film glides FEAR -> CALM -> MANIA and back to FEAR', () {
    final look = NeonContourMoodLook();
    for (final (t, mood) in const [
      (0.0, 1.0),
      (2.2, 2.7),
      (4.2, 6.0),
      (7.5, 1.0),
    ]) {
      NeonContourMoodMotion.timeline(t, look);
      expect(look.mood, closeTo(mood, 1e-6), reason: 't = $t');
    }
    expect(NeonContourMoodMotion.crossedBy(2), 2);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NeonContourMoodShaders.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NeonContourMood(previewTime: t),
      loop: NeonContourMood.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays on its own; a drag on the slider picks a mood; 2 s later the film restarts',
    (tester) async {
      await preparePort(tester, loadResources: NeonContourMoodShaders.load);
      await tester.pumpWidget(portView(const NeonContourMoodDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      expect(_state(tester).shownIndex, 1); // FEAR
      await _play(tester, 2); // the first beat: the thumb glides to CALM
      expect(_state(tester).shownIndex, 3);
      expect(await framePixels(tester), isNot(equals(first)));

      // The thumb is at 2.7; drag it 2.3 stops to the right: GREED.
      final from = _stop(tester, 3);
      final s = _state(tester).layout!.scale;
      final g = await tester.startGesture(from);
      await tester.pump();
      expect(_state(tester).driver.playing, isFalse);
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          Offset(10.35 * s, 0),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      // Rest on the stop before letting go, so the release carries no fling.
      await g.moveBy(Offset.zero, timeStamp: const Duration(milliseconds: 700));
      await tester.pump(const Duration(milliseconds: 300));
      await g.up(timeStamp: const Duration(milliseconds: 720));
      await _play(tester, 1.2);
      expect(_state(tester).shownIndex, 5); // GREED
      // Quiet for 2 s: it eases back to FEAR and the film plays again.
      await _play(tester, 2.5);
      expect(_state(tester).shownIndex, 1);
      expect(_state(tester).driver.playing, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no film, a tap on a stop picks it at once, the ticker sleeps',
    (tester) async {
      await preparePort(tester, loadResources: NeonContourMoodShaders.load);
      await tester.pumpWidget(
        portView(const NeonContourMoodDemo(), reduced: true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      expect(_state(tester).shownIndex, 1);

      await tester.tapAt(_stop(tester, 5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(_state(tester).shownIndex, 5);
      expect(await framePixels(tester), isNot(equals(rest)));
      // 2 s later it is FEAR again, then nothing moves.
      await _play(tester, 2.5);
      expect(_state(tester).shownIndex, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
