import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sleep_range_scale/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sleep_range_scale/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/sleep_range_scale/sleep_range_scale.dart';

import '../support/port_support.dart';

SleepRangeScaleState _state(WidgetTester tester) =>
    tester.state(find.byType(SleepRangeScale));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The sheet's top-left corner in the demo: 340 × 384 centred in a 460 pt box in the safe area.
const _card = Offset(
  (393 - 340) / 2,
  62 + (852 - 62 - 34 - 460) / 2 + (460 - 384) / 2,
);
double _x(num hour) =>
    _card.dx + SleepMetrics.scaleLeft + hour * SleepMetrics.pitch;
const _scaleY = 248.0 + SleepMetrics.tickY + 10;

void main() {
  test('the script ends where it began', () {
    final m = SleepModel(firstSleep: 3, firstWake: 11, use24: false)
      ..replay(0, 8.999);
    expect((m.sleep, m.wake, m.is24), (3, 11, false));
    expect(m.sleepAt.value(8.999), closeTo(3, 1e-3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ColoredBox(
        color: const Color(0xFFCFCDD8),
        child: SleepRangeScale(previewTime: t),
      ),
      loop: SleepRangeScale.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag moves the sleep handle; 2.8 s later the film starts over',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const SleepRangeScaleDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the wake handle comes in two hours
      expect(_state(tester).model.wake, 9);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(
        tester,
        1.2,
      ); // past the second beat: the sleep handle moved to 5
      expect(_state(tester).model.sleep, 5);

      final g = await tester.startGesture(Offset(_x(5), _scaleY));
      await tester.pump();
      expect(_state(tester).film, isFalse);
      expect(_state(tester).model.held, SleepPart.sleep);
      for (var i = 1; i <= 4; i++) {
        await g.moveBy(const Offset(-SleepMetrics.pitch / 2, 0));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await g.up();
      await _play(tester, .5);
      expect(_state(tester).model.sleep, 3);

      await tester.tapAt(_card + const Offset(72, SleepMetrics.footerY));
      await _play(tester, .5);
      expect(_state(tester).model.is24, isTrue);
      await _play(
        tester,
        2.5,
      ); // 2 s wait, back to the first times and 12 h, 0.8 s to settle
      expect(_state(tester).film, isTrue);
      expect(_state(tester).model.is24, isFalse);
      expect((_state(tester).model.sleep, _state(tester).model.wake), (3, 11));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no film, a tap moves the nearer handle at once', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SleepRangeScaleDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(Offset(_x(13), _scaleY));
    await tester.pump();
    expect(_state(tester).model.wake, 13);
    await _play(tester, .2);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
