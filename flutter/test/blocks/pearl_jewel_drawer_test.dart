import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/pearl_jewel_drawer/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/pearl_jewel_drawer/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/pearl_jewel_drawer/pearl_jewel_drawer.dart';

import '../support/port_support.dart';

// The test phone's safe area is 393 × 756, so the 393 × 760 design is scaled by 756 / 760.
const _s = 756 / 760;
Offset _screen(Offset design) =>
    Offset(196.5 + (design.dx - 196.5) * _s, 62 + design.dy * _s);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

PearlJewelDrawerState _state(WidgetTester tester) =>
    tester.state<PearlJewelDrawerState>(find.byType(PearlJewelDrawer));

void main() {
  test('the loop lifts the lid and lays it down again', () {
    expect(PearlJewelDrawerMotion.pose(0), 0);
    expect(PearlJewelDrawerMotion.pose(4), 1);
    expect(PearlJewelDrawerMotion.pose(7), 0);
    expect(PearlJewelDrawerMotion.released(.8, 1), .8);
    expect(PearlJewelDrawerMotion.released(.8, 2.45), 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PearlJewelDrawer(previewTime: t),
      loop: PearlJewelDrawer.loop,
      between: [2, 4, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts lifting within two seconds', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PearlJewelDrawerDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(_state(tester).pose, greaterThan(.1)); // the lift began at 1.4 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging up lifts the lid, the button opens it, then the loop returns',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const PearlJewelDrawerDemo()));
      await tester.pump();
      final state = _state(tester);
      final gesture = await tester.startGesture(
        _screen(const Offset(196, 400)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, -18));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.pose, closeTo(90 / _s / (180 * _s), .02));
      await gesture.up();
      await _frames(tester, 1);
      expect(state.pose, greaterThan(.45)); // held after release

      await tester.tapAt(_screen(PearlJewelDrawerLayout.button.center));
      await tester.pump();
      expect(state.activated, isTrue);
      expect(state.pose, 1);
      await _frames(tester, 2.6); // hold 2 s, settle .45 s, the loop restarts
      expect(state.pose, closeTo(0, 1e-9));
      await _frames(tester, 1);
      expect(state.pose, 0); // t = 1 s: before the loop's lift
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the open rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PearlJewelDrawerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).pose, PearlJewelDrawerMotion.reducedPose);
    await tester.pumpWidget(const SizedBox());
  });
}
