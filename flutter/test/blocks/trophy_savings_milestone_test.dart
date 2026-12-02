import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_savings_milestone/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_savings_milestone/motion.dart';
import 'package:native_cook_free_flutter/blocks/rewards/trophy_savings_milestone/trophy_savings_milestone.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TrophySavingsMilestoneState _state(WidgetTester tester) =>
    tester.state(find.byType(TrophySavingsMilestone));

// The design is 393 x 852 on the 393 x 852 test phone: design points are screen points.
const _trophy = Offset(196, 203);

void main() {
  test('the loop feeds the streamer, lets it go and is back at rest', () {
    expect(TsmMotion.loopPose(0), 0);
    expect(TsmMotion.loopPose(2), 1);
    expect(TsmMotion.loopPose(3.5), greaterThan(1));
    expect(TsmMotion.loopPose(4.9), 2);
    expect(TsmMotion.loopProgress(4.9), 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: TrophySavingsMilestoneResources.load,
    );
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TrophySavingsMilestone(previewTime: t),
      loop: TrophySavingsMilestone.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo feeds the paper within two seconds', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: TrophySavingsMilestoneResources.load,
    );
    await tester.pumpWidget(portView(const TrophySavingsMilestoneDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    final state = _state(tester);
    expect(state.motion.mode, TsmMode.loop);
    expect(state.progress, greaterThan(.9));
    expect(state.scene.contactStart, greaterThan(0));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap replays the celebration, a drag feeds the paper, the summary pauses the hero',
    (tester) async {
      await preparePort(
        tester,
        loadResources: TrophySavingsMilestoneResources.load,
      );
      await tester.pumpWidget(portView(const TrophySavingsMilestoneDemo()));
      await tester.pump();
      final state = _state(tester);
      await tester.tapAt(_trophy);
      await tester.pump();
      expect(state.motion.mode, TsmMode.event);
      await _frames(tester, .6);
      expect(state.progress, closeTo(1, .01));
      await _frames(tester, 3);
      expect(state.motion.mode, TsmMode.loop);

      final gesture = await tester.startGesture(_trophy);
      for (var i = 0; i < 14; i++) {
        await gesture.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.motion.mode, TsmMode.drag);
      expect(state.progress, greaterThan(.95));
      await gesture.up();
      await tester.pump();
      expect(state.motion.mode, TsmMode.event);
      await _frames(tester, 3);
      expect(state.motion.mode, TsmMode.loop);

      await tester.tapAt(const Offset(299, 762.5));
      await tester.pump();
      expect(state.sheet, 2);
      expect(state.motion.mode, TsmMode.paused);
      expect(find.text('Done'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pump();
      expect(state.sheet, 0);
      await _frames(tester, 3);
      expect(state.motion.mode, TsmMode.loop);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the rest; a tap only dims the trophy briefly',
    (tester) async {
      await preparePort(
        tester,
        loadResources: TrophySavingsMilestoneResources.load,
      );
      await tester.pumpWidget(
        portView(const TrophySavingsMilestoneDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_trophy);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      expect(_state(tester).trophyAlpha, closeTo(.88, .01));
      await _frames(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
