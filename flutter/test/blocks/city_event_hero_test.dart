import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/city_event_hero/city_event_hero.dart';
import 'package:native_cook_free_flutter/blocks/details/city_event_hero/controller.dart';
import 'package:native_cook_free_flutter/blocks/details/city_event_hero/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/city_event_hero/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/city_event_hero/scene.dart';

import '../support/port_support.dart';

const _frameStep = Duration(microseconds: 16667);

CehController _controller(WidgetTester tester) =>
    (tester.state(find.byType(CityEventHero)) as dynamic).controller
        as CehController;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(_frameStep);
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CityEventHeroResources.load);
    for (final t in [
      0.0,
      cehLoop / 4,
      cehLoop / 2,
      cehLoop * 3 / 4,
      cehLoop,
      6.5,
    ]) {
      await pumpAt(tester, (t) => CityEventHero(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CityEventHero(previewTime: t),
      loop: cehLoop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo plays its first beat', (tester) async {
    await preparePort(tester, loadResources: CityEventHeroResources.load);
    await tester.pumpWidget(portView(const CityEventHeroDemo()));
    await tester.pump();
    final c = _controller(tester);
    expect(c.mode, CehMode.auto);
    expect(c.frame.day, 0);
    await _frames(tester, 120);
    // 2 s: the sundial is past half way, the hour floats behind the tower, the camera has slid.
    expect(c.phase, closeTo(2, .05));
    expect(c.frame.day, greaterThan(.6));
    expect(c.frame.title, greaterThan(.99));
    expect(c.frame.camX, lessThan(-.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'View event brings the night, then the show; the loop comes back',
    (tester) async {
      await preparePort(tester, loadResources: CityEventHeroResources.load);
      await tester.pumpWidget(portView(const CityEventHeroDemo()));
      await tester.pump();
      await _frames(tester, 6);
      final c = _controller(tester);
      const s = 393 / 1206;
      await tester.tapAt(Offset(972 * s, 852 - (2622 - 2277.5) * s));
      await tester.pump();
      expect(c.mode, CehMode.touch);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(c.frame.night, 1); // night fell first (1.1 s)
      expect(c.frame.show, greaterThanOrEqualTo(0));
      await tester.pump(const Duration(milliseconds: 1500));
      expect(c.frame.show, greaterThan(1.2)); // the facade is lit
      expect(c.frame.camZ, greaterThan(.3)); // the camera dollies in
      // After the show (5.25 s) and two quiet seconds the loop resumes.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(c.mode, isNot(CehMode.touch));
      await tester.pump(const Duration(seconds: 1));
      expect(c.mode, CehMode.auto);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: CityEventHeroResources.load);
    await tester.pumpWidget(portView(const CityEventHeroDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_controller(tester).frame.day, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
