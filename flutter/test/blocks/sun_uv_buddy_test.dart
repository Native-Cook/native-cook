import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sheets/sun_uv_buddy/demo.dart';
import 'package:native_cook_free_flutter/blocks/sheets/sun_uv_buddy/motion.dart';
import 'package:native_cook_free_flutter/blocks/sheets/sun_uv_buddy/sun_uv_buddy.dart';

import '../support/port_support.dart';

const _loop = SunUvBuddyMotion.loop;
const _k = 393 / SunUvBuddyTheme.refW;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SunUvBuddyState _state(WidgetTester tester) =>
    tester.state(find.byType(SunUvBuddy));

Offset _bar(double hour) => Offset(
  (SunUvBuddyTheme.barsX0 +
          SunUvBuddyTheme.barsW / 2 +
          hour * (SunUvBuddyTheme.barsW + SunUvBuddyTheme.barsGap)) *
      _k,
  740 * _k,
);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SunUvBuddy(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo scrubs towards the evening', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SunUvBuddyDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.live.hour, 3);
    await _frames(tester, 2);
    expect(state.live.hour, greaterThan(6));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag along the bars picks an hour, a chip picks a day', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SunUvBuddy(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final gesture = await tester.startGesture(_bar(3));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(_bar(3 + i * .5));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // The finger rests: each still move decays the reported speed.
    for (var i = 0; i < 12; i++) {
      await gesture.moveTo(_bar(8));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _frames(tester, 1);
    expect(state.live.hour, closeTo(8, .02));

    await tester.tapAt(const Offset((-6 + 37) * _k, 148 * _k));
    await _frames(tester, 1);
    expect(state.live.to, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SunUvBuddyDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
