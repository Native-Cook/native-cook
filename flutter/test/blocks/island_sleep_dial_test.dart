import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/island_sleep_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/island_sleep_dial/island_sleep_dial.dart';

import '../support/port_support.dart';

IslandSleepDialState _state(WidgetTester tester) =>
    tester.state(find.byType(IslandSleepDial));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test(
    'the script sweeps 6 h to 9 h, back to 8 h with clouds, and rests on 6 h',
    () {
      for (final (t, hours) in const [
        (0.0, 6.0),
        (3.2, 9.0),
        (6.0, 8.0),
        (8.95, 6.0),
      ]) {
        expect(
          IslandSleepDialMotion.hoursAt(t),
          closeTo(hours, .001),
          reason: 't = $t',
        );
      }
      expect(IslandSleepDialMotion.cloudAt(6.8), 1);
      expect(IslandSleepDialMotion.duration(7.75), '7h 45m');
      expect(IslandSleepDialMotion.wake(7.75), '6:45 AM');
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => IslandSleepDial(previewTime: t),
      loop: IslandSleepDial.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; dragging the moon sets the length; Set alarm brings the clouds',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const IslandSleepDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2.1); // the first beat: the moon has swept past 7 h
      expect(_state(tester).hours, greaterThan(7));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 1.1); // 9 h
      final st = _state(tester);
      expect(st.hours, 9);

      // Drag the moon back a quarter turn: 6 h (the first move only picks it up).
      Offset at(double hours) {
        final a = -math.pi / 2 + hours / 12 * math.pi * 2;
        return Offset(st.cx + math.cos(a) * st.r, st.cy + math.sin(a) * st.r);
      }

      final g = await tester.startGesture(at(9));
      await tester.pump();
      for (var k = 1; k <= 13; k++) {
        await g.moveTo(at(9 - k * .25));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(st.hours, 6);
      expect(st.dragK, greaterThan(.5));
      await g.up();
      await _play(tester, 1);
      expect(st.hours, 6);

      await tester.tapAt(Offset(st.cx, st.buttonY));
      await _play(tester, 1);
      expect(st.cloud, greaterThan(.9));
      await _play(
        tester,
        4,
      ); // clouds gone, 3.5 s idle at 6 h: the loop runs again
      expect(st.hours, greaterThan(6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no script; the semantic adjust still steps a quarter hour',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const IslandSleepDialDemo(), reduced: true),
      );
      await _play(tester, 3);
      final st = _state(tester);
      expect(st.hours, 6);
      st.adjust(-.25);
      await _play(tester, .2);
      expect(st.hours, 5.75);
      for (var i = 0; i < 4; i++) {
        st.adjust(-.25);
      }
      await _play(tester, .5);
      expect(st.hours, 4.75);
      expect(
        tester.hasRunningAnimations,
        isFalse,
      ); // nothing moves below 5 h, as in the source
      await tester.pumpWidget(const SizedBox());
    },
  );
}
