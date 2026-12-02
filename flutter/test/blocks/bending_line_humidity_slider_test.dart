import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/bending_line_humidity_slider/bending_line_humidity_slider.dart';
import 'package:native_cook_free_flutter/blocks/sliders/bending_line_humidity_slider/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/bending_line_humidity_slider/motion.dart';

import '../support/port_support.dart';

typedef _Model = BendingLineHumiditySliderModel;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(BendingLineHumiditySlider)) as dynamic).model
        as _Model;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

final _scale = BendingLineHumiditySliderScale(const [
  100,
  75,
  50,
  45,
  40,
  35,
  30,
  25,
  10,
  0,
]);

_Model _film(double t) =>
    _Model.filmAt(t, scale: _scale, initial: 35, safeLow: 20, safeHigh: 55);

// The demo's slider on the port screen: 340 x 600, centred on a 640 pt stage under the 62 pt status bar.
const _origin = Offset((393 - 340) / 2, 62 + (852 - 62 - 34 - 640) / 2 + 20);

void main() {
  test('the film glides 35 → 48 → 28 → 18 (warning) → 35', () {
    expect(_film(0).ticked, 35);
    expect(_film(2).ticked, 48);
    expect(_film(4).ticked, 28);
    final low = _film(4.95);
    expect(low.ticked, 18);
    expect(low.warn, greaterThan(0));
    final end = _film(7.95);
    expect(end.ticked, 35);
    expect(end.shown, 35);
    expect(end.lag, closeTo(end.y, 1e-3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: BendingLineHumiditySlider(previewTime: t)),
      loop: BendingLineHumiditySlider.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag moves the knob, a tap on the scale sends it there, 2 s later it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const BendingLineHumiditySliderDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(tester, 2); // the first beat: up to 48%
      expect(m.playing, isTrue);
      expect(m.ticked, 48);
      expect(await framePixels(tester), isNot(equals(first)));

      // A drag down by one label's gap: 48% → 43%, and it rests on the whole percent.
      final g = await tester.startGesture(_origin + const Offset(100, 300));
      expect(m.playing, isFalse);
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(0, 7),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up(timeStamp: const Duration(milliseconds: 140));
      await _play(tester, .8);
      expect(m.ticked, 43);
      expect(m.y, closeTo(_scale.yOf(43), .01));

      // A tap on the 25% label sends the knob there.
      await tester.tapAt(_origin + Offset(40, _scale.yOf(25)));
      await _play(tester, .8);
      expect(m.ticked, 25);

      // Quiet for 2 s: it glides home to 35% and the loop starts again.
      await _play(tester, 3.2);
      expect(m.playing, isTrue);
      expect(m.ticked, 35);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap jumps the knob and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const BendingLineHumiditySliderDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_origin + Offset(40, _scale.yOf(10)));
      await tester.pump();
      expect(m.ticked, 10);
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(m.warn, 0);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
