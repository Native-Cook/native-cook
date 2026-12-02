import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/clay_prompt/clay_prompt.dart';
import 'package:native_cook_free_flutter/blocks/inputs/clay_prompt/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/clay_prompt/motion.dart';

import '../support/port_support.dart';

ClayPromptState _state(WidgetTester tester) =>
    tester.state(find.byType(ClayPrompt));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ClayPromptResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ClayPrompt(previewTime: t),
      loop: ClayPromptMotion.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into the field and pops the cat', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ClayPromptResources.load);
    await tester.pumpWidget(portView(const ClayPromptDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.clock, closeTo(2, .05));
    expect(state.field.text, 'a cat on a sofa und');
    expect(state.focus.hasFocus, isFalse);
    expect(state.frame.pops[0], closeTo(1, .05));
    expect(state.frame.pops[1], greaterThan(.5));
    expect(state.dust.alive, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing pops tokens, Generate sculpts, a drag melts it back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ClayPromptResources.load);
    await tester.pumpWidget(portView(const ClayPrompt(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final l = state.layout!;
    expect(state.generateEnabled, isFalse);
    await tester.tapAt(Offset(60, l.composerTop + 30));
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'a cat on a sofa');
    await tester.pump();
    await _frames(tester, 60);
    expect(state.kinds, [0, 1]);
    expect(state.frame.pops[1], closeTo(1, .02));

    await tester.tapAt(state.generateRect(l).center);
    await tester.pump();
    await _frames(tester, 170);
    expect(state.frame.g, closeTo(1, .001));
    expect(state.generated, isTrue);

    final gesture = await tester.startGesture(Offset(l.cx, l.cardY + 120));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, 16));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.frame.g, lessThan(.5));
    await gesture.up();
    await _frames(tester, 90);
    expect(state.frame.g, closeTo(0, .001));
    expect(state.generated, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ClayPromptResources.load);
    await tester.pumpWidget(portView(const ClayPromptDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
