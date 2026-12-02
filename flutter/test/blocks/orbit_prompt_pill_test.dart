import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/orbit_prompt_pill/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/orbit_prompt_pill/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/orbit_prompt_pill/orbit_prompt_pill.dart';

import '../support/port_support.dart';

OrbitPromptPillState _state(WidgetTester tester) =>
    tester.state(find.byType(OrbitPromptPill));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// A point in the component's box, on screen.
Offset _at(WidgetTester tester, Offset p) =>
    tester.getTopLeft(find.byType(OrbitPromptPill)) + p;

void main() {
  testWidgets('the bundled pictures decode', (tester) async {
    await tester.runAsync(OrbitPromptPill.load);
    expect(OrbitPromptPill.images.length, OrbitPromptPill.defaultPhotos.length);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => OrbitPromptPill(autoPlay: true, previewTime: t),
      loop: OrbitPromptPill.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into the field without focusing it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    await tester.pumpWidget(portView(const OrbitPromptPillDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.field.text, isNotEmpty);
    expect("What's today's run?".startsWith(state.field.text), isTrue);
    expect(state.focus.hasFocus, isFalse);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('"+" opens the ring; send folds it into the button', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    int? attached;
    (String, int)? sent;
    await tester.pumpWidget(
      portView(
        Center(
          child: OrbitPromptPill(
            onAttach: (n) => attached = n,
            onSend: (t, n) => sent = (t, n),
          ),
        ),
      ),
    );
    await _frames(tester, 60);
    final state = _state(tester);
    await tester.tapAt(_at(tester, OrbitPromptPillState.plusRect.center));
    await _frames(tester, 60);
    expect(attached, 6);
    expect(state.sim.stage, OrbitStage.open);
    expect(state.sim.out[0].x, greaterThan(.8));
    // A chip's cross removes it.
    await tester.tapAt(_at(tester, state.chipRects()[0].center));
    await _frames(tester, 30);
    expect(state.sim.chips[0].x, lessThan(.2));
    await tester.tapAt(_at(tester, OrbitPromptPillState.sendRect.center));
    await _frames(tester, 6);
    expect(sent, ('', 6));
    expect(state.sim.stage, OrbitStage.folding);
    await _frames(tester, 90);
    expect(state.sim.stage, OrbitStage.closed);
    expect(state.sim.count, 5);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing opens the ring; the keyboard sends', (tester) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    String? sent;
    await tester.pumpWidget(
      portView(Center(child: OrbitPromptPill(onSend: (t, _) => sent = t))),
    );
    await _frames(tester, 30);
    final state = _state(tester);
    await tester.tapAt(_at(tester, OrbitPromptPillState.fieldRect.center));
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'Hello');
    await _frames(tester, 30);
    expect(state.sim.stage, OrbitStage.open);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await _frames(tester, 6);
    expect(sent, 'Hello');
    expect(state.field.text, isEmpty);
    await _frames(tester, 60);
    expect(state.sim.stage, OrbitStage.closed);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop clears its text when the field is tapped', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    await tester.pumpWidget(portView(const OrbitPromptPillDemo()));
    await _frames(tester, 100);
    final state = _state(tester);
    expect(state.field.text, isNotEmpty);
    await tester.tapAt(_at(tester, OrbitPromptPillState.fieldRect.center));
    await _frames(tester, 3);
    expect(state.field.text, isEmpty);
    expect(state.sim.scripted, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: OrbitPromptPill.load);
    await tester.pumpWidget(
      portView(const OrbitPromptPillDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 150);
    final rest = await framePixels(tester);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).field.text, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
