import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/popup_burn_search/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/popup_burn_search/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/popup_burn_search/popup_burn_search.dart';

import '../support/port_support.dart';

typedef _M = PopupBurnSearchMotion;

PopupBurnSearchState _state(WidgetTester tester) =>
    tester.state(find.byType(PopupBurnSearch));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PopupBurnSearch(previewTime: t),
      loop: _M.loop,
      between: [_M.loop / 4, _M.loop / 2, 5.6, _M.loop * 3 / 4],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts typing the query', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PopupBurnSearchDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final f = _state(tester).frame;
    expect(f.typed, greaterThan(10));
    expect(f.typed, lessThan(_M.query.length));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on search spawns the windows, a tap burns one', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PopupBurnSearchDemo()));
    await tester.pump();
    await _frames(tester, 10);
    const w = 393.0, h = 852.0;
    await tester.tapAt(Offset(_M.buttonX(w), _M.barY(h)));
    await _frames(tester, 60);
    final state = _state(tester);
    expect(state.driver.manual, isTrue);
    for (var i = 0; i < 6; i++) {
      expect(state.frame.spawnAge[i], greaterThanOrEqualTo(0));
    }
    expect(state.frame.status, 1);
    await tester.tapAt(_M.windowRect(5, w, h).center + const Offset(0, 40));
    await _frames(tester, 70);
    expect(state.frame.burnAge[5], greaterThan(1));
    expect(state.frame.status, 6);
    // 2 s after the last touch the rest burns, then the loop comes back.
    await _frames(tester, 60 * 6);
    expect(state.driver.manual, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PopupBurnSearchDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    final f = _state(tester).frame;
    expect(f.typed, _M.query.length);
    expect(f.burstScale, 1);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
