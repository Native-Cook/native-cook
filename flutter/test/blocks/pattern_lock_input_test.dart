import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/pattern_lock_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/pattern_lock_input/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/pattern_lock_input/pattern_lock_input.dart';

import '../support/port_support.dart';

const _loop = PatternLockInputMetrics.loop;

PatternLockInputState _state(WidgetTester tester) =>
    tester.state<PatternLockInputState>(find.byType(PatternLockInput));

/// Lets time pass in 50 ms frames: the block takes a frame over 0.25 s as one sixtieth.
Future<void> _pass(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds * 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PatternLockInput(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the untouched demo draws the "L" and rejects it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PatternLockInputDemo()));
    await tester.pump();
    final engine = _state(tester).engine;
    var picked = 0;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      picked = engine.selected.length > picked
          ? engine.selected.length
          : picked;
    }
    expect(tester.takeException(), isNull);
    expect(picked, 5);
    expect(engine.status, PatternLockInputStatus.wrong);
    expect(engine.stage, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drawing the Z by hand unlocks; a short stroke is wrong', (
    tester,
  ) async {
    await preparePort(tester);
    var unlocked = 0;
    await tester.pumpWidget(
      portView(PatternLockInput(autoPlay: false, onUnlock: () => unlocked++)),
    );
    await tester.pump();
    final engine = _state(tester).engine;
    final dots = engine.grid!.dots;

    Future<void> draw(List<int> pattern) async {
      final gesture = await tester.startGesture(dots[pattern.first]);
      await tester.pump(const Duration(milliseconds: 16));
      for (final d in pattern.skip(1)) {
        await gesture.moveTo(dots[d]);
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 16));
    }

    await draw([0, 1, 2]);
    expect(engine.status, PatternLockInputStatus.wrong);
    await _pass(tester, 2);
    expect(engine.stage, 0);
    expect(engine.selected, isEmpty);

    // 2 -> 6 passes over 4: the middle dot is picked up too.
    await draw([0, 1, 2, 6, 7, 8]);
    expect(engine.selected, PatternLockInputMetrics.patternZ);
    expect(engine.status, PatternLockInputStatus.right);
    expect(unlocked, 1);
    await _pass(tester, 2);
    expect(engine.lock.value, closeTo(1, .01));
    await _pass(tester, 3);
    expect(engine.stage, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion holds the empty grid', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PatternLockInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await _pass(tester, 3);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).engine.selected, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
