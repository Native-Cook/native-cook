import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/tone_rewrite_composer/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/tone_rewrite_composer/model.dart';
import 'package:native_cook_free_flutter/blocks/inputs/tone_rewrite_composer/tone_rewrite_composer.dart';

import '../support/port_support.dart';

ToneRewriteComposerState _state(WidgetTester tester) =>
    tester.state(find.byType(ToneRewriteComposer));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: ToneRewriteComposer(previewTime: t)),
      loop: ToneRewriteComposer.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo scrolls the chips, then picks the last tone',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const ToneRewriteComposerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _frames(tester, 120);
      final state = _state(tester);
      expect(state.model.playing, isTrue);
      expect(state.model.scroll.at(state.now), greaterThan(.5));
      expect(await framePixels(tester), isNot(equals(first)));
      await _frames(tester, 60);
      expect(state.model.phase, TrcPhase.thinking);
      expect(state.field.text, 'Make supportive');
      expect(state.focus.hasFocus, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a chip rewrites, a swipe goes back to the draft, Cancel resets',
    (tester) async {
      await preparePort(tester);
      String? sent;
      var cancelled = false;
      await tester.pumpWidget(
        portView(
          Center(
            child: ToneRewriteComposer(
              onSend: (s) => sent = s,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      );
      await tester.pump();
      await _frames(tester, 10);
      final state = _state(tester);
      final origin = tester.getTopLeft(find.byType(ToneRewriteComposer));
      final chip = state.chipRect(0, 0).center;
      await tester.tapAt(origin + chip);
      await tester.pump();
      expect(state.model.playing, isFalse);
      expect(state.model.phase, TrcPhase.thinking);
      expect(sent, 'Rephrase');
      expect(state.field.text, 'Rephrase');
      await _frames(tester, 60 * 3);
      expect(state.model.index, 1);
      expect(state.model.written, state.widget.rewritten.length);
      final stage = origin + const Offset(177, 52 + 88);
      await tester.dragFrom(stage, const Offset(120, 0));
      await _frames(tester, 30);
      expect(state.model.index, 0);
      await tester.tapAt(origin + const Offset(40, 26));
      await _frames(tester, 30);
      expect(cancelled, isTrue);
      expect(state.model.hasResult, isFalse);
      expect(state.field.text, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ToneRewriteComposerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).model.playing, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
