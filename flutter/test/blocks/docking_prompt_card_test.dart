import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/docking_prompt_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/docking_prompt_card/docking_prompt_card.dart';
import 'package:native_cook_free_flutter/blocks/inputs/docking_prompt_card/motion.dart';

import '../support/port_support.dart';

DockingPromptCardState _state(WidgetTester tester) =>
    tester.state(find.byType(DockingPromptCard));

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
          Center(child: DockingPromptCard(autoPlay: true, previewTime: t)),
      loop: DockingPromptCardMotion.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the script unfocused', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DockingPromptCardDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.field.text, startsWith('Help me plan'));
    expect(state.focus.hasFocus, isFalse);
    expect(state.model.ready.value(state.now), greaterThan(.9));
    expect(state.model.dock.target, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing and sending docks the card and brings it back', (
    tester,
  ) async {
    await preparePort(tester);
    String? sent;
    await tester.pumpWidget(
      portView(Center(child: DockingPromptCard(onSend: (m) => sent = m))),
    );
    await tester.pump();
    final state = _state(tester);
    final card = tester.getTopLeft(find.byType(DockingPromptCard));
    await tester.tapAt(card + state.fieldRect(0).center);
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'Plan a  trip ');
    await tester.pump();
    expect(state.model.isReady, isTrue);
    await _frames(tester, 20);
    await tester.tapAt(card + state.actionCenter(0));
    await tester.pump();
    expect(sent, 'Plan a trip');
    expect(state.field.text, isEmpty);
    await _frames(tester, 60);
    expect(state.model.dock.value(state.now), closeTo(1, .05));
    await _frames(tester, 300);
    expect(state.model.busy, isFalse);
    expect(state.model.dock.value(state.now), closeTo(0, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DockingPromptCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
