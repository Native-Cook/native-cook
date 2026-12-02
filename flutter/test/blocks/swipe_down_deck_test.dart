import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/swipe_down_deck/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/swipe_down_deck/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/swipe_down_deck/swipe_down_deck.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SwipeDownDeckModel _model(WidgetTester tester) =>
    tester.state<SwipeDownDeckState>(find.byType(SwipeDownDeck)).model;

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SwipeDownDeck(previewTime: t),
      loop: SwipeDownDeckModel.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo stashes the first card', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwipeDownDeckDemo()));
    await tester.pump();
    expect(_model(tester).stashed, isEmpty);
    await _frames(tester, 2);
    final model = _model(tester);
    expect(model.stashed, [0]);
    expect(model.focus, 1);
    expect(model.landed, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a pull down stashes, a short one springs back, a swipe browses, a chip filters',
    (tester) async {
      await preparePort(tester);
      final added = <String>[];
      await tester.pumpWidget(
        portView(SwipeDownDeck(onAdd: (c) => added.add(c.title))),
      );
      await tester.pump();
      final l = SwipeDownDeckLayout(393, 852, 62, 34);
      final centre = Offset(l.width / 2, l.cardTop + l.cardH / 2);

      Future<void> drag(Offset by, {int steps = 12}) async {
        final g = await tester.startGesture(centre);
        for (var i = 1; i <= steps; i++) {
          await g.moveBy(by / steps.toDouble());
          await tester.pump(const Duration(milliseconds: 16));
        }
        for (var i = 0; i < 8; i++) {
          await g.moveBy(Offset.zero);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await g.up();
        await _frames(tester, 1.5);
      }

      await drag(const Offset(0, 60));
      final model = _model(tester);
      expect(model.stashed, isEmpty);
      expect(model.dy.value(model.now), closeTo(0, .5));

      await drag(const Offset(10, 200));
      expect(model.stashed, [0]);
      expect(model.landed, 1);
      expect(added, ['Ice Bath']);

      await drag(const Offset(-150, 0));
      expect(model.focus, 2);
      expect(model.scroll.value(model.now), closeTo(1, .01));

      // Diets.
      final frames = SwipeDownDeckState.chipFrames(const [
        'All',
        'New',
        'Protocols',
        'Supplements',
        'Diets',
      ], 0);
      final chipsTop = l.chipsTop + 16;
      // Scroll the chips so Diets shows, then tap it.
      final g = await tester.startGesture(Offset(300, chipsTop));
      for (var i = 0; i < 30; i++) {
        await g.moveBy(const Offset(-12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pump();
      final scroll = tester
          .state<SwipeDownDeckState>(find.byType(SwipeDownDeck))
          .chipScroll;
      expect(scroll, greaterThan(0));
      await tester.tapAt(Offset(frames[5].$1 - scroll + 20, chipsTop));
      await _frames(tester, .5);
      expect(model.chip, 4);
      expect(model.visible, [4, 5]);
      expect(model.focus, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SwipeDownDeckDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
