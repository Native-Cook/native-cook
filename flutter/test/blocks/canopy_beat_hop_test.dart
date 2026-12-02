import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/canopy_beat_hop/canopy_beat_hop.dart';
import 'package:native_cook_free_flutter/blocks/playground/canopy_beat_hop/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/canopy_beat_hop/motion.dart';

import '../support/port_support.dart';

CanopyBeatHopState _state(WidgetTester tester) =>
    tester.state(find.byType(CanopyBeatHop));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CanopyBeatHopResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CanopyBeatHop(previewTime: t),
      loop: CanopyBeatHopModel.loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts hopping', (tester) async {
    await preparePort(tester, loadResources: CanopyBeatHopResources.load);
    await tester.pumpWidget(portView(const CanopyBeatHopDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester);
    expect(s.time, closeTo(2, .05));
    expect(s.progress, greaterThan(3));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag steers, and the run resets 2.25 s after release', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CanopyBeatHopResources.load);
    await tester.pumpWidget(portView(const CanopyBeatHopDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final s = _state(tester);
    final g = await tester.startGesture(const Offset(196.5 + 80, 600));
    await _frames(tester, 2);
    expect(s.manualStart, isNotNull);
    expect(s.steeringLane, closeTo(.8, 1e-9));
    await g.moveTo(
      const Offset(196.5 - 100, 600),
      timeStamp: const Duration(milliseconds: 40),
    );
    await _frames(tester, 2);
    expect(s.steeringLane, closeTo(-1, 1e-9));
    final travelled = s.progress;
    await _frames(tester, 30);
    expect(s.progress, greaterThan(travelled + 1));
    await g.up(timeStamp: const Duration(milliseconds: 80));
    await _frames(tester, 120);
    expect(s.veil, greaterThan(0));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(s.manualStart, isNull);
    expect(s.time, lessThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the resting day scene', (tester) async {
    await preparePort(tester, loadResources: CanopyBeatHopResources.load);
    await tester.pumpWidget(portView(const CanopyBeatHopDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
