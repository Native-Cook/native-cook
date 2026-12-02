import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/disc_ring_stack/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/disc_ring_stack/disc_ring_stack.dart';

import '../support/port_support.dart';

DiscRingStackState _state(WidgetTester tester) =>
    tester.state<DiscRingStackState>(find.byType(DiscRingStack));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DiscRingStack(previewTime: t),
      loop: DiscRingStack.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the first token pops up', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DiscRingStackDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, .5);
    final s = _state(tester);
    expect(s.wall.slot, 0);
    expect(s.wall.up, greaterThan(.9));
    await _play(tester, 1.5);
    expect(s.wall.shift, closeTo(48, 1));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag slides the row, a tap pops a token, 2 s later the film resumes',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const DiscRingStackDemo()));
      await tester.pump();
      await _play(tester, 1.4); // the first pop has sunk
      final s = _state(tester);
      final g = await tester.startGesture(const Offset(200, 520));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-12, 0));
        await _play(tester, .05);
      }
      expect(s.manual, isTrue);
      final shift = s.wall.shift;
      expect(shift, greaterThan(24 * 1.4 + 60));
      await g.up();
      await _play(tester, .2);
      expect(s.wall.shift, shift);

      await tester.tapAt(const Offset(200, 300));
      await _play(tester, .5);
      expect(s.wall.slot, (shift / 36 + .5).floor());
      expect(s.wall.up, greaterThan(.9));
      await _play(tester, 2.2);
      expect(s.manual, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DiscRingStackDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tapAt(const Offset(200, 520));
    await tester.pump(const Duration(seconds: 1));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
