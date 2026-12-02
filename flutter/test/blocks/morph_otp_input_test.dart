import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morph_otp_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morph_otp_input/engine.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morph_otp_input/morph_otp_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/morph_otp_input/motion.dart';

import '../support/port_support.dart';

MorphOtpInputState _state(WidgetTester tester) =>
    tester.state(find.byType(MorphOtpInput));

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
      widgetAt: (t) => MorphOtpInput(autoPlay: true, previewTime: t),
      loop: MorphOtpInputMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the first code', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MorphOtpInputDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final e = _state(tester).engine;
    expect(e.playing, isTrue);
    expect(e.value.length, greaterThanOrEqualTo(4));
    expect('481390'.startsWith(e.value), isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap takes over; the right code verifies', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MorphOtpInputDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    await tester.tapAt(const Offset(196, 62 + 262 + 32));
    await _frames(tester, 5);
    expect(state.focus.hasFocus, isTrue);
    expect(state.engine.value, isEmpty);
    await tester.enterText(find.byType(EditableText), '481930');
    await _frames(tester, 30);
    expect(state.engine.phase, MorphOtpInputPhase.success);
    await _frames(tester, 90);
    expect(state.engine.check.value, closeTo(1, 1e-9));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MorphOtpInputDemo(), reduced: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.playing, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
