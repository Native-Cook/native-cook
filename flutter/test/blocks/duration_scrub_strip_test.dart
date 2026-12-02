import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/duration_scrub_strip/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/duration_scrub_strip/duration_scrub_strip.dart';
import 'package:native_cook_free_flutter/blocks/pickers/duration_scrub_strip/motion.dart';

import '../support/port_support.dart';

typedef _K = DurationScrubStripMetrics;

DurationScrubStripState _state(WidgetTester tester) =>
    tester.state<DurationScrubStripState>(find.byType(DurationScrubStrip));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFF161616),
  child: Center(child: DurationScrubStrip(previewTime: t)),
);

Offset _at(WidgetTester tester, double x) =>
    tester.getTopLeft(find.byType(DurationScrubStrip)) +
    Offset(x, _K.top + _K.height / 2);

void main() {
  test('labels, clock and the film', () {
    expect(durationScrubStripLabel(0), '0m');
    expect(durationScrubStripLabel(234), '3h 54m');
    expect(durationScrubStripLabel(720), '12h');
    expect(durationScrubStripClock(16 * 60 + 30 + 720), '4:30 AM');
    final sim = DurationScrubStripSim();
    for (final (t, m) in const [
      (.5, 0),
      (2.3, 234),
      (4.0, 494),
      (5.5, 720),
      (7.9, 0),
    ]) {
      DurationScrubStripSim.film(t, sim);
      expect(sim.minutes, m, reason: 't = $t');
    }
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: DurationScrubStrip.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag moves the marker, 2 s after the finger lifts it loops again',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const DurationScrubStripDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2.2); // the first run: up to 3h 54m
      expect(_state(tester).minutes, 234);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 5.8);
      expect(_state(tester).minutes, 0);
      expect(await framePixels(tester), equals(first)); // one loop later

      final g = await tester.startGesture(
        _at(tester, _K.trackX + _K.trackW / 4),
      );
      await tester.pump();
      expect(_state(tester).owned, isTrue);
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(4.8, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await _play(tester, .5);
      expect(_state(tester).minutes, 420); // 7h
      await g.up();
      await _play(tester, 1.5);
      expect(_state(tester).minutes, 420);
      // 2 s after the lift, 0.7 s back: the loop starts over at 0m.
      await _play(tester, 1.4);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).minutes, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap jumps the marker and the ticker sleeps',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const DurationScrubStripDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_at(tester, _K.trackX + _K.trackW));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_state(tester).minutes, 720);
      await _play(tester, .2);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
