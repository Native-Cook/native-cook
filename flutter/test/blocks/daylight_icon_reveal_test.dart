import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/daylight_icon_reveal/daylight_icon_reveal.dart';
import 'package:native_cook_free_flutter/blocks/splash/daylight_icon_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/daylight_icon_reveal/motion.dart';

import '../support/port_support.dart';

/// The Continue button's centre on the 393x852 phone once the copy has settled.
Offset _button(WidgetTester tester) => tester
    .state<DaylightIconRevealState>(find.byType(DaylightIconReveal))
    .buttonCenter;

void main() {
  testWidgets(
    'the demo plays by itself: the icon rises and the headline comes in',
    (tester) async {
      await preparePort(
        tester,
        loadResources: DaylightIconRevealResources.load,
      );
      await tester.pumpWidget(portView(const DaylightIconRevealDemo()));
      await tester.pump();
      final state = tester.state<DaylightIconRevealState>(
        find.byType(DaylightIconReveal),
      );
      final first = await framePixels(tester);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(tester.takeException(), isNull);
      expect(state.time, closeTo(2, .01));
      expect(DaylightMotion.iconOpacity(state.time, false), 1);
      expect(
        DaylightMotion.reveal(DaylightBlock.title, state.time, false, 1).$1,
        greaterThan(.3),
      );
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('the loop closes on the empty page and every beat paints', (
    tester,
  ) async {
    await preparePort(tester, loadResources: DaylightIconRevealResources.load);
    Widget at(double t) => DaylightIconReveal(previewTime: t);
    await pumpAt(tester, at, 0);
    final first = await framePixels(tester);
    for (final t in [.6, 1.3, 2.2, 3.0, 5.0, 7.4, 8.0]) {
      await pumpAt(tester, at, t);
      expect(await framePixels(tester), isNot(equals(first)), reason: 't = $t');
    }
    await pumpAt(tester, at, DaylightMotion.loop);
    expect(await framePixels(tester), equals(first));
  });

  testWidgets(
    'Continue stops the loop and rewrites the copy; Replay restarts it',
    (tester) async {
      await preparePort(
        tester,
        loadResources: DaylightIconRevealResources.load,
      );
      var continued = 0;
      await tester.pumpWidget(
        portView(DaylightIconReveal(onContinue: () => continued++)),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      final state = tester.state<DaylightIconRevealState>(
        find.byType(DaylightIconReveal),
      );
      await tester.tapAt(_button(tester));
      await tester.pump();
      expect(continued, 1);
      expect(state.began, isTrue);
      expect(state.time, 4);
      await tester.pump(const Duration(seconds: 3));
      expect(state.time, 4); // the loop stays stopped
      expect(tester.hasRunningAnimations, isFalse);

      await tester.tapAt(_button(tester));
      await tester.pump();
      expect(state.began, isFalse);
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.time, closeTo(.5, .02));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a finger on the button holds the clock; 2 s later it settles and restarts',
    (tester) async {
      await preparePort(
        tester,
        loadResources: DaylightIconRevealResources.load,
      );
      await tester.pumpWidget(portView(const DaylightIconReveal()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      final state = tester.state<DaylightIconRevealState>(
        find.byType(DaylightIconReveal),
      );
      final held = state.time;
      final gesture = await tester.startGesture(_button(tester));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(state.time, held);
      expect(state.press, closeTo(1, 1e-6));
      await gesture.moveBy(
        const Offset(0, -200),
      ); // off the button: no Continue
      await gesture.up();
      await tester.pump();
      expect(state.began, isFalse);
      await tester.pump(const Duration(milliseconds: 1900));
      expect(state.time, held);
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.time, 4); // settled
      await tester.pump(const Duration(milliseconds: 400));
      expect(state.time, closeTo(.05, .02)); // the loop again, 0.65 s after
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the settled screen', (tester) async {
    await preparePort(tester, loadResources: DaylightIconRevealResources.load);
    await tester.pumpWidget(
      portView(const DaylightIconReveal(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
