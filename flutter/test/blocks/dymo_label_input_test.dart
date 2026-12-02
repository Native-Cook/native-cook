import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/dymo_label_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/dymo_label_input/dymo_label_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/dymo_label_input/engine.dart';
import 'package:native_cook_free_flutter/blocks/inputs/dymo_label_input/motion.dart';

import '../support/port_support.dart';

const _loop = DymoLabelInputMotion.loop;

DymoLabelInputState _state(WidgetTester tester) =>
    tester.state(find.byType(DymoLabelInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: DymoLabelInputResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DymoLabelInput(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses the first letter', (tester) async {
    await preparePort(tester, loadResources: DymoLabelInputResources.load);
    await tester.pumpWidget(portView(const DymoLabelInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.engine.mode, DymoLabelInputMode.auto);
    expect(state.engine.loopT, closeTo(2, .05));
    expect(state.pose.count, 1);
    expect(state.text.text, 'O');
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the handle presses the letter under the head, '
      'typing presses more, and the loop comes back', (tester) async {
    await preparePort(tester, loadResources: DymoLabelInputResources.load);
    await tester.pumpWidget(portView(const DymoLabelInputDemo()));
    await tester.pump();
    await _frames(tester, 20);
    final state = _state(tester);
    final g = state.geo(portScreen);
    await tester.tapAt(
      Offset(g.wheelX + g.wheelR * 1.5, g.wheelY + g.wheelR * .6),
    );
    await tester.pump();
    expect(state.engine.mode, DymoLabelInputMode.user);
    expect(state.text.text, 'A');
    await _frames(tester, 30);
    expect(state.pose.count, 1);
    // Typing adds letters; the wheel spins to each.
    await tester.enterText(find.byType(EditableText), 'abc');
    await tester.pump();
    expect(state.text.text, 'ABC');
    await _frames(tester, 60);
    expect(state.pose.tape, 'ABC');
    // Return cuts the strip.
    state.cut();
    expect(state.text.text, '');
    expect(state.engine.user.strip, 'ABC');
    // Unfocused and idle, it eases back to the loop.
    state.focus.unfocus();
    await tester.pump();
    for (var i = 0; i < 150; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.engine.mode, DymoLabelInputMode.auto);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: DymoLabelInputResources.load);
    await tester.pumpWidget(
      portView(const DymoLabelInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.mode, DymoLabelInputMode.still);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
