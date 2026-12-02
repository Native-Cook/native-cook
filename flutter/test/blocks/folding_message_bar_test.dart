import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/folding_message_bar/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/folding_message_bar/folding_message_bar.dart';
import 'package:native_cook_free_flutter/blocks/inputs/folding_message_bar/motion.dart';

import '../support/port_support.dart';

FoldingMessageBarState _state(WidgetTester tester) =>
    tester.state(find.byType(FoldingMessageBar));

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
          Center(child: FoldingMessageBar(autoPlay: true, previewTime: t)),
      loop: FoldingMessageBarMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo engages the field and types', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FoldingMessageBarDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final m = _state(tester).model;
    expect(m.playing, isTrue);
    expect(m.engaged, isTrue);
    expect(m.active, isTrue);
    expect(m.draft, isNotEmpty);
    expect('Here is my order ID 1209475822'.startsWith(m.draft), isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap takes over; typing and sending makes a bubble', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FoldingMessageBarDemo()));
    await tester.pump();
    await _frames(tester, 30);
    await tester.tap(find.byType(EditableText));
    await tester.pump();
    final state = _state(tester);
    expect(state.model.playing, isFalse);
    await tester.enterText(find.byType(EditableText), 'Thanks');
    await _frames(tester, 30);
    expect(state.model.active, isTrue);
    state.tapButton();
    await _frames(tester, 40);
    expect(state.model.sent, 'Thanks');
    expect(state.model.bubble.to, 1);
    expect(state.field.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const FoldingMessageBarDemo(), reduced: true),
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
