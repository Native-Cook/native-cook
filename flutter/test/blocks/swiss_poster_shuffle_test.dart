import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/swiss_poster_shuffle/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/swiss_poster_shuffle/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/swiss_poster_shuffle/swiss_poster_shuffle.dart';

import '../support/port_support.dart';

SwissPosterShuffleState _state(WidgetTester tester) =>
    tester.state(find.byType(SwissPosterShuffle));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SwissPosterShuffle(previewTime: t),
      loop: SwissPosterShuffleMotion.loop,
      between: [1.65, 3.65, 5.65, 7.65],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo makes its first move', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwissPosterShuffleDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final (left, right) = _state(tester).steps;
    expect(left, closeTo(1, .001));
    expect(right, closeTo(.99, .02));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag moves one step per panel, snaps, holds and resumes', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwissPosterShuffleDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final state = _state(tester);
    final panel = state.layout!.panelHeight;
    final gesture = await tester.startGesture(const Offset(200, 400));
    await tester.pump();
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(Offset(0, -panel * .07));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.dragging, isTrue);
    expect(state.steps.$1, closeTo(.7, .001));
    await gesture.up();
    expect(state.snapTo, 1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.steps, (1.0, 1.0));
    await tester.pump(const Duration(seconds: 2));
    // 2.35 s after the release the loop resumes at step 1 (t = 2 s + 0.05 s).
    expect(state.steps.$1, closeTo(1, .001));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(state.steps.$1, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the initial grid', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SwissPosterShuffleDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).steps, (0.0, 0.0));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
