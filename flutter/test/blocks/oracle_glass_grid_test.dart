import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/oracle_glass_grid/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/oracle_glass_grid/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/oracle_glass_grid/oracle_glass_grid.dart';

import '../support/port_support.dart';

OracleGlassGridState _state(WidgetTester tester) =>
    tester.state(find.byType(OracleGlassGrid));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('the lava shader loads', (tester) async {
    await tester.runAsync(OracleGlassGrid.load);
    expect(OracleGlassGrid.program, isA<ui.FragmentProgram>());
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: OracleGlassGrid.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => OracleGlassGrid(previewTime: t),
      loop: OracleModel.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo picks Career and gathers the cards', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OracleGlassGrid.load);
    await tester.pumpWidget(portView(const OracleGlassGridDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final f = _state(tester).currentFrame();
    expect(f.chosen, OracleModel.autoChoice);
    expect(f.pick, greaterThan(.9));
    expect(f.gather.reduce((a, b) => a + b), greaterThan(.5));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap opens a card into the field; the back arrow folds it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OracleGlassGrid.load);
    await tester.pumpWidget(portView(const OracleGlassGrid(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final love = OracleModel.slot(2, state.grid);
    await tester.tapAt(love);
    await tester.pump();
    await _frames(tester, 240);
    var f = state.currentFrame();
    expect(f.chosen, 2);
    expect(f.open, closeTo(1, .01));
    expect(state.driver.holding, isTrue);
    await tester.tapAt(const Offset(30, 62 + 24));
    await tester.pump();
    await _frames(tester, 160);
    f = state.currentFrame();
    expect(f.open, 0);
    expect(f.cardAlpha, 1);
    expect(f.vanish, closeTo(0, 1e-9));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame; a tap crossfades', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OracleGlassGrid.load);
    await tester.pumpWidget(
      portView(const OracleGlassGridDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = _state(tester);
    await tester.tapAt(OracleModel.slot(4, state.grid));
    await tester.pump();
    await _frames(tester, 30);
    expect(state.currentFrame().fieldAlpha, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
