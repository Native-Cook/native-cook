import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/destination_swipe_stack/artwork.dart';
import 'package:native_cook_free_flutter/blocks/cards/destination_swipe_stack/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/destination_swipe_stack/destination_swipe_stack.dart';
import 'package:native_cook_free_flutter/blocks/cards/destination_swipe_stack/motion.dart';

import '../support/port_support.dart';

typedef _M = DestinationSwipeStackMotion;

// On the test phone the component's corner is at (26.5, 132.5): the front card's centre and arrow.
const _card = Offset(196.5, 402.5);
const _arrow = Offset(290.5, 255.5);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Finder _front(String title) => find.bySemanticsLabel(RegExp('^$title,'));

void main() {
  test('a card goes every two seconds and the deck comes round', () {
    expect(_M.script(.79, 4), 0);
    expect(_M.script(1.35, 4), closeTo(.5, 1e-9));
    expect(_M.script(2, 4), 1);
    expect(_M.script(7.99, 4), 4);
    final p = DestinationSwipeStackPose();
    _M.pose(p, 0, 4, 0, 0, false);
    expect((p.x, p.y, p.rotation, p.scale, p.face), (0, 0, 0, 1, 1));
    _M.pose(p, -1, 4, 0, 0, false);
    expect(p.y, _M.dropY);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: DestinationSwipeStackResources.load,
    );
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DestinationSwipeStack(previewTime: t),
      loop: DestinationSwipeStack.loop,
      between: [1.2, 2, 4, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo sends its first card away within two seconds',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(
        tester,
        loadResources: DestinationSwipeStackResources.load,
      );
      await tester.pumpWidget(portView(const DestinationSwipeStackDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      expect(_front('Ama Dablam'), findsOneWidget);
      await _frames(tester, 2);
      expect(tester.takeException(), isNull);
      expect(_front('Fire Valley'), findsOneWidget);
      expect(await framePixels(tester), isNot(equals(first)));
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a swipe sends the card away, the arrow opens the new one, the loop comes back',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(
        tester,
        loadResources: DestinationSwipeStackResources.load,
      );
      var changed = -1, opened = -1;
      await tester.pumpWidget(
        portView(
          DestinationSwipeStack(
            onChange: (i) => changed = i,
            onOpen: (i) => opened = i,
          ),
        ),
      );
      await tester.pump();
      await _frames(tester, .3);
      final gesture = await tester.startGesture(_card);
      for (var i = 0; i < 6; i++) {
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester, 1.3);
      expect(changed, 1);
      expect(_front('Fire Valley'), findsOneWidget);
      await tester.tapAt(_arrow);
      await tester.pump();
      expect(opened, 1);
      await _frames(
        tester,
        2.6,
      ); // 2.5 s at rest after the last touch, then the loop restarts...
      await _frames(tester, 1.4); // ...and sends this card away 0.8 s in
      expect(_front('Fairy Glen'), findsOneWidget);
      expect(changed, 2);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the first card; a swipe fades the deck through',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(
        tester,
        loadResources: DestinationSwipeStackResources.load,
      );
      await tester.pumpWidget(
        portView(const DestinationSwipeStackDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.dragFrom(_card, const Offset(0, 120));
      await tester.pump();
      await _frames(tester, .5);
      expect(_front('Fire Valley'), findsOneWidget);
      await _frames(tester, 3);
      expect(tester.hasRunningAnimations, isFalse);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
