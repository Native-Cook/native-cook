import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/bubble_wrap_pop/bubble_wrap_pop.dart';
import 'package:native_cook_free_flutter/blocks/playground/bubble_wrap_pop/demo.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: BubbleWrapPopResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BubbleWrapPop(previewTime: t),
      loop: BubbleWrapPop.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pops its first bubble', (tester) async {
    await preparePort(tester, loadResources: BubbleWrapPopResources.load);
    await tester.pumpWidget(portView(const BubbleWrapPopDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    // The first press starts at 0.5 s and pops after 0.46 s of pressure.
    await _frames(tester, 1.2);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, .8);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a held press pops a bubble and calls onPop', (tester) async {
    await preparePort(tester, loadResources: BubbleWrapPopResources.load);
    final pops = <int>[];
    // Under Reduce Motion the backdrop holds still, so frames compare; touch still works.
    await tester.pumpWidget(
      portView(
        BubbleWrapPop(autoPlay: false, onPop: (n, total) => pops.add(n)),
        reduced: true,
      ),
    );
    await tester.pump();
    // The sheet's first bubble: side 18 + margin 18 + half a pitch (321 / 6.5 / 2).
    final gesture = await tester.startGesture(
      Offset(36 + 321 / 13, 62 + 118 + 40),
    );
    await tester.pump();
    await _frames(tester, .7);
    await gesture.up();
    await _frames(tester, .2);
    expect(pops, [1]);
    await _frames(tester, 1);
    final popped = await framePixels(tester);
    // A drag from the film's edge tugs the sheet and it springs home.
    final tug = await tester.startGesture(const Offset(10, 500));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tug.moveBy(const Offset(6, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(await framePixels(tester), isNot(equals(popped)));
    await tug.up();
    // The touch holds the loop for 3 s after the last move; the clock then sleeps.
    await _frames(tester, 3.2);
    expect(await framePixels(tester), equals(popped));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the full sheet', (tester) async {
    await preparePort(tester, loadResources: BubbleWrapPopResources.load);
    await tester.pumpWidget(portView(const BubbleWrapPopDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
