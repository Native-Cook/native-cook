import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/text_effect_keys/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/text_effect_keys/text_effect_keys.dart';

import '../support/port_support.dart';

TextEffectKeysState _state(WidgetTester tester) =>
    tester.state(find.byType(TextEffectKeys));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TextEffectKeys(previewTime: t),
      loop: TextEffectKeys.loop,
    );
    await pumpAt(
      tester,
      (t) => TextEffectKeys(previewTime: t),
      1.3,
    ); // letters in flight, blurred
    await pumpAt(
      tester,
      (t) => TextEffectKeys(previewTime: t),
      5.3,
    ); // Bloom on the stage
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sends the message', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const TextEffectKeysDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final engine = _state(tester).engine;
    expect(engine.phase, closeTo(2, .02));
    expect(
      engine.frame.body,
      greaterThan(.9),
    ); // the lime bubble is in the thread
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holding a key stages its effect, and the film comes back', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const TextEffectKeysDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final state = _state(tester);
    final l = state.layout!;
    // The Ripple key (index 5): x 206...387, y 724...767 in design points.
    final at = Offset(296.5 * l.scale, (745.5 + l.oy) * l.scale);
    final gesture = await tester.startGesture(at);
    await tester.pump();
    expect(state.engine.auto, isFalse);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.engine.frame.depth[5], greaterThan(.8));
    expect(state.engine.frame.active[5], greaterThan(.5));
    await gesture.up();
    for (var i = 0; i < 300; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.engine.auto, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds a still frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const TextEffectKeysDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.frame.still, 1);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
