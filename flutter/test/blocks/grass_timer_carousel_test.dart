import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/grass_timer_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/grass_timer_carousel/grass_timer_carousel.dart';
import 'package:native_cook_free_flutter/blocks/cards/grass_timer_carousel/motion.dart';

import '../support/port_support.dart';

const _loop = GrassTimerCarouselTiming.loop;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(GrassTimerCarousel));
GrassTimerCarouselFrame _frame(WidgetTester tester) =>
    _state(tester).frame as GrassTimerCarouselFrame;
GrassTimerCarouselController _controller(WidgetTester tester) =>
    _state(tester).controller as GrassTimerCarouselController;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// A point given in the 402 pt reference space, on screen.
Offset _at(WidgetTester tester, double x, double y) {
  final s = _state(tester);
  return Offset(
    x * (s.scale as double),
    (s.originY as double) + y * (s.scale as double),
  );
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GrassTimerCarouselResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GrassTimerCarousel(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GrassTimerCarousel(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo holds the chip', (tester) async {
    await preparePort(tester, loadResources: GrassTimerCarouselResources.load);
    await tester.pumpWidget(portView(const GrassTimerCarouselDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.morph, 0);
    await _frames(tester, 120); // 2 s: the hold is under way
    expect(f.phase, GrassTimerCarouselPhase.pressing);
    expect(f.pressProgress, greaterThan(.4));
    await _frames(tester, 60); // 3 s: the card is becoming the lens
    expect(f.morph, greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tap starts the timer, Stop returns, a swipe picks Quiet Day', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GrassTimerCarouselResources.load);
    await tester.pumpWidget(
      portView(const GrassTimerCarousel(autoPlay: false)),
    );
    await tester.pump();
    final f = _frame(tester), c = _controller(tester);
    await tester.tapAt(_at(tester, 79, 282));
    await _frames(tester, 70);
    expect(f.phase, GrassTimerCarouselPhase.active);
    expect(f.timerOpacity, closeTo(1, 1e-6));
    await _frames(tester, 70);
    expect(f.remainingSeconds, lessThan(8 * 3600));
    await tester.tapAt(
      tester.getCenter(find.bySemanticsLabel('Stop focus timer')),
    );
    await _frames(tester, 60);
    expect(f.phase, GrassTimerCarouselPhase.idle);
    expect(f.morph, 0);
    final g = await tester.startGesture(_at(tester, 200, 150));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(Offset(-14 * (_state(tester).scale as double), 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await _frames(tester, 60);
    expect(c.selectedCard, 1);
    expect(f.carouselOffset.abs(), lessThan(1));
    expect(find.bySemanticsLabel('Start 1 day focus timer'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds still and fades the timer in', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GrassTimerCarouselResources.load);
    await tester.pumpWidget(
      portView(const GrassTimerCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(
      tester.getCenter(find.bySemanticsLabel('Start 8 hrs focus timer')),
    );
    await _frames(tester, 15);
    final f = _frame(tester);
    expect(f.morph, 0);
    expect(f.timerOpacity, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
