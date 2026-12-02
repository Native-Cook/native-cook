import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/liquid_charge_capsule/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/liquid_charge_capsule/liquid_charge_capsule.dart';

import '../support/port_support.dart';

const _loop = LiquidChargeCapsule.loop;

LiquidChargeCapsuleState _state(WidgetTester tester) =>
    tester.state(find.byType(LiquidChargeCapsule));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: LiquidChargeCapsuleResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LiquidChargeCapsule(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sloshes', (tester) async {
    await preparePort(tester, loadResources: LiquidChargeCapsuleResources.load);
    await tester.pumpWidget(portView(const LiquidChargeCapsuleDemo()));
    await tester.pump();
    expect(_state(tester).phase, 0);
    await _frames(tester, 2);
    expect(_state(tester).phase, greaterThan(.3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag tilts the liquid, which settles back', (tester) async {
    await preparePort(tester, loadResources: LiquidChargeCapsuleResources.load);
    await tester.pumpWidget(portView(const LiquidChargeCapsuleDemo()));
    await tester.pump();
    final s = _state(tester);
    final g = await tester.startGesture(const Offset(196, 440));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(8, 6));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.held, isTrue);
    expect(s.tilt, greaterThan(5));
    expect(s.level, greaterThan(5));
    await g.up();
    await _frames(tester, 2.8);
    expect(s.drag, Offset.zero);
    expect(s.tilt, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: LiquidChargeCapsuleResources.load);
    await tester.pumpWidget(
      portView(const LiquidChargeCapsuleDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => LiquidChargeCapsule(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
