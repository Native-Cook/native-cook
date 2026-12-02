import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/spinning_top_toy/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/spinning_top_toy/spinning_top_toy.dart';

import '../support/port_support.dart';

const _loop = SpinningTopToy.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SpinningTopToyState _state(WidgetTester tester) =>
    tester.state(find.byType(SpinningTopToy));

void main() {
  testWidgets('loads the shader and the photo', (tester) async {
    await tester.runAsync(SpinningTopToyResources.load);
    expect(SpinningTopToyResources.ready, isTrue);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: SpinningTopToyResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => SpinningTopToy(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SpinningTopToy(previewTime: t),
      loop: _loop,
      between: [1, 3, 5, 6.3, 7.1],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo flicks the top and counts', (tester) async {
    await preparePort(tester, loadResources: SpinningTopToyResources.load);
    await tester.pumpWidget(portView(const SpinningTopToyDemo()));
    await tester.pump();
    final m = _state(tester).motion;
    expect(m.frame.seconds, 0);
    await _frames(tester, 2);
    expect(m.mode, 0);
    expect(m.frame.seconds, closeTo(1.6, .05));
    expect(m.frame.spin, greaterThan(50));
    expect(m.frame.trail[2], greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a flick on the top spins it, it falls and the clock sleeps', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SpinningTopToyResources.load);
    await tester.pumpWidget(portView(const SpinningTopToy(autoPlay: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final m = _state(tester).motion;
    final gesture = await tester.startGesture(const Offset(200, 450));
    for (var i = 1; i <= 6; i++) {
      await gesture.moveBy(
        const Offset(-20, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 112));
    await tester.pump();
    expect(m.flicks, 1);
    expect(m.phase, 1);
    expect(m.duration, lessThan(5.2));
    await _frames(tester, 1);
    expect(m.frame.seconds, greaterThan(.9));
    expect(m.frame.spin, greaterThan(20));
    // Down, the rock decays, and the clock stops.
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(m.lands, 1);
    expect(m.frame.down, isTrue);
    expect(tester.hasRunningAnimations, isFalse);
    // A tap on the pill flicks again (the first tap rests it, the flick follows).
    await tester.tapAt(const Offset(196.5, 799));
    await _frames(tester, 1);
    expect(m.flicks, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: SpinningTopToyResources.load);
    await tester.pumpWidget(
      portView(const SpinningTopToyDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => SpinningTopToy(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
