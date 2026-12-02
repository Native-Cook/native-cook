import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/elastic_food_cards/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/elastic_food_cards/elastic_food_cards.dart';
import 'package:native_cook_free_flutter/blocks/cards/elastic_food_cards/motion.dart';

import '../support/port_support.dart';

const _loop = ElasticFoodCardsMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

ElasticFoodCardsState _state(WidgetTester tester) =>
    tester.state(find.byType(ElasticFoodCards));

void main() {
  testWidgets('shader loads', (tester) async {
    await preparePort(tester, loadResources: ElasticFoodCardsResources.load);
    expect(ElasticFoodCardsResources.ready, isTrue);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ElasticFoodCardsResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, 4.2, _loop]) {
      await pumpAt(tester, (t) => ElasticFoodCards(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ElasticFoodCards(previewTime: t),
      loop: _loop,
      between: [2.0, 4.2, 4.5],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo brings the hand down and pulls the menu', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ElasticFoodCardsResources.load);
    await tester.pumpWidget(portView(const ElasticFoodCardsDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.current.q[0], 0);
    await _frames(tester, 2);
    expect(state.current.q[0], greaterThan(.5));
    expect(state.current.handAlpha, greaterThan(.9));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging the header down pulls the bands, and it recovers after the touch',
    (tester) async {
      await preparePort(tester, loadResources: ElasticFoodCardsResources.load);
      await tester.pumpWidget(
        portView(const ElasticFoodCards(autoPlay: false)),
      );
      await tester.pump();
      final state = _state(tester);
      expect(tester.hasRunningAnimations, isFalse);
      final gesture = await tester.startGesture(const Offset(196, 150));
      for (var i = 1; i <= 15; i++) {
        await gesture.moveBy(
          const Offset(0, 10),
          timeStamp: Duration(milliseconds: 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      await _frames(tester, .5);
      expect(state.current.q[0], greaterThan(.7));
      await gesture.up(timeStamp: const Duration(milliseconds: 1000));
      await _frames(tester, 1.5);
      expect(state.current.q[0], closeTo(1, .05));
      await _frames(tester, 5);
      expect(state.current.q[0], closeTo(0, .01));
      expect(tester.hasRunningAnimations, isFalse);

      // A heart toggles.
      await tester.tapAt(const Offset(16 + 23.5, 389 + 29.5));
      await tester.pump();
      expect(state.saved, {0});
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ElasticFoodCardsResources.load);
    await tester.pumpWidget(
      portView(const ElasticFoodCardsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => ElasticFoodCards(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
