import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_lens_strip/date_lens_strip.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_lens_strip/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/date_lens_strip/motion.dart';

import '../support/port_support.dart';

typedef _K = DateLensStripMetrics;

DateLensStripState _state(WidgetTester tester) =>
    tester.state<DateLensStripState>(find.byType(DateLensStrip));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFFE6E6E8),
  child: Center(child: DateLensStrip(previewTime: t)),
);

const _cy = 62 + (852 - 62 - 34) / 2;

void main() {
  test('the days and the film', () {
    final days = DateLensStripDay.samples;
    expect(
      '${days[0].weekday} ${days[0].number} ${days[0].month}',
      'MON 26 OCTOBER',
    );
    expect(
      '${days[11].weekday} ${days[11].number} ${days[11].month}',
      'FRI 06 NOVEMBER',
    );
    final track = DateLensStripTrack(0);
    for (final (t, day) in const [
      (0.0, 11),
      (2.0, 12),
      (4.0, 16),
      (5.2, 14),
      (6.9, 11),
    ]) {
      DateLensStripFilm.strip(t, track);
      expect(track.value(t).round(), day, reason: 't = $t');
    }
    expect(DateLensStripFilm.stretch(2.4).$1.abs(), greaterThan(.3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(tester, widgetAt: _stage, loop: DateLensStrip.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap brings a day to the lens, a drag slides the strip, 2 s later it loops',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const DateLensStripDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: one day on
      expect(_state(tester).nearest, 12);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 5);
      expect(_state(tester).nearest, 11);

      // A tap on the day right of the lens brings it there.
      await tester.tapAt(const Offset(_K.margin + _K.lensX + _K.pitch, _cy));
      await _play(tester, 1);
      expect(_state(tester).owned, isTrue);
      expect(_state(tester).nearest, 12);

      // Drag left by about three days.
      final g = await tester.startGesture(const Offset(300, _cy));
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(-20, 0),
          timeStamp: Duration(milliseconds: 60 * i),
        );
        await tester.pump(const Duration(milliseconds: 60));
      }
      await g.up(timeStamp: const Duration(milliseconds: 1000));
      await _play(tester, 1);
      expect(_state(tester).nearest, inInclusiveRange(14, 16));

      // Quiet for 2 s: back to Friday 06, then the loop starts over.
      await _play(tester, 3);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).nearest, 11);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap jumps the strip and the ticker sleeps',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const DateLensStripDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(const Offset(_K.margin + _K.lensX - _K.pitch, _cy));
      await tester.pump();
      await tester.pump();
      expect(_state(tester).nearest, 10);
      await _play(tester, .1);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
