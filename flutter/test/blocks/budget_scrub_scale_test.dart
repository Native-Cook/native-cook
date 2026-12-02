import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/budget_scrub_scale/budget_scrub_scale.dart';
import 'package:native_cook_free_flutter/blocks/pickers/budget_scrub_scale/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/budget_scrub_scale/motion.dart';

import '../support/port_support.dart';

typedef _Model = BudgetScrubScaleModel;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(BudgetScrubScale)) as dynamic).model as _Model;

const _setup = BudgetScrubScaleSetup(
  amounts: [400, 650, 170, 320, 540],
  thresholds: [0, 600, 1200],
);

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo's panel on the port screen: 340 x 468, centred on a 520 pt stage under the 62 pt status bar.
const _origin = Offset((393 - 340) / 2, 62 + (852 - 62 - 34 - 520) / 2 + 26);

void main() {
  test(
    'the film flings to 900 and 1,600, opens Grocery and comes back to Cafe at 400',
    () {
      var m = _Model.filmAt(0, _setup);
      expect(m.value, 400);
      m = _Model.filmAt(2.2, _setup);
      expect(m.value, 900);
      expect(m.verdict, 1);
      m = _Model.filmAt(3.5, _setup);
      expect(m.value, 1600);
      expect(m.verdict, 2);
      expect(m.presence[3], 1);
      m = _Model.filmAt(4.8, _setup);
      expect(m.selected, 1);
      expect(m.value, 650);
      m = _Model.filmAt(6.95, _setup);
      expect(m.selected, 0);
      expect(m.value, 400);
      expect(m.verdict, 0);
      expect(m.moving, isTrue); // autoplay keeps the clock running
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: BudgetScrubScale(previewTime: t)),
      loop: BudgetScrubScale.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag scrubs the ruler, a chip opens its category, then it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const BudgetScrubScaleDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(tester, 2); // the first beat: the ruler is flung to 900
      expect(m.playing, isTrue);
      expect(m.value, closeTo(900, 1));
      expect(await framePixels(tester), isNot(equals(first)));

      // A slow drag left by ten marks adds 100, and the ruler snaps on the mark.
      final g = await tester.startGesture(_origin + const Offset(200, 300));
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(-14, 0),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(m.playing, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      await g.up(timeStamp: const Duration(milliseconds: 500));
      await _play(tester, .8);
      expect(m.amounts[0], closeTo(1000, 10));
      expect(m.value, m.amounts[0]);

      // A tap on Taxi (the third chip, right of the open Cafe pill) opens it and runs the ruler to 170.
      await tester.tapAt(
        _origin + const Offset(24 + 150 + 16 + 52 + 16 + 26, 56),
      );
      await _play(tester, .8);
      expect(m.selected, 2);
      expect(m.value, 170);

      // Quiet for 2 s: every amount goes back and the loop starts again from Cafe.
      await _play(tester, 3);
      expect(m.playing, isTrue);
      expect(m.selected, 0);
      expect(m.amounts[0], 400);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a chip opens at once and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const BudgetScrubScaleDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_origin + const Offset(24 + 150 + 16 + 26, 56));
      await tester.pump();
      expect(m.selected, 1);
      expect(m.value, 650);
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
