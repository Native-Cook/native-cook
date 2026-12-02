import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/weather_fan_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/weather_fan_dial/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/weather_fan_dial/weather_fan_dial.dart';

import '../support/port_support.dart';

typedef _K = WeatherFanDialMetrics;
typedef _Model = WeatherFanDialModel;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(WeatherFanDial)) as dynamic).model as _Model;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo's dial on the port screen: 340 x 320, centred on a 360 pt stage under the 62 pt inset.
const _origin = Offset(
  (393 - _K.width) / 2,
  62 + (852 - 62 - 34 - _K.height) / 2,
);

Offset _at(double degrees, double radius) {
  final a = degrees * math.pi / 180;
  return _origin +
      Offset(_K.knobX + radius * math.sin(a), _K.knobY - radius * math.cos(a));
}

void main() {
  test(
    'the film steps one on, flicks two more, taps the knob and spins back',
    () {
      expect(_Model.filmAt(0).target, 0);
      expect(_Model.filmAt(1.9).target, 1);
      final flicked = _Model.filmAt(3.9);
      expect(flicked.target, 3);
      expect(flicked.turn.value(flicked.clock), closeTo(3, .01));
      final knob = _Model.filmAt(4.4);
      expect(knob.arrow.value(knob.clock), inExclusiveRange(1, 360));
      final end = _Model.filmAt(6.9);
      expect(end.target, 0);
      expect(end.turn.value(end.clock), 0);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: WeatherFanDial(previewTime: t)),
      loop: WeatherFanDial.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag turns the wheel, a tap brings a side segment in, then it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const WeatherFanDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(tester, 2); // the first beat: one segment on
      expect(m.target, 1);
      expect(await framePixels(tester), isNot(equals(first)));

      // A slow drag of 90 degrees clockwise round the knob turns the wheel back two segments.
      final g = await tester.startGesture(_at(-45, 120));
      for (var i = 1; i <= 18; i++) {
        await g.moveTo(
          _at(-45 + 5.0 * i, 120),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(m.begin, isNull);
      expect(m.turn.value(m.clock), closeTo(m.target - 2, .3));
      await tester.pump(const Duration(milliseconds: 300));
      await g.up(timeStamp: const Duration(milliseconds: 1100));
      await _play(tester, 1);
      final dragged = m.target;
      expect(m.turn.value(m.clock), closeTo(dragged.toDouble(), .01));

      // A tap on the segment right of the pointer brings it in.
      await tester.tapAt(_at(_K.segment, _K.iconRadius));
      await _play(tester, 1);
      expect(m.target, dragged + 1);

      // Quiet for 2 s: back to the first condition, and the loop starts again.
      await _play(tester, 2.5);
      expect(m.wrap(m.target), 0);
      expect(m.begin, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap on a side segment jumps and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const WeatherFanDialDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_at(-_K.segment, _K.iconRadius));
      await tester.pump();
      expect(m.target, -1);
      expect(m.turn.value(m.clock), -1);
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
