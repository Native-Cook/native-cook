import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/swipe_reply_composer/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/swipe_reply_composer/swipe_reply_composer.dart';

import '../support/port_support.dart';

SwipeReplyComposerState _state(WidgetTester tester) =>
    tester.state(find.byType(SwipeReplyComposer));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// The panel's top-left corner on the 393 x 852 test screen.
Offset _origin(WidgetTester tester) =>
    tester.getTopLeft(find.byType(SwipeReplyComposer));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: SwipeReplyComposer(previewTime: t)),
      loop: SwipeReplyComposer.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo swipes the second paragraph', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwipeReplyComposerDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final m = _state(tester).model;
    expect(m.playing, isTrue);
    expect(m.quoted, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe quotes a paragraph; the cross dismisses it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwipeReplyComposerDemo()));
    await tester.pump();
    await _frames(tester, 10);
    final state = _state(tester);
    final o = _origin(tester);
    final gesture = await tester.startGesture(o + const Offset(60, 80));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(18, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.model.playing, isFalse);
    expect(state.model.armed, isTrue);
    await gesture.up();
    await _frames(tester, 30);
    expect(state.model.quoted, 0);
    // the cross at the right end of the quote preview
    await tester.tapAt(o + const Offset(18 + 314 - 18, 308 + 18));
    await _frames(tester, 30);
    expect(state.model.quoted, isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing in the field and sending empties it', (tester) async {
    await preparePort(tester);
    String? sent;
    await tester.pumpWidget(
      portView(Center(child: SwipeReplyComposer(onSend: (m, _) => sent = m))),
    );
    await tester.pump();
    await _frames(tester, 10);
    final state = _state(tester);
    await tester.tapAt(_origin(tester) + const Offset(120, 372));
    await tester.pump();
    expect(state.model.playing, isFalse);
    await tester.enterText(find.byType(EditableText), 'Thanks');
    await _frames(tester, 20);
    expect(state.model.hasText, isTrue);
    state.tapSend();
    await _frames(tester, 30);
    expect(sent, 'Thanks');
    expect(state.field.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SwipeReplyComposerDemo(), reduced: true),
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
