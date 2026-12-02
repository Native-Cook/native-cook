import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mention_autocomplete/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mention_autocomplete/mention_autocomplete.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mention_autocomplete/motion.dart';

import '../support/port_support.dart';

MentionAutocompleteState _state(WidgetTester tester) =>
    tester.state(find.byType(MentionAutocomplete));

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
      widgetAt: (t) => MentionAutocomplete(previewTime: t),
      loop: MentionMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types a mention and opens the popover', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MentionAutocompleteDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.field.text, startsWith('cc @m'));
    expect(state.model.pose(state.now).pop, greaterThan(0.9));
    expect(state.focus.hasFocus, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'typing "@pr" and picking Priya makes a chip; Backspace breaks it',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const MentionAutocomplete(autoPlay: false)),
      );
      await tester.pump();
      final semantics = tester.ensureSemantics();
      await tester.showKeyboard(find.byType(EditableText));
      await tester.enterText(find.byType(EditableText), 'hi @pr');
      await _frames(tester, 30);
      final state = _state(tester);
      expect(state.model.uQuery?.query, 'pr');
      await tester.tap(find.bySemanticsLabel('Mention Priya Raman'));
      await _frames(tester, 40);
      expect(state.field.text, 'hi @Priya Raman ');
      expect(state.model.uDoc.chips, hasLength(1));
      // Backspace the space, then the chip: first selects, second breaks it.
      await tester.enterText(find.byType(EditableText), 'hi @Priya Raman');
      await _frames(tester, 5);
      await tester.enterText(find.byType(EditableText), 'hi @Priya Rama');
      await _frames(tester, 5);
      expect(state.model.uDoc.selected, 0);
      await tester.enterText(find.byType(EditableText), 'hi @Priya Rama');
      await _frames(tester, 40);
      expect(state.model.uDoc.chips, isEmpty);
      await tester.tap(find.bySemanticsLabel('Send'));
      await _frames(tester, 30);
      expect(state.model.messages.length, 4);
      semantics.dispose();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the composed message', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MentionAutocompleteDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).field.text, 'cc @Maya Okafor for review');
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
