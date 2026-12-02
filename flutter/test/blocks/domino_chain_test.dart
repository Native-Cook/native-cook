import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/domino_chain/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/domino_chain/domino_chain.dart';

import '../support/port_support.dart';

DominoChainState _state(WidgetTester tester) =>
    tester.state<DominoChainState>(find.byType(DominoChain));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('the felt shader loads', (tester) async {
    await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(
        'lib/blocks/playground/domino_chain/felt.frag',
      ),
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: DominoChainResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DominoChain(previewTime: t),
      loop: DominoChain.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays by itself: the spiral is being laid', (tester) async {
    await preparePort(tester, loadResources: DominoChainResources.load);
    await tester.pumpWidget(portView(const DominoChainDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    final e = _state(tester).engine;
    expect(e.started, isTrue);
    expect(e.drawing, isTrue);
    expect(e.liveRun.count, greaterThan(10));
    expect(await framePixels(tester), isNot(equals(first)));
    await _play(tester, 1.5); // past the tap at 3.2 s
    expect(e.liveRun.anyFallen, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the first tile topples a run; a drag lays a new one', (
    tester,
  ) async {
    await preparePort(tester, loadResources: DominoChainResources.load);
    await tester.pumpWidget(portView(const DominoChain(autoPlay: false)));
    await tester.pump();
    await _play(tester, .2);
    final e = _state(tester).engine;
    final c = e.liveRun;
    expect(c.count, greaterThan(40)); // the spiral stands, ready to tip
    expect(c.anyFallen, isFalse);
    e.layout.project(c.x[0], 40 * .6, c.z[0]);
    await tester.tapAt(Offset(e.layout.px, e.layout.py));
    await _play(tester, 1);
    expect(c.anyFallen, isTrue);
    expect(c.hits, greaterThan(3));

    await _play(tester, 6); // let the run fall
    // A sweep stands it back up.
    final g = await tester.startGesture(const Offset(60, 650));
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(22, 0));
      await _play(tester, .03);
    }
    await g.up();
    await _play(tester, 3);
    expect(c.anyFallen, isFalse);

    // A drag on empty felt lays a new run in the other slot.
    final before = e.live;
    final d = await tester.startGesture(const Offset(60, 720));
    for (var i = 0; i < 14; i++) {
      await d.moveBy(const Offset(18, -2));
      await _play(tester, .03);
    }
    await d.up();
    await _play(tester, .5);
    expect(e.live, isNot(before));
    expect(e.liveRun.count, greaterThan(5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion: the spiral stands still; a tap still topples it',
    (tester) async {
      await preparePort(tester, loadResources: DominoChainResources.load);
      await tester.pumpWidget(portView(const DominoChainDemo(), reduced: true));
      await tester.pump();
      await _play(tester, 1);
      expect(tester.hasRunningAnimations, isFalse);
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(await framePixels(tester), equals(rest));
      final semantics = tester.ensureSemantics();
      tester.semantics.tap(find.semantics.byLabel(RegExp('A run of dominoes')));
      await _play(tester, 1);
      expect(_state(tester).engine.liveRun.anyFallen, isTrue);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
