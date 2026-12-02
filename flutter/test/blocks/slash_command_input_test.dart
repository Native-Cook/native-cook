import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/slash_command_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/slash_command_input/slash_command_input.dart';

import '../support/port_support.dart';

SlashCommandInputState _state(WidgetTester tester) =>
    tester.state(find.byType(SlashCommandInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Widget _at(double t) =>
    Center(child: SlashCommandInput(autoPlay: true, previewTime: t));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: _at, loop: SlashCommandInput.loop);
    // the simulated film itself comes back to its first frame
    await pumpAt(tester, _at, 0);
    final first = await framePixels(tester);
    await pumpAt(tester, _at, SlashCommandInput.loop - .001);
    expect(await framePixels(tester), equals(first));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into the field', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SlashCommandInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.scripted, isTrue);
    expect(state.field.text, isNotEmpty);
    expect('I need help with /'.startsWith(state.field.text), isTrue);
    expect(state.focus.hasFocus, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap takes over; a slash command becomes a chip', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SlashCommandInputDemo()));
    await tester.pump();
    await _frames(tester, 90);
    await tester.tap(find.byType(EditableText));
    await _frames(tester, 2);
    final state = _state(tester);
    expect(state.field.text, isEmpty);
    await tester.enterText(find.byType(EditableText), 'Make it /fr');
    await _frames(tester, 30);
    expect(state.model.open, isTrue);
    expect(state.model.matches[1], isTrue);
    expect(state.model.matches[0], isFalse);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await _frames(tester, 40);
    expect(state.model.chips, ['Design', 'from-brief']);
    expect(state.field.text, 'Make it ');
    expect(state.model.scripted, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SlashCommandInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).field.text, isEmpty);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
