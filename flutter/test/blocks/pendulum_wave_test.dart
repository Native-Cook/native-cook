import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/pendulum_wave/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/pendulum_wave/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/pendulum_wave/pendulum_wave.dart';

import '../support/port_support.dart';

PendulumWaveEngine _engine(WidgetTester tester) =>
    tester.state<PendulumWaveState>(find.byType(PendulumWave)).engine;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

const _middle = Offset(393 / 2, 852 / 2);

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PendulumWave(previewTime: t),
      loop: PendulumWave.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the comb takes the bobs aside', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PendulumWaveDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    final s = _engine(tester).sim;
    expect(s.held, isTrue);
    expect(s.combX, greaterThan(1));
    expect(s.x[7], greaterThan(.8));
    expect(await framePixels(tester), isNot(equals(first)));
    await _play(tester, .6);
    expect(s.held, isFalse);
    expect(s.sinceRelease, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a sideways drag works the comb; a tap changes the view', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PendulumWave(autoPlay: false)));
    await tester.pump();
    await _play(tester, .2);
    final e = _engine(tester);
    final g = await tester.startGesture(_middle);
    await _play(tester, .05);
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(10, 0));
      await _play(tester, .05);
    }
    expect(e.dragging, isTrue);
    expect(e.sim.held, isTrue);
    await _play(tester, .5);
    expect(e.sim.x[0].abs(), greaterThan(.1));
    await g.up();
    await _play(tester, .1);
    expect(e.sim.held, isFalse);
    expect(e.sim.sinceRelease, greaterThan(0));

    expect(e.viewTo, PendulumWaveTuning.viewThreeQuarter);
    await tester.tapAt(_middle);
    await _play(tester, .1);
    expect(e.viewTo, PendulumWaveTuning.viewTop);
    await _play(tester, 1.6);
    expect(e.morph, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds; a tap jumps the view', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PendulumWaveDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_middle);
    await tester.pump();
    final e = _engine(tester);
    expect(e.viewTo, PendulumWaveTuning.viewTop);
    expect(e.morph, 1);
    await _play(tester, 4.2);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
