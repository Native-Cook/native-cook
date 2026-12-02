import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/dice_roll_picker/art.dart';
import 'package:native_cook_free_flutter/blocks/pickers/dice_roll_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/dice_roll_picker/dice_roll_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/dice_roll_picker/math.dart';
import 'package:native_cook_free_flutter/blocks/pickers/dice_roll_picker/motion.dart';

import '../support/port_support.dart';

DiceRollPickerState _state(WidgetTester tester) =>
    tester.state<DiceRollPickerState>(find.byType(DiceRollPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Offset _button(WidgetTester tester) {
  final g = _state(tester).geo!;
  return Offset(g.cx, g.ctaTop + 28);
}

void main() {
  test('the film rests on 3 and 4, lands on 5 and 6, and goes home', () {
    int top(int i, double t) =>
        DiceMath.topFace(DiceRollPickerMotion.autoPose(i, t).m);
    expect([top(0, 0), top(1, 0)], [3, 4]);
    expect([top(0, 4.5), top(1, 4.5)], [5, 6]);
    expect([top(0, 7.5), top(1, 7.5)], [3, 4]);
    expect(DiceRollPickerMotion.autoPose(0, 2.0).hop, greaterThan(20));
    expect(DicePlayer.forSum(11), 5);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: DiceRollPickerArt.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DiceRollPicker(previewTime: t),
      loop: DiceRollPicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; the button throws, 2 s after the dice stop they go home and it loops',
    (tester) async {
      await preparePort(tester, loadResources: DiceRollPickerArt.load);
      await tester.pumpWidget(portView(const DiceRollPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the dice are up in the air
      final e = _state(tester).engine;
      expect(e.shot.a.hop, greaterThan(10));
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(_button(tester));
      await _play(tester, .5);
      expect(e.mode, 1);
      expect(e.shot.a.hop + e.shot.b.hop, greaterThan(10)); // thrown again

      // Quiet: they slide home and the loop restarts.
      await _play(tester, 3.8);
      expect(e.mode, 0);
      expect(DiceMath.topFace(e.shot.a.m), 3);

      // A push on a die rolls it over; let go and it lies flat.
      await _play(tester, .3);
      final g = _state(tester).geo!;
      final a = e.shot.a;
      final z = a.hop + DiceMath.support(a.m);
      final at = Offset(g.sx(a.x, a.y, z), g.sy(a.x, a.y, z));
      final gesture = await tester.startGesture(at);
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(-6, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(e.shot.a.x, lessThan(a.x - 20));
      await gesture.up();
      await _play(tester, .5);
      expect(DiceMath.support(e.shot.a.m), closeTo(DiceMath.half, 1e-6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the result shows, the ticker sleeps, a throw lands at once',
    (tester) async {
      await preparePort(tester, loadResources: DiceRollPickerArt.load);
      await tester.pumpWidget(
        portView(const DiceRollPickerDemo(), reduced: true),
      );
      await tester.pump();
      await _play(tester, 2);
      expect(tester.hasRunningAnimations, isFalse);
      final e = _state(tester).engine;
      expect(e.shot.k, 1);
      expect(e.shot.sum, 7);
      final rest = await framePixels(tester);
      await tester.tapAt(_button(tester));
      await tester.pump();
      await tester.pump();
      expect(e.shot.a.hop, 0);
      await _play(tester, 2);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
