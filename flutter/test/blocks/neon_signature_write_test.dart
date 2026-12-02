import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/neon_signature_write/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/neon_signature_write/neon_signature_write.dart';

import '../support/port_support.dart';

typedef _M = NeonSignatureWriteMotion;

NeonSignatureWriteState _state(WidgetTester tester) =>
    tester.state(find.byType(NeonSignatureWrite));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NeonSignatureWrite(previewTime: t),
      loop: _M.loop,
      between: const [1.0, 2.2, 3.0, 5.0, 8.0],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo breathes, then switches Afterglow off and writes Midnight',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const NeonSignatureWriteDemo()));
      await tester.pump();
      final state = _state(tester);
      expect(state.look.word, 0);
      final lit = await framePixels(tester);
      await _frames(tester, 60);
      expect(state.clock, closeTo(1, .02));
      expect(state.look.word, 0);
      expect(state.look.off, greaterThan(0));
      expect(await framePixels(tester), isNot(equals(lit)));
      await _frames(tester, 60);
      expect(state.look.word, 1);
      expect(state.look.tau, inInclusiveRange(.6, 1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a drag scrubs the pen; a tap writes the next word; 2 s later the loop returns',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const NeonSignatureWrite(autoPlay: true)),
      );
      await tester.pump();
      final state = _state(tester);
      final g = await tester.startGesture(const Offset(60, 380));
      await tester.pump(const Duration(milliseconds: 16));
      await g.moveTo(const Offset(196, 380));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.scrubbing, isTrue);
      expect(state.look.tau, inExclusiveRange(.3, 1.2));
      await g.up();
      await _frames(tester, 90);
      expect(state.look.tau, _M.lit);
      await tester.tapAt(const Offset(196, 380));
      await _frames(tester, 60);
      expect(state.look.word, 1);
      await _frames(
        tester,
        150,
      ); // the tap's switch-over ends, then the switch back begins
      expect(state.look.word, 0);
      await _frames(
        tester,
        85,
      ); // the switch back takes 2.4 s from the end of the tap's
      expect(state.manual, isFalse);
      expect(state.clock, lessThan(.3));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the first word lit; a tap cross-fades to the next',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const NeonSignatureWriteDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(const Offset(196, 380));
      await _frames(tester, 40);
      expect(_state(tester).look.word, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
