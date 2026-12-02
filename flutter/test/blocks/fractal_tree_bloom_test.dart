import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/fractal_tree_bloom/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/fractal_tree_bloom/fractal_tree_bloom.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

FractalTreeBloomState _state(WidgetTester tester) =>
    tester.state<FractalTreeBloomState>(find.byType(FractalTreeBloom));

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FractalTreeBloom(previewTime: t),
      loop: FractalTreeBloom.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts growing from its seed', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FractalTreeBloomDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    // The script grows the tree from 0.4 s.
    await _frames(tester, 2);
    final e = _state(tester).engine!;
    expect(e.growth, greaterThan(2));
    expect(e.growing, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap turns the season, a drag bends the wind, a hold replants',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const FractalTreeBloom(autoPlay: false)),
      );
      await tester.pump();
      await _frames(tester, .2);
      final e = _state(tester).engine!;
      expect(e.shownSeason, 0);
      await tester.tapAt(const Offset(200, 400));
      await _frames(tester, 2);
      expect(e.shownSeason, 1);
      expect(e.hold, greaterThan(0));

      final drag = await tester.startGesture(const Offset(100, 400));
      await tester.pump();
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(e.weather.target, closeTo(120 / 150, 1e-9));
      await drag.up();
      await _frames(tester, .5);
      expect(e.weather.target, 0);
      expect(e.weather.levels[7], isNot(0));

      final hold = await tester.startGesture(const Offset(200, 400));
      await tester.pump();
      await _frames(tester, .6);
      expect(e.growing, -1);
      await hold.up();
      await _frames(tester, 1.5);
      expect(e.growing, isNot(-1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the grown tree; a tap still turns it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const FractalTreeBloomDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(200, 400));
    await tester.pump();
    await _frames(tester, 1);
    expect(_state(tester).engine!.shownSeason, 1);
    expect(await framePixels(tester), isNot(equals(rest)));
    await _frames(tester, 4.5);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
