import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/mesh_gradient_weather/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/mesh_gradient_weather/mesh_gradient_weather.dart';

import '../support/port_support.dart';

const _loop = MeshGradientWeather.loop;

MeshGradientWeatherState _state(WidgetTester tester) =>
    tester.state(find.byType(MeshGradientWeather));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: MeshGradientWeatherResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MeshGradientWeather(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drifts, then starts scrolling the day', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MeshGradientWeatherResources.load);
    await tester.pumpWidget(portView(const MeshGradientWeatherDemo()));
    await tester.pump();
    final s = _state(tester);
    expect(s.hour, 0);
    final drift = List.of(s.offsets);
    await _frames(tester, 2.4);
    expect(s.hour, greaterThan(.05));
    expect(s.offsets, isNot(equals(drift)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag snaps to an hour, a tap scrolls there, and the film comes back',
    (tester) async {
      await preparePort(
        tester,
        loadResources: MeshGradientWeatherResources.load,
      );
      await tester.pumpWidget(portView(const MeshGradientWeatherDemo()));
      await tester.pump();
      final s = _state(tester);
      // The row: 62 pt columns, "Now" centred on the card.
      final rowY = tester
          .getCenter(find.bySemanticsLabel(RegExp('^Hourly forecast')))
          .dy;
      final g = await tester.startGesture(Offset(300, rowY));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(-14, 0));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await g.up();
      await _frames(tester, .8);
      expect(s.hour, s.hour.roundToDouble());
      expect(s.hour, greaterThanOrEqualTo(2));
      // Tap the column right of the centre: one hour on.
      final before = s.hour;
      await tester.tapAt(Offset(196.5 + 62, rowY));
      await _frames(tester, .6);
      expect(s.hour, before + 1);
      // 2 s idle, then 1.1 s back to Now.
      await _frames(tester, 3.4);
      expect(s.hour, lessThan(.01));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: MeshGradientWeatherResources.load);
    await tester.pumpWidget(
      portView(const MeshGradientWeatherDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => MeshGradientWeather(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
