import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/kinetic_stats_story/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/kinetic_stats_story/kinetic_stats_story.dart';
import 'package:native_cook_free_flutter/blocks/text/kinetic_stats_story/motion.dart';

import '../support/port_support.dart';

KineticStatsStoryState _state(WidgetTester tester) =>
    tester.state(find.byType(KineticStatsStory));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('timeline numbers', () {
    expect(KineticStatsStoryMotion.grouped(1284), '1,284');
    expect(KineticStatsStoryMotion.cardAt(0), 0);
    expect(KineticStatsStoryMotion.cardAt(3), 1);
    expect(KineticStatsStoryMotion.cardAt(9.5), 0);
    final (a, b, c) = KineticStatsStoryMotion.meshWeights(9.95);
    expect((a, b, c), (1.0, 0.0, 0.0));
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => KineticStatsStory(previewTime: t),
      loop: KineticStatsStoryMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo leaves the cover for the first card', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KineticStatsStoryDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final t = _state(tester).storyTime;
    expect(t, closeTo(2, .03));
    expect(KineticStatsStoryMotion.cardAt(t), 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('taps step between cards and holding pauses', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KineticStatsStoryDemo()));
    await tester.pump();
    await _frames(tester, 12);
    final state = _state(tester);
    await tester.tapAt(const Offset(300, 400));
    await tester.pump();
    expect(state.storyTime, closeTo(1.55, .02));
    await tester.tapAt(const Offset(300, 400));
    await tester.pump();
    expect(state.storyTime, closeTo(4.95, .02));
    await tester.tapAt(const Offset(40, 400));
    await tester.pump();
    expect(state.storyTime, closeTo(1.55, .02));
    final gesture = await tester.startGesture(const Offset(200, 400));
    await tester.pump();
    final held = state.storyTime;
    await _frames(tester, 40);
    expect(state.storyTime, held);
    await gesture.up();
    await _frames(tester, 30);
    expect(state.storyTime, closeTo(held + .5, .03));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds a card and cross-fades on a tap', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const KineticStatsStoryDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = _state(tester);
    await tester.tapAt(const Offset(300, 400));
    await tester.pump();
    expect(state.still, 1);
    await _frames(tester, 30);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
