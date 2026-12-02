import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/growing_composer_pill/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/growing_composer_pill/growing_composer_pill.dart';
import 'package:native_cook_free_flutter/blocks/inputs/growing_composer_pill/motion.dart';

import '../support/port_support.dart';

GrowingComposerPillState _state(WidgetTester tester) =>
    tester.state(find.byType(GrowingComposerPill));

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
      widgetAt: (t) =>
          Center(child: GrowingComposerPill(autoPlay: true, previewTime: t)),
      loop: GrowingComposerPillMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo shows the caret and starts typing', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GrowingComposerPillDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.playing, isTrue);
    expect(state.model.caretOn, isTrue);
    expect(state.model.text, isNotEmpty);
    expect(state.widget.script.startsWith(state.model.text), isTrue);
    expect(state.model.send.target, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a long typed message opens the card, send collapses it to the status',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const GrowingComposerPillDemo()));
      await tester.pump();
      final state = _state(tester);
      state.takeOver();
      state.focus.requestFocus();
      await _frames(tester, 2);
      expect(state.model.playing, isFalse);
      state.field.text =
          'A message long enough to leave the pill and open the card for two lines';
      await _frames(tester, 60);
      expect(state.model.expanded, isTrue);
      expect(
        state.model.height.at(state.now),
        greaterThan(GrowingComposerPillMetrics.pill + 30),
      );
      state.send();
      await _frames(tester, 40);
      expect(state.model.phase, GrowingComposerPillPhase.thinking);
      expect(state.field.text, isEmpty);
      await _frames(tester, 150);
      expect(state.model.phase, GrowingComposerPillPhase.compose);
      expect(
        state.model.height.at(state.now),
        closeTo(GrowingComposerPillMetrics.pill, .5),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion still plays, with plain fades', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GrowingComposerPillDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.reduced, isTrue);
    expect(state.model.text, isNotEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
