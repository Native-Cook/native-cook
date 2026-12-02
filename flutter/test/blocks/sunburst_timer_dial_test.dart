import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sunburst_timer_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sunburst_timer_dial/sunburst_timer_dial.dart';

import '../support/port_support.dart';

SunburstTimerDialState _state(WidgetTester tester) =>
    tester.state(find.byType(SunburstTimerDial));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SunburstTimerDial(autoPlay: true, previewTime: t),
      loop: SunburstTimerDial.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'sweeps untouched; a drag sets the angle under the finger; the loop comes back',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const SunburstTimerDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first sweep: 0 -> 15, rays lit clockwise
      final s = _state(tester);
      expect(s.shown, closeTo(15, .01));
      expect(s.count, greaterThan(7));
      expect(await framePixels(tester), isNot(equals(first)));

      final centre = tester.getCenter(
        find.descendant(
          of: find.byType(SunburstTimerDial),
          matching: find.byType(CustomPaint),
        ),
      );
      final g = await tester.startGesture(
        centre + const Offset(0, 100),
      ); // 6 o'clock: 30
      await _play(tester, .5);
      expect(s.shown, closeTo(30, .01));
      await g.moveTo(centre + const Offset(-100, 0)); // 9 o'clock: 45
      await _play(tester, .3);
      expect(s.shown, closeTo(45, .01));
      await g.up();
      await _play(tester, 1.5);
      expect(s.shown, closeTo(45, .01));
      expect(s.loopStart, isNull);
      await _play(
        tester,
        1.2,
      ); // 2 s after the release it sweeps back to 0 and plays again
      expect(s.loopStart, isNotNull);
      expect(s.shown, closeTo(0, .01));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the first value', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SunburstTimerDialDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
