import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mood_mask_voice/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mood_mask_voice/mood_mask_voice.dart';
import 'package:native_cook_free_flutter/blocks/inputs/mood_mask_voice/motion.dart';

import '../support/port_support.dart';

MoodMaskVoiceState _state(WidgetTester tester) =>
    tester.state(find.byType(MoodMaskVoice));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: MoodMaskVoiceResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MoodMaskVoice(autoPlay: true, previewTime: t),
      loop: MoodMaskVoiceMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts listening', (tester) async {
    await preparePort(tester, loadResources: MoodMaskVoiceResources.load);
    await tester.pumpWidget(portView(const MoodMaskVoiceDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    expect(_state(tester).levels.listen, closeTo(1, 1e-9));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hold listens; the release resumes at the reply', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MoodMaskVoiceResources.load);
    await tester.pumpWidget(portView(const MoodMaskVoiceDemo()));
    await tester.pump();
    await _frames(tester, 20);
    final gesture = await tester.startGesture(const Offset(196, 400));
    await _frames(tester, 30);
    final state = _state(tester);
    expect(state.holding, isTrue);
    expect(state.levels.listen, closeTo(1, 1e-9));
    await gesture.up();
    await _frames(tester, 60);
    expect(state.holding, isFalse);
    expect(state.levels.mood, greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: MoodMaskVoiceResources.load);
    await tester.pumpWidget(portView(const MoodMaskVoiceDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
