import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/stamp_diary_calendar/controller.dart';
import 'package:native_cook_free_flutter/blocks/pickers/stamp_diary_calendar/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/stamp_diary_calendar/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/stamp_diary_calendar/stamp_diary_calendar.dart';

import '../support/port_support.dart';

typedef M = StampMotion;

StampDiaryCalendarState _state(WidgetTester tester) =>
    tester.state(find.byType(StampDiaryCalendar));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// The screen point of a reference point (393 pt wide, 62 pt top inset).
Offset _screen(double x, double y) {
  const s = 393 / 402;
  return Offset(x * s, 62 - 62 * s + y * s);
}

void main() {
  test(
    'May 2026 starts on a Friday; the story rests at both ends and lands on its twin',
    () {
      expect(M.firstWeekday(M.may2026), 5);
      expect(
        M.dayAt(M.cellX(12, M.may2026), M.cellY(12, M.may2026), M.may2026),
        12,
      );
      final release = StampCurl(), pose = StampPose();
      M.detachCurl(3, release);
      M.storyPose(3, 0, release, pose);
      expect(pose.active, 0);
      M.storyPose(3, 1.5, release, pose);
      expect(pose.lift, greaterThan(1.5));
      expect(pose.curl.r, greaterThan(0));
      M.storyPose(3, 4, release, pose);
      final q = M.landingQuad(3);
      expect(pose.cx, closeTo(q.x + q.w / 2, 1e-9));
      expect(pose.inkOn, 1);
      M.storyPose(3, M.loop - .01, release, pose);
      expect(pose.active, 0);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: StampDiaryCalendarResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => StampDiaryCalendar(previewTime: t),
      loop: StampDiaryCalendar.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a tap sends the landed stamp home; a drag peels May 9 off',
    (tester) async {
      await preparePort(
        tester,
        loadResources: StampDiaryCalendarResources.load,
      );
      await tester.pumpWidget(portView(const StampDiaryCalendarDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 1.6); // the first beat: May 12 peels off its cell
      final c = _state(tester).controller;
      expect(c.mode, StampMode.auto);
      expect(c.pose.active, 1);
      expect(c.pose.lift, greaterThan(1.3));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 2); // landed, postmarked
      expect(c.pose.inkOn, 1);

      await tester.tapAt(const Offset(200, 300));
      await _play(tester, .1);
      expect(c.mode, StampMode.story);
      expect(c.rate, M.returnRate);
      await _play(tester, 2);
      expect(c.mode, StampMode.idle);
      expect(c.pose.active, 0);

      final cell = _screen(M.cellX(9, M.may2026), M.cellY(9, M.may2026));
      final g = await tester.startGesture(cell);
      await tester.pump(const Duration(milliseconds: 50));
      expect(c.mode, StampMode.finger);
      expect(c.memory, 1);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-3, -3));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(c.pose.curl.r, greaterThan(0));
      await g.up();
      await _play(tester, .2);
      expect(c.mode, StampMode.story);
      await _play(tester, 3);
      expect(c.pose.inkOn, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the pin; a tap fades the stamp in on its spot',
    (tester) async {
      await preparePort(
        tester,
        loadResources: StampDiaryCalendarResources.load,
      );
      await tester.pumpWidget(
        portView(const StampDiaryCalendarDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(
        _screen(M.cellX(12, M.may2026), M.cellY(12, M.may2026)),
      );
      await _play(tester, .4);
      final c = _state(tester).controller;
      expect(c.mode, StampMode.quiet);
      expect(c.pose.opacity, 1);
      expect(c.pose.active, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
