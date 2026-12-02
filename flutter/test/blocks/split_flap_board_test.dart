import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/split_flap_board/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/split_flap_board/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/split_flap_board/split_flap_board.dart';

import '../support/port_support.dart';

typedef _M = SplitFlapBoardMotion;

SplitFlapBoardState _state(WidgetTester tester) =>
    tester.state(find.byType(SplitFlapBoard));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('sequences flip towards the new letter, at most cap flips', (
    tester,
  ) async {
    expect(_M.sequence('A', 'A', 5), ['A']);
    expect(_M.sequence('A', 'C', 5), ['A', 'B', 'C']);
    expect(_M.sequence('A', 'Z', 3), ['A', 'X', 'Y', 'Z']);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: SplitFlapBoardResources.load,
      systemFonts: true,
    );
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SplitFlapBoard(autoPlay: true, previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo flips to the second message', (tester) async {
    await preparePort(
      tester,
      loadResources: SplitFlapBoardResources.load,
      systemFonts: true,
    );
    await tester.pumpWidget(portView(const SplitFlapBoardDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 60);
    final state = _state(tester);
    expect(state.model.shown, 1);
    expect(state.model.flipping, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 90);
    expect(state.model.flipping, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap shows the next message; 2 s later the board goes back to the first',
    (tester) async {
      await preparePort(
        tester,
        loadResources: SplitFlapBoardResources.load,
        systemFonts: true,
      );
      await tester.pumpWidget(portView(const SplitFlapBoardDemo()));
      await tester.pump();
      await _frames(tester, 6);
      await tester.tap(find.byType(GestureDetector));
      await tester.pump();
      final state = _state(tester);
      expect(state.model.shown, 1);
      expect(state.manual, isTrue);
      await _frames(tester, 100);
      expect(state.model.shown, 1);
      await _frames(tester, 30);
      expect(state.model.shown, 0);
      await _frames(tester, 150);
      expect(state.manual, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the first message, a tap cross-fades', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: SplitFlapBoardResources.load,
      systemFonts: true,
    );
    await tester.pumpWidget(
      portView(const SplitFlapBoardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tap(find.byType(GestureDetector));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(_state(tester).model.shown, 1);
    expect(_state(tester).model.flipping, isFalse);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
