import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/scale_arc_weight_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/scale_arc_weight_picker/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/scale_arc_weight_picker/scale_arc_weight_picker.dart';

import '../support/port_support.dart';

ScaleArcWeightPickerState _state(WidgetTester tester) =>
    tester.state(find.byType(ScaleArcWeightPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFFF4F3FA),
  child: Center(child: ScaleArcWeightPicker(previewTime: t)),
);

// The card is centred in the safe area of the 393 x 852 phone (insets 62 / 34).
const _left = (393 - 340) / 2, _top = 62 + (852 - 62 - 34) / 2 - 356 / 2;

void main() {
  test('the film turns to 76, 64, 57 and back to 70', () {
    final film = ScaleArcWeightFilm(60, 70);
    for (final (t, kg) in const [
      (0.0, 70),
      (2.2, 76),
      (4.2, 64),
      (5.5, 57),
      (7.5, 70),
    ]) {
      film.seek(t);
      expect(film.sim.value, closeTo(kg, .05), reason: 't = $t');
    }
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: ScaleArcWeightPicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag turns the dial, lbs converts, 2 s later it comes back and loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const ScaleArcWeightPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: up six units
      expect(_state(tester).shown.value, closeTo(76, .1));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(await framePixels(tester), equals(first)); // one loop later

      // Drag the dial ten units' worth to the right: lighter, coasting a little further.
      final g = await tester.startGesture(const Offset(200, _top + 300));
      await tester.pump();
      expect(_state(tester).owned, isTrue);
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(16.6, 0),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up(timeStamp: const Duration(milliseconds: 420));
      await _play(tester, 1.5);
      final dragged = _state(tester).live.value;
      expect(dragged, inInclusiveRange(50, 62));
      expect(dragged, closeTo(dragged.roundToDouble(), .05));

      // lbs: the same weights in pounds.
      await tester.tapAt(const Offset(_left + 170 + 24, _top + 110));
      await _play(tester, 1);
      expect(_state(tester).live.pounds, isTrue);
      expect(
        _state(tester).live.value,
        closeTo(
          (dragged.roundToDouble() * ScaleArcWeightMetrics.pound)
              .roundToDouble(),
          .05,
        ),
      );

      // Quiet: back to kg (.7 s), back to 70 (.8 s + .6 s), then the loop from its start.
      await _play(tester, 3.3);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).shown.pounds, isFalse);
      expect(_state(tester).shown.value, closeTo(70, .05));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no loop, lbs jumps and the ticker sleeps', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ScaleArcWeightPickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(_left + 170 + 24, _top + 110));
    await tester.pump();
    expect(_state(tester).live.pounds, isTrue);
    expect(_state(tester).live.value, 154);
    await _play(tester, .1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
