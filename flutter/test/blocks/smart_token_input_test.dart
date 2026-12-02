import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/smart_token_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/smart_token_input/model.dart';
import 'package:native_cook_free_flutter/blocks/inputs/smart_token_input/smart_token_input.dart';

import '../support/port_support.dart';

SmartTokenInputState _state(WidgetTester tester) =>
    tester.state(find.byType(SmartTokenInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Widget _at(double t) => ColoredBox(
  color: const Color(0xFFCFD4D9),
  child: Center(child: SmartTokenInput(autoPlay: true, previewTime: t)),
);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: _at, loop: SmartTokenInput.loop);
    // the film itself comes back to its first frame
    await pumpAt(tester, _at, 0);
    final first = await framePixels(tester);
    await pumpAt(tester, _at, SmartTokenInput.loop - .001);
    expect(await framePixels(tester), equals(first));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into the field', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SmartTokenInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.field.text, isNotEmpty);
    expect('Send email to John on Wed'.startsWith(state.field.text), isTrue);
    expect(state.focus.hasFocus, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    // by 2.4 s the date word has opened the schedule menu
    await _frames(tester, 30);
    expect(state.model.menu, SmartTokenMenu.schedule);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap takes over; a date row and a file are chosen', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SmartTokenInputDemo()));
    await tester.pump();
    await _frames(tester, 90);
    await tester.tap(find.byType(EditableText));
    await _frames(tester, 2);
    final state = _state(tester);
    expect(state.field.text, isEmpty);
    expect(state.model.playing, isFalse);
    await tester.enterText(find.byType(EditableText), 'Call Ann tomorrow');
    await _frames(tester, 30);
    expect(state.model.menu, SmartTokenMenu.schedule);
    final origin = tester.getTopLeft(find.byType(SmartTokenInput));
    var m = state.model;
    await tester.tapAt(
      origin + Offset(m.scheduleX + 60, m.scheduleY + 28 + 34 + 17),
    );
    await _frames(tester, 30);
    expect(state.model.pickIndex, 2);
    expect(state.model.row, 1);
    expect(state.model.menu, SmartTokenMenu.none);
    await tester.enterText(find.byType(EditableText), 'Call Ann tomorrow /f');
    await _frames(tester, 30);
    expect(state.model.menu, SmartTokenMenu.attach);
    m = state.model;
    await tester.tapAt(origin + Offset(m.attachX + 60, m.attachY + 28 + 17));
    await _frames(tester, 30);
    expect(state.model.files, hasLength(1));
    expect(state.field.text, 'Call Ann tomorrow ');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SmartTokenInputDemo(), reduced: true),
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
