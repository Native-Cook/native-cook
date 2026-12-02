import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cylinder_month_carousel/cylinder_month_carousel.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cylinder_month_carousel/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cylinder_month_carousel/motion.dart';

import '../support/port_support.dart';

typedef _K = CylinderMonthCarouselMetrics;

CylinderMonthCarouselState _state(WidgetTester tester) =>
    tester.state(find.byType(CylinderMonthCarousel));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFF1B1B1D),
  child: Center(child: CylinderMonthCarousel(previewTime: t)),
);

void main() {
  test('the film turns, flings, turns and spins home', () {
    final film = CylinderMonthCarouselFilm(8, 0);
    for (final (t, card) in const [
      (0.5, 0.0),
      (2.2, 1.0),
      (4.0, 4.0),
      (5.2, 5.0),
      (7.9, 0.0),
    ]) {
      film.at(t);
      expect(film.model.pos.value(t), closeTo(card, .03), reason: 't = $t');
    }
    expect(film.model.captioned, 0);
    expect(film.model.caption.value(7.9), 1);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: _stage, loop: _K.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag turns the drum, 2 s later it goes home and loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const CylinderMonthCarouselDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: one card on at 1 s
      expect(_state(tester).shown.target, 1);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(_state(tester).shown.target, 0);
      expect(await framePixels(tester), equals(first));

      // Drag left by two cards' worth, slowly: the drum lands two cards on.
      final centre = tester.getCenter(find.byType(CylinderMonthCarousel));
      final g = await tester.startGesture(centre);
      for (var i = 1; i <= 20; i++) {
        await g.moveBy(
          const Offset(-20.5, 0),
          timeStamp: Duration(milliseconds: 100 * i),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await g.up(timeStamp: const Duration(milliseconds: 2300));
      expect(_state(tester).owned, isTrue);
      await _play(tester, 1);
      expect(_state(tester).shown.target, 2);
      expect(
        _state(tester).shown.pos.value(_state(tester).clock),
        closeTo(2, .05),
      );

      // A tap on the card to the right brings it to the front.
      await tester.tapAt(centre + const Offset(150, -100));
      await _play(tester, 1);
      expect(_state(tester).shown.target, 3);

      // Quiet for 2 s: the drum goes home and the loop starts over.
      await _play(tester, 2.5);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).shown.target, 0);
      await _play(tester, 1.6);
      expect(_state(tester).shown.target, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no loop, a tap jumps the drum', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const CylinderMonthCarouselDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final centre = tester.getCenter(find.byType(CylinderMonthCarousel));
    await tester.tapAt(centre + const Offset(150, -100));
    await tester.pump();
    expect(_state(tester).shown.target, 1);
    expect(_state(tester).shown.pos.value(_state(tester).clock), 1);
    await _play(tester, .5);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
