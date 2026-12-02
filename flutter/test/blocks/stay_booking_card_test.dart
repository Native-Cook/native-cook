import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/stay_booking_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/stay_booking_card/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/stay_booking_card/stay_booking_card.dart';

import '../support/port_support.dart';

const _loop = StayBookingCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

StayBookingCardState _state(WidgetTester tester) =>
    tester.state(find.byType(StayBookingCard));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: StayBookingCardPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => StayBookingCard(previewTime: t),
      loop: _loop,
    );
    // The reservation is on screen at its busiest beat.
    await pumpAt(tester, (t) => StayBookingCard(previewTime: t), 6.8);
    expect(_state(tester).shown.confirm, closeTo(1, .01));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo swipes to the next stay', (tester) async {
    await preparePort(tester, loadResources: StayBookingCardPhotos.load);
    await tester.pumpWidget(portView(const StayBookingCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.pager.pos, 0);
    await _frames(tester, 2);
    expect(state.pager.target, 1);
    expect(state.pager.pos, closeTo(1, .02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe changes one stay and the button reserves it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: StayBookingCardPhotos.load);
    final changes = <int>[], reserves = <int>[];
    await tester.pumpWidget(
      portView(
        Center(
          child: SizedBox(
            width: 393,
            height: 520,
            child: StayBookingCard(
              autoPlay: false,
              onChange: changes.add,
              onReserve: reserves.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final state = _state(tester);
    final card =
        tester.getCenter(find.byType(StayBookingCard)) - const Offset(165, 220);
    final gesture = await tester.startGesture(card + const Offset(250, 150));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _frames(tester, 1);
    expect(state.pager.target, 1);
    expect(state.pager.pos, closeTo(1, .01));
    expect(changes, [1]);

    await tester.tapAt(card + const Offset(212, 403));
    await _frames(tester, 1.6);
    expect(reserves, [1]);
    expect(state.pager.reserved, 1);
    expect(state.pager.confirm, 1);
    await _frames(tester, 3);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: StayBookingCardPhotos.load);
    await tester.pumpWidget(
      portView(const StayBookingCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
