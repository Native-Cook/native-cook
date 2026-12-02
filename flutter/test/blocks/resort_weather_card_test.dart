import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/resort_weather_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/resort_weather_card/resort_weather_card.dart';

import '../support/port_support.dart';

const _loop = ResortWeatherCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

ResortWeatherCardState _state(WidgetTester tester) =>
    tester.state(find.byType(ResortWeatherCard));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ResortWeatherCardPhotos.load);
    for (final t in [0.0, 1.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => ResortWeatherCard(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ResortWeatherCard(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo picks the next resort at 0.8 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ResortWeatherCardPhotos.load);
    await tester.pumpWidget(portView(const ResortWeatherCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.shown.$1.to, 0);
    await _frames(tester, 2);
    final (model, at) = state.shown;
    expect(model.to, 1);
    expect(model.selection.value(at), closeTo(1, .02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a thumbnail tap picks its resort; 2.5 s later the loop starts over',
    (tester) async {
      await preparePort(tester, loadResources: ResortWeatherCardPhotos.load);
      int? picked;
      await tester.pumpWidget(
        portView(ResortWeatherCard(onSelect: (i) => picked = i)),
      );
      await tester.pump();
      final state = _state(tester);
      final panel =
          tester.getCenter(find.byType(ResortWeatherCard)) -
          const Offset(170, 300);
      final thumbs = ResortWeatherCardLayout.thumbRects(0, 4);
      await tester.tapAt(panel + thumbs[2].center);
      await tester.pump();
      expect(picked, 2);
      await _frames(tester, 1);
      expect(state.live.to, 2);
      expect(state.filmTime, isNull);
      await _frames(tester, 2.5);
      expect(state.live.to, 0);
      await _frames(tester, 1);
      expect(state.filmTime, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame; a tap still picks', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ResortWeatherCardPhotos.load);
    await tester.pumpWidget(portView(const ResortWeatherCard(), reduced: true));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final panel =
        tester.getCenter(find.byType(ResortWeatherCard)) -
        const Offset(170, 300);
    await tester.tapAt(
      panel + ResortWeatherCardLayout.thumbRects(0, 4)[1].center,
    );
    await tester.pump();
    expect(_state(tester).live.to, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
