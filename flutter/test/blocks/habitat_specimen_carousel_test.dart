import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/habitat_specimen_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/habitat_specimen_carousel/driver.dart';
import 'package:native_cook_free_flutter/blocks/cards/habitat_specimen_carousel/habitat_specimen_carousel.dart';
import 'package:native_cook_free_flutter/blocks/cards/habitat_specimen_carousel/motion.dart';

import '../support/port_support.dart';

const _loop = hscLoop;

HscDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(HabitatSpecimenCarousel)) as dynamic).driver
        as HscDriver;

HabitatSpecimenCarouselLayout _layout(WidgetTester tester) =>
    (tester.state(find.byType(HabitatSpecimenCarousel)) as dynamic).layout
        as HabitatSpecimenCarouselLayout;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: HabitatSpecimenCarouselResources.load,
    );
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => HabitatSpecimenCarousel(previewTime: t), t);
    }
    // Mid-move frames of each specimen's signature, and a crossing.
    for (final t in [1.5, 6.0, 10.5, 3.6, 12.6]) {
      await pumpAt(tester, (t) => HabitatSpecimenCarousel(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HabitatSpecimenCarousel(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo performs the first move', (tester) async {
    await preparePort(
      tester,
      loadResources: HabitatSpecimenCarouselResources.load,
    );
    await tester.pumpWidget(portView(const HabitatSpecimenCarouselDemo()));
    await tester.pump();
    final d = _driver(tester);
    expect(d.position, 0);
    await _frames(tester, 120);
    // 2 s: Charizard rests and is mid-way through its move (it starts at 0.55 s, lasts 1.8 s).
    expect(d.selectedIndex, 0);
    expect(d.power.value, closeTo((2 - .55) / 1.8, .03));
    expect(d.fx.value, closeTo(1.45, .03));
    // 3.7 s: the first crossing is under way.
    await _frames(tester, 100);
    expect(d.position, inExclusiveRange(.05, .95));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag pages, a tap performs, the demo comes back', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: HabitatSpecimenCarouselResources.load,
    );
    await tester.pumpWidget(portView(const HabitatSpecimenCarouselDemo()));
    await tester.pump();
    final d = _driver(tester), l = _layout(tester);
    final centre = Offset(l.w / 2, l.heroTop + l.heroHeight / 2);
    final g = await tester.startGesture(centre);
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(-16, 0),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(d.manual, isTrue);
    expect(d.rawPosition.value, greaterThan(.4));
    await g.up(timeStamp: const Duration(milliseconds: 220));
    await _frames(tester, 60);
    expect(d.selectedIndex, 1);
    expect(d.rawPosition.value, closeTo(1, .02));
    await tester.tapAt(centre);
    await _frames(tester, 30);
    expect(d.powerIndex, 1);
    expect(d.power.value, greaterThan(.2));
    // 1.8 s for the move, then 2 s of quiet: the demo resumes at this specimen's slot.
    await _frames(tester, 240);
    expect(d.manual, isFalse);
    expect(d.selectedIndex, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hold pets the specimen', (tester) async {
    await preparePort(
      tester,
      loadResources: HabitatSpecimenCarouselResources.load,
    );
    await tester.pumpWidget(portView(const HabitatSpecimenCarouselDemo()));
    await tester.pump();
    final d = _driver(tester), l = _layout(tester);
    final g = await tester.startGesture(
      Offset(l.w / 2, l.heroTop + l.heroHeight / 2),
    );
    await _frames(tester, 40);
    expect(d.pet.value, greaterThan(.5));
    await g.up();
    await _frames(tester, 30);
    expect(d.pet.value, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion holds the rest frame', (tester) async {
    await preparePort(
      tester,
      loadResources: HabitatSpecimenCarouselResources.load,
    );
    await tester.pumpWidget(
      portView(const HabitatSpecimenCarouselDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 10);
    final first = await framePixels(tester);
    await _frames(tester, 50);
    expect(await framePixels(tester), equals(first));
    final d = _driver(tester);
    await _frames(tester, 300);
    expect(d.position, 0);
    expect(d.power.value, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
