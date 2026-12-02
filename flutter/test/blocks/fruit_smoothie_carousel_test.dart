import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/fruit_smoothie_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/fruit_smoothie_carousel/fruit_smoothie_carousel.dart';
import 'package:native_cook_free_flutter/blocks/cards/fruit_smoothie_carousel/motion.dart';

import '../support/port_support.dart';

const _loop = FruitSmoothieCarouselMotion.loop;

double _q(WidgetTester tester) =>
    ((tester.state(find.byType(FruitSmoothieCarousel)) as dynamic).selection()
        as double);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: FruitSmoothieCarouselResources.load,
    );
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => FruitSmoothieCarousel(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FruitSmoothieCarousel(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo steps to Blueberry', (tester) async {
    await preparePort(
      tester,
      loadResources: FruitSmoothieCarouselResources.load,
    );
    await tester.pumpWidget(portView(const FruitSmoothieCarouselDemo()));
    await tester.pump();
    expect(_q(tester), 0);
    await _frames(tester, 2);
    expect(_q(tester), closeTo(1, .01));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe goes to the next flavour; a tab picks one', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: FruitSmoothieCarouselResources.load,
    );
    await tester.pumpWidget(
      portView(const FruitSmoothieCarousel(autoPlay: false)),
    );
    await tester.pump();
    await tester.dragFrom(const Offset(300, 450), const Offset(-200, 0));
    await tester.pump();
    await _frames(tester, 1);
    expect(_q(tester), closeTo(1, .01));
    // The "Orange" tab (x = 315 - shift of 133 at Blueberry).
    await tester.tapAt(const Offset(315 - 133 + 30, 754));
    await tester.pump();
    await _frames(tester, 1);
    expect(_q(tester), closeTo(2, .01));
    expect(tester.hasRunningAnimations, isFalse);
    // The menu opens the flavour sheet.
    await tester.tapAt(const Offset(76, 84.5));
    await tester.pump();
    expect(find.text('Kiwi'), findsOneWidget);
    await tester.tap(find.text('Kiwi'));
    await tester.pump();
    await _frames(tester, 1);
    expect(_q(tester), closeTo(3, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(
      tester,
      loadResources: FruitSmoothieCarouselResources.load,
    );
    await tester.pumpWidget(
      portView(const FruitSmoothieCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
