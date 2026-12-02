import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/scrub_number_field/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/scrub_number_field/scrub_number_field.dart';

import '../support/port_support.dart';

ScrubNumberFieldState _state(WidgetTester tester) =>
    tester.state(find.byType(ScrubNumberField));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ScrubNumberFieldResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ScrubNumberField(previewTime: t),
      loop: ScrubNumberField.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo scrubs Exposure', (tester) async {
    await preparePort(tester, loadResources: ScrubNumberFieldResources.load);
    await tester.pumpWidget(portView(const ScrubNumberFieldDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester).snapshot;
    expect(s.auto, isTrue);
    expect(s.active[0], greaterThan(.9));
    expect(s.pos[0], greaterThan(8));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag on Warmth takes over and snaps to a step', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ScrubNumberFieldResources.load);
    await tester.pumpWidget(portView(const ScrubNumberFieldDemo()));
    await tester.pump();
    await _frames(tester, 10);
    // Warmth: the second field (fieldsTop 532, 76 tall, 10 apart)
    final gesture = await tester.startGesture(const Offset(150, 656));
    await _frames(tester, 2);
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(8, 0));
      await _frames(tester, 1);
    }
    final state = _state(tester);
    expect(state.manual, isTrue);
    expect(state.snapshot.active[1], greaterThan(.5));
    expect(state.snapshot.pos[1], greaterThan(12 + 5));
    await gesture.up();
    await _frames(tester, 60);
    final p = state.snapshot.pos[1];
    expect(p, closeTo(p.roundToDouble(), .02));
    expect(state.fields[1].shown, greaterThan(12));
    // 2 s after the last touch the values ease back and the film returns
    await _frames(tester, 180);
    expect(state.snapshot.auto, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ScrubNumberFieldResources.load);
    await tester.pumpWidget(
      portView(const ScrubNumberFieldDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
