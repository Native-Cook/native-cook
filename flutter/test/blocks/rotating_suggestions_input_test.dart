import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rotating_suggestions_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rotating_suggestions_input/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rotating_suggestions_input/rotating_suggestions_input.dart';

import '../support/port_support.dart';

typedef _M = RsiMetrics;

RotatingSuggestionsInputState _state(WidgetTester tester) =>
    tester.state(find.byType(RotatingSuggestionsInput));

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
      widgetAt: (t) => ColoredBox(
        color: const Color(0xFFE4E4E9),
        child: Center(child: RotatingSuggestionsInput(previewTime: t)),
      ),
      loop: RsiTiming.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('autoplay types the third pill into the unfocused field', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const Center(child: RotatingSuggestionsInput(previewTime: 4.2))),
    );
    final s = _state(tester);
    expect(s.field.text, startsWith('What are'));
    expect(s.focus.hasFocus, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo rotates the first set', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RotatingSuggestionsInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester);
    expect(s.model.set, 1);
    expect(s.model.pills[0].label, 'Show the concept of time travel');
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tapped pill types itself into the field and sends', (
    tester,
  ) async {
    final selected = <String>[];
    await preparePort(tester);
    await tester.pumpWidget(
      portView(
        ColoredBox(
          color: const Color(0xFFE4E4E9),
          child: Center(
            child: RotatingSuggestionsInput(onSelect: selected.add),
          ),
        ),
      ),
    );
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(RotatingSuggestionsInput));
    await tester.tapAt(
      origin + Offset(_M.fieldX + 40, _M.pillTop(1) + _M.pillHeight / 2),
    );
    await _frames(tester, 70);
    final s = _state(tester);
    expect(selected, ['Top books of the year']);
    expect(s.field.text, 'Top books of the year');
    expect(s.model.scripted, isFalse);
    await _frames(tester, 70);
    expect(s.field.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const RotatingSuggestionsInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
