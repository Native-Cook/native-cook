import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/morph_bubble_column/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/morph_bubble_column/morph_bubble_column.dart';
import 'package:native_cook_free_flutter/blocks/pickers/morph_bubble_column/motion.dart';

import '../support/port_support.dart';

MorphBubbleColumnEngine _engine(WidgetTester tester) =>
    tester.state<MorphBubbleColumnState>(find.byType(MorphBubbleColumn)).engine;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Offset _centre(MorphBubbleColumnBox b) => Offset(b.x + b.w / 2, b.y + b.h / 2);

Widget _stage(double t) => MorphBubbleColumn(previewTime: t);

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MorphBubbleColumnResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: MorphBubbleColumn.loop,
      between: [4.5, 7, 9.5, 13, 15],
    );
    // The film opens the third site and reads it.
    await pumpAt(tester, _stage, 7);
    final open = tester
        .state<MorphBubbleColumnState>(find.byType(MorphBubbleColumn))
        .shown;
    expect(open.openSite, MorphBubbleColumnMetrics.autoSite);
    expect(open.open, closeTo(1, .01));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap opens the selected site, a drag down closes it, then the film resumes',
    (tester) async {
      await preparePort(tester, loadResources: MorphBubbleColumnResources.load);
      await tester.pumpWidget(portView(const MorphBubbleColumnDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat (1.2 s): the selection walks to the second site
      var e = _engine(tester);
      expect(e.focusTarget, 1);
      expect(e.focus, greaterThan(.6));
      expect(e.boxes[0].scale, closeTo(1, .01)); // the entrance bloomed
      expect(await framePixels(tester), isNot(equals(first)));

      // A tap on the selected (second) bubble opens it full screen.
      await tester.tapAt(_centre(e.boxes[1]));
      await tester.pump();
      expect(e.openSite, 1);
      await _play(tester, 1.2);
      expect(e.open, closeTo(1, .03));
      expect(e.looping && e.hold > 0, isTrue);

      // A drag down closes it.
      final g = await tester.startGesture(const Offset(200, 400));
      for (var i = 1; i <= 12; i++) {
        await g.moveBy(
          const Offset(0, 30),
          timeStamp: Duration(milliseconds: 20 * i),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      await g.up(timeStamp: const Duration(milliseconds: 260));
      await _play(tester, 1.5);
      expect(e.openSite, -1);

      // The hold (8 s from the open, counted from the drag) runs out: the film restarts from rest.
      await _play(tester, 7);
      e = _engine(tester);
      expect(e.hold, lessThanOrEqualTo(0));
      expect(e.clock, lessThan(1));
      expect(e.focusTarget, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no film, a tap jumps the selection and the ticker sleeps',
    (tester) async {
      await preparePort(tester, loadResources: MorphBubbleColumnResources.load);
      await tester.pumpWidget(
        portView(const MorphBubbleColumnDemo(), reduced: true),
      );
      await tester.pump();
      await _play(tester, 2);
      expect(tester.hasRunningAnimations, isFalse);
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(await framePixels(tester), equals(rest));
      final e = _engine(tester);
      expect(e.focus, 0);
      await tester.tapAt(_centre(e.boxes[3]));
      await tester.pump();
      expect(e.focus, 3);
      await _play(tester, .3);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
