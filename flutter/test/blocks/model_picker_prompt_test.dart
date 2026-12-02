import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/model_picker_prompt/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/model_picker_prompt/model_picker_prompt.dart';
import 'package:native_cook_free_flutter/blocks/inputs/model_picker_prompt/motion.dart';

import '../support/port_support.dart';

typedef _M = ModelPickerPromptMotion;
typedef _S = ModelPickerPromptState;

_S _state(WidgetTester tester) => tester.state(find.byType(ModelPickerPrompt));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Widget _at(double t) => Center(child: ModelPickerPrompt(previewTime: t));

void main() {
  testWidgets('paints the two-loop cycle and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: _at, loop: _M.cycle);
    // The real end of the cycle (not the wrapped time) is the first frame again.
    await pumpAt(tester, _at, 0);
    final first = await framePixels(tester);
    await pumpAt(tester, _at, _M.cycle - .01);
    expect(await framePixels(tester), equals(first));
    // Mid-cycle beats: generating, the menu open, the second model chosen.
    await pumpAt(tester, _at, 4);
    expect(_state(tester).model.generating, isTrue);
    await pumpAt(tester, _at, 6.5);
    expect(_state(tester).model.menuOpen, isTrue);
    await pumpAt(tester, _at, 8);
    expect(_state(tester).model.selected, 1);
    await pumpAt(tester, _at, _M.loop + 8);
    expect(_state(tester).model.selected, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the script unfocused', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ModelPickerPromptDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.box.value(state.now), closeTo(1, .01));
    expect(state.model.caretOn, isTrue);
    expect(state.model.typed, startsWith('Plan'));
    expect(state.model.mode, 1);
    expect(state.focus.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a touch takes over; send, stop and the model menu work', (
    tester,
  ) async {
    await preparePort(tester);
    String? sent;
    var stopped = false;
    int? chosen;
    await tester.pumpWidget(
      portView(
        Center(
          child: ModelPickerPrompt(
            onSend: (m) => sent = m,
            onStop: () => stopped = true,
            onModelChange: (i) => chosen = i,
          ),
        ),
      ),
    );
    await tester.pump();
    await _frames(tester, 70);
    final state = _state(tester);
    final origin = tester.getTopLeft(find.byType(ModelPickerPrompt));
    await tester.tapAt(origin + _S.fieldRect.center);
    await tester.pump();
    expect(state.playing, isFalse);
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), ' Hello there ');
    await tester.pump();
    expect(state.model.mode, 1);
    await tester.tapAt(origin + _S.actionCenter);
    await tester.pump();
    expect(sent, 'Hello there');
    expect(state.model.generating, isTrue);
    await _frames(tester, 20);
    expect(state.field.text, isEmpty);
    await tester.tapAt(origin + _S.actionCenter);
    await tester.pump();
    expect(stopped, isTrue);
    expect(state.model.generating, isFalse);

    await tester.tapAt(origin + _S.labelRect.center);
    await tester.pump();
    expect(state.model.menuOpen, isTrue);
    await _frames(tester, 20);
    await tester.tapAt(origin + _S.rowRect(2).center);
    await tester.pump();
    expect(chosen, 2);
    expect(state.model.selected, 2);
    expect(state.model.menuOpen, isFalse);
    await _frames(tester, 30);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ModelPickerPromptDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
