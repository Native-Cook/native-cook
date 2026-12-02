import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/expanding_trip_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/expanding_trip_card/expanding_trip_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/expanding_trip_card/motion.dart';

import '../support/port_support.dart';

const _loop = ExpandingTripCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

ExpandingTripCardState _state(WidgetTester tester) =>
    tester.state(find.byType(ExpandingTripCard));
double _pos(ExpandingTripCardState s) => s.shown.pos.at(s.shownTime);
double _open(ExpandingTripCardState s) => s.shown.open.at(s.shownTime);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ExpandingTripCardPhotos.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, 5.0, _loop]) {
      await pumpAt(tester, (t) => ExpandingTripCard(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ExpandingTripCard(previewTime: t),
      loop: _loop,
      between: [1.2, 5.0],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo slides to the next trip', (tester) async {
    await preparePort(tester, loadResources: ExpandingTripCardPhotos.load);
    await tester.pumpWidget(portView(const ExpandingTripCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(_pos(state), 0);
    await _frames(tester, 2);
    expect(_pos(state), closeTo(1, .02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe moves one card, a tap opens it, close brings it back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ExpandingTripCardPhotos.load);
    await tester.pumpWidget(portView(const ExpandingTripCard(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final panel =
        tester.getCenter(find.byType(ExpandingTripCard)) -
        const Offset(170, 300);
    final gesture = await tester.startGesture(panel + const Offset(250, 250));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _frames(tester, 1.5);
    expect(_pos(state), closeTo(1, .01));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tapAt(panel + const Offset(100, 250));
    await _frames(tester, 1.5);
    expect(state.live.isOpen, isTrue);
    expect(state.live.openIndex, 1);
    expect(_open(state), closeTo(1, .01));

    await tester.tapAt(panel + const Offset(38, 40));
    await _frames(tester, 1.5);
    expect(state.live.isOpen, isFalse);
    expect(_open(state), closeTo(0, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ExpandingTripCardPhotos.load);
    await tester.pumpWidget(
      portView(const ExpandingTripCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
