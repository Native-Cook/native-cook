import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/mood_character_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/mood_character_dial/mood_character_dial.dart';
import 'package:native_cook_free_flutter/blocks/pickers/mood_character_dial/motion.dart';

import '../support/port_support.dart';

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(MoodCharacterDial));

// The demo's component on the 393 × 852 phone (insets 62 / 34): a 630 pt box centred in a 660 pt stage.
const _top = 62 + (852 - 62 - 34 - 630) / 2;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test(
    'the script: Recovery Mode, a flick to Thoughtful, Nostalgic, and home to Sleepy',
    () {
      final m = MoodCharacterDialModel(9, 1)
        ..measure(List.filled(9, 60))
        ..reset();
      final s = MoodCharacterDialScript()..start(0);
      final seen = <int>[];
      for (var i = 0; i <= 8 * 120; i++) {
        s.advance(i / 120, m);
        m.step(i / 120);
        if (seen.isEmpty || seen.last != m.target) seen.add(m.target);
        if (i == 2 * 120) expect(m.filled, 2);
        if (i == 4 * 120) expect(m.filled, 5);
      }
      expect(seen, [1, 2, 5, 6, 1]);
      expect(m.pos.value(8), closeTo(1, 1e-9));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) =>
          SizedBox(height: 660, child: MoodCharacterDial(previewTime: t)),
      loop: MoodCharacterDial.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'plays; a drag carries the row and snaps; a tap on a chip sends the dial there',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const MoodCharacterDialDemo()));
      await tester.pump();
      await _frames(tester, 2);
      final s = _state(tester);
      // The first beat: a step to Recovery Mode at 1 s, landed and filled.
      var m = s.model as MoodCharacterDialModel;
      expect(m.target, 2);
      expect(m.filled, 2);
      expect(s.p as double, closeTo(2, .05));

      final g = await tester.startGesture(const Offset(196.5, _top + 300));
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(-25, 0),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(m.dragging, isTrue);
      expect(s.p as double, greaterThan(2.5));
      await tester.pump(const Duration(milliseconds: 300));
      await g.up(timeStamp: const Duration(milliseconds: 700));
      await _frames(tester, 1.2);
      final landed = m.target;
      expect(landed, greaterThan(2));
      expect(m.filled, landed);
      expect(s.p as double, closeTo(landed, .01));

      final step = m.centres[landed + 1] - m.centres[landed];
      await tester.tapAt(Offset(196.5 + step, _top + 598));
      await _frames(tester, 1);
      expect(m.target, landed + 1);
      expect(m.filled, landed + 1);
      // 2 s after the touch it goes home, then the script starts over.
      await _frames(tester, 2.5);
      m = s.model as MoodCharacterDialModel;
      expect(m.target, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MoodCharacterDialDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
