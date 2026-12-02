import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/branching_price_wheel/branching_price_wheel.dart';
import 'package:native_cook_free_flutter/blocks/pickers/branching_price_wheel/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/branching_price_wheel/motion.dart';

import '../support/port_support.dart';

typedef _Model = BranchingPriceWheelModel;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(BranchingPriceWheel)) as dynamic).model as _Model;

_Model _film(double t) => _Model.filmAt(t, low: 30, high: 100, initial: 60);

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo's card on the port screen: 320 x 500, centred on a 580 pt stage under the 62 pt status bar.
const _origin = Offset((393 - 320) / 2, 62 + (852 - 62 - 34 - 580) / 2 + 40);

void main() {
  test('the film slides 61, 62, 60, turns to 80, 81, 80 and back to 60', () {
    expect(_film(0).amount, 60);
    expect(_film(1.2).amount, 61);
    expect(_film(2).amount, 62);
    expect(_film(3).amount, 60);
    expect(_film(4.5).amount, 80);
    expect(_film(5.5).amount, 81);
    final end = _film(8.45);
    expect(end.amount, 60);
    expect(end.column.value(end.now), closeTo(3, 1e-6));
    expect(end.branch.value(end.now), 1);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: BranchingPriceWheel(previewTime: t)),
      loop: BranchingPriceWheel.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag turns the column, a tap slides the units, Save keeps it, then it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const BranchingPriceWheelDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(tester, 2); // the first beats: the units slide to 61$ and 62$
      expect(m.playing, isTrue);
      expect(m.amount, 62);
      expect(await framePixels(tester), isNot(equals(first)));

      // A slow drag up by two rows turns the column to 80$ (the units fold back to the ten).
      final g = await tester.startGesture(_origin + const Offset(100, 350));
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(0, -10),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(m.playing, isFalse);
      await tester.pump(const Duration(milliseconds: 200));
      await g.up(timeStamp: const Duration(milliseconds: 500));
      await _play(tester, 1);
      expect(m.amount, 80);
      expect(m.branch.value(m.now), 1);

      // A tap two units right of the shared cell slides the branch to 82$; Save keeps it.
      await tester.tapAt(
        _origin + const Offset(_K.cellX + 30 + 2 * _K.unitPitch, _K.centerY),
      );
      await _play(tester, .6);
      expect(m.amount, 82);
      expect(m.units.value(m.now), closeTo(2, .01));
      await tester.tapAt(_origin + const Offset(_K.saveX, _K.saveY));
      await _play(tester, .3);
      expect(m.kept, 82);
      expect(m.saved.value(m.now), greaterThan(.5));

      // Quiet for 2 s: back to 60$ and the loop starts again.
      await _play(tester, 3.2);
      expect(m.playing, isTrue);
      expect(m.amount, 60);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap on a row jumps there and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const BranchingPriceWheelDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_origin + const Offset(100, _K.centerY + _K.rowPitch));
      await tester.pump();
      expect(m.amount, 70);
      expect(m.column.value(m.now), 4);
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}

typedef _K = BranchingPriceWheelMetrics;
