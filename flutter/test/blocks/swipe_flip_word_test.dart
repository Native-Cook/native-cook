import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/swipe_flip_word/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/swipe_flip_word/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/swipe_flip_word/swipe_flip_word.dart';

import '../support/port_support.dart';

const _loop = SwipeFlipWordMotion.loop;

SwipeFlipWordState _state(WidgetTester tester) =>
    tester.state<SwipeFlipWordState>(find.byType(SwipeFlipWord));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: SwipeFlipWordResources.load);
    for (final t in [0.0, 1.0, 2.4, 3.6, _loop]) {
      await pumpAt(tester, (t) => SwipeFlipWord(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SwipeFlipWord(previewTime: t),
      loop: _loop,
      between: [1.0, 3.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo rolls the word to the right', (tester) async {
    await preparePort(tester, loadResources: SwipeFlipWordResources.load);
    await tester.pumpWidget(portView(const SwipeFlipWordDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.roll.a, 0);
    await _frames(tester, 1.1);
    final r = state.roll;
    expect(r.sign, 1);
    expect(r.a, greaterThan(.4));
    await _frames(tester, .9);
    expect(state.roll.a, 0, reason: 'the first roll has finished by 1.85 s');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag scrubs a roll and a release finishes it', (tester) async {
    await preparePort(tester, loadResources: SwipeFlipWordResources.load);
    await tester.pumpWidget(portView(const SwipeFlipWord(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final gesture = await tester.startGesture(const Offset(80, 360));
    for (var i = 1; i <= 12; i++) {
      await gesture.moveBy(
        const Offset(12, 0),
        timeStamp: Duration(milliseconds: 40 * i),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(state.scrub!.$1, 1);
    expect(state.roll.a, greaterThan(.5));
    await gesture.up(timeStamp: const Duration(milliseconds: 500));
    await _frames(tester, .5);
    expect(state.roll.a, 0);
    expect(tester.hasRunningAnimations, isFalse);
    // A tap plays one roll.
    await tester.tapAt(const Offset(200, 360));
    await _frames(tester, .5);
    expect(state.roll.a, greaterThan(.3));
    await _frames(tester, 1);
    expect(state.roll.a, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the word', (tester) async {
    await preparePort(tester, loadResources: SwipeFlipWordResources.load);
    await tester.pumpWidget(portView(const SwipeFlipWordDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
