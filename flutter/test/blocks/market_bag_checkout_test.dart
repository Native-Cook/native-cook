import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/forms/market_bag_checkout/demo.dart';
import 'package:native_cook_free_flutter/blocks/forms/market_bag_checkout/market_bag_checkout.dart';

import '../support/port_support.dart';

const _loop = MarketBagCheckout.loop;

MarketBagCheckoutState _state(WidgetTester tester) =>
    tester.state(find.byType(MarketBagCheckout));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: MarketBagCheckoutResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MarketBagCheckout(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts packing', (tester) async {
    await preparePort(tester, loadResources: MarketBagCheckoutResources.load);
    await tester.pumpWidget(portView(const MarketBagCheckoutDemo()));
    await tester.pump();
    expect(_state(tester).clock.pose.fly[0], 0);
    await _frames(tester, 2);
    final pose = _state(tester).clock.pose;
    expect(pose.fly[0], 1);
    expect(pose.land[0], greaterThan(0));
    expect(pose.fly[2], greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a row packs, holding pays, a tap unpacks', (tester) async {
    await preparePort(tester, loadResources: MarketBagCheckoutResources.load);
    await tester.pumpWidget(portView(const MarketBagCheckout(autoPlay: false)));
    await tester.pump();
    final s = _state(tester);
    final g = s.geometry;
    await tester.tapAt(Offset(200, g.rowY(1)));
    await _frames(tester, .8);
    expect(s.clock.pose.fly[1], 1);
    expect(s.clock.pose.fly[0], 0);
    // Letting go early sets the hold back.
    var hold = await tester.startGesture(Offset(g.centerX, g.buttonY + 28));
    await _frames(tester, .5);
    expect(s.clock.pose.hold, greaterThan(.3));
    await hold.up();
    await _frames(tester, .5);
    expect(s.clock.pose.hold, 0);
    hold = await tester.startGesture(Offset(g.centerX, g.buttonY + 28));
    await _frames(tester, 1.4);
    expect(s.clock.pose.paid, greaterThan(0));
    await hold.up();
    await _frames(tester, 1);
    for (var i = 0; i < 5; i++) {
      expect(s.clock.pose.fly[i], 1);
    }
    await tester.tapAt(Offset(g.centerX, g.buttonY + 28));
    await _frames(tester, 2.5);
    expect(s.clock.pose.paid, -1);
    for (var i = 0; i < 5; i++) {
      expect(s.clock.pose.fly[i], 0);
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: MarketBagCheckoutResources.load);
    await tester.pumpWidget(
      portView(const MarketBagCheckoutDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => MarketBagCheckout(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
