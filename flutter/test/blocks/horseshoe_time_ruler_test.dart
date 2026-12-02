import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/horseshoe_time_ruler/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/horseshoe_time_ruler/horseshoe_time_ruler.dart';

import '../support/port_support.dart';

HorseshoeTimeRulerState _state(WidgetTester tester) =>
    tester.state(find.byType(HorseshoeTimeRuler));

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
      widgetAt: (t) => HorseshoeTimeRuler(previewTime: t),
      loop: HorseshoeTimeRuler.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag travels the day, a tap jumps to the afternoon; 2.4 s later the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const HorseshoeTimeRulerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the day has started sliding round the bend
      expect(_state(tester).travel, greaterThan(50));
      expect(await framePixels(tester), isNot(equals(first)));

      final g = await tester.startGesture(const Offset(196, 400));
      await tester.pump();
      final at = _state(tester).time;
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, -9));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_state(tester).time, closeTo(at + 1, .05));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await tester.pump();
      await tester.tapAt(const Offset(196, 400));
      await tester.pump();
      expect(_state(tester).time, closeTo(3.8, .01));
      await _play(tester, 2.2);
      expect(_state(tester).time, lessThan(3.8));
      await _play(tester, .4);
      expect(_state(tester).time, lessThan(.3));
      await _play(tester, 2);
      expect(_state(tester).travel, greaterThan(50));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: a still afternoon', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const HorseshoeTimeRulerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).time, 3.8);
    await tester.pumpWidget(const SizedBox());
  });
}
