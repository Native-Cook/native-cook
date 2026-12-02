import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/truchet_wave_tiles/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/truchet_wave_tiles/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/truchet_wave_tiles/truchet_wave_tiles.dart';

import '../support/port_support.dart';

TruchetWaveTilesState _state(WidgetTester tester) =>
    tester.state(find.byType(TruchetWaveTiles));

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
        'lib/blocks/playground/truchet_wave_tiles/grain.frag',
      ),
    );
  });

  test('the opening pattern is the React Native one (mulberry32, seed 7)', () {
    expect(TwMetrics.opening.take(16).toList(), [
      0, 0, 3, 2, 2, 1, 1, 0, 2, 2, 1, 0, 3, 2, 0, 1, //
    ]);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TruchetWaveTilesResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TruchetWaveTiles(previewTime: t),
      loop: TruchetWaveTiles.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays; a tap sends a wave, a drag flips, the controls act', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TruchetWaveTilesResources.load);
    await tester.pumpWidget(portView(const TruchetWaveTilesDemo()));
    await tester.pump();
    await _play(tester, 2); // the first wave left at 0.6 s
    final s = _state(tester);
    final e = s.engine;
    var turning = 0;
    for (var i = 0; i < e.count; i++) {
      if (e.turns[i] * 90 != e.angle[i]) turning++;
    }
    expect(turning, greaterThan(10));

    // A tap: a wave from the finger, the script on hold.
    final waves = e.waves.length;
    await tester.tapAt(const Offset(200, 300));
    await tester.pump();
    expect(e.waves.length, waves + 1);
    expect(e.hold, greaterThan(3.9));

    // A drag across a row flips the tiles it crosses.
    await _play(tester, 1.5);
    final row = e.tileAt(10, 500);
    final before = [for (var i = 0; i < 8; i++) e.turns[row + i]];
    await tester.dragFrom(const Offset(10, 500), const Offset(380, 0));
    await tester.pump();
    var flipped = 0;
    for (var i = 0; i < 8; i++) {
      if (e.turns[row + i] != before[i]) flipped++;
    }
    expect(flipped, greaterThanOrEqualTo(7));

    // The segmented control and the swatch act on press.
    final bar = tester.getRect(find.bySemanticsLabel('Diagonals'));
    await tester.tapAt(bar.center);
    await tester.pump();
    expect(e.selected, 1);
    final palette = e.palette.value;
    await tester.tapAt(s.swatchCentre);
    await _play(tester, 1.5);
    expect(e.palette.value, greaterThan(palette.floorToDouble()));

    // 4 s after the last touch the script starts over.
    await _play(tester, 3.5);
    expect(e.hold, lessThanOrEqualTo(0));
    expect(e.clock, lessThan(1.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion: the frame still; a tap snaps tiles a quarter on',
    (tester) async {
      await preparePort(tester, loadResources: TruchetWaveTilesResources.load);
      await tester.pumpWidget(
        portView(const TruchetWaveTilesDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));

      final e = _state(tester).engine;
      final i = e.tileAt(200, 300);
      final turns = e.turns[i];
      await tester.tapAt(const Offset(200, 300));
      await tester.pump();
      await _play(tester, .3); // the ring reaches the tile's centre
      expect(e.turns[i], (turns + 1) % 4);
      expect(e.angle[i], e.turns[i] * 90);
      await _play(
        tester,
        6,
      ); // the hold (frame time, capped per frame) runs out
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
