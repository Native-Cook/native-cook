import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/etch_sketch_signature/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/etch_sketch_signature/etch_sketch_signature.dart';
import 'package:native_cook_free_flutter/blocks/inputs/etch_sketch_signature/motion.dart';

import '../support/port_support.dart';

EtchSketchSignatureState _state(WidgetTester tester) =>
    tester.state(find.byType(EtchSketchSignature));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: EtchSketchSignatureResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => EtchSketchSignature(autoPlay: true, previewTime: t),
      loop: EtchSketchSignatureMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts its shake', (tester) async {
    await preparePort(tester, loadResources: EtchSketchSignatureResources.load);
    await tester.pumpWidget(portView(const EtchSketchSignatureDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    // 1.2 s rest on the signature, then the shake and the sweep from 1.4 s.
    await _frames(tester, 100);
    final state = _state(tester);
    expect(state.model.clock, closeTo(1.65, .05));
    final e = state.model.etch;
    expect(e.sweep, greaterThan(-1000));
    expect(e.wobble, isNot(0));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finger draws, Clear wipes, and the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: EtchSketchSignatureResources.load);
    await tester.pumpWidget(portView(const EtchSketchSignatureDemo()));
    await tester.pump();
    final state = _state(tester);
    final s = state.layout!.screen;
    final gesture = await tester.startGesture(s.center);
    await _frames(tester, 5);
    expect(state.model.user, isTrue);
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(4, 2));
      await _frames(tester, 2);
    }
    expect(state.model.etch.sx, greaterThan(s.center.dx + 30));
    await gesture.up();
    await tester.tap(find.text('Clear'));
    await _frames(tester, 30);
    expect(state.model.etch.sweep, greaterThan(-1000));
    for (var i = 0; i < 300; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      if (!state.model.user) break;
    }
    expect(state.model.user, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the signed rest frame', (tester) async {
    await preparePort(tester, loadResources: EtchSketchSignatureResources.load);
    await tester.pumpWidget(
      portView(const EtchSketchSignatureDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).model.etch.drawn, greaterThan(100));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
