import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/holo_cash_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/holo_cash_card/holo_cash_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/holo_cash_card/motion.dart';

import '../support/port_support.dart';

typedef _M = HoloCashCardMotion;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// The card's rows of the frame (the balance under it accrues on its own).
Uint8List _card(Uint8List rgba) =>
    Uint8List.sublistView(rgba, 393 * 4 * 100, 393 * 4 * 340);

void main() {
  test('the script tilts, boosts and rolls the balance back', () {
    expect(_M.ticksAt(3), 10);
    final s = _M.at(1.6);
    expect(s.rx.abs() + s.ry.abs(), greaterThan(3));
    expect(_M.at(5).boost, isTrue);
    expect(_M.at(5).boostK, greaterThan(.9));
    expect(_M.at(7.9).value, _M.start);
    expect(_M.at(7.9).boost, isFalse);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: HoloCashCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HoloCashCard(previewTime: t),
      loop: HoloCashCard.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo tilts the card after 1 s', (tester) async {
    await preparePort(tester, loadResources: HoloCashCardResources.load);
    await tester.pumpWidget(portView(const HoloCashCardDemo()));
    await tester.pump();
    final first = _card(await framePixels(tester));
    await _frames(tester, .8);
    expect(_card(await framePixels(tester)), equals(first));
    await _frames(tester, 1.2);
    expect(_card(await framePixels(tester)), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the eye hides the balance and the sticker boosts', (
    tester,
  ) async {
    await preparePort(tester, loadResources: HoloCashCardResources.load);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const HoloCashCardDemo()));
    await tester.pump();
    await tester.tapAt(const Offset(18 + 357 - 66, 75));
    await tester.pump();
    expect(find.bySemanticsLabel('Show balance'), findsOneWidget);
    expect(find.bySemanticsLabel('Balance hidden'), findsOneWidget);
    final sticker = tester.getRect(
      find.bySemanticsLabel('Boost rewards to 8 percent'),
    );
    await tester.tapAt(sticker.center);
    await tester.pump();
    expect(
      tester
          .getSemantics(find.bySemanticsLabel('Boost rewards to 8 percent'))
          .getSemanticsData()
          .value,
      'On',
    );
    // A drag tilts the card; 2 s after the last touch the script carries on.
    final gesture = await tester.startGesture(const Offset(196, 230));
    await tester.pump();
    await gesture.moveBy(const Offset(60, -60));
    await _frames(tester, .5);
    await gesture.up();
    await _frames(tester, 2.5);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the still balance', (tester) async {
    await preparePort(tester, loadResources: HoloCashCardResources.load);
    await pumpAt(tester, (t) => HoloCashCard(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(portView(const HoloCashCardDemo(), reduced: true));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
