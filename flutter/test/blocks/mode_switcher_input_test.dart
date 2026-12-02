import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mode_switcher_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mode_switcher_input/mode_switcher_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mode_switcher_input/motion.dart';

import '../support/port_support.dart';

ModeSwitcherInputState _state(WidgetTester tester) =>
    tester.state(find.byType(ModeSwitcherInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// The centre of a painted control, from its semantics node.
Offset _at(WidgetTester tester, String label) {
  final node = find.semantics.byLabel(label).evaluate().single;
  return tester.getTopLeft(find.byType(ModeSwitcherInput)) + node.rect.center;
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(
        child: SizedBox(height: 420, child: ModeSwitcherInput(previewTime: t)),
      ),
      loop: ModeSwitcherInputMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the menu and changes mode', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ModeSwitcherInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 60);
    final m = _state(tester).model;
    expect(m.playing, isTrue);
    expect(m.menuOpen, isTrue);
    await _frames(tester, 66);
    expect(m.menuOpen, isFalse);
    expect(m.mode, 2);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap takes over: the menu chooses a mode', (tester) async {
    await preparePort(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(portView(const ModeSwitcherInputDemo()));
    await tester.pump();
    await _frames(tester, 20);
    final state = _state(tester);
    await tester.tapAt(_at(tester, 'Mode'));
    await _frames(tester, 20);
    expect(state.model.playing, isFalse);
    expect(state.model.menuOpen, isTrue);
    await tester.tapAt(_at(tester, 'Research'));
    await _frames(tester, 40);
    expect(state.model.mode, 3);
    expect(state.model.menuOpen, isFalse);
    await tester.tapAt(_at(tester, 'Tone'));
    await _frames(tester, 30);
    expect(state.model.tone, 1);
    await tester.enterText(find.byType(EditableText), 'Hello');
    await _frames(tester, 10);
    state.submit();
    await _frames(tester, 10);
    expect(state.field.text, isEmpty);
    expect(state.model.ghost, 'Hello');
    expect(tester.takeException(), isNull);
    handle.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ModeSwitcherInputDemo(), reduced: true),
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
