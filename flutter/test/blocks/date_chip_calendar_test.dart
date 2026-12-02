import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_chip_calendar/data.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_chip_calendar/date_chip_calendar.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_chip_calendar/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_chip_calendar/motion.dart';

import '../support/port_support.dart';

typedef _M = DccMotion;

DateChipCalendarState _state(WidgetTester tester) =>
    tester.state(find.byType(DateChipCalendar));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// The centre of a December day on the open grid.
Offset _day(DccGeometry g, int day) {
  final m = DccStay.months[DccStay.december];
  final i = day - 1 + m.offset;
  return Offset(
    g.gridX + (i % 7 + .5) * g.cell,
    g.gridY + (i ~/ 7 + .5) * _M.dayRow,
  );
}

void main() {
  test('the calendar data and the total read as the Swift build', () {
    expect(DccStay.scriptLabel, 'Dec 9 – Dec 21');
    expect(DccStay.months[1].offset, 2); // December 2026 starts on a Tuesday
    expect(DccStay.months[1].days, 31);
    expect(DccStay.totalLabel(12, false), '\$2,148 · 12 nights');
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DateChipCalendar(previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a touch takes over, days pick a stay, 2 s later it folds and loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const DateChipCalendarDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the chip opens
      expect(_state(tester).frame.open, greaterThan(.9));
      expect(await framePixels(tester), isNot(equals(first)));

      final g = _state(tester).model.geometry;
      // A tap on Dec 14, then Dec 18: a stay of four nights.
      await tester.tapAt(_day(g, 14));
      await tester.pump();
      expect(_state(tester).model.mode, 1);
      await _play(tester, .2);
      await tester.tapAt(_day(g, 18));
      await _play(tester, .6);
      expect(_state(tester).model.label, 'Dec 14 – Dec 18');
      expect(_state(tester).model.shownNights, 4);
      expect(_state(tester).frame.roll, closeTo(1, .01));

      // Dragging the end cap from Dec 18 down to Dec 25 stretches the stay.
      final d = await tester.startGesture(_day(g, 18));
      for (var i = 1; i <= 12; i++) {
        await d.moveTo(Offset.lerp(_day(g, 18), _day(g, 25), i / 12)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await d.up();
      await _play(tester, .6);
      expect(_state(tester).model.label, 'Dec 14 – Dec 25');

      // Quiet for 2 s: it folds, the loop starts again.
      await _play(tester, 4);
      expect(_state(tester).model.mode, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no loop, the chip opens with a short fade', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DateChipCalendarDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final g = _state(tester).model.geometry;
    await tester.tapAt(Offset(g.chipX - 60, g.chipY));
    await _play(tester, .5);
    expect(_state(tester).model.isOpen, isTrue);
    expect(_state(tester).frame.open, 1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
