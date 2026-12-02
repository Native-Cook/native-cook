import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/scroll_read_highlight/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/scroll_read_highlight/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/scroll_read_highlight/scroll_read_highlight.dart';

import '../support/port_support.dart';

typedef _M = ScrollReadHighlightMotion;

ScrollReadHighlightState _state(WidgetTester tester) =>
    tester.state(find.byType(ScrollReadHighlight));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ScrollReadHighlight(previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo flicks down', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const ScrollReadHighlightDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.clock, closeTo(2, .05));
    expect(
      state.controller.offset,
      closeTo(_M.scriptAt(state.clock) * state.geometry!.maxScroll, 1),
    );
    expect(state.controller.offset, greaterThan(50));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a finger scrolls, and 2 s after rest the page returns to the loop',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const ScrollReadHighlightDemo()));
      await tester.pump();
      await _frames(tester, 20);
      final state = _state(tester);
      final gesture = await tester.startGesture(const Offset(200, 600));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      expect(state.auto, isFalse);
      expect(state.controller.offset, greaterThan(150));
      await _frames(tester, 60);
      expect(state.auto, isFalse);
      await _frames(tester, 360);
      expect(state.auto, isTrue);
      expect(state.clock, lessThan(4));
      expect(
        state.controller.offset,
        closeTo(_M.scriptAt(state.clock) * state.geometry!.maxScroll, 1),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the inked article', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(
      portView(const ScrollReadHighlightDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
