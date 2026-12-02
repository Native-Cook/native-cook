import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/thinking_frame_search/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/thinking_frame_search/model.dart';
import 'package:native_cook_free_flutter/blocks/inputs/thinking_frame_search/thinking_frame_search.dart';

import '../support/port_support.dart';

ThinkingFrameSearchState _state(WidgetTester tester) =>
    tester.state(find.byType(ThinkingFrameSearch));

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
      widgetAt: (t) => Center(child: ThinkingFrameSearch(previewTime: t)),
      loop: ThinkingFrameSearch.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the prompt into the field', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ThinkingFrameSearchDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.playing, isTrue);
    expect(state.field.text, 'Yesterday');
    expect(state.focus.hasFocus, isFalse);
    await _frames(tester, 30);
    expect(state.model.phase, TfsPhase.thinking);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a query sent by hand thinks, shows results and a row clears it',
    (tester) async {
      await preparePort(tester);
      String? picked;
      await tester.pumpWidget(
        portView(
          Center(child: ThinkingFrameSearch(onSelect: (r) => picked = r.title)),
        ),
      );
      await tester.pump();
      await _frames(tester, 10);
      final state = _state(tester);
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      expect(state.model.playing, isFalse);
      await tester.enterText(find.byType(EditableText), 'Notes');
      state.send();
      await _frames(tester, 60 * 3 + 30);
      expect(state.model.phase, TfsPhase.results);
      await _frames(tester, 50);
      final origin = tester.getTopLeft(find.byType(ThinkingFrameSearch));
      await tester.tapAt(origin + const Offset(100, 26 + 48 + 8 + 30 + 23));
      await _frames(tester, 30);
      expect(picked, 'Standup notes');
      expect(state.field.text, isEmpty);
      expect(state.model.phase, TfsPhase.idle);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ThinkingFrameSearchDemo(), reduced: true),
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
