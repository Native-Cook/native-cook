import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/ferrofluid_blob/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/ferrofluid_blob/ferrofluid_blob.dart';
import 'package:native_cook_free_flutter/blocks/playground/ferrofluid_blob/motion.dart';

import '../support/port_support.dart';

FerrofluidBlobState _state(WidgetTester tester) =>
    tester.state(find.byType(FerrofluidBlob));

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
        'lib/blocks/playground/ferrofluid_blob/ferrofluid_blob.frag',
      ),
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FerrofluidBlobResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FerrofluidBlob(previewTime: t),
      loop: FerrofluidBlob.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays; a finger raises a crown and a tap pulses it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FerrofluidBlobResources.load);
    await tester.pumpWidget(portView(const FerrofluidBlobDemo()));
    await tester.pump();
    await _play(tester, 2); // the first magnet came down at 0.9 s
    final s = _state(tester);
    expect(s.engine.sim.m.any((g) => g.touch == FfTuning.scriptID), isTrue);
    expect(s.engine.sim.m[0].spike + s.engine.sim.m[1].spike, greaterThan(.5));

    // Hold a finger on the dish: the script lets go, a crown rises under it.
    final l = s.layout!;
    final g = await tester.startGesture(Offset(l.cx + 60, l.cy - 20));
    await tester.pump();
    await _play(tester, 1);
    final held = s.engine.sim.m.firstWhere((m) => m.touch > 0);
    expect(held.spike, greaterThan(.8));
    expect(s.engine.sim.m.any((m) => m.touch == FfTuning.scriptID), isFalse);
    await g.up();

    // A tap kicks the crown up.
    await _play(tester, 2);
    await tester.tapAt(Offset(l.cx - 40, l.cy));
    await tester.pump();
    final tapped = s.engine.sim.m.firstWhere((m) => m.linger > 0);
    expect(tapped.spikeV, greaterThan(5));

    // 3.5 s after the last touch the script starts over from t = 0.
    await _play(tester, 4);
    expect(s.engine.hold, lessThanOrEqualTo(0));
    expect(s.engine.clock, lessThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the fluid at rest, the frame still', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FerrofluidBlobResources.load);
    await tester.pumpWidget(
      portView(const FerrofluidBlobDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).engine.sim.settled, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
