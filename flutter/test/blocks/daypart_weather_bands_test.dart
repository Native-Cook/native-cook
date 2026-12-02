import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/daypart_weather_bands/daypart_weather_bands.dart';
import 'package:native_cook_free_flutter/blocks/details/daypart_weather_bands/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/daypart_weather_bands/motion.dart';

import '../support/port_support.dart';

typedef _M = DaypartWeatherBandsMotion;

const _labels = [
  'Morning, minus 1 degree, sunny',
  'Day, plus 3 degrees, partly cloudy',
  'Evening, plus 1 degree, light rain',
  'Night, minus 2 degrees, light snow',
];

/// The band the semantics mark as open.
int _open() {
  for (var i = 0; i < 4; i++) {
    final node = find.semantics.byLabel(_labels[i]).evaluate().single;
    if (node.getSemanticsData().flagsCollection.isSelected.toBoolOrNull() ==
        true)
      return i;
  }
  return -1;
}

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('each band holds two seconds and hands over to the next', () {
    final w = Float64List(4);
    _M.autoWeights(0, w);
    expect(w, [1, 0, 0, 0]);
    _M.autoWeights(1.6, w);
    expect(w[1], greaterThan(.3));
    expect(w[0] + w[1], closeTo(1, 1e-9));
    _M.autoWeights(2.5, w);
    expect(w, [0, 1, 0, 0]);
    _M.autoWeights(7.99, w);
    expect(w[0], closeTo(1, 1e-3));
    expect(_M.rubber(-1), greaterThan(-.55));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DaypartWeatherBands(previewTime: t),
      loop: DaypartWeatherBands.loop,
      between: [1.6, 2, 4, 6, 7.6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo hands morning over to day within two seconds',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester);
      await tester.pumpWidget(portView(const DaypartWeatherBandsDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      expect(_open(), 0);
      await _frames(tester, 2);
      expect(tester.takeException(), isNull);
      expect(_open(), 1);
      expect(await framePixels(tester), isNot(equals(first)));
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a tap opens a band, a drag up the next one; the loop resumes 2 s later',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester);
      await tester.pumpWidget(portView(const DaypartWeatherBandsDemo()));
      await tester.pump();
      await _frames(tester, .3);
      // Morning open: tops 0, 476, 548, 620 under a header ending at 126.
      await tester.tapAt(const Offset(200, 126 + 548 + 30));
      await _frames(tester, 1.2);
      expect(_open(), 2);
      final gesture = await tester.startGesture(const Offset(200, 500));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester, 1.2);
      expect(_open(), 3);
      await _frames(
        tester,
        1,
      ); // two seconds after the release the loop picks up at night...
      await _frames(tester, 1.2); // ...which hands over to morning 1.35 s later
      expect(_open(), 3);
      await _frames(tester, .5);
      expect(_open(), 0);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the morning and cross-fades a tap', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DaypartWeatherBandsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(200, 126 + 476 + 30));
    await tester.pump();
    await _frames(tester, .2);
    expect(await framePixels(tester), isNot(equals(rest)));
    await _frames(tester, .3);
    expect(_open(), 1);
    await _frames(tester, 2.2);
    expect(tester.hasRunningAnimations, isFalse);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}
