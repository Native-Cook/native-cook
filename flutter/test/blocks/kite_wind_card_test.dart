import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/kite_wind_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/kite_wind_card/kite_wind_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/kite_wind_card/motion.dart';

import '../support/port_support.dart';

typedef _M = KiteWindCardMotion;

String? _wind(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel('Wind')).getSemanticsData().value;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the loop glides from 12 pm to 3 pm and back', () {
    expect(_M.loopP(.5), 3);
    expect(_M.loopP(2.2), closeTo(4.5, 1e-9));
    expect(_M.loopP(4), 6);
    expect(_M.loopP(7), 3);
    expect(_M.wind(6), 26);
    expect(_M.hour(3), '12 pm');
    expect(_M.hour(6), '3 pm');
    expect(_M.hour(0), '9 am');
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: KiteWindCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => KiteWindCard(previewTime: t),
      loop: KiteWindCard.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts gliding towards 3 pm', (tester) async {
    await preparePort(tester, loadResources: KiteWindCardResources.load);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const KiteWindCardDemo()));
    await tester.pump();
    expect(_wind(tester), startsWith('12 pm'));
    await _frames(tester, 2);
    expect(_wind(tester), startsWith('1 pm'));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag on the card scrubs the hours, then the loop returns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: KiteWindCardResources.load);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const KiteWindCardDemo()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(150, 760));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(31.4 * 2 / 6, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_wind(tester), startsWith('2 pm'));
    await gesture.up();
    await _frames(tester, 1);
    expect(_wind(tester), startsWith('2 pm'));
    await _frames(tester, 2);
    expect(_wind(tester), startsWith('12 pm')); // eased back after 2 s
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds 12 pm with the kite still', (tester) async {
    await preparePort(tester, loadResources: KiteWindCardResources.load);
    await pumpAt(tester, (t) => KiteWindCard(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(portView(const KiteWindCardDemo(), reduced: true));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
