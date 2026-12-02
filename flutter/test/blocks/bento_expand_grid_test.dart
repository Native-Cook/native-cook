import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/bento_expand_grid/bento_expand_grid.dart';
import 'package:native_cook_free_flutter/blocks/cards/bento_expand_grid/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/bento_expand_grid/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/bento_expand_grid/notes.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<BentoExpandGridState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester, loadResources: BentoPhotos.load);
  await tester.pumpWidget(
    portView(const BentoExpandGridDemo(), reduced: reduced),
  );
  await tester.pump();
  await tester.pump();
  return tester.state<BentoExpandGridState>(find.byType(BentoExpandGrid));
}

void main() {
  test('springs settle on their target and timings follow their curve', () {
    final v = BentoDriven(0)..spring(1, .8, .88);
    var t = 0.0;
    while (v.isMoving && t < 3) {
      v.step(1 / 60);
      t += 1 / 60;
    }
    expect(v.value, 1);
    expect(t, inInclusiveRange(.9, 1.3));
    final w = BentoDriven(0)..timing(10, 1);
    w.step(.5);
    expect(w.value, closeTo(5, 1e-9));
    w.step(.5);
    expect(w.isMoving, isFalse);
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester, loadResources: BentoPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BentoExpandGrid(previewTime: t),
      loop: BentoExpandGrid.loop,
      between: [1.4, 3, 5.2, 8.6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the desk note at one second', (
    tester,
  ) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(state.engine.active, BentoMetrics.noteA);
    expect(state.engine.open.value, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap opens a note, a drag down closes it, the loop comes back', (
    tester,
  ) async {
    final state = await _open(tester);
    final quote = state.engine.rects[4]; // the quote tile
    await tester.tapAt(quote.center);
    await _frames(tester, 1.2);
    expect(state.engine.active, 4);
    expect(state.engine.open.value, closeTo(1, .01));

    final gesture = await tester.startGesture(const Offset(196, 500));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.engine.dragY.value, greaterThan(150));
    await gesture.up();
    await _frames(tester, 1.2);
    expect(state.engine.active, isNull);

    // A page's touch holds the loop for seven seconds; then it restarts at t = 0.
    await _frames(tester, 5.6);
    expect(state.engine.active, isNull);
    await _frames(tester, 1.4);
    expect(state.engine.active, BentoMetrics.noteA);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the close button closes the page', (tester) async {
    final state = await _open(tester);
    await tester.tapAt(state.engine.rects[1].center);
    await _frames(tester, 1.2);
    expect(state.engine.active, 1);
    await tester.tapAt(const Offset(393 - 16 - 19, 62 + 8 + 19));
    await _frames(tester, 1.2);
    expect(state.engine.active, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the grid and fades pages', (tester) async {
    final state = await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(state.engine.rects[0].center);
    await _frames(tester, .3);
    expect(state.engine.active, 0);
    expect(state.engine.open.value, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
