import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/revolving_text_ring/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/revolving_text_ring/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/revolving_text_ring/revolving_text_ring.dart';

import '../support/port_support.dart';

typedef _M = RevolvingTextRingMotion;

RevolvingTextRingState _state(WidgetTester tester) =>
    tester.state<RevolvingTextRingState>(find.byType(RevolvingTextRing));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the timeline: two turns, dark in the middle, light at both ends', () {
    expect(_M.darkAt(0), 0);
    expect(_M.darkAt(3.6), closeTo(.5, 1e-9));
    expect(_M.darkAt(5), 1);
    expect(_M.darkAt(7.99), closeTo(0, 1e-4));
    expect(_M.angleAt(8), closeTo(4 * math.pi, 1e-9));
    final ring = RevolvingTextRingGeometry(
      big: 'OPEN AIR • OPEN AIR • ',
      small: 'FRIDAY TO SUNDAY · RIVERSIDE PARK · GATES AT 4 PM · ',
      width: 393,
      bigAdvances: List.filled(22, .7),
      smallAdvances: List.filled(52, .6),
    );
    expect(ring.radius, closeTo(393 * .39, 1e-9));
    expect(ring.chars.length, 22 - 6 + 52 - 12);
    ring.layout(1, 196, 360);
    // Back to front, opacity from 0.3 (facing away) to 1 (facing the viewer).
    for (var k = 1; k < ring.order.length; k++) {
      expect(
        ring.depth[ring.order[k]],
        greaterThanOrEqualTo(ring.depth[ring.order[k - 1]]),
      );
    }
    expect(ring.opacity.reduce(math.min), closeTo(.3, 1e-9));
    expect(ring.opacity.reduce(math.max), closeTo(1, 1e-9));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RevolvingTextRing(previewTime: t),
      loop: RevolvingTextRing.loop,
      between: [1, 2, 3.6, 5, 7.6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns the ring half way within two seconds', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RevolvingTextRingDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final state = _state(tester);
    expect(state.angle, 0);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(state.angle, closeTo(math.pi, .05));
    expect(state.dark, 0);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag turns the ring, a tap inverts the colours', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RevolvingTextRing(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final radius = state.ring!.radius;
    final gesture = await tester.startGesture(const Offset(300, 360));
    for (var i = 1; i <= 8; i++) {
      await gesture.moveTo(Offset(300 - 10.0 * i, 360));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.angle, closeTo(80 / radius, 1e-6));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pump();
    await _frames(tester, 2);
    expect(
      state.angle,
      closeTo(80 / radius, .02),
    ); // a resting finger leaves no glide
    await tester.tapAt(const Offset(200, 360));
    await tester.pump();
    await _frames(tester, .7);
    expect(state.dark, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the light, still ring', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const RevolvingTextRingDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).angle, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
