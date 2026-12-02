import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/lunar_walking_points/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/lunar_walking_points/lunar_walking_points.dart';

import '../support/port_support.dart';

const _loop = LunarWalkingPoints.loop;

LunarWalkingPointsState _state(WidgetTester tester) =>
    tester.state(find.byType(LunarWalkingPoints));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: LunarWalkingPointsResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LunarWalkingPoints(previewTime: t),
      loop: _loop,
      between: [2, 3.5, 5],
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo lifts the runner and swings the orbit', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LunarWalkingPointsResources.load);
    await tester.pumpWidget(portView(const LunarWalkingPointsDemo()));
    await tester.pump();
    expect(_state(tester).orbit.envelope, 0);
    await _frames(tester, 2);
    final o = _state(tester).orbit;
    expect(o.envelope, greaterThan(.1));
    expect(o.q, greaterThan(.005));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag swings the orbit, a tap picks a friend, a button opens the alert',
    (tester) async {
      await preparePort(
        tester,
        loadResources: LunarWalkingPointsResources.load,
      );
      await tester.pumpWidget(
        portView(const LunarWalkingPoints(autoPlay: false)),
      );
      await tester.pump();
      final s = _state(tester);
      final g = await tester.startGesture(const Offset(200, 560));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-6, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.orbit.q, lessThan(-.05));
      expect(s.orbit.q, greaterThanOrEqualTo(-.065));
      await g.up();
      await _frames(tester, 1.4);
      expect(s.orbit.q, 0);
      // Mika at (344, 405).
      await tester.tapAt(const Offset(344, 405));
      await _frames(tester, .4);
      expect(s.friend.value, 1);
      expect(s.displayedFriend, 1);
      // Leaderboard.
      await tester.tapAt(const Offset(282, 701));
      await tester.pump();
      expect(s.message, 'Your current rank is 34.');
      expect(find.text('Walking Activity'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pump();
      expect(s.message, isNull);
      await _frames(tester, 1.4);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: LunarWalkingPointsResources.load);
    await tester.pumpWidget(
      portView(const LunarWalkingPointsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => LunarWalkingPoints(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
