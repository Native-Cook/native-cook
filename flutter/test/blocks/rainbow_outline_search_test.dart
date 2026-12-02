import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rainbow_outline_search/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rainbow_outline_search/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/rainbow_outline_search/rainbow_outline_search.dart';

import '../support/port_support.dart';

typedef _K = RainbowOutlineSearchMotion;

RainbowOutlineSearchState _state(WidgetTester tester) =>
    tester.state(find.byType(RainbowOutlineSearch));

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
      widgetAt: (t) => Center(child: RainbowOutlineSearch(previewTime: t)),
      loop: _K.loop,
      between: [1.0, 2.6, 3.95, 4.4, 5.2, 6.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the card and types', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RainbowOutlineSearchDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester);
    expect(s.model.playing, isTrue);
    expect(s.model.opened, isTrue);
    expect(s.field.text, isNotEmpty);
    expect(_K.script.startsWith(s.field.text), isTrue);
    expect(s.focus.hasFocus, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap opens the card; typing and sending folds it away', (
    tester,
  ) async {
    String? sent;
    await preparePort(tester);
    await tester.pumpWidget(
      portView(Center(child: RainbowOutlineSearch(onSend: (v) => sent = v))),
    );
    await tester.pump();
    await _frames(tester, 10);
    await tester.tapAt(const Offset(196.5, 426));
    await _frames(tester, 40);
    final s = _state(tester);
    expect(s.model.playing, isFalse);
    expect(s.model.opened, isTrue);
    await tester.enterText(find.byType(EditableText), 'Trails');
    await _frames(tester, 5);
    expect(s.model.value, 'Trails');
    await tester.tapAt(const Offset(31.5 + 294, 368 + 82));
    await _frames(tester, 10);
    expect(sent, 'Trails');
    expect(s.model.busy, isTrue);
    await _frames(tester, 150);
    expect(s.model.opened, isFalse);
    expect(s.field.text, isEmpty);
    // The tap with no callback: the demo widget too.
    await tester.pumpWidget(portView(const RainbowOutlineSearchDemo()));
    await tester.pump();
    await tester.tapAt(const Offset(196.5, 426));
    await _frames(tester, 40);
    expect(_state(tester).model.opened, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const RainbowOutlineSearchDemo(), reduced: true),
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
