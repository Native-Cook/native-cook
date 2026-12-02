import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/travel_stat_story_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/travel_stat_story_card/travel_stat_story_card.dart';

import '../support/port_support.dart';

final _loop = TravelStatStoryCardMotion.loopFor(3);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TravelStatStoryCardState _state(WidgetTester tester) =>
    tester.state(find.byType(TravelStatStoryCard));

void main() {
  test('a story change blurs, washes a cover over and counts up', () {
    final m = TssMotion()..set(.3, calm: false);
    expect(m.blur, greaterThan(8));
    expect(m.cover, greaterThan(.5));
    expect(m.count(35), lessThan(10));
    m.set(2, calm: false);
    expect(m.blur, 0);
    expect(m.cover, 0);
    expect(m.count(35), 35);
    expect(m.entering(3), 1);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TravelStatStoryCardPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: TravelStatStoryCard(previewTime: t)),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo moves on to the second story', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TravelStatStoryCardPhotos.load);
    await tester.pumpWidget(portView(const TravelStatStoryCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.index, 0);
    await _frames(tester, 2);
    expect(state.index, 1);
    expect(state.elapsed, closeTo(1.1, .05));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap moves on, the loop waits, then resumes', (tester) async {
    await preparePort(tester, loadResources: TravelStatStoryCardPhotos.load);
    final changes = <int>[];
    await tester.pumpWidget(
      portView(Center(child: TravelStatStoryCard(onChange: changes.add))),
    );
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, .3);
    await tester.tap(find.byType(TravelStatStoryCard));
    await tester.pump();
    expect(changes, [1]);
    expect(state.running, isFalse);
    await _frames(tester, 2.6);
    expect(state.running, isTrue);
    expect(state.index, 1);
    await _frames(tester, .4);
    expect(state.index, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without autoPlay a tap settles and the clock stops', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TravelStatStoryCardPhotos.load);
    await tester.pumpWidget(
      portView(const Center(child: TravelStatStoryCard(autoPlay: false))),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tap(find.byType(TravelStatStoryCard));
    await _frames(tester, 3.2);
    expect(_state(tester).index, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TravelStatStoryCardPhotos.load);
    await tester.pumpWidget(
      portView(const TravelStatStoryCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
