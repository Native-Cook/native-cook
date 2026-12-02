import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/scribble_emphasis_notes/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/scribble_emphasis_notes/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/scribble_emphasis_notes/scribble_emphasis_notes.dart';

import '../support/port_support.dart';

typedef _M = ScribbleEmphasisNotesMotion;

ScribbleEmphasisNotesState _state(WidgetTester tester) =>
    tester.state(find.byType(ScribbleEmphasisNotes));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ScribbleEmphasisNotes(previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo circles the term', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const ScribbleEmphasisNotesDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.clock, closeTo(2, .05));
    expect(_M.markAt(state.model.clock, state.model.cap, _M.circle), 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap highlights the sentence, and the loop resumes 2 s later', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const ScribbleEmphasisNotesDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    final page = state.layout!.page;
    final word = page.wordAt(page.wordX[2] + 4, page.lineBase[0] - 6);
    await tester.tapAt(Offset(page.wordX[word] + 4, page.lineBase[0] - 6));
    await _frames(tester, 40);
    expect(state.model.auto, isFalse);
    final slot = state.model.slots.firstWhere((s) => s.used);
    expect(slot.first, page.sentenceFirst[0]);
    expect(slot.last, page.sentenceLast[0]);
    expect(slot.amount, 1);
    await _frames(tester, 150);
    expect(state.model.auto, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on a swatch picks the ink', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const ScribbleEmphasisNotesDemo()));
    await tester.pump();
    final state = _state(tester);
    await tester.tapAt(state.layout!.swatch(2));
    await tester.pump();
    expect(state.model.tint, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the finished page', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(
      portView(const ScribbleEmphasisNotesDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).model.clock, _M.hold);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
