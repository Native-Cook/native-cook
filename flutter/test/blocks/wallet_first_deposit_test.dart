import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/wallet_first_deposit/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/wallet_first_deposit/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/wallet_first_deposit/wallet_first_deposit.dart';

import '../support/port_support.dart';

const _scale = 393 / 1206;
const _y0 = 62 - 186 * _scale;
Offset _sheet(double x, double y) => Offset(x * _scale, _y0 + y * _scale);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WalletFirstDeposit(previewTime: t),
      loop: WfdMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the untouched demo plays its first beat', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const WalletFirstDepositDemo()));
    await tester.pump();
    final state = tester.state<WalletFirstDepositState>(
      find.byType(WalletFirstDeposit),
    );
    final first = await framePixels(tester);
    await _frames(tester, 2.2);
    expect(state.phase, closeTo(2.2, .05));
    expect(state.look.frame.fill, greaterThan(.4)); // verification fills
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('banner funds, docked card returns', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const WalletFirstDeposit(autoPlay: false)),
    );
    await tester.pump();
    final state = tester.state<WalletFirstDepositState>(
      find.byType(WalletFirstDeposit),
    );
    expect(state.phase, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.tapAt(_sheet(601.875, 901.9));
    await tester.pump();
    await _frames(tester, 1);
    expect(state.phase, closeTo(2.4, .05)); // starts at 1.4
    await _frames(tester, 4);
    expect(state.phase, WfdMotion.fundedPhase);
    expect(state.look.frame.flight, closeTo(1, .001)); // docked
    await _frames(tester, .5);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tapAt(_sheet(595.5, 268.5));
    await tester.pump();
    await _frames(tester, 1.2);
    expect(state.phase, inExclusiveRange(8.4, 10));
    await _frames(tester, .5);
    expect(state.phase, 0);
    await _frames(tester, .3);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion rests funded and fades on tap', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const WalletFirstDepositDemo(), reduced: true),
    );
    await tester.pump();
    final state = tester.state<WalletFirstDepositState>(
      find.byType(WalletFirstDeposit),
    );
    expect(state.phase, WfdMotion.fundedPhase);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));

    await tester.tapAt(_sheet(595.5, 268.5));
    await tester.pump();
    await _frames(tester, .3);
    expect(state.phase, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
