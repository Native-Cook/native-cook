import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/horizon_arc_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/horizon_arc_splash/horizon_arc_splash.dart';

import '../support/port_support.dart';

HorizonArcSplashState _state(WidgetTester tester) =>
    tester.state(find.byType(HorizonArcSplash));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HorizonArcSplash(previewTime: t),
      loop: HorizonArcSplash.loop,
      between: [.7, 1.6, 2.2, 3.2, 4.3, 6, 7.6, 8.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sweeps the rim and fades the words in', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const HorizonArcSplashDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(_state(tester).loopTime, closeTo(2, .02));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap sends a shower without stopping the clock', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const HorizonArcSplashDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    final state = _state(tester);
    expect(state.shower, closeTo(1, .01));
    expect(state.loopTime, closeTo(1.4, .02));
    await tester.pump(const Duration(seconds: 1));
    expect(state.shower, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the welcome page', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const HorizonArcSplashDemo(), reduced: true),
    );
    await tester.pump();
    expect(_state(tester).loopTime, 6);
    final rest = await framePixels(tester);
    await tester.tapAt(const Offset(196, 400));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
