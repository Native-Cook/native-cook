import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/clay_press_blob/clay_press_blob.dart';
import 'package:native_cook_free_flutter/blocks/playground/clay_press_blob/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/clay_press_blob/engine.dart';

import '../support/port_support.dart';

ClayEngine _engine(WidgetTester tester) =>
    (tester.state(find.byType(ClayPressBlob)) as dynamic).engine as ClayEngine;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The clay's home on the 393 x 852 phone (stage 186...752) and its radius.
const _home = Offset(196.5, 469);
const _r0 = 393 * .3;

void main() {
  test('the grain shader loads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(
      await ui.FragmentProgram.fromAsset(
        'lib/blocks/playground/clay_press_blob/clay_grain.frag',
      ),
      isNotNull,
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ClayPressBlobResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ClayPressBlob(previewTime: t),
      loop: ClayPressBlob.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the first poke sinks a dent', (tester) async {
    await preparePort(tester, loadResources: ClayPressBlobResources.load);
    await tester.pumpWidget(portView(const ClayPressBlobDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    final sim = _engine(tester).sim!;
    expect(sim.dents.where((d) => d.live && d.depth > .3), isNotEmpty);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap recolours the clay; a drag pulls a lump out', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ClayPressBlobResources.load);
    final picked = <String>[];
    await tester.pumpWidget(
      portView(
        ClayPressBlob(autoPlay: false, onRecolour: (c) => picked.add(c.name)),
      ),
    );
    await tester.pump();
    await _play(tester, .2);
    await tester.tapAt(_home);
    await _play(tester, 1);
    final e = _engine(tester);
    expect(e.sim!.colourTo, 1);
    expect(e.label, 1);
    expect(picked, ['Cobalt']);

    final rim = _home + const Offset(_r0 - 4, 0);
    final g = await tester.startGesture(rim);
    await _play(tester, .05);
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(0, 10));
      await _play(tester, .05);
    }
    final sim = e.sim!;
    expect(sim.mode, 2);
    expect(sim.grab, greaterThanOrEqualTo(0));
    expect(sim.y[sim.grab], greaterThan(_home.dy + 30));
    await g.up();
    await _play(tester, 4);
    expect(sim.mode, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame; a tap still recolours', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ClayPressBlobResources.load);
    await tester.pumpWidget(portView(const ClayPressBlobDemo(), reduced: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_home);
    await _play(tester, 1.5);
    expect(_engine(tester).sim!.colourTo, 1);
    await _play(tester, 4);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
