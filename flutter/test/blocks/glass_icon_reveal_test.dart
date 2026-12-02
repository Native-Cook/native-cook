import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/glass_icon_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/glass_icon_reveal/glass_icon_reveal.dart';
import 'package:native_cook_free_flutter/blocks/splash/glass_icon_reveal/motion.dart';

import '../support/port_support.dart';

GlassIconRevealState _state(WidgetTester tester) =>
    tester.state(find.byType(GlassIconReveal));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassIconReveal(previewTime: t),
      loop: GlassIconReveal.loop,
      between: [1.75, 2.5, 3.1, 4.6, 5.25, 6.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo floods the icon', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlassIconRevealDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    final t = _state(tester).loopTime;
    expect(t, closeTo(2, .05));
    expect(GlassIconRevealFrame(t).flood, greaterThan(150));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the icon restarts at the flood', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlassIconRevealDemo()));
    await tester.pump();
    await _frames(tester, 3.5);
    await tester.tapAt(const Offset(196.5, 852 * .47));
    await tester.pump();
    expect(
      _state(tester).loopTime,
      closeTo(GlassIconRevealMotion.tapTime, .03),
    );
    await _frames(tester, .5);
    expect(_state(tester).loopTime, closeTo(1.7, .05));
    // Outside the icon nothing happens.
    await tester.tapAt(const Offset(196.5, 120));
    await tester.pump();
    expect(_state(tester).loopTime, closeTo(1.7, .05));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the lit pose', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GlassIconRevealDemo(), reduced: true),
    );
    await tester.pump();
    expect(_state(tester).loopTime, GlassIconRevealMotion.restTime);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
