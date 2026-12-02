import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/arc_activity_picker/arc_activity_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/arc_activity_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/arc_activity_picker/motion.dart';

import '../support/port_support.dart';

typedef _K = ArcActivityPickerMetrics;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(ArcActivityPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFFF3F3F3),
  child: Center(
    child: SizedBox(height: 700, child: ArcActivityPicker(previewTime: t)),
  ),
);

void main() {
  test(
    'the film visits Power Training, Skipping, Sleep and comes back to Cycling',
    () {
      final s = ArcActivityPickerState();
      for (final (t, row) in const [
        (0.0, 4),
        (2.2, 6),
        (4.0, 2),
        (5.5, 1),
        (7.9, 4),
      ]) {
        ArcActivityPickerFilm.at(t, s);
        expect(arcActivityPickerWrapped(s.nearest), row, reason: 't = $t');
      }
      ArcActivityPickerFilm.at(7.99, s);
      expect(s.wheel.value(7.99), closeTo(4, 1e-4));
      expect(s.seats[4].value(7.99), closeTo(1, 1e-4));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: ArcActivityPicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag turns the wheel, a tap brings a row to the knob, 2 s later it loops again',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const ArcActivityPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the wheel turns two rows down
      expect(arcActivityPickerWrapped(_state(tester).shown.nearest as int), 6);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(await framePixels(tester), equals(first)); // one loop later

      // Drag up by about two rows: the wheel follows and settles on a whole row.
      const cy = 62 + (852 - 62 - 34) / 2;
      final g = await tester.startGesture(const Offset(200, cy));
      await tester.pump();
      expect(_state(tester).owned, isTrue);
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(0, -20),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up(timeStamp: const Duration(milliseconds: 1000));
      await _play(tester, 1.5);
      final afterDrag = _state(tester).shown.nearest as int;
      expect(afterDrag, inInclusiveRange(5, 7));

      // A tap on the row two below the knob brings it there.
      final y = cy + _K.radiusY * math.sin(2 * _K.step);
      final x = 196.5 + _K.chipX + _K.radiusX * (1 - math.cos(2 * _K.step));
      await tester.tapAt(Offset(x - 60, y));
      await _play(tester, 1.2);
      expect(_state(tester).shown.nearest, afterDrag + 2);

      // Quiet for 2 s: it turns back to Cycling and the loop starts over.
      // 2 s after the tap, the turn back (about 1 s), then the film's still first second.
      await _play(tester, 2.3);
      expect(_state(tester).owned, isFalse);
      expect(
        arcActivityPickerWrapped(_state(tester).shown.nearest as int),
        _K.initial,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap jumps the seat and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const ArcActivityPickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      const cy = 62 + (852 - 62 - 34) / 2;
      final y = cy + _K.radiusY * math.sin(-1 * _K.step);
      await tester.tapAt(Offset(220, y));
      await tester.pump();
      await tester.pump();
      expect(_state(tester).shown.nearest, _K.initial - 1);
      await _play(tester, .1);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
