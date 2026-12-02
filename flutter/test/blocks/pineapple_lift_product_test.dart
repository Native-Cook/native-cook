import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/pineapple_lift_product/art.dart';
import 'package:native_cook_free_flutter/blocks/details/pineapple_lift_product/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/pineapple_lift_product/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/pineapple_lift_product/pineapple_lift_product.dart';

import '../support/port_support.dart';

const _loop = PineappleLiftProductMotion.loop;

PineappleLiftFrame _frame(WidgetTester tester) {
  final s = tester.state(find.byType(PineappleLiftProduct)) as dynamic;
  return (s.shown() as (PineappleLiftFrame, double)).$1;
}

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: PineappleLiftResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PineappleLiftProduct(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PineappleLiftProduct(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo lifts the top and bursts the juice', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PineappleLiftResources.load);
    await tester.pumpWidget(portView(const PineappleLiftProductDemo()));
    await tester.pump();
    expect(_frame(tester).open, 0);
    await _frames(tester, 120);
    final f = _frame(tester);
    expect(f.open, greaterThan(.5)); // lifted from 1.15 s
    expect(f.rise, greaterThan(.3));
    expect(f.bursts, 1); // the ring of drops at 1.45 s
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag up lifts the top, release springs it shut, a tap hops', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PineappleLiftResources.load);
    await tester.pumpWidget(
      portView(const PineappleLiftProduct(autoPlay: false)),
    );
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(196, 420));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, -16));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(_frame(tester).open, greaterThan(.6));
    expect(_frame(tester).bursts, 1); // past 0.55 it splashes
    await gesture.up();
    await _frames(tester, 60);
    expect(_frame(tester).open, lessThan(.1));

    await tester.tapAt(const Offset(196, 420));
    await _frames(tester, 12);
    expect(_frame(tester).open, greaterThan(.1)); // the hop
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the open product shot', (tester) async {
    await preparePort(tester, loadResources: PineappleLiftResources.load);
    await tester.pumpWidget(
      portView(const PineappleLiftProductDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_frame(tester).open, 1);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
