import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/pluck_string_harp/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/pluck_string_harp/pluck_string_harp.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

PluckStringHarpState _state(WidgetTester tester) =>
    tester.state<PluckStringHarpState>(find.byType(PluckStringHarp));

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PluckStringHarp(previewTime: t),
      loop: PluckStringHarp.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo plucks its first string', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PluckStringHarpDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    // The first stroke starts at 0.5 s and crosses the low C by about 0.6 s.
    await _frames(tester, 1);
    final sim = _state(tester).sim;
    expect(sim.noteAge.any((a) => a >= 0), isTrue);
    expect(sim.heat[0], greaterThan(.3));
    expect(sim.userPlucks, 0);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a strum plucks all eight strings and holds the loop', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PluckStringHarpDemo()));
    await tester.pump();
    await _frames(tester, .2);
    final state = _state(tester);
    final g = state.geometry!;
    final y = (g.top[4] + g.bottom[4]) / 2;
    final gesture = await tester.startGesture(Offset(g.x[0] - 30, y));
    await tester.pump();
    for (var i = 0; i < 24; i++) {
      await gesture.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(microseconds: 16667));
    }
    await gesture.up();
    await tester.pump(const Duration(microseconds: 16667));
    expect(state.sim.userPlucks, 8);
    // The touch holds the loop (its clock stands still) for 3 s; then it starts over at t = 0.
    final held = state.sim.clock;
    await _frames(tester, 2.5);
    expect(state.sim.clock, held);
    expect(state.sim.hold, greaterThan(0));
    await _frames(tester, 1);
    expect(state.sim.hold, lessThanOrEqualTo(0));
    expect(state.sim.clock, inExclusiveRange(0, .6));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the still harp; a pluck still glows', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PluckStringHarpDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final g = _state(tester).geometry!;
    await tester.tapAt(Offset(g.x[2] + 3, (g.top[2] + g.bottom[2]) / 2));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_state(tester).sim.userPlucks, 1);
    expect(await framePixels(tester), isNot(equals(rest)));
    await _frames(tester, 6);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
