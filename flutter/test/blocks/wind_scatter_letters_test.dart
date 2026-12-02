import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/wind_scatter_letters/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/wind_scatter_letters/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/wind_scatter_letters/wind_scatter_letters.dart';

import '../support/port_support.dart';

WindScatterLettersState _state(WidgetTester tester) =>
    tester.state(find.byType(WindScatterLetters));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WindScatterLetters(previewTime: t),
      loop: WindScatterLettersMotion.loop,
      between: [2, 3, 4.5, 6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts its gust', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const WindScatterLettersDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final state = _state(tester);
    expect(state.clock, closeTo(2, .01));
    expect(state.air, greaterThan(.3)); // the gust builds from 1.6 s
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe blows the letters; they settle and the loop restarts', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const WindScatterLettersDemo()));
    await tester.pump();
    final state = _state(tester);
    final home = state.layout!.homes.first;
    final gesture = await tester.startGesture(Offset(home.x, home.y));
    await tester.pump();
    expect(state.mode, 1);
    for (var i = 1; i <= 8; i++) {
      await gesture.moveBy(
        const Offset(20, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.wind.fvx, greaterThan(800));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.sim!.x[0].abs() + state.sim!.y[0].abs(), greaterThan(5));
    await gesture.up(timeStamp: const Duration(milliseconds: 150));
    for (var i = 0; i < 300 && state.mode == 1; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.mode, 0);
    expect(state.clock, lessThan(.2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the headline at rest', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const WindScatterLettersDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).air, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
