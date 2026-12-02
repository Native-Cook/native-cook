import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sky_time_scrub/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sky_time_scrub/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sky_time_scrub/sky_time_scrub.dart';

import '../support/port_support.dart';

SkyTimeScrubState _state(WidgetTester tester) =>
    tester.state(find.byType(SkyTimeScrub));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the film goes to sunset, dusk, night and back to now', () {
    final timeline = SkyTimeline(day: SkyDay());
    final pose = SkyPose();
    timeline.sample(0, pose);
    expect(pose.minutes, SkyMotion.rest);
    timeline.sample(2, pose);
    expect(pose.minutes, 1098);
    expect(pose.held, closeTo(1, 1e-9));
    timeline.sample(9.99, pose);
    expect(pose.held, 0);
  });

  testWidgets('the block loads its own sky shader (the sky, sun and ruler)', (
    tester,
  ) async {
    await preparePort(tester);
    expect(SkyTimeScrubResources.started, isFalse);
    await tester.pumpWidget(portView(const SkyTimeScrubDemo()));
    expect(SkyTimeScrubResources.started, isTrue);
    await tester.runAsync(SkyTimeScrubResources.load);
    expect(SkyTimeScrubResources.ready, isTrue);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SkyTimeScrubResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SkyTimeScrub(previewTime: t),
      loop: SkyTimeScrub.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a hold and slide scrubs the day; 2 s later it returns to now',
    (tester) async {
      await preparePort(tester, loadResources: SkyTimeScrubResources.load);
      await tester.pumpWidget(portView(const SkyTimeScrubDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the lens inflates and the day runs on to sunset
      expect(_state(tester).driver.pose.minutes, closeTo(1098, 1e-6));
      expect(_state(tester).driver.pose.held, greaterThan(.9));
      expect(await framePixels(tester), isNot(equals(first)));

      final l = _state(tester).layout!;
      final g = await tester.startGesture(Offset(200, l.rulerY));
      await _play(tester, .4); // a long press inflates the lens
      expect(_state(tester).driver.pose.held, greaterThan(.5));
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(-10, 0),
          timeStamp: Duration(milliseconds: 400 + 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      // Dragging left by 100 pt moves the day on by 100 / s * 2.5 minutes.
      expect(
        _state(tester).driver.pose.minutes,
        closeTo(1098 + 100 / l.s * 2.5, 1),
      );
      await g.up(timeStamp: const Duration(milliseconds: 800));
      await _play(tester, 3.2);
      expect(_state(tester).driver.mode, 0);
      expect(_state(tester).driver.pose.minutes, closeTo(SkyMotion.rest, 1e-6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'the grid control opens the solar times; Reduce Motion holds the rest frame',
    (tester) async {
      await preparePort(tester, loadResources: SkyTimeScrubResources.load);
      await tester.pumpWidget(
        portView(const SkyTimeScrubDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final rect = SkyControls(_state(tester).layout!).rect(2);
      await tester.tapAt(rect.center);
      await tester.pump();
      expect(_state(tester).scheduleOpen, isTrue);
      await tester.pump(const Duration(milliseconds: 100));
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
