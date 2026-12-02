import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/pop_up_quest_card/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/pop_up_quest_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/pop_up_quest_card/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/pop_up_quest_card/pop_up_quest_card.dart';

import '../support/port_support.dart';

const _loop = PopUpQuestCardMotion.loop;

PopUpQuestClock _clock(WidgetTester tester) =>
    (tester.state(find.byType(PopUpQuestCard)) as dynamic).clock
        as PopUpQuestClock;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: PopUpQuestResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PopUpQuestCard(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PopUpQuestCard(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the first quest', (tester) async {
    await preparePort(tester, loadResources: PopUpQuestResources.load);
    await tester.pumpWidget(portView(const PopUpQuestCardDemo()));
    await tester.pump();
    final c = _clock(tester);
    await _frames(tester, 120);
    expect(
      c.scripted,
      isTrue,
    ); // the loop runs, still at rest (as in Swift, it opens at 3 s)
    expect(c.pose.o, 0);
    await _frames(tester, 90);
    expect(c.pose.o, greaterThan(.1));
    expect(c.active, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap opens a quest, a sideways drag looks, a drag down closes',
    (tester) async {
      await preparePort(tester, loadResources: PopUpQuestResources.load);
      await tester.pumpWidget(portView(const PopUpQuestCard(autoPlay: false)));
      await tester.pump();
      final c = _clock(tester);
      // Rocket Camp, top right.
      await tester.tapAt(const Offset(290, 62 + 176 + 100));
      await _frames(tester, 90);
      expect(c.active, 1);
      expect(c.pose.o, greaterThan(.95));

      var gesture = await tester.startGesture(const Offset(120, 300));
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(14, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(c.pose.yaw, greaterThan(.1));
      await gesture.up();
      await _frames(tester, 90);
      expect(c.pose.yaw.abs(), lessThan(.05));

      gesture = await tester.startGesture(const Offset(196, 250));
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(c.pose.o, lessThan(.75));
      await gesture.up();
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(c.pose.o, 0);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the list', (tester) async {
    await preparePort(tester, loadResources: PopUpQuestResources.load);
    await tester.pumpWidget(
      portView(const PopUpQuestCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
