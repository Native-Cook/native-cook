import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/segmented_ring_selector/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/segmented_ring_selector/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/segmented_ring_selector/segmented_ring_selector.dart';

import '../support/port_support.dart';

SegmentedRingSelectorState _state(WidgetTester tester) =>
    tester.state(find.byType(SegmentedRingSelector));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFF22343A),
  child: Center(child: SegmentedRingSelector(previewTime: t)),
);

/// The demo's ring centre on the phone, and a point at [bearing] degrees, [radius] out.
const _centre = Offset(393 / 2, 62 + (852 - 62 - 34) / 2);
Offset _at(double bearing, double radius) {
  final a = bearing * math.pi / 180;
  return _centre + Offset(radius * math.sin(a), -radius * math.cos(a));
}

void main() {
  test(
    'the film steps two options, the next item, one option, and comes back',
    () {
      final m = SegmentedRingModel(SegmentedRingSelectorItem.samples.length);
      for (final (t, item, option) in const [
        (0.0, 0, 0),
        (1.3, 0, 1),
        (2.0, 0, 2),
        (3.5, 1, 0),
        (4.8, 1, 1),
        (5.6, 0, 2),
        (7.9, 0, 0),
      ]) {
        segmentedRingFilm(m, t);
        expect((m.item, m.option), (item, option), reason: 't = $t');
      }
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: SegmentedRingSelector.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; taps turn the rings, 2 s later both turn home and it loops again',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const SegmentedRingSelectorDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beats: two options on
      expect(_state(tester).shown.option, 2);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(_state(tester).shown.option, 0);

      // A tap on the next block clockwise brings it under the index.
      await tester.tapAt(_at(12, 148));
      await _play(tester, .8);
      final s = _state(tester);
      expect(s.owned, isTrue);
      expect((s.shown.item, s.shown.option), (0, 1));

      // A tap on the item at 40° turns the menu ring to Wheels.
      await tester.tapAt(_at(40, 113));
      await _play(tester, .8);
      expect(_state(tester).shown.item, 1);

      // A drag counter-clockwise on the outer ring turns it on by about two blocks.
      final g = await tester.startGesture(_at(0, 150));
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(
          _at(-3.0 * i, 150),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      for (var i = 9; i <= 12; i++) {
        // Held still before the lift: no fling.
        await g.moveTo(
          _at(-24, 150),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up(timeStamp: const Duration(milliseconds: 500));
      await _play(tester, .8);
      expect(_state(tester).shown.option, 2);

      // Quiet: 2 s, then the menu and the option go home 0.7 s apart, then the film restarts.
      await _play(tester, 2 + 1.4 + .2);
      expect(_state(tester).owned, isFalse);
      expect((_state(tester).shown.item, _state(tester).shown.option), (0, 0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap jumps the ring and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const SegmentedRingSelectorDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_at(-40, 113));
      await tester.pump();
      await tester.pump();
      expect(_state(tester).shown.item, 8);
      await _play(tester, .1);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
