import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/snow_cloud_forecast/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/snow_cloud_forecast/snow_cloud_forecast.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<SnowCloudForecastState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester, loadResources: ScfCloud.load);
  await tester.pumpWidget(
    portView(const SnowCloudForecastDemo(), reduced: reduced),
  );
  await tester.pump();
  return tester.state<SnowCloudForecastState>(find.byType(SnowCloudForecast));
}

int _shown(SnowCloudForecastState state) {
  final f = state.field(state.time, ScfField());
  var n = 0;
  for (var i = 0; i < SnowCloudForecastState.flakes.length; i++) {
    if (state.flake(i, state.time, f.tau, 300)) n++;
  }
  return n;
}

void main() {
  test('the loop breathes, snows and rests', () {
    expect(SnowCloudForecastState.intensityAt(0), 0);
    expect(SnowCloudForecastState.intensityAt(3), 1);
    expect(SnowCloudForecastState.intensityAt(7), 0);
    expect(SnowCloudForecastState.breathAt(1.1), greaterThan(.04));
    expect(SnowCloudForecastState.breathAt(7.9), 0);
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester, loadResources: ScfCloud.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SnowCloudForecast(previewTime: t),
      loop: SnowCloudForecast.loop,
      between: const [1.1, 2.5, 4.5, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo breathes and starts to snow', (tester) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, 1.1);
    expect(state.shown.breath, greaterThan(.03));
    await _frames(tester, .9);
    expect(_shown(state), greaterThan(5));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag carries the cloud and it snows under the finger', (
    tester,
  ) async {
    final state = await _open(tester);
    final gesture = await tester.startGesture(const Offset(196, 400));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _frames(tester, .6);
    final f = state.field(state.now, ScfField());
    expect(f.x, closeTo(196.5 - 110, .01));
    expect(f.intensity, 1);
    expect(_shown(state), greaterThan(10));
    await gesture.up();
    await _frames(tester, 3);
    expect(state.field(state.now, ScfField()).x, closeTo(196.5, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion shows the still cloud', (tester) async {
    await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
