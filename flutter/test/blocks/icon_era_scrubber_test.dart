import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/icon_era_scrubber/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/icon_era_scrubber/icon_era_scrubber.dart';
import 'package:native_cook_free_flutter/blocks/pickers/icon_era_scrubber/motion.dart';

import '../support/port_support.dart';

IconEraScrubberState _state(WidgetTester tester) =>
    tester.state(find.byType(IconEraScrubber));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

const _l = IconEraScrubberLayout(393, 852, 62, 34);

void main() {
  test('the shader loads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(
      await ui.FragmentProgram.fromAsset(
        'lib/blocks/pickers/icon_era_scrubber/icon.frag',
      ),
      isNotNull,
    );
  });

  test('the script scrubs to 2026 and flicks back to 2008', () {
    final f = IconEraScrubberFrame();
    for (final (t, year) in const [
      (0.0, 2008.0),
      (2.2, 2012.3),
      (7.5, 2026.0),
      (9.99, 2008.0),
    ]) {
      IconEraScrubberMotion.frameAt(t, f);
      expect(f.year, closeTo(year, .05), reason: 't = $t');
    }
    IconEraScrubberMotion.frameAt(1.5, f);
    expect(f.finger, 1);
    expect(f.lean, greaterThan(0));
    final glide = IconEraScrubberAnimation.glide(2010, 2014, 0, .7, .85);
    expect(glide.value(glide.end), 2014);
    expect(glide.value(.3), greaterThan(2011));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: IconEraScrubberResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => IconEraScrubber(previewTime: t),
      loop: IconEraScrubber.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a ruler drag takes over and glides to a year; 2 s later it returns',
    (tester) async {
      await preparePort(tester, loadResources: IconEraScrubberResources.load);
      await tester.pumpWidget(portView(const IconEraScrubberDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2.1); // the first beat: the finger scrubbed to 2012
      expect(_state(tester).shown, 2012);
      expect(await framePixels(tester), isNot(equals(first)));

      final g = await tester.startGesture(Offset(200, _l.rulerTop + 20));
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(-14, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await g.up();
      await _play(tester, 1.2);
      expect(_state(tester).frame.year, closeTo(2017, .01));
      await _play(tester, 2.1);
      expect(_state(tester).frame.year, lessThan(2017));
      await _play(tester, 1.2);
      expect(_state(tester).driver.sampledManual, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no lean, no drifting lights; a tap on the ruler eases to its year',
    (tester) async {
      await preparePort(tester, loadResources: IconEraScrubberResources.load);
      await tester.pumpWidget(
        portView(const IconEraScrubberDemo(), reduced: true),
      );
      await tester.pump();
      await _play(tester, .5);
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(Offset(_l.w / 2 + 3 * 28, _l.rulerTop + 20));
      await _play(tester, .5);
      expect(_state(tester).shown, 2011);
      expect(_state(tester).frame.lean, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
