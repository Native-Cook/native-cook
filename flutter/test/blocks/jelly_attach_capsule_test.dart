import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/jelly_attach_capsule/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/jelly_attach_capsule/jelly_attach_capsule.dart';
import 'package:native_cook_free_flutter/blocks/inputs/jelly_attach_capsule/motion.dart';

import '../support/port_support.dart';

JellyAttachCapsuleState _state(WidgetTester tester) =>
    tester.state(find.byType(JellyAttachCapsule));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: JellyAttachCapsule(previewTime: t)),
      loop: JellyAttachCapsuleMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the capsule by itself', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const JellyAttachCapsuleDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.playing, isTrue);
    expect(state.model.open, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the plus opens it; a pick closes it again', (
    tester,
  ) async {
    await preparePort(tester);
    JellyAttachCapsuleKind? picked;
    await tester.pumpWidget(
      portView(Center(child: JellyAttachCapsule(onPick: (k) => picked = k))),
    );
    await tester.pump();
    final semantics = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel('Attach'));
    await _frames(tester, 30);
    final state = _state(tester);
    expect(state.playing, isFalse);
    expect(state.model.open, isTrue);
    await tester.tap(find.bySemanticsLabel('Camera'));
    await _frames(tester, 30);
    expect(picked, JellyAttachCapsuleKind.camera);
    expect(state.model.open, isFalse);
    await tester.enterText(find.byType(EditableText), 'Hi');
    await _frames(tester, 5);
    expect(state.field.text, 'Hi');
    semantics.dispose();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const JellyAttachCapsuleDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).playing, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
