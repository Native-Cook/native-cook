import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/frosted_destination_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/frosted_destination_carousel/frosted_destination_carousel.dart';
import 'package:native_cook_free_flutter/blocks/cards/frosted_destination_carousel/motion.dart';

import '../support/port_support.dart';

const _loop = FrostedDestinationCarouselMotion.loop;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(FrostedDestinationCarousel)) as dynamic;

Widget _centred(Widget child) => Center(
  child: SizedBox(height: 440, width: double.infinity, child: child),
);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: FrostedDestinationCarouselResources.load,
    );
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(
        tester,
        (t) => FrostedDestinationCarousel(previewTime: t),
        t,
      );
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FrostedDestinationCarousel(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo steps to Dubai', (tester) async {
    await preparePort(
      tester,
      loadResources: FrostedDestinationCarouselResources.load,
    );
    await tester.pumpWidget(portView(const FrostedDestinationCarouselDemo()));
    await tester.pump();
    final s = _state(tester);
    expect(s.target, 1);
    await _frames(tester, 1.7);
    expect(s.target, 2);
    expect((s.scroll as FdcSpring).value(s.time as double), closeTo(2, .02));
    expect((s.lifts[2] as FdcSpring).value(s.time as double), closeTo(1, .05));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe moves one card; a tap selects a card', (tester) async {
    await preparePort(
      tester,
      loadResources: FrostedDestinationCarouselResources.load,
    );
    await tester.pumpWidget(
      portView(_centred(const FrostedDestinationCarousel(autoPlay: false))),
    );
    await tester.pump();
    final s = _state(tester);
    await tester.dragFrom(const Offset(250, 426), const Offset(-120, 0));
    await tester.pump();
    await _frames(tester, 1.5);
    expect(s.target, 2);
    expect(s.selected, 2);
    // The card on the left (Indonesia) is tapped back.
    await tester.tapAt(const Offset(30, 426));
    await tester.pump();
    await _frames(tester, 1.5);
    expect(s.target, 1);
    await _frames(tester, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(
      tester,
      loadResources: FrostedDestinationCarouselResources.load,
    );
    await tester.pumpWidget(
      portView(const FrostedDestinationCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
