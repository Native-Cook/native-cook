import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/escape_poster_cards/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/escape_poster_cards/escape_poster_cards.dart';
import 'package:native_cook_free_flutter/blocks/cards/escape_poster_cards/motion.dart';

import '../support/port_support.dart';

const _loop = EscapePosterCardsMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

EscapePosterCardsState _state(WidgetTester tester) =>
    tester.state(find.byType(EscapePosterCards));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: EscapePosterCardsResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, 1.8, _loop]) {
      await pumpAt(tester, (t) => EscapePosterCards(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => EscapePosterCards(previewTime: t),
      loop: _loop,
      between: [1.8, 4.0],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts turning to the next trip', (
    tester,
  ) async {
    await preparePort(tester, loadResources: EscapePosterCardsResources.load);
    await tester.pumpWidget(portView(const EscapePosterCardsDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.index, 0);
    await _frames(tester, 2);
    expect(state.index, greaterThan(.2));
    expect(state.index, lessThan(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe turns one trip, snaps, holds and plays on', (
    tester,
  ) async {
    await preparePort(tester, loadResources: EscapePosterCardsResources.load);
    await tester.pumpWidget(portView(const EscapePosterCards()));
    await tester.pump();
    final state = _state(tester);
    final gesture = await tester.startGesture(const Offset(300, 400));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.touching, isTrue);
    expect(state.index, closeTo(200 / 300, .05));
    await gesture.up();
    await _frames(tester, .6);
    expect(state.index, 1);
    await _frames(tester, 2);
    expect(state.index, 1);
    await _frames(tester, 1.5);
    expect(state.index, greaterThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: EscapePosterCardsResources.load);
    await tester.pumpWidget(
      portView(const EscapePosterCardsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => EscapePosterCards(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
