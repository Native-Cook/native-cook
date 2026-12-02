import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tape_measure_picker/art.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tape_measure_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tape_measure_picker/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tape_measure_picker/tape_measure_picker.dart';

import '../support/port_support.dart';

TapeMeasurePickerState _state(WidgetTester tester) =>
    tester.state(find.byType(TapeMeasurePicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the script rests at 178 cm at both ends and reaches 192', () {
    expect(TapeMotion.loopValue(0), 178);
    expect(TapeMotion.loopValue(3.6), closeTo(192, .3));
    expect(TapeMotion.loopValue(7.99), 178);
    expect(TapeMotion.unband(TapeMotion.band(236)), closeTo(236, 1e-9));
    expect(TapeMotion.feetInches(178), '5 ft 10 in');
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TapeMeasurePicker(autoPlay: true, previewTime: t),
      loop: TapeMeasurePicker.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag left reels the tape in and snaps to a centimetre; 178 comes back',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const TapeMeasurePickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the tape is pulled out past 185
      final e = _state(tester).engine;
      expect(e.value, greaterThan(185));
      expect(e.amp, greaterThan(.5));
      expect(await framePixels(tester), isNot(equals(first)));

      final g = TapeGeo(393, 852);
      final gesture = await tester.createGesture();
      await gesture.down(
        Offset(300, g.tapeY),
        timeStamp: const Duration(milliseconds: 100),
      );
      await tester.pump(const Duration(microseconds: 16667));
      final from = e.value;
      for (var i = 1; i <= 30; i++) {
        await gesture.moveTo(
          Offset(300 - i * 4.0, g.tapeY),
          timeStamp: Duration(milliseconds: 16 * i + 100),
        );
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(e.value, closeTo(from - 6, .01));
      // The release aims at the centimetre the drag's momentum carries it to.
      final aim = TapeMotion.round(e.value + e.dragVelocity * .12);
      await gesture.up(timeStamp: const Duration(milliseconds: 600));
      await _play(tester, 1.2);
      expect(e.value, aim);
      expect(aim, lessThan(from - 6));
      await _play(tester, 2);
      expect(e.mode, 0);
      expect(e.value, closeTo(178, .2));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds 178 cm', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const TapeMeasurePickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(find.bySemanticsLabel('Continue'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
