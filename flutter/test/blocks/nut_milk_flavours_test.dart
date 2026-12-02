import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/nut_milk_flavours/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/nut_milk_flavours/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/nut_milk_flavours/nut_milk_flavours.dart';

import '../support/port_support.dart';

typedef _M = NutMilkFlavoursMotion;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

NutMilkFlavoursState _state(WidgetTester tester) =>
    tester.state<NutMilkFlavoursState>(find.byType(NutMilkFlavours));

void main() {
  test('three stops, a cubic switch and a fall with two bounces', () {
    expect(_M.stopAt(1).index, 0);
    expect(_M.stopAt(2.6).index, 1);
    expect(_M.stopAt(2.25).index, closeTo(.5, 1e-9));
    expect(_M.stopAt(7.79).index, closeTo(3, 1e-3));
    expect(_M.dropHeight(0), 260);
    expect(_M.dropHeight(.45), closeTo(0, 1e-9));
    expect(_M.dropHeight(.585), closeTo(34, 1e-9));
    expect(_M.dropHeight(1), 0);
    expect(_M.offset(0, 2.9), closeTo(.1, 1e-9));
    expect(_M.nuts.length, 6);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NutMilkFlavoursResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NutMilkFlavours(previewTime: t),
      loop: NutMilkFlavours.loop,
      between: [2.2, 4.5, 6.8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drops the nuts and starts the switch', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NutMilkFlavoursResources.load);
    await tester.pumpWidget(portView(const NutMilkFlavoursDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    final f = _state(tester).frame;
    expect(f.local, closeTo(2, .05));
    expect(f.index, greaterThan(0)); // the switch began at 1.9 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe left moves to hazelnut, snaps, holds, then plays on', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NutMilkFlavoursResources.load);
    await tester.pumpWidget(portView(const NutMilkFlavoursDemo()));
    await tester.pump();
    await _frames(tester, .2);
    final state = _state(tester);
    final gesture = await tester.startGesture(const Offset(330, 300));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.frame.index, closeTo(1, .01));
    await gesture.up();
    await _frames(tester, .5);
    expect(state.frame.index, 1);
    expect(state.flavour, 1);
    await _frames(
      tester,
      2.2,
    ); // the hold ends: hazelnut plays on from its 1.2 s
    final f = state.frame;
    expect(f.index, inInclusiveRange(1, 1.5));
    expect(f.clock, closeTo(_M.stop + 1.2 + .35, .1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first stop', (tester) async {
    await preparePort(tester, loadResources: NutMilkFlavoursResources.load);
    await tester.pumpWidget(
      portView(const NutMilkFlavoursDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).frame.index, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
