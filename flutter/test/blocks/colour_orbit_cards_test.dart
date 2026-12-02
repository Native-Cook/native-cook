import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/colour_orbit_cards/colour_orbit_cards.dart';
import 'package:native_cook_free_flutter/blocks/cards/colour_orbit_cards/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/colour_orbit_cards/motion.dart';

import '../support/port_support.dart';

const _loop = ColourOrbitCardsMotion.loop;

double _time(WidgetTester tester) =>
    (tester.state(find.byType(ColourOrbitCards)) as dynamic).time as double;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => ColourOrbitCards(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ColourOrbitCards(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns the orbit', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ColourOrbitCardsDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(_time(tester), closeTo(2, .05));
    expect(
      ColourOrbitCardsMotion.turn(_time(tester)),
      closeTo(120, 1),
    ); // the first step is done
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag orbits the cards, a tap brings the next print forward', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ColourOrbitCards(autoPlay: false)));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(100, 340));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(
        const Offset(9, 0),
        timeStamp: Duration(milliseconds: 40 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_time(tester), closeTo(1, .01)); // 90 pt = one second of the loop
    await gesture.up(timeStamp: const Duration(milliseconds: 440));
    await _frames(tester, 3);
    expect(_time(tester), 0); // eased back to rest
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tapAt(const Offset(196, 340));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(_time(tester), closeTo(2.5, .01));
    await _frames(tester, 3);
    expect(_time(tester), 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ColourOrbitCardsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => ColourOrbitCards(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
