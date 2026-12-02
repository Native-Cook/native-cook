import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/aura_wallet_widget/aura_wallet_widget.dart';
import 'package:native_cook_free_flutter/blocks/cards/aura_wallet_widget/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/aura_wallet_widget/machine.dart';
import 'package:native_cook_free_flutter/blocks/cards/aura_wallet_widget/motion.dart';

import '../support/port_support.dart';

AuraWalletWidgetState _state(WidgetTester tester) =>
    tester.state<AuraWalletWidgetState>(find.byType(AuraWalletWidget));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Offset _at(WidgetTester tester, double x, double y) {
  final l = _state(tester).layout!;
  return Offset(l.x + x * l.u, l.y + y * l.u);
}

Future<void> _arrive(WidgetTester tester) async {
  await preparePort(tester, loadResources: AuraWalletWidgetResources.load);
  await tester.pumpWidget(portView(const AuraWalletWidgetDemo()));
  await tester.pump();
  await _frames(tester, 120);
}

void main() {
  testWidgets('the untouched demo arrives and rests', (tester) async {
    await _arrive(tester);
    final m = _state(tester).machine;
    expect(m.drive.shown.value, 1);
    expect(m.drive.entered.value, -1);
    expect(m.drive.phase, AuraPhase.rest);
    expect(m.displayedBalance, 5200250);
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    expect(rest.toSet().length, greaterThan(8));
    await tester.pump();
    expect(await framePixels(tester), equals(rest));
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(find.bySemanticsLabel('Maya'), findsOneWidget);
    expect(find.bySemanticsLabel('Send'), findsOneWidget);
    semantics.dispose();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap arms a friend, Send drops \$60 on the pane', (
    tester,
  ) async {
    await _arrive(tester);
    final m = _state(tester).machine;
    await tester.tapAt(_at(tester, auraSlotX(1), AuraDesign.lipCy));
    await _frames(tester, 30);
    expect(m.drive.phase, AuraPhase.armed);
    expect(m.drive.chosen, 1);
    expect(m.preview, isTrue);
    expect(m.displayedBalance, 5200250 - 6000);
    await tester.tapAt(_at(tester, 300, 324));
    await _frames(tester, 30);
    expect(m.drive.phase, AuraPhase.sending);
    await _frames(tester, 90);
    expect(m.receipt.friend, 1);
    expect(m.balanceCents, 5200250 - 6000);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pulling a friend down climbs the amount and sends on release', (
    tester,
  ) async {
    await _arrive(tester);
    final m = _state(tester).machine;
    final g = await tester.startGesture(
      _at(tester, auraSlotX(2), AuraDesign.lipCy),
    );
    await tester.pump();
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(0, 5),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(m.drive.phase, AuraPhase.pulling);
    expect(m.drive.amount, greaterThanOrEqualTo(30));
    final amount = m.drive.amount;
    await g.up(timeStamp: const Duration(milliseconds: 220));
    await _frames(tester, 6);
    expect(m.drive.phase, AuraPhase.sending);
    await _frames(tester, 90);
    expect(m.receipt.friend, 2);
    expect(m.balanceCents, 5200250 - amount * 100);
    await _frames(tester, 60);
    expect(m.drive.phase, AuraPhase.rest);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: AuraWalletWidgetResources.load);
    await tester.pumpWidget(
      portView(const AuraWalletWidgetDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).machine.drive.shown.value, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
