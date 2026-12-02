import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/poster_morph_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/poster_morph_carousel/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/poster_morph_carousel/poster_morph_carousel.dart';

import '../support/port_support.dart';

typedef _M = PosterMorphCarouselMotion;

PosterMorphCarouselState _state(WidgetTester tester) =>
    tester.state<PosterMorphCarouselState>(find.byType(PosterMorphCarousel));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('stops, changes and slats', () {
    expect(_M.index(0), 0);
    expect(_M.index(.95), 0);
    expect(_M.index(1.6), 1);
    expect(_M.index(1.275), closeTo(.5, 1e-9));
    expect(_M.slat(0, 1), 1);
    expect(_M.slat(5, .1), 0);
    expect(_M.step(-.5), 0);
    expect(_M.modulo(-1), 4);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PosterMorphCarousel(previewTime: t),
      loop: PosterMorphCarousel.loop,
      between: [1.3, 2, 4.2, 6, 7.8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo changes to the second poster within two seconds',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const PosterMorphCarouselDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final state = _state(tester);
      expect(state.index, 0);
      await _frames(tester, 1.3);
      expect(state.index, inExclusiveRange(0, 1));
      await _frames(tester, .7);
      expect(tester.takeException(), isNull);
      expect(state.index, 1);
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a drag scrubs and snaps to the nearest poster', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PosterMorphCarousel(autoPlay: false)),
    );
    await tester.pump();
    final state = _state(tester);
    final gesture = await tester.startGesture(const Offset(320, 400));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(Offset(320 - 30.0 * i, 400));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.index, closeTo(300 / 260, 1e-6));
    await gesture.up();
    await tester.pump();
    await _frames(tester, .5);
    expect(state.index, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first poster', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PosterMorphCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).index, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
