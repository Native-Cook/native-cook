import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/moon_orbit_time_scrubber/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/moon_orbit_time_scrubber/moon_orbit_time_scrubber.dart';
import 'package:native_cook_free_flutter/blocks/pickers/moon_orbit_time_scrubber/motion.dart';

import '../support/port_support.dart';

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(MoonOrbitTimeScrubber));

// The demo's card on the 393 × 852 phone (insets 62 / 34): 640 pt in a 680 pt stage centred in the safe area.
const _cardTop = 62 + (852 - 62 - 34 - 680) / 2 + 20;
double _y(double minute) => _cardTop + 64 + 444 * minute / 1439;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test(
    'the script: noon, 22:00, 23:50, 04:00 and back to noon; the pose and the sky',
    () {
      final m = MoonOrbitTimeScrubberModel(720)..startScript(0);
      for (final (t, minute) in [
        (0.5, 720.0),
        (3.0, 1320.0),
        (4.6, 1430.0),
        (6.7, 240.0),
        (8.5, 720.0),
      ]) {
        m.advance(t);
        expect(m.time.value(t), closeTo(minute, .01), reason: 't = $t');
      }
      m.advance(9);
      expect(m.grab.value(9), closeTo(0, .01));
      final pose = MoonOrbitTimeScrubberPose()..at(7);
      expect(pose.open, closeTo(.06, 1e-9));
      expect(moonOrbitDaylight(0), 0);
      expect(moonOrbitDaylight(12), 1);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MoonOrbitTimeScrubber(previewTime: t),
      loop: MoonOrbitTimeScrubber.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'plays; a touch on the edge takes the pill, it settles on five minutes, then the film resumes',
    (tester) async {
      final settled = <int>[];
      await preparePort(tester);
      await tester.pumpWidget(portView(const MoonOrbitTimeScrubberDemo()));
      await tester.pump();
      await _frames(tester, 2);
      final s = _state(tester);
      // The first beat: the pill is held and on its way down into the night.
      expect(s.time as double, inExclusiveRange(800, 1320));
      expect(s.grab as double, greaterThan(.9));

      final g = await tester.startGesture(Offset(360, _y(362)));
      await _frames(tester, .5);
      final m = s.model as MoonOrbitTimeScrubberModel;
      m.onChange = settled.add;
      expect(m.held, isTrue);
      expect(s.time as double, closeTo(362, 2));
      await g.moveTo(Offset(360, _y(600)));
      await _frames(tester, .5);
      expect(s.time as double, closeTo(600, 3));
      expect(find.bySemanticsLabel('Time'), findsOneWidget);
      await g.up();
      await _frames(tester, 1);
      expect(settled, [600]);
      expect(s.time as double, closeTo(600, .01));
      expect(s.grab as double, closeTo(0, .01));
      // 2 s after the touch it glides back to noon and starts over.
      await _frames(tester, 2);
      expect(s.time as double, closeTo(720, .5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a touch away from the edge does nothing', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MoonOrbitTimeScrubber(autoPlay: false)),
    );
    await tester.pump();
    await tester.tapAt(Offset(100, _y(100) + 20));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect((_state(tester).time as double), 720);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the pill jumps to the finger and to its snap', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MoonOrbitTimeScrubberDemo(), reduced: true),
    );
    await tester.pump();
    final s = _state(tester);
    final g = await tester.startGesture(Offset(360, _y(602)));
    await tester.pump();
    expect(s.time as double, closeTo(602, 2));
    await g.up();
    await tester.pump();
    expect(s.time as double, 600);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MoonOrbitTimeScrubberDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
