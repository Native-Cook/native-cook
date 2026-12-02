import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/storm_cloud_weather/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/storm_cloud_weather/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/storm_cloud_weather/storm_cloud_weather.dart';

import '../support/port_support.dart';

const _loop = StormCloudWeatherMotion.loop;

StormCloudWeatherState _state(WidgetTester tester) =>
    tester.state(find.byType(StormCloudWeather));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: StormCloudWeatherResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => StormCloudWeather(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo strikes its first lightning', (tester) async {
    await preparePort(tester, loadResources: StormCloudWeatherResources.load);
    await tester.pumpWidget(portView(const StormCloudWeatherDemo()));
    await tester.pump();
    final state = _state(tester);
    var flash = 0.0;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      if (state.frame.flash > flash) flash = state.frame.flash;
    }
    expect(flash, greaterThan(.5));
    expect(state.clock.time, closeTo(2, .05));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an hour card picks its weather, a drag turns the cloud', (
    tester,
  ) async {
    await preparePort(tester, loadResources: StormCloudWeatherResources.load);
    final picks = <int>[];
    await tester.pumpWidget(
      portView(StormCloudWeather(autoPlay: false, onPick: picks.add)),
    );
    await tester.pump();
    final state = _state(tester);
    // The third card: x 24 + 2 * (cw + 10), row at top 62 + 78 + 430 + 57.
    const cw = (393 - 68) / 3;
    await tester.tapAt(
      const Offset(24 + 2 * (cw + 10) + cw / 2, 62 + 78 + 430 + 57 + 52),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(picks, [2]);
    expect(state.frame.to, 2);
    expect(state.frame.m, closeTo(1, .001));

    final gesture = await tester.startGesture(const Offset(196, 62 + 78 + 160));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(
        const Offset(10, 0),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.frame.yaw, closeTo(80 / 220, .01));
    await gesture.up(timeStamp: const Duration(milliseconds: 170));
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(state.frame.yaw.abs(), lessThan(.05));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: StormCloudWeatherResources.load);
    await tester.pumpWidget(
      portView(const StormCloudWeatherDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
