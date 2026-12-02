import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morphing_mic_pill/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morphing_mic_pill/morphing_mic_pill.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morphing_mic_pill/motion.dart';

import '../support/port_support.dart';

MorphingMicPillState _state(WidgetTester tester) =>
    tester.state(find.byType(MorphingMicPill));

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
      widgetAt: (t) => Center(child: MorphingMicPill(previewTime: t)),
      loop: MicMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo taps the first card and thinks', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MorphingMicPillDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester).sim;
    expect(s.thinking, isTrue);
    expect(s.asked, 0);
    expect(s.width.x, greaterThan(MicMetrics.micWidth + 20));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on a card asks it; holding the capsule records', (
    tester,
  ) async {
    await preparePort(tester);
    String? recorded;
    await tester.pumpWidget(
      portView(
        Center(
          child: MorphingMicPill(
            autoPlay: false,
            onRecordStart: () => recorded = 'start',
            onRecordEnd: () => recorded = 'end',
          ),
        ),
      ),
    );
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(MorphingMicPill));
    final s = _state(tester).sim;
    // Third card.
    await tester.tapAt(origin + const Offset(175, 72 + 140 + 31));
    await _frames(tester, 10);
    expect(s.thinking, isTrue);
    expect(s.asked, 2);
    await _frames(tester, 200);
    expect(s.answering, isTrue);
    expect(s.answer, 1);
    // Hold the capsule.
    final g = await tester.startGesture(origin + const Offset(175, 354));
    await _frames(tester, 30);
    expect(s.recording, isTrue);
    expect(recorded, 'start');
    await g.up();
    await _frames(tester, 30);
    expect(s.recording, isFalse);
    expect(recorded, 'end');
    // "+" brings the suggestions back.
    await tester.tapAt(origin + const Offset(42, 354));
    await _frames(tester, 80);
    expect(s.answering, isFalse);
    expect(s.cards, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the keyboard button opens the field and sends', (tester) async {
    await preparePort(tester);
    String? sent;
    await tester.pumpWidget(
      portView(
        Center(
          child: MorphingMicPill(autoPlay: false, onSend: (q) => sent = q),
        ),
      ),
    );
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(MorphingMicPill));
    await tester.tapAt(origin + const Offset(308, 354));
    await _frames(tester, 30);
    final state = _state(tester);
    expect(state.typing, isTrue);
    expect(state.sim.width.x, closeTo(MicMetrics.fieldWidth, 2));
    await tester.enterText(find.byType(EditableText), 'Why grass?');
    await tester.pump();
    await tester.tapAt(origin + const Offset(308, 354));
    await _frames(tester, 10);
    expect(sent, 'Why grass?');
    expect(state.typing, isFalse);
    expect(state.sim.thinking, isTrue);
    await _frames(tester, 200);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MorphingMicPillDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).sim.looping, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
