import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/send_amplify_preview/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/send_amplify_preview/send_amplify_preview.dart';

import '../support/port_support.dart';

SendAmplifyPreviewState _state(WidgetTester tester) =>
    tester.state(find.byType(SendAmplifyPreview));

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
      widgetAt: (t) => SendAmplifyPreview(autoPlay: true, previewTime: t),
      loop: SendAmplifyPreview.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns the preview into ink', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SendAmplifyPreviewDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final pose = _state(tester).pose;
    expect(pose.selection, 1);
    expect(pose.focus, 3);
    expect(pose.ink, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the send button plays Amplify, the film returns later', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SendAmplifyPreviewDemo()));
    await tester.pump();
    await _frames(tester, 10);
    final gesture = await tester.startGesture(const Offset(343, 739));
    await _frames(tester, 2);
    await gesture.up();
    await _frames(tester, 12);
    final state = _state(tester);
    expect(state.manualRow, 0);
    expect(state.manualLive, isTrue);
    expect(state.pose.focus, closeTo(0, .01));
    expect(state.pose.scale, greaterThan(.5));
    await _frames(tester, 200);
    expect(state.manualLive, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag down the rail picks Lift', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SendAmplifyPreviewDemo()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(359, 251));
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, 9));
      await _frames(tester, 1);
    }
    expect(_state(tester).manualRow, 1);
    await gesture.up();
    await _frames(tester, 5);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SendAmplifyPreviewDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
