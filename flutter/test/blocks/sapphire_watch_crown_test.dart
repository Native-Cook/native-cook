import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/sapphire_watch_crown/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/sapphire_watch_crown/sapphire_watch_crown.dart';

import '../support/port_support.dart';

const _loop = SapphireWatchCrownMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SapphireWatchCrownState _state(WidgetTester tester) =>
    tester.state(find.byType(SapphireWatchCrown));

void main() {
  testWidgets('paints the film and closes the loop', (tester) async {
    await preparePort(tester, loadResources: SapphireWatchCrownResources.load);
    for (final t in [0.0, 1.5, 3.5, 5.0, 8.2, _loop]) {
      await pumpAt(tester, (t) => SapphireWatchCrown(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SapphireWatchCrown(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo winds the crown', (tester) async {
    await preparePort(tester, loadResources: SapphireWatchCrownResources.load);
    await tester.pumpWidget(portView(const SapphireWatchCrownDemo()));
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, 2);
    final f = state.shown.$1;
    expect(f.hours - SapphireWatchCrownMotion.restHours, greaterThan(6));
    expect(f.finger, greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a swipe turns the watch over; a swatch recasts it; the film comes back',
    (tester) async {
      await preparePort(
        tester,
        loadResources: SapphireWatchCrownResources.load,
      );
      int? metal;
      await tester.pumpWidget(
        portView(SapphireWatchCrown(autoPlay: true, onMetal: (i) => metal = i)),
      );
      await tester.pump();
      final state = _state(tester);
      await _frames(tester, .3);
      final l = state.layout!;
      final origin = tester.getTopLeft(find.byType(SapphireWatchCrown));
      await tester.dragFrom(
        origin + Offset(l.cx + 30, l.cy),
        const Offset(-90, 0),
      );
      await tester.pump();
      await _frames(tester, 1);
      expect(state.driver.frame.flip, 1);
      expect(state.driver.filmPlaying, isFalse);
      await tester.tapAt(origin + state.swatchRect(l, 3).center);
      await tester.pump();
      await _frames(tester, .8);
      expect(metal, 3);
      expect(state.driver.frame.selectedMetal, 3);
      // The crown: a slide along it moves the hands.
      final before = state.driver.frame.hours;
      final g = await tester.startGesture(origin + Offset(l.crownX, l.crownY));
      for (var i = 0; i < 5; i++) {
        await g.moveBy(const Offset(4, -4));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pump();
      expect(state.driver.frame.hours, isNot(closeTo(before, .1)));
      await _frames(tester, 6);
      expect(state.driver.filmPlaying, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the page still; a swipe still turns the watch',
    (tester) async {
      await preparePort(
        tester,
        loadResources: SapphireWatchCrownResources.load,
      );
      await tester.pumpWidget(
        portView(const SapphireWatchCrown(autoPlay: true), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final state = _state(tester);
      state.turnWatch();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.driver.frame.flip, 1);
      state.turnWatch();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.driver.frame.flip, 0);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
