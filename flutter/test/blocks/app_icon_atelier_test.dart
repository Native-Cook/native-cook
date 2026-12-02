import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/app_icon_atelier/app_icon_atelier.dart';
import 'package:native_cook_free_flutter/blocks/pickers/app_icon_atelier/artwork.dart';
import 'package:native_cook_free_flutter/blocks/pickers/app_icon_atelier/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/app_icon_atelier/motion.dart';

import '../support/port_support.dart';

typedef _M = AppIconAtelierMotion;

AppIconAtelierDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(AppIconAtelier)) as dynamic).driver
        as AppIconAtelierDriver;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the film pours Pearl, sweeps to Amber, previews it and comes back', () {
    final f = AppIconAtelierFrame();
    _M.at(0, f);
    expect(f.shown, 0);
    _M.at(2.5, f);
    expect(f.shown, 1);
    _M.at(4.5, f);
    expect(f.shown, 3);
    _M.at(6.3, f);
    expect(f.peek, closeTo(1, .05));
    _M.at(9.9, f);
    expect(f.shown, 0);
    expect(f.front, _M.end);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: AppIconAtelierResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => AppIconAtelier(previewTime: t),
      loop: AppIconAtelier.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a swipe pours the next glass, a chip sweeps, the button sets it, 2 s later it loops',
    (tester) async {
      await preparePort(tester, loadResources: AppIconAtelierResources.load);
      await tester.pumpWidget(portView(const AppIconAtelierDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final d = _driver(tester);
      await _play(tester, 2); // the first beat: the demo finger swipes Pearl in
      expect(d.manual, isFalse);
      expect(d.f.shown, 1);
      expect(await framePixels(tester), isNot(equals(first)));

      // A swipe to the left on the pebble takes over and pours the next glass.
      final l = AppIconAtelierLayout(393, 852, 62, 34);
      final g = await tester.startGesture(Offset(l.heroX + 40, l.heroY));
      await tester.pump();
      expect(d.manual, isTrue);
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(-14, 0),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up(timeStamp: const Duration(milliseconds: 150));
      await _play(tester, 1.2);
      final afterSwipe = d.f.a;
      expect(afterSwipe, isNot(0));

      // A chip tap sweeps to Smoke; the button sets it.
      await tester.tapAt(Offset(l.chip(4), l.chipsTop + 26));
      await _play(tester, 1.2);
      expect(d.f.shown, 4);
      expect(find.bySemanticsLabel('Use This Icon'), findsOneWidget);
      await tester.tapAt(Offset(l.w / 2, l.ctaTop + 28));
      await tester.pump();
      expect(d.f.applied, 4);
      expect(d.updated, isTrue);

      // Quiet for 2 s: it glides back to Lilac Glass and the film starts again.
      await _play(tester, 4);
      expect(d.manual, isFalse);
      expect(d.f.applied, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no film; a chip changes the glass in 0.22 s and the ticker sleeps',
    (tester) async {
      await preparePort(tester, loadResources: AppIconAtelierResources.load);
      await tester.pumpWidget(
        portView(const AppIconAtelierDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final l = AppIconAtelierLayout(393, 852, 62, 34);
      await tester.tapAt(Offset(l.chip(2), l.chipsTop + 26));
      await tester.pump();
      await _play(tester, .6);
      expect(_driver(tester).f.shown, 2);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
