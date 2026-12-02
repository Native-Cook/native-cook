import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/mood_card_shuffle/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/mood_card_shuffle/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/mood_card_shuffle/mood_card_shuffle.dart';

import '../support/port_support.dart';

typedef _D = MoodCardShuffleMath;

MoodCardShuffleState _state(WidgetTester tester) =>
    tester.state<MoodCardShuffleState>(find.byType(MoodCardShuffle));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test(
    'the drum: front upright, peeks turned away, a reshuffle edge-on mid-way',
    () {
      final p = MoodCardShufflePose();
      _D.poseOf(
        p,
        0,
        progress: 0,
        heading: 1,
        shuffle: 0,
        reduced: false,
        cardW: 267,
      );
      expect((p.x, p.y, p.scale, p.turn, p.text), (0, 0, 1, 0, 1));
      _D.poseOf(
        p,
        1,
        progress: 0,
        heading: 1,
        shuffle: 0,
        reduced: false,
        cardW: 267,
      );
      expect(p.x, closeTo(.25 * 267, 1e-9));
      expect(p.turn, closeTo(16, 1e-9));
      expect(_D.shuffleTurnOf(.5), closeTo(90, 1e-9));
      expect(MoodCardShuffleMetrics.cardSize(393), (267, 224));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MoodCardShuffleResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MoodCardShuffle(previewTime: t),
      loop: MoodCardShuffle.loop,
      between: [3.5, 4.3, 7.0, 10.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns its first card within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MoodCardShuffleResources.load);
    await tester.pumpWidget(portView(const MoodCardShuffleDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final engine = _state(tester).engine;
    expect(engine.frontPlace.name, 'Mù Cang Chải');
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(engine.progress, greaterThan(.5));
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, .5);
    expect(engine.frontPlace.name, 'Black Forest');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe turns the deck, a chip reshuffles it', (tester) async {
    await preparePort(tester, loadResources: MoodCardShuffleResources.load);
    String? mood;
    await tester.pumpWidget(
      portView(MoodCardShuffle(autoPlay: false, onMoodChange: (m) => mood = m)),
    );
    await tester.pump();
    final state = _state(tester);
    final engine = state.engine;
    final deck = Offset(196.5, engine.deckMidY);
    final gesture = await tester.startGesture(deck);
    for (var i = 1; i <= 8; i++) {
      await gesture.moveBy(
        const Offset(-20, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 150));
    await _frames(tester, 1.5);
    expect(engine.progress, closeTo(1, 1e-6));
    expect(engine.frontPlace.name, 'Black Forest');

    // "Nature" is the second chip.
    final l = state.layout;
    await tester.tapAt(Offset(l.chipX[1] + l.chipW[1] / 2, l.chipsTop + 22));
    await tester.pump();
    expect(engine.shuffling, isTrue);
    await _frames(tester, 1.5);
    expect(mood, 'Nature');
    expect(engine.shuffling, isFalse);
    expect(engine.frontPlace.name, 'Hoàng Su Phì');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: MoodCardShuffleResources.load);
    await tester.pumpWidget(
      portView(const MoodCardShuffleDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
