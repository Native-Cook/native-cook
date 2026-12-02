import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/dreambook_hinge_journal/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/dreambook_hinge_journal/dreambook_hinge_journal.dart';
import 'package:native_cook_free_flutter/blocks/cards/dreambook_hinge_journal/motion.dart';

import '../support/port_support.dart';

const _loop = DreambookHingeJournalMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

DreambookHingeJournalState _state(WidgetTester tester) =>
    tester.state(find.byType(DreambookHingeJournal));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [
      0.0,
      1.5,
      _loop / 4,
      3.8,
      _loop / 2,
      5.8,
      6.3,
      _loop * 3 / 4,
      _loop,
    ]) {
      await pumpAt(tester, (t) => DreambookHingeJournal(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DreambookHingeJournal(previewTime: t),
      loop: _loop,
      between: [_loop / 4, _loop / 2, 6.3],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the journal at its spine', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DreambookHingeJournalDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.pose.openness, 0);
    await _frames(tester, 1.5);
    expect(state.pose.openness, greaterThan(.3));
    await _frames(tester, .5);
    expect(state.pose.openness, 1);
    expect(state.mesh.paperAlpha, closeTo(1, 1e-6));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap opens the closed book, a left drag unfolds it, and it settles back',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const DreambookHingeJournal(autoPlay: false)),
      );
      await tester.pump();
      final state = _state(tester);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.tapAt(const Offset(196, 430));
      await tester.pump();
      await _frames(tester, 1.4);
      expect(state.pose.openness, closeTo(1, .02));
      expect(state.pose.expansion, closeTo(1, .02));
      await _frames(tester, 1.5);
      expect(
        state.pose.openness,
        0,
      ); // 2.6 s after the touch it is back at rest
      await _frames(tester, .2);
      expect(tester.hasRunningAnimations, isFalse);

      final gesture = await tester.startGesture(const Offset(250, 430));
      await tester.pump();
      for (var i = 1; i <= 10; i++) {
        await gesture.moveBy(
          const Offset(-14, 0),
          timeStamp: Duration(milliseconds: 20 * i),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(state.dragging, isTrue);
      expect(state.pose.openness, closeTo(140 / 180, .01));
      await gesture.up(timeStamp: const Duration(milliseconds: 220));
      await _frames(tester, 1);
      expect(state.pose.openness, closeTo(1, .02));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the open page', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DreambookHingeJournalDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    expect(_state(tester).pose.openness, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(
      tester,
      (t) => DreambookHingeJournal(previewTime: t),
      3,
      reduced: true,
    );
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
