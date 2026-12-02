import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/maps/quest_map_unroll/demo.dart';
import 'package:native_cook_free_flutter/blocks/maps/quest_map_unroll/motion.dart';
import 'package:native_cook_free_flutter/blocks/maps/quest_map_unroll/quest_map_unroll.dart';

import '../support/port_support.dart';

typedef _M = QuestMapUnrollMotion;

// On the test phone the map is 353 x 510 at (20, 158).
Offset _node(int i) => Offset(
  20 + _M.landmarks[i].$1 / 900 * 353,
  158 + _M.landmarks[i].$2 / 1300 * 510,
);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

QuestMapUnrollFrame _f(WidgetTester tester) =>
    (tester.state(find.byType(QuestMapUnroll)) as dynamic).f
        as QuestMapUnrollFrame;

void main() {
  test(
    'the loop unrolls, flies to the next level, shows its card and rolls up',
    () {
      final f = QuestMapUnrollFrame();
      _M.at(.5, f);
      expect(f.u, 0);
      _M.at(1.5, f);
      expect(f.u, closeTo(.5, 1e-9));
      _M.at(3.6, f);
      expect(f.wisp, closeTo(2.5, 1e-9));
      _M.at(5, f);
      expect(f.card, 1);
      expect(f.wisp, 3);
      _M.at(8.5, f);
      expect(f.u, 0);
      expect(f.card, 0);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: QuestMapUnrollResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => QuestMapUnroll(previewTime: t),
      loop: QuestMapUnroll.loop,
      between: [1.5, 3.6, 5.0, 7.4],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts unrolling the map', (tester) async {
    await preparePort(tester, loadResources: QuestMapUnrollResources.load);
    await tester.pumpWidget(portView(const QuestMapUnrollDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(_f(tester).u, greaterThan(.5));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap unrolls, a level sends the wisp and its card, a flick rolls it up',
    (tester) async {
      await preparePort(tester, loadResources: QuestMapUnrollResources.load);
      await tester.pumpWidget(portView(const QuestMapUnroll(autoPlay: false)));
      await tester.pump();
      expect(_f(tester).u, 0);
      await tester.tapAt(const Offset(196, 300));
      await _frames(tester, 1.5);
      expect(_f(tester).u, closeTo(1, 1e-3));

      await tester.tapAt(_node(4));
      await _frames(tester, 2.2);
      expect(_f(tester).wisp, 4);
      expect(_f(tester).level, 4);
      expect(_f(tester).card, greaterThan(.5));

      await tester.flingFrom(
        const Offset(196, 600),
        const Offset(0, -300),
        2000,
      );
      await _frames(tester, 2.5);
      expect(_f(tester).u, closeTo(0, 1e-3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rolled map still', (tester) async {
    await preparePort(tester, loadResources: QuestMapUnrollResources.load);
    await tester.pumpWidget(
      portView(const QuestMapUnrollDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_f(tester).u, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
