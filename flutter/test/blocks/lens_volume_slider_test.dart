import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/lens_volume_slider/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/lens_volume_slider/lens_volume_slider.dart';
import 'package:native_cook_free_flutter/blocks/sliders/lens_volume_slider/motion.dart';

import '../support/port_support.dart';

LensVolumeSliderState _state(WidgetTester tester) =>
    tester.state(find.byType(LensVolumeSlider));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('the shader loads', (tester) async {
    await preparePort(tester, loadResources: LensVolumeSliderResources.load);
    expect(LensVolumeSliderResources.ready, isTrue);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: LensVolumeSliderResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LensVolumeSlider(previewTime: t),
      loop: LensVolumeSliderMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo plays the film', (tester) async {
    await preparePort(tester, loadResources: LensVolumeSliderResources.load);
    await tester.pumpWidget(portView(const LensVolumeSliderDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.automatic, isTrue);
    // By 2 s the film has swiped the value up past 80.
    expect(state.shown.value, greaterThan(80));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag sets the value; a tap on the speaker mutes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LensVolumeSliderResources.load);
    await tester.pumpWidget(portView(const LensVolumeSliderDemo()));
    await tester.pump();
    final state = _state(tester);
    // The track: x 24...378, y 852 - 181 ... + 104 (scale 393 / 402).
    const k = 393 / 402;
    final mid = (852 / k - 181 + 52) * k;
    final gesture = await tester.startGesture(Offset(200 * k, mid));
    await tester.pump();
    expect(state.automatic, isFalse);
    expect(state.holding, isTrue);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(-5 * k, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.value, closeTo(52 - 20, 1));
    await gesture.up();
    await _frames(tester, 40);
    expect(state.holding, isFalse);
    await tester.tapAt(Offset(60 * k, mid));
    await _frames(tester, 60);
    expect(state.value, closeTo(0, 0.5));
    expect(state.shown.marble, 1);
    // Two seconds after the last touch it springs back to 52 and the film starts again.
    await _frames(tester, 240);
    expect(state.automatic, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: LensVolumeSliderResources.load);
    await tester.pumpWidget(
      portView(const LensVolumeSliderDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).automatic, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
