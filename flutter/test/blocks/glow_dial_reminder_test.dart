import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glow_dial_reminder/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glow_dial_reminder/glow_dial_reminder.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glow_dial_reminder/motion.dart';

import '../support/port_support.dart';

GlowDialReminderState _state(WidgetTester tester) =>
    tester.state(find.byType(GlowDialReminder));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// 393 x 852, bottom inset 34: scale = 393 / 402.
const _s = 393 / 402;

void main() {
  test(
    'the film rises to 11, falls to 6, drains and blooms, and rests at 8',
    () {
      final f = GlowDialReminderFrame();
      GlowDialReminderMotion.film(0, f);
      expect(f.value, 8);
      GlowDialReminderMotion.film(1.7, f);
      expect(f.value.round(), 11);
      GlowDialReminderMotion.film(5.8, f);
      expect((f.value, f.off, f.pool), (6, 1, 0));
      GlowDialReminderMotion.film(9.99, f);
      expect((f.value, f.off), (8, 0));
      expect(f.pool, closeTo(1.06, 1e-9));
      expect(GlowDialReminderMotion.bedtime(8), (10, 0));
      expect(GlowDialReminderMotion.bedtime(6.75), (11, 15));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlowDialReminderResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlowDialReminder(previewTime: t),
      loop: GlowDialReminder.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag and a tap take over, 2 s later the film restarts',
    (tester) async {
      await preparePort(tester, loadResources: GlowDialReminderResources.load);
      await tester.pumpWidget(portView(const GlowDialReminderDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the goal climbs to 11
      expect(_state(tester).automatic, isTrue);
      expect(_state(tester).frame.value.round(), 11);
      expect(await framePixels(tester), isNot(equals(first)));

      // Drag the ruler two hours to the left: the goal grows by two.
      await _play(tester, 2.1); // t = 4.1, the goal rests at 6
      final g = await tester.startGesture(const Offset(196.5, 520 * _s));
      await tester.pump();
      expect(_state(tester).automatic, isFalse);
      for (var i = 0; i < 9; i++) {
        await g.moveBy(const Offset(-16 * _s, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _play(tester, .2);
      expect(_state(tester).frame.value, 8);

      // A tap on the toggle switches the reminder off.
      await tester.tapAt(const Offset(307 * _s, 216 * _s));
      await tester.pump();
      expect(_state(tester).shownEnabled, isFalse);
      await _play(tester, 1.5);
      expect(_state(tester).frame.ember, closeTo(1, 1e-6));

      // Quiet for 2 s: the values spring back, then the film starts over.
      await _play(tester, .6);
      expect(_state(tester).automatic, isFalse);
      await _play(tester, .8);
      expect(_state(tester).automatic, isTrue);
      expect(_state(tester).shownEnabled, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the rest frame holds; the dial still turns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlowDialReminderResources.load);
    await tester.pumpWidget(
      portView(const GlowDialReminderDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).frame.value, 8);

    // A quarter turn clockwise from the top of the dial: +3 hours.
    const c = Offset(306 * _s, 680 * _s);
    final g = await tester.startGesture(c + const Offset(0, -50));
    await tester.pump();
    for (var i = 1; i <= 9; i++) {
      final a = i * 10 * math.pi / 180;
      await g.moveTo(c + Offset(50 * math.sin(a), -50 * math.cos(a)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pump();
    expect(_state(tester).frame.value, 11);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).automatic, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
