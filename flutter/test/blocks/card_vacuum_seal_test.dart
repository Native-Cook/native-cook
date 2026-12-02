import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/card_vacuum_seal/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/card_vacuum_seal/card_vacuum_seal.dart';
import 'package:native_cook_free_flutter/blocks/cards/card_vacuum_seal/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/card_vacuum_seal/driver.dart';
import 'package:native_cook_free_flutter/blocks/cards/card_vacuum_seal/motion.dart';

import '../support/port_support.dart';

const _loop = CardVacuumSealMotion.loop;

CardVacuumSealDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(CardVacuumSeal)) as dynamic).driver
        as CardVacuumSealDriver;

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CardVacuumSealResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => CardVacuumSeal(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CardVacuumSeal(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo plays its first beat', (tester) async {
    await preparePort(tester, loadResources: CardVacuumSealResources.load);
    await tester.pumpWidget(portView(const CardVacuumSealDemo()));
    await tester.pump();
    final d = _driver(tester);
    expect(d.look.p, 1);
    for (var i = 0; i < 66; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    // 1.1 s: the sheet has dropped, the air is out, the label reads "Protect Card" again.
    expect(d.look.p, lessThan(.05));
    expect(d.label, lessThan(.1));
    for (var i = 0; i < 54; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(d.look.p, greaterThan(.5)); // 2 s: the finger-less squeeze refills it
    expect(
      d.sealed,
      isTrue,
    ); // the film's own loop does not toggle the card's state
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holding Protect unseals the card, then the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CardVacuumSealResources.load);
    await tester.pumpWidget(portView(const CardVacuumSealDemo()));
    await tester.pump();
    final d = _driver(tester);
    final s = 393 / 402, dy = 62 - 62 * s;
    final tile = Offset((145 + 56) * s, dy + (367 + 56) * s);
    final gesture = await tester.startGesture(tile);
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(d.look.press, greaterThan(.8));
    expect(d.look.p, lessThan(.2)); // the air is drawn back in while held
    await gesture.up();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(d.sealed, isFalse);
    expect(d.look.p, lessThan(.01));
    // Two seconds after the finger, the film seals again and the loop restarts.
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(d.sealed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the sealed rest frame', (tester) async {
    await preparePort(tester, loadResources: CardVacuumSealResources.load);
    await tester.pumpWidget(
      portView(const CardVacuumSealDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_driver(tester).look.p, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
