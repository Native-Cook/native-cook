import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/tap_ride_pass/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/tap_ride_pass/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/tap_ride_pass/tap_ride_pass.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TapRidePassDriver _driver(WidgetTester tester) =>
    tester.state<TapRidePassState>(find.byType(TapRidePass)).driver;

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: TapRidePassResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TapRidePass(previewTime: t),
      loop: TapRidePassMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo lifts the card toward the reader', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TapRidePassResources.load);
    await tester.pumpWidget(portView(const TapRidePassDemo()));
    await tester.pump();
    final l = TapRidePassGeometry(393, 852, 62, 34);
    final driver = _driver(tester);
    expect(driver.scripted, isTrue);
    await _frames(tester, 2);
    expect(driver.lift, greaterThan(.5));
    expect(driver.cardY, lessThan(l.homeY - 40));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap sends the card to the reader, the ticket prints, Done closes and charges',
    (tester) async {
      await preparePort(tester, loadResources: TapRidePassResources.load);
      await tester.pumpWidget(portView(const TapRidePass()));
      await tester.pump();
      final l = TapRidePassGeometry(393, 852, 62, 34);
      final driver = _driver(tester);
      await tester.tapAt(Offset(l.homeX, l.homeY));
      await _frames(tester, 1.5);
      expect(driver.mode, 5);
      await _frames(tester, 3);
      expect(driver.ticketProgress, closeTo(1, .001));
      expect(driver.roll, closeTo(1, .001));
      await tester.tapAt(
        Offset(
          l.width / 2,
          l.ticketY + TapRidePassGeometry.ticketHeight / 2 + 46,
        ),
      );
      await _frames(tester, 1.5);
      expect(driver.mode, 0);
      expect(driver.ticketProgress, 0);
      expect(driver.balance, closeTo(15.65, 1e-9));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a drag onto the reader docks the card', (tester) async {
    await preparePort(tester, loadResources: TapRidePassResources.load);
    await tester.pumpWidget(portView(const TapRidePass()));
    await tester.pump();
    final l = TapRidePassGeometry(393, 852, 62, 34);
    final driver = _driver(tester);
    final g = await tester.startGesture(Offset(l.homeX, l.homeY));
    final to = Offset(l.readerX - l.homeX, l.readerY - l.homeY);
    for (var i = 1; i <= 30; i++) {
      await g.moveTo(Offset(l.homeX, l.homeY) + to * (i / 30));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _frames(tester, .3);
    expect(driver.mode, anyOf(4, 5));
    await g.up();
    await _frames(tester, 1);
    expect(driver.mode, 5);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TapRidePassResources.load);
    await tester.pumpWidget(portView(const TapRidePassDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
