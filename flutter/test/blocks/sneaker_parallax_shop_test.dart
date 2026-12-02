import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/sneaker_parallax_shop/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/sneaker_parallax_shop/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/sneaker_parallax_shop/sneaker_parallax_shop.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<SneakerParallaxShopState> _open(
  WidgetTester tester, {
  bool reduced = false,
  bool autoPlay = true,
}) async {
  await preparePort(tester, loadResources: SpsPhotos.load);
  await tester.pumpWidget(
    portView(
      autoPlay
          ? const SneakerParallaxShopDemo()
          : const SneakerParallaxShop(autoPlay: false),
      reduced: reduced,
    ),
  );
  await tester.pump();
  return tester.state<SneakerParallaxShopState>(
    find.byType(SneakerParallaxShop),
  );
}

void main() {
  test('the script swipes, opens and comes back', () {
    expect(SpsMotion.automatic(0).q, 0);
    expect(SpsMotion.automatic(2.6).q, closeTo(2, 1e-9));
    expect(SpsMotion.automatic(4).e, 1);
    expect(SpsMotion.automatic(7.49).q, closeTo(0, 1e-6));
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester, loadResources: SpsPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SneakerParallaxShop(previewTime: t),
      loop: SneakerParallaxShop.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo swipes to the next shoe', (tester) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(state.frame.q, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a swipe moves to the next card, a tap opens it, a drag down closes it',
    (tester) async {
      final state = await _open(tester, autoPlay: false);
      await tester.timedDragFrom(
        const Offset(250, 360),
        const Offset(-200, 0),
        const Duration(milliseconds: 300),
      );
      await _frames(tester, .8);
      expect(state.frame.q, closeTo(1, 1e-6));
      await tester.tapAt(const Offset(200, 360));
      await _frames(tester, 1);
      expect(state.frame.e, closeTo(1, 1e-6));
      expect(state.frame.detail, 1);
      await tester.timedDragFrom(
        const Offset(200, 400),
        const Offset(0, 200),
        const Duration(milliseconds: 400),
      );
      await _frames(tester, 1);
      expect(state.frame.e, closeTo(0, 1e-6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the open detail page', (tester) async {
    final state = await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(state.frame.e, 1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
