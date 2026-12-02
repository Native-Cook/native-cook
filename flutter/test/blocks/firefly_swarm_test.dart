import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/firefly_swarm/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/firefly_swarm/firefly_swarm.dart';
import 'package:native_cook_free_flutter/blocks/playground/firefly_swarm/motion.dart';

import '../support/port_support.dart';

FireflySwarmState _state(WidgetTester tester) =>
    tester.state(find.byType(FireflySwarm));

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FireflySwarm(previewTime: t),
      loop: FireflyMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts the figure eight', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FireflySwarmDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final engine = _state(tester).engine;
    expect(engine.fingerDown, isFalse);
    await _frames(tester, 120);
    expect(engine.clock, greaterThan(FireflyMotion.eightFrom));
    expect(engine.autoFinger, isTrue);
    expect(engine.pull, greaterThan(.5));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hold syncs, a flick scatters, autoplay comes back', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FireflySwarmDemo()));
    await tester.pump();
    await _frames(tester, 10);
    final engine = _state(tester).engine;
    final hold = await tester.startGesture(const Offset(180, 420));
    await _frames(tester, 40);
    expect(engine.holding, isTrue);
    expect(engine.hold, FireflyMotion.resume);
    await hold.up();
    await _frames(tester, 2);
    expect(engine.holding, isFalse);

    final fling = await tester.startGesture(const Offset(100, 400));
    for (var i = 1; i <= 6; i++) {
      await fling.moveBy(
        const Offset(40, -10),
        timeStamp: Duration(milliseconds: 10 * i),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    await fling.up(timeStamp: const Duration(milliseconds: 70));
    await tester.pump();
    expect(engine.pull, 0); // the scatter dropped the pull
    await _frames(tester, 190); // 3 s after the lift
    expect(engine.hold, lessThanOrEqualTo(0));
    expect(engine.clock, greaterThanOrEqualTo(FireflyMotion.homeFrom));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest; a touch still gathers', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FireflySwarmDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => FireflySwarm(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));

    await tester.pumpWidget(portView(const FireflySwarmDemo(), reduced: true));
    await tester.pump();
    final g = await tester.startGesture(const Offset(196, 450));
    await _frames(tester, 30);
    expect(_state(tester).engine.fingerDown, isTrue);
    await g.up();
    await _frames(tester, 30);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
