import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/monster_age_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/monster_age_picker/monster_age_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/monster_age_picker/motion.dart';

import '../support/port_support.dart';

typedef _M = MonsterAgePickerMotion;

MonsterAgePickerModel _model(WidgetTester tester) =>
    (tester.state(find.byType(MonsterAgePicker)) as dynamic).model
        as MonsterAgePickerModel;

// The middle of the mouth and of Continue on the 393 × 852 phone (insets 62 / 34).
const _mouth = Offset(196.5, 477);
const _continue = Offset(196.5, 769);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the film: 5 → 8, a chomp on 8, back to 5; it closes', () {
    expect(_M.scriptOff(0), 2);
    expect(_M.scriptOff(2.6), 5);
    expect(_M.scriptOff(_M.loop), _M.scriptOff(0));
    expect(_M.scriptJaw(3.4 + .2), 1);
    expect(_M.scriptJaw(0), 0);
    expect(_M.pinnedChosen(3), -1);
    expect(_M.pinnedChosen(4), 5);
    expect(_M.pinnedChosen(7), -1);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MonsterAgePicker(previewTime: t),
      loop: MonsterAgePicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'plays; a drag moves the row and snaps; a tap steps; Continue chomps and names the age',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const MonsterAgePickerDemo()));
      await tester.pump();
      final m = _model(tester);
      await _frames(tester, 2);
      // The first beat: the row slides from 5 towards 8.
      expect(m.scripted, isTrue);
      expect(m.off, inExclusiveRange(3, 5));

      final g = await tester.startGesture(_mouth);
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(-13, 0),
          timeStamp: Duration(milliseconds: 40 * i),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(m.dragging, isTrue);
      expect(m.scripted, isFalse);
      await tester.pump(const Duration(milliseconds: 300));
      await g.up(timeStamp: const Duration(milliseconds: 700));
      await _frames(tester, 1.5);
      expect(m.off, closeTo(m.target, .01));
      expect(m.target, inInclusiveRange(5, 8));
      final age = m.age;
      expect(age, m.target.round() + 3);

      await tester.tapAt(_mouth - const Offset(60, 0));
      await _frames(tester, 1.2);
      expect(m.age, age - 1);

      await tester.tapAt(_continue);
      await _frames(tester, .3);
      expect(m.jaw, greaterThan(.5));
      expect(find.text('Yum! ${age - 1} years old'), findsOneWidget);
      await _frames(tester, 1);
      expect(m.jaw, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('without autoplay it rests, and blinks every 4.2 s', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const MonsterAgePicker(autoPlay: false)));
    await tester.pump();
    final m = _model(tester);
    await _frames(tester, .5);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pump(const Duration(seconds: 4));
    await _frames(tester, .07);
    expect(m.blink, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MonsterAgePickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
