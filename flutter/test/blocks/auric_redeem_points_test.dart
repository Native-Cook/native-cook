import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/auric_redeem_points/artwork.dart';
import 'package:native_cook_free_flutter/blocks/rewards/auric_redeem_points/auric_redeem_points.dart';
import 'package:native_cook_free_flutter/blocks/rewards/auric_redeem_points/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/auric_redeem_points/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

AuricRedeemPointsState _state(WidgetTester tester) =>
    tester.state<AuricRedeemPointsState>(find.byType(AuricRedeemPoints));

void main() {
  test('the coin presses, celebrates, turns and comes to rest', () {
    expect(AuricRedeemPointsMotion.preview(0).atRest, isTrue);
    expect(AuricRedeemPointsMotion.preview(.95).scaleY, lessThan(.92));
    expect(AuricRedeemPointsMotion.preview(1.2).light, greaterThan(.3));
    expect(AuricRedeemPointsMotion.preview(3.3).yaw, greaterThan(10));
    expect(AuricRedeemPointsMotion.preview(7).atRest, isTrue);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: AuricRedeemPointsResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => AuricRedeemPoints(previewTime: t),
      loop: AuricRedeemPoints.loop,
      between: [1.1, 3.3, 5.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses and releases the coin in 2 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: AuricRedeemPointsResources.load);
    await tester.pumpWidget(portView(const AuricRedeemPointsDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 1.1);
    expect(_state(tester).pose.light, greaterThan(.2)); // the released flash
    await _frames(tester, .9);
    expect(_state(tester).pose.atRest, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag tilts the coin; Redeem opens the details; X closes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: AuricRedeemPointsResources.load);
    await tester.pumpWidget(portView(const AuricRedeemPointsDemo()));
    await tester.pump();
    final state = _state(tester);
    final gesture = await tester.startGesture(AuricLayout.mint);
    await tester.pump(const Duration(milliseconds: 150));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.pose.scaleY, closeTo(.9, .01));
    expect(state.pose.yaw, greaterThan(10));
    await gesture.up();
    await _frames(tester, .2);
    expect(state.pose.light, greaterThan(.1)); // the release flash
    await _frames(tester, 1.2);
    expect(
      state.pose.yaw.abs(),
      lessThan(.5),
    ); // sprung back, the loop still waits

    await tester.tapAt(AuricLayout.redeem.center);
    await tester.pump();
    expect(state.detailsVisible, isTrue);
    await _frames(tester, .5);
    expect(state.detailsReady, isTrue);
    expect(state.detailProgress, closeTo(1, .02));
    await tester.tapAt(AuricLayout.close.center);
    await tester.pump();
    await _frames(tester, .3);
    expect(state.detailsVisible, isFalse);

    await tester.tapAt(AuricLayout.claim.center);
    await tester.pump();
    expect(state.message, isNotNull);
    await _frames(tester, .3);
    await tester.tapAt(AuricLayout.alertOk.center);
    await tester.pump();
    expect(state.message, isNull);
    await _frames(tester, 2.2); // released, 2 s, then the loop restarts at rest
    expect(state.pose.atRest, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the coin at rest', (tester) async {
    await preparePort(tester, loadResources: AuricRedeemPointsResources.load);
    await pumpAt(tester, (t) => AuricRedeemPoints(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(
      portView(const AuricRedeemPointsDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
