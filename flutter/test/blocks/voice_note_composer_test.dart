import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/voice_note_composer/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/voice_note_composer/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/voice_note_composer/voice_note_composer.dart';

import '../support/port_support.dart';

typedef _K = VoiceNoteComposerMetrics;

VoiceNoteComposerState _state(WidgetTester tester) =>
    tester.state(find.byType(VoiceNoteComposer));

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
      widgetAt: (t) => Center(child: VoiceNoteComposer(previewTime: t)),
      loop: _K.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts a take, stops it and sends it', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const VoiceNoteComposerDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.playing, isTrue);
    expect(state.model.phase, VoiceNotePhase.recording);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 180);
    expect(state.model.phase, VoiceNotePhase.preview);
    expect(state.model.take, closeTo(2.4, 1e-6));
    await _frames(tester, 30);
    expect(state.model.phase, VoiceNotePhase.idle);
    expect(state.model.generating, isTrue);
    await _frames(tester, 90);
    expect(state.model.transcribed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the record button takes over and records', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const VoiceNoteComposerDemo()));
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(VoiceNoteComposer));
    final main = origin + const Offset(_K.pillX + _K.mainX + 18, _K.rowY + 22);
    final gesture = await tester.startGesture(main);
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pump();
    final state = _state(tester);
    expect(state.model.playing, isFalse);
    expect(state.model.phase, VoiceNotePhase.recording);
    await _frames(tester, 90);
    await tester.tapAt(main);
    await tester.pump();
    expect(state.model.phase, VoiceNotePhase.preview);
    expect(state.model.take, greaterThan(1));
    // Discard, then the script comes back after its pause.
    await tester.tapAt(
      origin + const Offset(_K.pillX + _K.discardX + 15, _K.rowY + 22),
    );
    await tester.pump();
    expect(state.model.phase, VoiceNotePhase.idle);
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.model.playing, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the empty composer', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const VoiceNoteComposerDemo(), reduced: true),
    );
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.playing, isFalse);
    expect(state.model.phase, VoiceNotePhase.idle);
    expect(await framePixels(tester), equals(first));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
