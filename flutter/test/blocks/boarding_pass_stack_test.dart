import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/boarding_pass_stack/boarding_pass_stack.dart';
import 'package:native_cook_free_flutter/blocks/cards/boarding_pass_stack/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/boarding_pass_stack/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<BoardingPassStackState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester);
  await tester.pumpWidget(
    portView(const BoardingPassStackDemo(), reduced: reduced),
  );
  await tester.pump();
  return tester.state<BoardingPassStackState>(find.byType(BoardingPassStack));
}

/// A point in the panel, which the demo centres in the safe area.
Offset _panel(WidgetTester tester, double x, double y) =>
    tester.getTopLeft(find.byType(BoardingPassStack)) + Offset(x, y);

void main() {
  test(
    'the script shuffles three times a loop, the spring overshoots once',
    () {
      expect(bpsScript(0, 3), 0);
      expect(bpsScript(2.1, 3), 1);
      expect(bpsScript(7.199, 3), closeTo(3, 1e-9));
      var peak = 0.0;
      for (var t = 0.0; t < 1; t += .01) {
        if (bpsSpring(t) > peak) peak = bpsSpring(t);
      }
      expect(peak, inInclusiveRange(1.05, 1.12));
      final pose = BpsPose();
      bpsPose(0, 3, false, pose);
      expect((pose.top, pose.scale, pose.alpha), (0, 1, 1));
      bpsPose(.5, 3, false, pose); // the next pass, half-way pulled
      expect(pose.z, 4);
      expect(pose.tilt, lessThan(0));
    },
  );

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: BoardingPassStack(previewTime: t)),
      loop: BoardingPassStack.loop,
      between: [1.2, 1.6, 3.6, 6.0],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pulls the next pass at 0.8 s', (
    tester,
  ) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, 2.2);
    expect(state.pos, 1); // one shuffle, 0.8 to 2.1 s
    expect(state.front, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe up shuffles once, a tap on the back strip twice', (
    tester,
  ) async {
    final state = await _open(tester);
    await tester.dragFrom(_panel(tester, 170, 450), const Offset(0, -80));
    await _frames(tester, 1.5);
    expect(state.pos, 1);
    // As in Swift, the two-pass tap zone is the 8 pt above the back-most pass.
    await tester.tapAt(_panel(tester, 170, 174));
    await _frames(tester, 2.8);
    expect(state.pos, 3);
    expect(state.front, 0);
    // 2.5 s after the shuffles end the loop starts again and pulls at 0.8 s.
    await _frames(tester, 2.5 + 1.6);
    expect(state.pos, greaterThan(.3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds still and fades a shuffle through', (
    tester,
  ) async {
    final state = await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_panel(tester, 170, 246 - 34 + 4));
    await _frames(tester, .4);
    expect(state.pos, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
