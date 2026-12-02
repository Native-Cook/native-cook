import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/kaleidoscope_twist.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/sim.dart';

import '../support/port_support.dart';

KaleidoscopeTwistState _state(WidgetTester tester) =>
    tester.state(find.byType(KaleidoscopeTwist));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('the shader loads', (tester) async {
    await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(
        'lib/blocks/playground/kaleidoscope_twist/kaleidoscope_view.frag',
      ),
    );
  });

  test(
    'the script turns, morphs the mirrors and closes the iris over the seam',
    () {
      final sim = KtSim(20261014, looping: true, reduced: false);
      expect(sim.count, KtConst.startPieces);
      for (var i = 0; i < 60; i++) {
        sim.step();
      }
      expect(sim.iris, 1);
      for (var i = 0; i < 6 * 60; i++) {
        sim.step();
      }
      expect(sim.segTarget, 12);
      expect(sim.angle, greaterThan(3));
      for (var i = 0; i < 7 * 60; i++) {
        sim.step();
      }
      expect(sim.iris, closeTo(0, 1e-9));
      expect(sim.angle, 0);
      expect(sim.segTarget, 8);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: KaleidoscopeTwistResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => KaleidoscopeTwist(previewTime: t),
      loop: KtConst.loop,
      between: [3.5, 7, 10.5],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag turns the chamber, a tap drops a bead, a pinch changes the mirrors',
    (tester) async {
      await preparePort(tester, loadResources: KaleidoscopeTwistResources.load);
      await tester.pumpWidget(portView(const KaleidoscopeTwistDemo()));
      await tester.pump();
      await _play(tester, 2); // the iris has opened and the turn begun
      final s = _state(tester);
      expect(s.sim.iris, 1);
      final l = s.layout!;
      final c = Offset(l.cx, l.cy);

      // Drag a quarter turn round the window (the pan starts past the 4 pt slop, 1/12 of the way).
      final angle = s.sim.angle;
      final g = await tester.startGesture(c + const Offset(120, 0));
      for (var i = 1; i <= 12; i++) {
        final a = i / 12 * 1.5;
        await g.moveTo(c + Offset(120 * _cos(a), 120 * _sin(a)));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.sim.dragging, isTrue);
      expect(s.sim.angle - angle, closeTo(1.375, .01));
      await g.up();
      expect(s.sim.hold, greaterThan(3));

      // Tap: one more piece.
      final count = s.sim.count;
      await tester.tapAt(c + const Offset(30, -40));
      await tester.pump();
      expect(s.sim.count, count + 1);

      // Pinch out: fewer mirrors.
      final a = await tester.startGesture(c + const Offset(-40, 0));
      final b = await tester.startGesture(c + const Offset(40, 0));
      for (var i = 1; i <= 10; i++) {
        await a.moveTo(c + Offset(-40 - 6.0 * i, 0));
        await b.moveTo(c + Offset(40 + 6.0 * i, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pump();
      expect(s.sim.segTarget, 6);

      // The script picks up 4 s later.
      await _play(tester, 5);
      expect(s.sim.hold, lessThanOrEqualTo(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the iris open, the frame still', (tester) async {
    await preparePort(tester, loadResources: KaleidoscopeTwistResources.load);
    await tester.pumpWidget(
      portView(const KaleidoscopeTwistDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).sim.iris, 1);
    await tester.pumpWidget(const SizedBox());
  });
}

double _cos(double a) => ui.Offset.fromDirection(a).dx;
double _sin(double a) => ui.Offset.fromDirection(a).dy;
