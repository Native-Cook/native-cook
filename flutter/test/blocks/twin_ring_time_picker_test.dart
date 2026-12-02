import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/twin_ring_time_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/twin_ring_time_picker/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/twin_ring_time_picker/twin_ring_time_picker.dart';

import '../support/port_support.dart';

typedef _M = TwinRingTimePickerMotion;

TwinRingTimePickerDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(TwinRingTimePicker)) as dynamic).driver
        as TwinRingTimePickerDriver;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// Design points (402 wide) on the 393 × 852 phone.
const _u = 393 / 402;
final _dy = (852 / _u - 874) / 2;
Offset _at(double x, double y) => Offset(x * _u, (y + _dy) * _u);

void main() {
  test('the script reads 08:30, then 01:00 PM, and closes', () {
    final a = _M.frame(0), b = _M.frame(_M.loop), pm = _M.frame(6.5);
    expect(a.h, 8);
    expect(a.m, 6);
    expect(_M.meridiem(pm.h), 1);
    expect(pm.open, greaterThan(.9));
    expect(b.h, a.h);
    expect(b.ampm, a.ampm);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TwinRingTimePicker(previewTime: t),
      loop: TwinRingTimePicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('plays; a drag on the hours turns them, then it drifts home', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const TwinRingTimePickerDemo()));
    await tester.pump(); // the ticker's zero
    final d = _driver(tester);
    await _frames(tester, 2);
    // The first beat: the minutes rolled round to :00.
    expect(d.auto, isTrue);
    expect(d.frame.m, greaterThan(11));

    final g = await tester.startGesture(_at(90, 495));
    await tester.pump();
    expect(d.auto, isFalse);
    final start = d.frame.h;
    const per = 155 * 3.141592653589793 / 10;
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        Offset(0, per * _u / 10),
        timeStamp: Duration(milliseconds: 50 * i),
      );
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(d.frame.h, closeTo(start + 1, .02));
    await g.up(timeStamp: const Duration(milliseconds: 1500));
    await _frames(tester, 1.5);
    expect(d.frame.h, closeTo(d.frame.h.roundToDouble(), .01));
    await _frames(tester, 5);
    expect(d.auto, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Continue opens the success state', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const TwinRingTimePicker(autoPlay: false)),
    );
    await tester.pump();
    final d = _driver(tester);
    await tester.tapAt(_at(200, 748 + 32));
    await tester.pump();
    await _frames(tester, 1.5);
    expect(d.frame.open, closeTo(1, .02));
    expect(d.frame.fill, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const TwinRingTimePickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_driver(tester).frame.h, 8);
    await tester.pumpWidget(const SizedBox());
  });
}
