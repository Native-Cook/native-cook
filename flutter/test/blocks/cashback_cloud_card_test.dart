import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/cashback_cloud_card/cashback_cloud_card.dart';
import 'package:native_cook_free_flutter/blocks/rewards/cashback_cloud_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/cashback_cloud_card/motion.dart';

import '../support/port_support.dart';

const _loop = CashbackCloudCardMotion.loop;

CashbackCloudCardFrame _frame(WidgetTester tester) =>
    (tester.state(find.byType(CashbackCloudCard)) as dynamic).frame
        as CashbackCloudCardFrame;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CashbackCloudCardResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => CashbackCloudCard(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CashbackCloudCard(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo squeezes the cloud and starts the rain', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CashbackCloudCardResources.load);
    await tester.pumpWidget(portView(const CashbackCloudCardDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.squeeze, 0);
    await _frames(tester, 2);
    expect(f.squeeze, closeTo(1, .01));
    expect(f.rainU, greaterThan(.5));
    expect(f.fraction, greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holding the cloud squeezes it and rains the coins', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CashbackCloudCardResources.load);
    await tester.pumpWidget(portView(const CashbackCloudCard(autoPlay: false)));
    await tester.pump();
    final f = _frame(tester);
    final gesture = await tester.startGesture(const Offset(196, 62 + 250));
    await _frames(tester, .5);
    expect(f.squeeze, greaterThan(.8));
    expect(f.rainU, greaterThanOrEqualTo(0));
    await gesture.up();
    await _frames(tester, 3);
    expect(f.fraction, 1); // all six coins landed
    await _frames(tester, 6);
    expect(f.rainU, -1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: CashbackCloudCardResources.load);
    await tester.pumpWidget(
      portView(const CashbackCloudCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => CashbackCloudCard(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
