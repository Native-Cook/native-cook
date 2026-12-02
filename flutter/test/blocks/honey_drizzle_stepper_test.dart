import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/honey_drizzle_stepper/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/honey_drizzle_stepper/honey_drizzle_stepper.dart';
import 'package:native_cook_free_flutter/blocks/sliders/honey_drizzle_stepper/motion.dart';

import '../support/port_support.dart';

const _loop = HoneyDrizzleStepperMotion.loop;

HoneyDrizzleStepperState _state(WidgetTester tester) =>
    tester.state(find.byType(HoneyDrizzleStepper));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: HoneyDrizzleStepperResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HoneyDrizzleStepper(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pours more honey', (tester) async {
    await preparePort(tester, loadResources: HoneyDrizzleStepperResources.load);
    await tester.pumpWidget(portView(const HoneyDrizzleStepperDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final f = _state(tester).core.out;
    expect(f.amount, greaterThan(4.5));
    expect(f.number, 5);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plus steps up, a drag up pours more', (tester) async {
    await preparePort(tester, loadResources: HoneyDrizzleStepperResources.load);
    await tester.pumpWidget(portView(const HoneyDrizzleStepperDemo()));
    await tester.pump();
    await _frames(tester, 6);
    final s = _state(tester);
    // + sits at x 300...361, y 776...834.
    final g = await tester.startGesture(const Offset(330, 800));
    await _frames(tester, 24);
    await g.up();
    await _frames(tester, 2);
    expect(s.core.out.number, 3);

    final d = await tester.startGesture(const Offset(200, 300));
    for (var i = 0; i < 10; i++) {
      await d.moveBy(const Offset(0, -12));
      await _frames(tester, 1);
    }
    await d.up();
    await _frames(tester, 24);
    expect(s.core.out.number, 5);
    expect(s.core.ticks, greaterThanOrEqualTo(3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the still photograph', (tester) async {
    await preparePort(tester, loadResources: HoneyDrizzleStepperResources.load);
    await tester.pumpWidget(
      portView(const HoneyDrizzleStepperDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).core.out.still, isTrue);
    expect(_state(tester).core.out.number, 2);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
