import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/season_tier_medals/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/season_tier_medals/season_tier_medals.dart';

import '../support/port_support.dart';

const _loop = SeasonTierMedalsMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SeasonTierMedalsState _state(WidgetTester tester) =>
    tester.state(find.byType(SeasonTierMedals));

void main() {
  testWidgets('paints the film and closes the loop', (tester) async {
    await preparePort(tester, loadResources: SeasonTierMedalsResources.load);
    for (final t in [0.0, 1.8, 3.0, 4.8, 6.5, _loop]) {
      await pumpAt(tester, (t) => SeasonTierMedals(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SeasonTierMedals(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo moves up to Gold at 1.4 s and spins it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SeasonTierMedalsResources.load);
    await tester.pumpWidget(portView(const SeasonTierMedalsDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.shown.current, 1);
    await _frames(tester, 2);
    final f = state.shown;
    expect(f.rail.target, 2);
    expect(f.rail.p, greaterThan(1.5));
    expect(f.rail.spins[2], greaterThan(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag to the left lands on Gold; the film comes back after the pause',
    (tester) async {
      await preparePort(tester, loadResources: SeasonTierMedalsResources.load);
      int? level;
      await tester.pumpWidget(
        portView(SeasonTierMedals(autoPlay: true, onLevel: (i) => level = i)),
      );
      await tester.pump();
      final state = _state(tester);
      await _frames(tester, .3);
      final origin = tester.getTopLeft(find.byType(SeasonTierMedals));
      final g = await tester.startGesture(
        origin + Offset(state.w / 2, state.my),
      );
      for (var i = 0; i < 10; i++) {
        await g.moveBy(
          const Offset(-14, 0),
          timeStamp: Duration(milliseconds: 20 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.driver.rail.p, greaterThan(1.5));
      await g.up();
      await tester.pump();
      await _frames(tester, 1.5);
      expect(level, 2);
      expect(state.driver.frame.current, 2);
      expect(state.driver.filmPlaying, isFalse);
      await _frames(tester, 1);
      expect(state.driver.filmPlaying, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds Silver still; a step goes to Gold without a spin',
    (tester) async {
      await preparePort(tester, loadResources: SeasonTierMedalsResources.load);
      await tester.pumpWidget(
        portView(const SeasonTierMedals(autoPlay: true), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final state = _state(tester);
      state.step(1);
      await tester.pump();
      await _frames(tester, 1.5);
      expect(state.driver.frame.current, 2);
      expect(state.driver.rail.spins, everyElement(-10.0));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
