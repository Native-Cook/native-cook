import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/hold_to_speak_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/hold_to_speak_input/hold_to_speak_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/hold_to_speak_input/model.dart';
import 'package:native_cook_free_flutter/blocks/inputs/hold_to_speak_input/motion.dart';

import '../support/port_support.dart';

const _loop = HoldToSpeakMotion.loop;

HoldToSpeakInputState _state(WidgetTester tester) =>
    tester.state(find.byType(HoldToSpeakInput));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('one more loop leaves the rolled model where it was', () {
    final a = HoldToSpeakModel.rolled();
    final b = HoldToSpeakModel.rolled();
    for (var i = 0; i < 576; i++) {
      b.advance(1 / 60, engaged: false, still: false);
    }
    expect(b.clock, closeTo(0, 1e-6));
    expect(b.glowX.x, closeTo(a.glowX.x, 1e-3));
    expect(b.listen, closeTo(a.listen, 1e-6));
    expect(b.chips, a.chips);
    expect(b.phase, HoldPhase.idle);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HoldToSpeakInput(previewTime: t),
      loop: _loop,
      between: [1.2, 2.6, 4.0, 7.6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses and listens', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const HoldToSpeakInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final m = _state(tester).model;
    expect(m.phase, HoldPhase.listening);
    expect(m.listen, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    // The first pass lets go at 3.4 s and drops the transcript into the field.
    await _frames(tester, 100);
    expect(_state(tester).controller.text, HoldToSpeakMotion.transcript);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hold speaks, sliding up cancels, a tap focuses', (
    tester,
  ) async {
    await preparePort(tester);
    var sent = '';
    bool? cancelled;
    await tester.pumpWidget(
      portView(
        Center(
          child: HoldToSpeakInput(
            onSend: (t) => sent = t,
            onRecordEnd: (c) => cancelled = c,
          ),
        ),
      ),
    );
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(HoldToSpeakInput));
    final at = origin + const Offset(100, HoldToSpeakMotion.pillY + 26);

    final g = await tester.startGesture(at);
    await _frames(tester, 30);
    final s = _state(tester);
    expect(s.model.phase, HoldPhase.listening);
    expect(s.model.micX.x, closeTo(100, 2));
    await g.up();
    await tester.pump();
    expect(cancelled, isFalse);
    expect(sent, HoldToSpeakMotion.transcript);
    expect(s.controller.text, HoldToSpeakMotion.transcript);

    await _frames(tester, 180);
    final g2 = await tester.startGesture(at);
    await _frames(tester, 20);
    await g2.moveBy(const Offset(0, -60));
    await _frames(tester, 20);
    expect(s.model.armed, isTrue);
    await g2.up();
    await tester.pump();
    expect(cancelled, isTrue);
    expect(s.model.phase, HoldPhase.idle);

    await tester.tapAt(at);
    await _frames(tester, 3);
    expect(s.focus.hasFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const HoldToSpeakInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).model.phase, HoldPhase.idle);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
