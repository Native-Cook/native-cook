import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/stream_fade_answer/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/stream_fade_answer/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/stream_fade_answer/stream_fade_answer.dart';

import '../support/port_support.dart';

const _loop = StreamFadeAnswerMotion.loop;

StreamFadeAnswerState _state(WidgetTester tester) =>
    tester.state<StreamFadeAnswerState>(find.byType(StreamFadeAnswer));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => StreamFadeAnswer(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => StreamFadeAnswer(previewTime: t),
      loop: _loop,
      between: [0.85, 2.0, 3.0, 5.0, 7.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo fades the answer and starts thinking', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const StreamFadeAnswerDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.shown.answerAlpha, 1);
    await _frames(tester, .9);
    expect(state.shown.answerAlpha, lessThan(.7));
    await _frames(tester, 1.1);
    expect(state.shown.thinkAlpha, greaterThan(.9));
    await _frames(tester, 1.4);
    expect(state.shown.stream, inInclusiveRange(.6, 1.0)); // the stream runs
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap finishes the answer and a sideways drag scrubs it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const StreamFadeAnswerDemo()));
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, 4);
    final end = state.thread(393).end;
    expect(state.shown.stream, lessThan(end - 2));
    await tester.tapAt(const Offset(200, 400));
    await _frames(tester, 1);
    expect(state.model.touching, isTrue);
    expect(state.shown.stream, closeTo(end, .02));

    final gesture = await tester.startGesture(const Offset(300, 400));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(
        const Offset(-15, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.shown.stream, lessThan(end - 1));
    await gesture.up(timeStamp: const Duration(milliseconds: 180));
    // 2 s after the last touch the stream eases to its end and the loop starts again from rest.
    await _frames(tester, 3.5);
    expect(state.model.touching, isFalse);
    expect(state.shown.stream, closeTo(end, .02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the finished answer', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const StreamFadeAnswerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => StreamFadeAnswer(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
