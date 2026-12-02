import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/chalkboard_search/chalkboard_search.dart';
import 'package:native_cook_free_flutter/blocks/inputs/chalkboard_search/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/chalkboard_search/motion.dart';

import '../support/port_support.dart';

const _loop = ChalkboardSearchMotion.loop;

ChalkboardSearchState _state(WidgetTester tester) =>
    tester.state(find.byType(ChalkboardSearch));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ChalkboardSearchResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ChalkboardSearch(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo chalks its query without focus', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ChalkboardSearchResources.load);
    await tester.pumpWidget(portView(const ChalkboardSearchDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.clock, closeTo(2, .05));
    expect(state.field.text, 'lemo');
    expect(state.focus.hasFocus, isFalse);
    expect(state.board.pen, greaterThan(state.geo!.qx + 40));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing chalks matching lines, a swipe wipes the board', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ChalkboardSearchResources.load);
    await tester.pumpWidget(portView(const ChalkboardSearch(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    await tester.tapAt(const Offset(200, 210));
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    expect(state.mode, 1);
    await tester.enterText(find.byType(EditableText), 'scone');
    await tester.pump();
    await _frames(tester, 60);
    expect(state.query, 'scone');
    expect(state.lines!.sugs.length, 2);
    expect(state.board.sug[1], closeTo(1, .01));

    state.focus.unfocus();
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(60, 300));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(25, 2));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.board.eraserOn, greaterThan(.5));
    await gesture.up();
    await tester.pump();
    expect(state.query, isEmpty);
    // 2 s idle, then the board fades back to rest.
    await _frames(tester, 240);
    expect(state.mode, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ChalkboardSearchResources.load);
    await tester.pumpWidget(
      portView(const ChalkboardSearchDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
