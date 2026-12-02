import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/cross_stitch_input/cross_stitch_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/cross_stitch_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/cross_stitch_input/engine.dart';
import 'package:native_cook_free_flutter/blocks/inputs/cross_stitch_input/motion.dart';

import '../support/port_support.dart';

CrossStitchInputState _state(WidgetTester tester) =>
    tester.state(find.byType(CrossStitchInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CrossStitchInputResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CrossStitchInput(previewTime: t),
      loop: CrossStitchInputMotion.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo unpicks "Hi" and types "J" unfocused', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CrossStitchInputResources.load);
    await tester.pumpWidget(portView(const CrossStitchInputDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.engine.loopT, closeTo(2, .06));
    expect(state.field.text, 'J');
    expect(state.focus.hasFocus, isFalse);
    final rest = state.engine.restL.total + state.engine.borderCount;
    expect(state.engine.counts.$1, lessThan(rest - 10));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing stitches the name, a chip re-threads it', (tester) async {
    await preparePort(tester, loadResources: CrossStitchInputResources.load);
    await tester.pumpWidget(portView(const CrossStitchInput(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    final g = state.engine.geo!;
    await tester.tapAt(Offset(g.cx, g.cy));
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'Ann');
    await tester.pump();
    expect(state.engine.mode, StitchMode.user);
    await _frames(tester, 90);
    final layout = CrossStitchFont.layout('Ann');
    expect(
      state.engine.counts.$1,
      closeTo(layout.total + state.engine.borderCount, .001),
    );

    final chip = find.bySemanticsLabel('Moss thread');
    await tester.tapAt(tester.getCenter(chip));
    await tester.pump();
    expect(state.thread, 3);
    await _frames(tester, 60);
    expect(state.engine.chipPos, closeTo(3, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: CrossStitchInputResources.load);
    await tester.pumpWidget(
      portView(const CrossStitchInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
