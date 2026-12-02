import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/apex_review_relief/apex_review_relief.dart';
import 'package:native_cook_free_flutter/blocks/cards/apex_review_relief/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/apex_review_relief/motion.dart';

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

void main() {
  test('the loop lifts the relief and lays it down again', () {
    expect(ApexReviewReliefMotion.pose(0), 0);
    expect(ApexReviewReliefMotion.pose(3.5), 1);
    expect(ApexReviewReliefMotion.pose(6.4), 0);
    expect(ApexReviewReliefMotion.released(.8, 1), .8);
    expect(ApexReviewReliefMotion.released(.8, 2.45), 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ApexReviewRelief(previewTime: t),
      loop: ApexReviewRelief.loop,
      between: [2, 3.5, 5.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts lifting within two seconds', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ApexReviewReliefDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final state = tester.state<ApexReviewReliefState>(
      find.byType(ApexReviewRelief),
    );
    await _frames(tester, 2);
    expect(state.pose, greaterThan(.1)); // the lift began at 1.4 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag lifts the relief, a star rates, then the loop returns', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ApexReviewReliefDemo()));
    await tester.pump();
    final state = tester.state<ApexReviewReliefState>(
      find.byType(ApexReviewRelief),
    );
    final gesture = await tester.startGesture(_screen(const Offset(150, 280)));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.pose, closeTo(100 / 150 / _s, .02));
    await gesture.up();
    await _frames(tester, 1);
    expect(state.pose, greaterThan(.6)); // held after release

    await tester.tapAt(_screen(ApexReviewReliefLayout.star(1).center));
    await tester.pump();
    expect(state.rating, 2);
    await _frames(tester, 2.6); // hold 2 s, settle .45 s, the loop restarts
    expect(state.pose, closeTo(0, 1e-9));
    await _frames(tester, 1);
    expect(state.pose, 0); // t = 1 s: before the loop's lift
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the lifted rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ApexReviewReliefDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = tester.state<ApexReviewReliefState>(
      find.byType(ApexReviewRelief),
    );
    expect(state.pose, ApexReviewReliefMotion.reducedPose);
    await tester.pumpWidget(const SizedBox());
  });
}
