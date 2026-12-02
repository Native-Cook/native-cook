import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/noodle_net_orbit/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/noodle_net_orbit/noodle_net_orbit.dart';

import '../support/port_support.dart';

NoodleNetOrbitState _state(WidgetTester tester) =>
    tester.state<NoodleNetOrbitState>(find.byType(NoodleNetOrbit));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The circle's centre on the 393 x 852 phone.
const _centre = Offset(393 / 2, 852 * .47);

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NoodleNetOrbit(previewTime: t),
      loop: NoodleNetOrbit.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the bead rolls round and sinks in', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const NoodleNetOrbitDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final s = _state(tester);
    expect(s.frame.press, 0);
    await _play(tester, 2);
    expect(s.frame.press, greaterThan(.4));
    expect(s.frame.angle, greaterThan(-math.pi / 2 + .3));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag pulls the bead; it goes home 2.8 s after release', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const NoodleNetOrbit()));
    await tester.pump();
    await _play(tester, .5);
    final s = _state(tester);
    final g = await tester.startGesture(_centre + const Offset(110, 0));
    await _play(tester, .1);
    expect(s.touching, isTrue);
    expect(s.frame.touching, isTrue);
    expect(s.frame.angle, closeTo(0, 1e-9));
    expect(s.frame.press, closeTo((165.06 - 9 - 110) / 64, 1e-6));
    await g.moveBy(const Offset(-110, 110));
    await _play(tester, .1);
    expect(s.frame.angle, closeTo(math.pi / 2, 1e-9));
    await g.up();
    await _play(tester, 1.9);
    expect(s.frame.angle, closeTo(math.pi / 2, 1e-9));
    await _play(tester, 1);
    expect(s.released, isNull);
    expect(s.frame.press, lessThan(.05));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds still', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const NoodleNetOrbitDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(portView(NoodleNetOrbit(previewTime: 0)));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
