import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cashback_pick_five/cashback_pick_five.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cashback_pick_five/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/cashback_pick_five/motion.dart';

import '../support/port_support.dart';

typedef _M = CpfMotion;
typedef _T = CpfTheme;

CashbackPickFiveState _state(WidgetTester tester) =>
    tester.state(find.byType(CashbackPickFive));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// A row's centre on the 393 pt phone (pin pixels scaled by 393 / 736), unscrolled.
Offset _row(int i) => Offset(300, (_T.listTop + i * _T.pitch) * 393 / _T.pinW);

void main() {
  test('the film picks five, is refused a sixth and puts them back', () {
    final f = CpfFrame();
    _M.frameAt(.5, f);
    expect(f.state.pickCount, 0);
    _M.frameAt(3.2, f);
    expect(f.state.pickCount, 5);
    _M.frameAt(4.6, f);
    expect(f.state.nopeRow, 6);
    expect(f.state.pickCount, 5);
    _M.frameAt(8.9, f);
    expect(f.state.pickCount, 0);
    expect(f.scroll, 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CashbackPickFive(previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays; a tap picks a row, 2 s later it flies home and loops', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const CashbackPickFiveDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2); // the first beats: three picks
    expect(_state(tester).frame.state.pickCount, 3);
    expect(await framePixels(tester), isNot(equals(first)));
    await _play(tester, 7);
    expect(_state(tester).driver.mode, 0);
    expect(_state(tester).frame.state.pickCount, 0);

    // A tap on the third row picks it.
    await tester.tapAt(_row(2));
    await tester.pump();
    expect(_state(tester).driver.mode, 2);
    await _play(tester, .8);
    expect(_state(tester).frame.state.slotOf[2], 0);

    // A drag scrolls the page.
    final g = await tester.startGesture(const Offset(200, 600));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(0, -15),
        timeStamp: Duration(milliseconds: 30 * i),
      );
      await tester.pump(const Duration(milliseconds: 30));
    }
    await g.up(timeStamp: const Duration(milliseconds: 400));
    await tester.pump();
    expect(_state(tester).driver.scroll, greaterThan(100));

    // Quiet for 2 s: the pick flies home, the page scrolls back, the loop starts again.
    await _play(tester, 3.2);
    expect(_state(tester).driver.mode, 0);
    expect(_state(tester).driver.scroll, 0);
    expect(_state(tester).driver.t, inExclusiveRange(0, 1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: no loop, a tap lands at once', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const CashbackPickFiveDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_row(0));
    await tester.pump();
    await tester.pump();
    expect(_state(tester).frame.state.pickCount, 1);
    await _play(tester, .7); // the landing haptic comes 0.5 s after the tap
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
