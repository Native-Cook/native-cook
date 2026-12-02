import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/pet_rock_carousel/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/pet_rock_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/pet_rock_carousel/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/pet_rock_carousel/pet_rock_carousel.dart';

import '../support/port_support.dart';

const _loop = PetRockCarouselMotion.loop;

PetRockEngine _engine(WidgetTester tester) =>
    (tester.state(find.byType(PetRockCarousel)) as dynamic).engine
        as PetRockEngine;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: PetRockResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PetRockCarousel(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PetRockCarousel(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses Enter and opens the carousel', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PetRockResources.load);
    await tester.pumpWidget(portView(const PetRockCarouselDemo()));
    await tester.pump();
    final e = _engine(tester);
    expect(e.inCarousel, isFalse);
    await _frames(tester, 120);
    expect(e.inCarousel, isTrue); // Enter at 1.1 s
    expect(e.intro.value, greaterThan(.8));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Enter, a drag to the next rock, a tap squashes it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PetRockResources.load);
    await tester.pumpWidget(portView(const PetRockCarousel(autoPlay: false)));
    await tester.pump();
    final e = _engine(tester);
    await tester.tapAt(const Offset(196, 852 - 34 - 14 - 25));
    await _frames(tester, 60);
    expect(e.inCarousel, isTrue);

    final gesture = await tester.startGesture(const Offset(196, 520));
    for (var i = 1; i <= 8; i++) {
      await gesture.moveBy(
        const Offset(0, -24),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 180));
    await _frames(tester, 90);
    expect(e.focus, greaterThan(0)); // thrown down the carousel
    // The rock that came to rest changes face.
    expect(e.faces[e.focus], isNot(petRocks[e.focus].face));

    await tester.tapAt(const Offset(196, 426));
    await _frames(tester, 6);
    expect(e.squash.value, greaterThan(.3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the title', (tester) async {
    await preparePort(tester, loadResources: PetRockResources.load);
    await tester.pumpWidget(
      portView(const PetRockCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_engine(tester).inCarousel, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
