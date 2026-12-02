import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/thinking_word_shimmer/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/thinking_word_shimmer/thinking_word_shimmer.dart';

import '../support/port_support.dart';

ThinkingWordShimmerState _state(WidgetTester tester) =>
    tester.state(find.byType(ThinkingWordShimmer));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ThinkingWordShimmer(previewTime: t),
      loop: 10,
      between: [.65, 1.6, 2.5, 5, 7.5],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sweeps and moves on to Processing', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ThinkingWordShimmerDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(_state(tester).words.$1, 1);
    expect(find.bySemanticsLabel('Processing…'), findsOneWidget);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap skips ahead; 2 s later the loop starts over', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ThinkingWordShimmerDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final state = _state(tester);
    await tester.tapAt(const Offset(196, 450));
    await tester.pump();
    expect(state.auto, isFalse);
    expect(state.words.$1, 1);
    await tester.tapAt(const Offset(196, 450));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(state.words.$1, 2); // held, no autoplay change
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.words.$1, 0); // back to the first word, rising in
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.auto, isTrue);
    expect(state.loopTime, closeTo(.05, .02));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the word still', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ThinkingWordShimmerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(196, 450));
    await tester.pump();
    expect(_state(tester).words.$1, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
