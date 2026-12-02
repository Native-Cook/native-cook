import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/parcel_locker_pickup/artwork.dart';
import 'package:native_cook_free_flutter/blocks/details/parcel_locker_pickup/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/parcel_locker_pickup/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/parcel_locker_pickup/parcel_locker_pickup.dart';

import '../support/port_support.dart';

typedef _M = ParcelLockerPickupMotion;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

ParcelLockerPickupState _state(WidgetTester tester) =>
    tester.state<ParcelLockerPickupState>(find.byType(ParcelLockerPickup));

void main() {
  test('the script rests at both ends and plays its beats between', () {
    final pose = ParcelLockerPickupPose();
    _M.script(0, pose);
    expect(pose.angle, 0);
    expect(pose.sheet, 0);
    _M.script(3.5, pose);
    expect(pose.angle, greaterThan(90));
    expect(pose.digits, 4);
    expect(pose.led, 1);
    _M.script(6, pose);
    expect(pose.sheet, closeTo(1, .01));
    expect(pose.angle, lessThan(3));
    expect(pose.led, 2);
    _M.script(9.99, pose);
    expect(pose.sheet, 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ParcelLockerPickupResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ParcelLockerPickup(previewTime: t),
      loop: ParcelLockerPickup.loop,
      between: [2.5, 5, 8.6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses Open and lights the code', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ParcelLockerPickupResources.load);
    await tester.pumpWidget(portView(const ParcelLockerPickupDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    final state = _state(tester);
    expect(state.driver.automatic, isTrue);
    expect(state.pose.digits, 4); // Open at 1.4 s, the four digits by 1.9 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Open, take the parcel, Done, then the loop returns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ParcelLockerPickupResources.load);
    await tester.pumpWidget(portView(const ParcelLockerPickupDemo()));
    await tester.pump();
    await _frames(tester, .2);
    final state = _state(tester);
    final g = state.geometry!, labels = state.labels!;
    final open = Offset(
      g.width / 2,
      g.sheet(0).top + labels.pickupButtonTop + 26,
    );
    await tester.tapAt(open);
    await tester.pump();
    expect(state.driver.automatic, isFalse);
    expect(state.driver.mode, 1);
    await _frames(tester, 2.5);
    expect(state.pose.angle, closeTo(104, 6));

    await tester.tapAt(g.door.center);
    await tester.pump();
    expect(state.driver.mode, 2);
    await _frames(tester, 1.5);
    expect(state.pose.sheet, closeTo(1, .05));
    expect(state.pose.angle, lessThan(10)); // the door slams after the take

    final done = Offset(
      g.width / 2,
      g.sheet(1).top + labels.receiptButtonTop + 25,
    );
    await tester.tapAt(done);
    await tester.pump();
    expect(state.driver.mode, 3);
    await _frames(tester, 1);
    expect(state.driver.mode, 0);
    expect(state.pose.sheet, 0);
    await _frames(
      tester,
      1.5,
    ); // 2 s after the last touch the script takes over again
    expect(state.driver.automatic, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the closed locker', (tester) async {
    await preparePort(tester, loadResources: ParcelLockerPickupResources.load);
    await tester.pumpWidget(
      portView(const ParcelLockerPickupDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).driver.automatic, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
